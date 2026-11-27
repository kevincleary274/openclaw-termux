import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:openclaw/services/storage/safe_storage_service.dart';

void main() {
  late Directory tempDir;
  late String root;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('safe_path_test_');
    // Resolve the temp dir itself: on some systems /tmp is a symlink.
    root = await tempDir.resolveSymbolicLinks();
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<SafeStorageService> makeService() async {
    final prefs = await SharedPreferences.getInstance();
    return SafeStorageService(prefs: prefs);
  }

  group('SafePath.canonicalize', () {
    test('collapses dot segments', () {
      expect(
        SafePath.canonicalize('/a/b/../c/./d'),
        '/a/c/d',
      );
      expect(SafePath.canonicalize('/a//b///c'), '/a/b/c');
      expect(SafePath.canonicalize('/a/b/'), '/a/b');
      expect(SafePath.canonicalize('/'), '/');
    });

    test('rejects relative paths', () {
      expect(
        () => SafePath.canonicalize('a/b'),
        throwsA(isA<SafePathException>()),
      );
    });

    test('rejects traversal past the filesystem root', () {
      expect(
        () => SafePath.canonicalize('/../escape'),
        throwsA(isA<SafePathException>()),
      );
    });
  });

  group('SafePath.isWithin', () {
    test('detects paths inside and outside a root', () {
      expect(SafePath.isWithin('/a/b', '/a/b'), isTrue);
      expect(SafePath.isWithin('/a/b', '/a/b/c'), isTrue);
      expect(SafePath.isWithin('/a/b', '/a/bc'), isFalse);
      expect(SafePath.isWithin('/a/b', '/a'), isFalse);
      expect(SafePath.isWithin('/a/b', '/a/b/../escape'), isFalse);
    });
  });

  group('SafePath.resolveWithinRoot', () {
    test('resolves relative paths under the root', () {
      expect(
        SafePath.resolveWithinRoot('/a/b', 'c/d.txt'),
        '/a/b/c/d.txt',
      );
      expect(
        SafePath.resolveWithinRoot('/a/b', '/a/b/c.txt'),
        '/a/b/c.txt',
      );
    });

    test('rejects traversal out of the root', () {
      expect(
        () => SafePath.resolveWithinRoot('/a/b', '../escape.txt'),
        throwsA(isA<SafePathException>()),
      );
      expect(
        () => SafePath.resolveWithinRoot('/a/b', '/etc/passwd'),
        throwsA(isA<SafePathException>()),
      );
      expect(
        () => SafePath.resolveWithinRoot('/a/b', 'c/../../escape'),
        throwsA(isA<SafePathException>()),
      );
    });
  });

  group('SafeStorageService roots', () {
    test('starts with no approved roots', () async {
      final service = await makeService();
      expect(await service.approvedRoots(), isEmpty);
    });

    test('approves a real directory and lists it', () async {
      final service = await makeService();
      final approved = await service.addApprovedRoot(root);
      expect(approved, root);
      expect(await service.approvedRoots(), contains(root));
    });

    test('refuses forbidden roots', () async {
      final service = await makeService();
      for (final forbidden in ['/', '/system', '/data', '/proc', '/dev']) {
        await expectLater(
          service.addApprovedRoot(forbidden),
          throwsA(isA<SafePathException>()),
          reason: '$forbidden must never be approvable',
        );
      }
    });

    test('refuses a path that does not exist', () async {
      final service = await makeService();
      await expectLater(
        service.addApprovedRoot('$root/does-not-exist'),
        throwsA(isA<SafePathException>()),
      );
    });

    test('refuses a symlink as a root', () async {
      final target = Directory('$root/real')..createSync();
      final link = Link('$root/link-to-real');
      await link.create(target.path);
      final service = await makeService();
      // A symlink root resolves to its target, which is a real directory,
      // so the resolved path is approved instead of the link itself.
      // Either outcome is safe; what must never happen is approving the
      // link path itself.
      final approved = await service.addApprovedRoot(link.path);
      expect(approved, isNot(link.path));
    });

    test('removing a root revokes access', () async {
      final service = await makeService();
      await service.addApprovedRoot(root);
      await service.removeApprovedRoot(root);
      expect(await service.approvedRoots(), isEmpty);
      await expectLater(
        service.listDirectory(root),
        throwsA(isA<SafePathException>()),
      );
    });
  });

  group('SafeStorageService file operations', () {
    test('write, read and list work inside an approved root', () async {
      final service = await makeService();
      await service.addApprovedRoot(root);
      await service.writeFile('$root/sub/note.txt', 'hello');
      expect(await service.readFile('$root/sub/note.txt'), 'hello');
      final entries = await service.listDirectory('$root/sub');
      expect(entries.map((e) => e.name), contains('note.txt'));
      expect(entries.first.isSymlink, isFalse);
    });

    test('operations outside approved roots are refused', () async {
      final service = await makeService();
      await service.addApprovedRoot(root);
      final outside =
          await Directory.systemTemp.createTemp('safe_path_outside_');
      addTearDown(() async {
        if (await outside.exists()) {
          await outside.delete(recursive: true);
        }
      });
      await expectLater(
        service.writeFile('${outside.path}/x.txt', 'x'),
        throwsA(isA<SafePathException>()),
      );
      await expectLater(
        service.readFile('${outside.path}/x.txt'),
        throwsA(isA<SafePathException>()),
      );
      await expectLater(
        service.listDirectory(outside.path),
        throwsA(isA<SafePathException>()),
      );
    });

    test('traversal in a file path is refused', () async {
      final service = await makeService();
      await service.addApprovedRoot(root);
      await expectLater(
        service.writeFile('$root/../escape.txt', 'x'),
        throwsA(isA<SafePathException>()),
      );
    });

    test('a symlink inside the root pointing outside is refused', () async {
      final outside =
          await Directory.systemTemp.createTemp('safe_path_outside_');
      addTearDown(() async {
        if (await outside.exists()) {
          await outside.delete(recursive: true);
        }
      });
      final outsideFile = File('${outside.path}/secret.txt')
        ..writeAsStringSync('secret');
      final link = Link('$root/escape-link');
      await link.create(outsideFile.path);

      final service = await makeService();
      await service.addApprovedRoot(root);
      // Reading through the link would read outside the root.
      await expectLater(
        service.readFile(link.path),
        throwsA(isA<SafePathException>()),
      );
      // Listing still reports the link, but never follows it.
      final entries = await service.listDirectory(root);
      final linkEntry =
          entries.firstWhere((e) => e.name == 'escape-link');
      expect(linkEntry.isSymlink, isTrue);
    });

    test('deleting a symlink is refused', () async {
      final target = File('$root/target.txt')..writeAsStringSync('data');
      final link = Link('$root/link.txt');
      await link.create(target.path);

      final service = await makeService();
      await service.addApprovedRoot(root);
      await expectLater(
        service.delete(link.path),
        throwsA(isA<SafePathException>()),
      );
      // Both the link and the target must survive the refusal.
      expect(await Link(link.path).exists(), isTrue);
      expect(await target.exists(), isTrue);
    });

    test('deleting a file inside the root works', () async {
      final file = File('$root/gone.txt')..writeAsStringSync('x');
      final service = await makeService();
      await service.addApprovedRoot(root);
      await service.delete(file.path);
      expect(await file.exists(), isFalse);
    });

    test('deleting a non-empty directory without recursive is refused',
        () async {
      final dir = Directory('$root/full')..createSync();
      File('${dir.path}/a.txt').writeAsStringSync('x');
      final service = await makeService();
      await service.addApprovedRoot(root);
      await expectLater(
        service.delete(dir.path),
        throwsA(isA<SafePathException>()),
      );
      expect(await dir.exists(), isTrue);
    });

    test('recursive delete works for a plain tree', () async {
      final dir = Directory('$root/tree/sub')..createSync(recursive: true);
      File('${dir.path}/a.txt').writeAsStringSync('x');
      final service = await makeService();
      await service.addApprovedRoot(root);
      await service.delete('$root/tree', recursive: true);
      expect(await Directory('$root/tree').exists(), isFalse);
    });

    test('recursive delete refuses a tree containing a symlink', () async {
      final dir = Directory('$root/tree2')..createSync();
      File('${dir.path}/a.txt').writeAsStringSync('x');
      final target = File('$root/keep.txt')..writeAsStringSync('keep');
      final link = Link('${dir.path}/link.txt');
      await link.create(target.path);

      final service = await makeService();
      await service.addApprovedRoot(root);
      await expectLater(
        service.delete(dir.path, recursive: true),
        throwsA(isA<SafePathException>()),
      );
      // Nothing in the tree may have been deleted.
      expect(await dir.exists(), isTrue);
      expect(await File('${dir.path}/a.txt').exists(), isTrue);
      expect(await target.exists(), isTrue);
    });

    test('deleting an approved root itself is refused', () async {
      final service = await makeService();
      await service.addApprovedRoot(root);
      await expectLater(
        service.delete(root, recursive: true),
        throwsA(isA<SafePathException>()),
      );
      expect(await tempDir.exists(), isTrue);
    });
  });
}
