import 'package:flutter_test/flutter_test.dart';
import 'package:openclaw/services/privilege/privilege_types.dart';
import 'package:openclaw/services/privilege/root_service.dart';

/// Fake shell: canned output per command, records what ran.
class FakeShell {
  FakeShell(this.responses);

  final Map<String, CommandResult> responses;
  final List<String> ran = [];

  Future<CommandResult> call(String command) async {
    ran.add(command);
    for (final entry in responses.entries) {
      if (command.startsWith(entry.key)) return entry.value;
    }
    return const CommandResult(stdout: '', stderr: '', exitCode: 1);
  }
}

CommandResult out(String stdout, {int exitCode = 0}) {
  return CommandResult(stdout: stdout, stderr: '', exitCode: exitCode);
}

void main() {
  group('RootDetection.parseWhichSu', () {
    test('finds a su path', () {
      expect(RootDetection.parseWhichSu('/system/xbin/su\n'), isTrue);
      expect(RootDetection.parseWhichSu('/sbin/su'), isTrue);
    });

    test('empty output means no su', () {
      expect(RootDetection.parseWhichSu(''), isFalse);
      expect(RootDetection.parseWhichSu('   \n'), isFalse);
    });

    test('unrelated output does not count', () {
      expect(RootDetection.parseWhichSu('no su in /system/bin'), isFalse);
    });
  });

  group('RootDetection.parseBuildTags', () {
    test('test-keys is detected', () {
      expect(
        RootDetection.parseBuildTags('release-keys'),
        isFalse,
      );
      expect(
        RootDetection.parseBuildTags('test-keys'),
        isTrue,
      );
    });
  });

  group('RootDetection.parseSuPaths', () {
    test('any existing su path counts', () {
      expect(
        RootDetection.parseSuPaths({
          '/system/bin/su': false,
          '/system/xbin/su': true,
        }),
        isTrue,
      );
      expect(
        RootDetection.parseSuPaths({
          '/system/bin/su': false,
          '/system/xbin/su': false,
        }),
        isFalse,
      );
    });
  });

  group('RootDetection.parseIdOutput', () {
    test('uid=0 counts, other uids do not', () {
      expect(
        RootDetection.parseIdOutput('uid=0(root) gid=0(root)'),
        isTrue,
      );
      expect(
        RootDetection.parseIdOutput('uid=2000(shell) gid=2000(shell)'),
        isFalse,
      );
      expect(RootDetection.parseIdOutput(''), isFalse);
    });
  });

  group('RootDetection.evaluate', () {
    test('test-keys alone is not root', () {
      final result = RootDetection.evaluate(
        whichSuFound: false,
        suPathFound: false,
        testKeys: true,
        idIsRoot: false,
      );
      expect(result.isRooted, isFalse);
      expect(result.testKeysBuild, isTrue);
      expect(result.signals, contains('build tags contain test-keys'));
    });

    test('any su signal means rooted', () {
      for (final args in [
        (true, false, false),
        (false, true, false),
        (false, false, true),
      ]) {
        final result = RootDetection.evaluate(
          whichSuFound: args.$1,
          suPathFound: args.$2,
          testKeys: false,
          idIsRoot: args.$3,
        );
        expect(result.isRooted, isTrue);
      }
    });

    test('no signals means not rooted', () {
      final result = RootDetection.evaluate(
        whichSuFound: false,
        suPathFound: false,
        testKeys: false,
        idIsRoot: false,
      );
      expect(result.isRooted, isFalse);
      expect(result.signals, isEmpty);
    });
  });

  group('RootService.detect with a fake shell', () {
    test('detects root from which su', () async {
      final shell = FakeShell({
        'which su': out('/system/xbin/su\n'),
        'ls -d': out(''),
        'getprop ro.build.tags': out('release-keys\n'),
      });
      final service = RootService(shellRunner: shell.call);
      final result = await service.detect();
      expect(result.isRooted, isTrue);
      expect(result.signals.length, 1);
    });

    test('detects root from a known su path', () async {
      final shell = FakeShell({
        'which su': out(''),
        'ls -d': out('/system/bin/su\n'),
        'getprop ro.build.tags': out('release-keys\n'),
      });
      final service = RootService(shellRunner: shell.call);
      final result = await service.detect();
      expect(result.isRooted, isTrue);
    });

    test('reports not rooted on a clean device', () async {
      final shell = FakeShell({
        'which su': out(''),
        'ls -d': out(''),
        'getprop ro.build.tags': out('release-keys\n'),
      });
      final service = RootService(shellRunner: shell.call);
      final result = await service.detect();
      expect(result.isRooted, isFalse);
      expect(result.testKeysBuild, isFalse);
    });

    test('detect never invokes su', () async {
      final shell = FakeShell({
        'which su': out(''),
        'ls -d': out(''),
        'getprop ro.build.tags': out('release-keys\n'),
      });
      final service = RootService(shellRunner: shell.call);
      await service.detect();
      expect(
        shell.ran.any((c) => c.startsWith('su ')),
        isFalse,
      );
    });

    test('shell failures are treated as not rooted', () async {
      Future<CommandResult> failingShell(String command) async {
        throw Exception('no shell');
      }

      final service = RootService(shellRunner: failingShell);
      final result = await service.detect();
      expect(result.isRooted, isFalse);
    });
  });

  group('RootService.verifyRootAccess', () {
    test('needs approval before invoking su', () async {
      final shell = FakeShell({
        'su -c': out('uid=0(root) gid=0(root)\n'),
      });
      final service = RootService(shellRunner: shell.call);
      await expectLater(
        service.verifyRootAccess(),
        throwsA(isA<ApprovalDeniedException>()),
      );
      expect(shell.ran, isEmpty);
    });

    test('returns true when su reports uid 0', () async {
      final shell = FakeShell({
        'su -c': out('uid=0(root) gid=0(root)\n'),
      });
      final service = RootService(shellRunner: shell.call);
      expect(
        await service.verifyRootAccess(approvalAlreadyGranted: true),
        isTrue,
      );
    });

    test('returns false when su reports a non-root uid', () async {
      final shell = FakeShell({
        'su -c': out('uid=2000(shell) gid=2000(shell)\n'),
      });
      final service = RootService(shellRunner: shell.call);
      expect(
        await service.verifyRootAccess(approvalAlreadyGranted: true),
        isFalse,
      );
    });
  });

  group('RootService.runAsRoot', () {
    test('blocked commands never reach the shell', () async {
      final shell = FakeShell({});
      final service = RootService(shellRunner: shell.call);
      await expectLater(
        service.runAsRoot('rm -rf /', approvalAlreadyGranted: true),
        throwsA(isA<BlockedCommandException>()),
      );
      expect(shell.ran, isEmpty);
    });

    test('caution commands need approval', () async {
      final shell = FakeShell({
        'su -c': out('ok\n'),
      });
      final service = RootService(shellRunner: shell.call);
      await expectLater(
        service.runAsRoot('reboot'),
        throwsA(isA<ApprovalDeniedException>()),
      );
      expect(shell.ran, isEmpty);
    });

    test('safe commands run through su -c', () async {
      final shell = FakeShell({
        'su -c': out('hello\n'),
      });
      final service = RootService(shellRunner: shell.call);
      final result = await service.runAsRoot('echo hello');
      expect(result.stdout, 'hello\n');
      expect(result.succeeded, isTrue);
      expect(result.levelLabel, 'Root');
      expect(shell.ran.single, "su -c 'echo hello'");
    });

    test('caution commands run once approved', () async {
      final shell = FakeShell({
        'su -c': out(''),
      });
      final service = RootService(shellRunner: shell.call);
      final result = await service.runAsRoot(
        'rm -rf /tmp/old',
        approvalAlreadyGranted: true,
      );
      expect(result.succeeded, isTrue);
      expect(shell.ran.single, "su -c 'rm -rf /tmp/old'");
    });
  });

  group('RootService command building', () {
    test('shellEscape quotes single quotes safely', () {
      expect(RootService.shellEscape('echo hi'), "'echo hi'");
      expect(
        RootService.shellEscape("echo 'hi'"),
        "'echo '\\''hi'\\'''",
      );
    });

    test('buildSuCommand wraps the command', () {
      expect(
        RootService.buildSuCommand('id'),
        "su -c 'id'",
      );
      expect(
        RootService.buildSuCommand('  ls /  '),
        "su -c 'ls /'",
      );
    });
  });
}
