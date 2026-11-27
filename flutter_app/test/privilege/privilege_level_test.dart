import 'package:flutter_test/flutter_test.dart';
import 'package:openclaw/services/privilege/danger_check.dart';
import 'package:openclaw/services/privilege/privilege_service.dart';
import 'package:openclaw/services/privilege/privilege_types.dart';

class FakeBackend implements PrivilegeBackend {
  FakeBackend(this.level, {this.available = true});

  @override
  final PrivilegeLevel level;

  final bool available;
  final List<String> ran = [];

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<CommandResult> run(
    String command, {
    bool approvalAlreadyGranted = false,
  }) async {
    ran.add(command);
    return CommandResult(
      stdout: 'ran via ${level.label}',
      stderr: '',
      exitCode: 0,
      levelLabel: level.label,
    );
  }
}

void main() {
  group('PrivilegeLevelResolver', () {
    test('root wins over everything', () {
      expect(
        PrivilegeLevelResolver.resolve(
          isRooted: true,
          shizukuReady: true,
          adbReady: true,
        ),
        PrivilegeLevel.root,
      );
    });

    test('shizuku wins over adb', () {
      expect(
        PrivilegeLevelResolver.resolve(
          isRooted: false,
          shizukuReady: true,
          adbReady: true,
        ),
        PrivilegeLevel.shizuku,
      );
    });

    test('adb alone gives adb', () {
      expect(
        PrivilegeLevelResolver.resolve(
          isRooted: false,
          shizukuReady: false,
          adbReady: true,
        ),
        PrivilegeLevel.adb,
      );
    });

    test('nothing available gives none', () {
      expect(
        PrivilegeLevelResolver.resolve(
          isRooted: false,
          shizukuReady: false,
          adbReady: false,
        ),
        PrivilegeLevel.none,
      );
    });

    test('level ranks order none < adb < shizuku < root', () {
      expect(
        PrivilegeLevel.none.rank < PrivilegeLevel.adb.rank,
        isTrue,
      );
      expect(
        PrivilegeLevel.adb.rank < PrivilegeLevel.shizuku.rank,
        isTrue,
      );
      expect(
        PrivilegeLevel.shizuku.rank < PrivilegeLevel.root.rank,
        isTrue,
      );
    });
  });

  group('PrivilegeService.detectLevel with fake backends', () {
    test('detects shizuku when only shizuku is available', () async {
      final service = PrivilegeService(
        backends: [
          FakeBackend(PrivilegeLevel.shizuku),
          FakeBackend(PrivilegeLevel.root, available: false),
        ],
      );
      expect(await service.detectLevel(), PrivilegeLevel.shizuku);
    });

    test('detects root when root is available', () async {
      final service = PrivilegeService(
        backends: [
          FakeBackend(PrivilegeLevel.shizuku),
          FakeBackend(PrivilegeLevel.root),
        ],
      );
      expect(await service.detectLevel(), PrivilegeLevel.root);
    });

    test('detects none when no backend is available', () async {
      final service = PrivilegeService(
        backends: [
          FakeBackend(PrivilegeLevel.shizuku, available: false),
          FakeBackend(PrivilegeLevel.root, available: false),
        ],
      );
      // ADB status comes from the real AdbService channel, which is
      // absent in tests and reports false.
      expect(await service.detectLevel(), PrivilegeLevel.none);
    });
  });

  group('PrivilegeService.runPrivilegedCommand', () {
    test('blocked commands never run on any backend', () async {
      final shizuku = FakeBackend(PrivilegeLevel.shizuku);
      final root = FakeBackend(PrivilegeLevel.root);
      final service = PrivilegeService(
        backends: [shizuku, root],
        approvalHandler: (_) async => true,
      );
      await expectLater(
        service.runPrivilegedCommand('rm -rf /'),
        throwsA(isA<BlockedCommandException>()),
      );
      expect(shizuku.ran, isEmpty);
      expect(root.ran, isEmpty);
    });

    test('safe commands run without an approval handler', () async {
      final shizuku = FakeBackend(PrivilegeLevel.shizuku);
      final service = PrivilegeService(backends: [shizuku]);
      final result = await service.runPrivilegedCommand('id');
      expect(result.stdout, 'ran via Shizuku');
      expect(shizuku.ran, ['id']);
    });

    test('prefers shizuku over root (least privilege)', () async {
      final shizuku = FakeBackend(PrivilegeLevel.shizuku);
      final root = FakeBackend(PrivilegeLevel.root);
      final service = PrivilegeService(backends: [root, shizuku]);
      await service.runPrivilegedCommand('id');
      expect(shizuku.ran, ['id']);
      expect(root.ran, isEmpty);
    });

    test('preferLevel forces a specific backend', () async {
      final shizuku = FakeBackend(PrivilegeLevel.shizuku);
      final root = FakeBackend(PrivilegeLevel.root);
      final service = PrivilegeService(backends: [shizuku, root]);
      await service.runPrivilegedCommand(
        'id',
        preferLevel: PrivilegeLevel.root,
      );
      expect(shizuku.ran, isEmpty);
      expect(root.ran, ['id']);
    });

    test('preferLevel with no such backend throws', () async {
      final shizuku = FakeBackend(PrivilegeLevel.shizuku);
      final service = PrivilegeService(backends: [shizuku]);
      await expectLater(
        service.runPrivilegedCommand(
          'id',
          preferLevel: PrivilegeLevel.root,
        ),
        throwsA(isA<NoPrivilegeBackendException>()),
      );
    });

    test('no backend available throws', () async {
      final service = PrivilegeService(
        backends: [FakeBackend(PrivilegeLevel.shizuku, available: false)],
      );
      await expectLater(
        service.runPrivilegedCommand('id'),
        throwsA(isA<NoPrivilegeBackendException>()),
      );
    });

    test('caution without an approval handler is denied', () async {
      final shizuku = FakeBackend(PrivilegeLevel.shizuku);
      final service = PrivilegeService(backends: [shizuku]);
      await expectLater(
        service.runPrivilegedCommand('reboot'),
        throwsA(isA<ApprovalDeniedException>()),
      );
      expect(shizuku.ran, isEmpty);
    });

    test('caution with a denying handler is denied', () async {
      final shizuku = FakeBackend(PrivilegeLevel.shizuku);
      final service = PrivilegeService(
        backends: [shizuku],
        approvalHandler: (_) async => false,
      );
      await expectLater(
        service.runPrivilegedCommand('reboot'),
        throwsA(isA<ApprovalDeniedException>()),
      );
      expect(shizuku.ran, isEmpty);
    });

    test('caution with an allowing handler runs', () async {
      final shizuku = FakeBackend(PrivilegeLevel.shizuku);
      PrivilegeApprovalRequest? seen;
      final service = PrivilegeService(
        backends: [shizuku],
        approvalHandler: (request) async {
          seen = request;
          return true;
        },
      );
      await service.runPrivilegedCommand('reboot');
      expect(shizuku.ran, ['reboot']);
      expect(seen, isNotNull);
      expect(seen!.command, 'reboot');
      expect(seen!.rating, DangerRating.caution);
      expect(seen!.level, PrivilegeLevel.shizuku);
    });

    test('empty command is refused', () async {
      final service = PrivilegeService(
        backends: [FakeBackend(PrivilegeLevel.shizuku)],
      );
      await expectLater(
        service.runPrivilegedCommand('   '),
        throwsA(isA<PrivilegeException>()),
      );
    });
  });
}
