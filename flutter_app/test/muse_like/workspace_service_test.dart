import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:openclaw/models/workspace_doc.dart';
import 'package:openclaw/services/workspace/workspace_service.dart';

void main() {
  late Directory tempDir;
  late WorkspaceService service;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('workspace_test');
    service = WorkspaceService(directory: tempDir);
    await service.init();
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('create writes a markdown file with front-matter', () async {
    final doc = await service.create(title: 'My Note');
    expect(doc.id, isNotEmpty);
    expect(doc.title, 'My Note');

    final file = File('${tempDir.path}/${doc.fileName}');
    expect(await file.exists(), isTrue);
    final raw = await file.readAsString();
    expect(raw, contains('<!-- id: ${doc.id} -->'));
    expect(raw, contains('# My Note'));
  });

  test('create rejects empty title', () async {
    await expectLater(service.create(title: '   '), throwsArgumentError);
  });

  test('create with explicit content keeps it', () async {
    final doc = await service.create(
      title: 'Custom',
      content: '# Custom\n\nHello world',
    );
    expect(doc.content, contains('Hello world'));
  });

  test('templates produce starter content', () {
    final note = WorkspaceService.templateContent(
      WorkspaceTemplate.note,
      'T',
    );
    expect(note, contains('# T'));

    final plan = WorkspaceService.templateContent(
      WorkspaceTemplate.plan,
      'T',
    );
    expect(plan, contains('## Steps'));

    final checklist = WorkspaceService.templateContent(
      WorkspaceTemplate.checklist,
      'T',
    );
    expect(checklist, contains('- [ ]'));

    final blank = WorkspaceService.templateContent(
      WorkspaceTemplate.blank,
      'T',
    );
    expect(blank, '# T\n\n');
  });

  test('create with template fills content', () async {
    final doc = await service.create(
      title: 'Shopping',
      template: WorkspaceTemplate.checklist,
    );
    expect(doc.content, contains('- [ ]'));
  });

  test('listAll reads docs back sorted by updatedAt', () async {
    await service.create(title: 'First');
    await Future<void>.delayed(const Duration(milliseconds: 10));
    await service.create(title: 'Second');
    final docs = await service.listAll();
    expect(docs.length, 2);
    expect(docs.first.title, 'Second');
    expect(docs.last.title, 'First');
  });

  test('get returns a doc by id', () async {
    final doc = await service.create(title: 'Find me');
    final fetched = await service.get(doc.id);
    expect(fetched, isNotNull);
    expect(fetched!.title, 'Find me');
    expect(await service.get('missing-id'), isNull);
  });

  test('update changes content and title', () async {
    final doc = await service.create(title: 'Old title');
    final updated = await service.update(
      doc,
      title: 'New title',
      content: '# New title\n\nNew body',
    );
    expect(updated.title, 'New title');
    expect(updated.content, contains('New body'));

    final fetched = await service.get(doc.id);
    expect(fetched!.title, 'New title');

    // The old file is gone; only one file remains.
    final files = await tempDir
        .list()
        .where((e) => e.path.endsWith('.md'))
        .toList();
    expect(files.length, 1);
  });

  test('update ignores blank title', () async {
    final doc = await service.create(title: 'Keep');
    final updated = await service.update(doc, title: '   ');
    expect(updated.title, 'Keep');
  });

  test('remove deletes the file', () async {
    final doc = await service.create(title: 'Delete me');
    await service.remove(doc.id);
    expect(await service.get(doc.id), isNull);
    expect(await service.listAll(), isEmpty);
  });

  test('remove of missing id is a no-op', () async {
    await service.remove('no-such-id');
  });

  test('search matches title and content case-insensitively', () async {
    await service.create(title: 'Grocery list', content: 'milk, eggs');
    await service.create(title: 'Ideas', content: 'build a robot');
    await service.create(title: 'Milkshake recipe', content: 'blend it');

    final milk = await service.search('milk');
    expect(milk.length, 2);

    final robot = await service.search('ROBOT');
    expect(robot.length, 1);
    expect(robot.first.title, 'Ideas');

    expect(await service.search(''), hasLength(3));
    expect(await service.search('zzz'), isEmpty);
  });

  test('exportDoc writes a copy to the target directory', () async {
    final doc = await service.create(
      title: 'Export me',
      content: '# Export me\n\nbody',
    );
    final exportDir =
        await Directory.systemTemp.createTemp('workspace_export');
    try {
      final file = await service.exportDoc(doc, targetDir: exportDir);
      expect(await file.exists(), isTrue);
      expect(await file.readAsString(), contains('body'));
    } finally {
      await exportDir.delete(recursive: true);
    }
  });

  test('fileName is slugified and unique per id', () {
    final now = DateTime.now();
    final doc = WorkspaceDoc(
      id: 'abc-123',
      title: 'Hello, World! 2026',
      createdAt: now,
      updatedAt: now,
    );
    expect(doc.fileName, 'abc-123_hello-world-2026.md');

    final empty = WorkspaceDoc(
      id: 'x',
      title: '!!!',
      createdAt: now,
      updatedAt: now,
    );
    expect(empty.fileName, 'x_doc.md');
  });

  test('fileName keeps Bangla letters', () {
    final now = DateTime.now();
    final doc = WorkspaceDoc(
      id: 'bn',
      title: 'আমার নোট',
      createdAt: now,
      updatedAt: now,
    );
    expect(doc.fileName, contains('আমার-নোট'));
  });

  test('docs survive a service restart (new instance, same dir)', () async {
    final doc = await service.create(title: 'Survivor');
    final service2 = WorkspaceService(directory: tempDir);
    await service2.init();
    final fetched = await service2.get(doc.id);
    expect(fetched, isNotNull);
    expect(fetched!.title, 'Survivor');
  });

  test('WorkspaceDoc map round-trip', () {
    final now = DateTime.now();
    final doc = WorkspaceDoc(
      id: 'd1',
      title: 'T',
      content: 'C',
      createdAt: now,
      updatedAt: now,
    );
    final restored = WorkspaceDoc.fromMap(doc.toMap());
    expect(restored.id, 'd1');
    expect(restored.content, 'C');
    // Maps store milliseconds, so compare at millisecond precision.
    expect(
      restored.createdAt.millisecondsSinceEpoch,
      now.millisecondsSinceEpoch,
    );
  });
}
