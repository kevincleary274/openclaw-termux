import 'package:flutter_test/flutter_test.dart';
import 'package:openclaw/models/memory_entry.dart';
import 'package:openclaw/services/memory/memory_database.dart';
import 'package:openclaw/services/memory/memory_service.dart';

/// In-memory fake: sqflite needs platform channels and cannot run under
/// `flutter test` without a ffi backend, so all service logic is tested
/// against this fake. The sqflite implementation is code-reviewed only.
class FakeMemoryRepository implements MemoryRepository {
  final Map<String, MemoryEntry> _entries = {};

  @override
  Future<void> init() async {}

  @override
  Future<void> insert(MemoryEntry entry) async {
    _entries[entry.id] = entry;
  }

  @override
  Future<void> update(MemoryEntry entry) async {
    _entries[entry.id] = entry;
  }

  @override
  Future<void> delete(String id) async {
    _entries.remove(id);
  }

  @override
  Future<MemoryEntry?> getById(String id) async => _entries[id];

  @override
  Future<List<MemoryEntry>> listAll() async {
    final list = _entries.values.toList();
    list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  @override
  Future<List<MemoryEntry>> search(String query) async {
    final trimmed = query.trim().toLowerCase();
    if (trimmed.isEmpty) return listAll();
    final list = _entries.values
        .where(
          (e) =>
              e.title.toLowerCase().contains(trimmed) ||
              e.content.toLowerCase().contains(trimmed),
        )
        .toList();
    list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  @override
  Future<List<MemoryEntry>> listByCategory(MemoryCategory category) async {
    final list =
        _entries.values.where((e) => e.category == category).toList();
    list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  @override
  Future<void> deleteAll() async {
    _entries.clear();
  }

  @override
  Future<void> close() async {}
}

void main() {
  late MemoryService service;

  setUp(() {
    service = MemoryService(repository: FakeMemoryRepository());
  });

  test('add stores an entry and returns it with an id', () async {
    final entry = await service.add(
      title: 'User name',
      content: 'The user is called Shahnewz',
      category: MemoryCategory.fact,
    );
    expect(entry.id, isNotEmpty);
    expect(entry.title, 'User name');
    expect(entry.category, MemoryCategory.fact);

    final fetched = await service.get(entry.id);
    expect(fetched, isNotNull);
    expect(fetched!.content, 'The user is called Shahnewz');
  });

  test('add trims title and content', () async {
    final entry = await service.add(
      title: '  spaced  ',
      content: '  padded  ',
    );
    expect(entry.title, 'spaced');
    expect(entry.content, 'padded');
  });

  test('add rejects empty title and empty content', () async {
    await expectLater(
      service.add(title: '  ', content: 'x'),
      throwsArgumentError,
    );
    await expectLater(
      service.add(title: 'x', content: '  '),
      throwsArgumentError,
    );
  });

  test('edit updates fields and bumps updatedAt', () async {
    final entry = await service.add(title: 'Old', content: 'old content');
    final updated = await service.edit(
      entry,
      title: 'New',
      category: MemoryCategory.preference,
    );
    expect(updated.title, 'New');
    expect(updated.content, 'old content');
    expect(updated.category, MemoryCategory.preference);
    expect(
      updated.updatedAt.isAfter(entry.updatedAt) ||
          updated.updatedAt.isAtSameMomentAs(entry.updatedAt),
      isTrue,
    );
    final fetched = await service.get(entry.id);
    expect(fetched!.title, 'New');
  });

  test('edit ignores blank title and content', () async {
    final entry = await service.add(title: 'Keep', content: 'keep me');
    final updated = await service.edit(entry, title: '   ', content: '');
    expect(updated.title, 'Keep');
    expect(updated.content, 'keep me');
  });

  test('remove deletes the entry', () async {
    final entry = await service.add(title: 'Temp', content: 'temp');
    await service.remove(entry.id);
    expect(await service.get(entry.id), isNull);
    expect(await service.listAll(), isEmpty);
  });

  test('search matches title and content case-insensitively', () async {
    await service.add(title: 'Cat facts', content: 'Cats sleep a lot');
    await service.add(title: 'Dog facts', content: 'Dogs bark');
    await service.add(title: 'Birds', content: 'Cats are not birds');

    final cats = await service.search('cats');
    expect(cats.length, 2);

    final dogs = await service.search('DOG');
    expect(dogs.length, 1);
    expect(dogs.first.title, 'Dog facts');

    final all = await service.search('');
    expect(all.length, 3);
  });

  test('listByCategory filters correctly', () async {
    await service.add(
      title: 'A',
      content: 'a',
      category: MemoryCategory.fact,
    );
    await service.add(
      title: 'B',
      content: 'b',
      category: MemoryCategory.preference,
    );
    await service.add(
      title: 'C',
      content: 'c',
      category: MemoryCategory.fact,
    );

    final facts = await service.listByCategory(MemoryCategory.fact);
    expect(facts.length, 2);
    final prefs = await service.listByCategory(MemoryCategory.preference);
    expect(prefs.length, 1);
    final notes = await service.listByCategory(MemoryCategory.note);
    expect(notes, isEmpty);
  });

  test('export/import round-trips entries', () async {
    await service.add(
      title: 'One',
      content: 'first',
      category: MemoryCategory.fact,
    );
    await service.add(
      title: 'Two',
      content: 'second',
      category: MemoryCategory.note,
    );

    final json = await service.exportJson();
    expect(json, contains('One'));
    expect(json, contains('Two'));

    await service.wipeAll();
    expect(await service.listAll(), isEmpty);

    final imported = await service.importJson(json);
    expect(imported, 2);
    final entries = await service.listAll();
    expect(entries.map((e) => e.title).toSet(), {'One', 'Two'});
  });

  test('import rejects malformed JSON', () async {
    await expectLater(
      service.importJson('not json'),
      throwsFormatException,
    );
    await expectLater(
      service.importJson('{"not": "a list"}'),
      throwsFormatException,
    );
    await expectLater(
      service.importJson('[1, 2, 3]'),
      throwsFormatException,
    );
  });

  test('import replaces entries with existing ids', () async {
    final entry = await service.add(title: 'Original', content: 'v1');
    final json = await service.exportJson();
    await service.edit(entry, title: 'Changed', content: 'v2');
    await service.importJson(json);
    final restored = await service.get(entry.id);
    expect(restored!.title, 'Original');
    expect((await service.listAll()).length, 1);
  });

  test('wipeAll deletes everything', () async {
    await service.add(title: 'A', content: 'a');
    await service.add(title: 'B', content: 'b');
    await service.wipeAll();
    expect(await service.listAll(), isEmpty);
  });

  test('MemoryEntry map round-trip preserves fields', () {
    final now = DateTime.now();
    final entry = MemoryEntry(
      id: 'id-1',
      title: 'T',
      content: 'C',
      category: MemoryCategory.preference,
      createdAt: now,
      updatedAt: now,
    );
    final restored = MemoryEntry.fromMap(entry.toMap());
    expect(restored.id, 'id-1');
    expect(restored.title, 'T');
    expect(restored.category, MemoryCategory.preference);
    // Maps store milliseconds, so compare at millisecond precision.
    expect(
      restored.createdAt.millisecondsSinceEpoch,
      now.millisecondsSinceEpoch,
    );
  });

  test('MemoryEntry fromMap tolerates unknown category', () {
    final restored = MemoryEntry.fromMap(<String, Object?>{
      'id': 'x',
      'title': 't',
      'content': 'c',
      'category': 'not_a_category',
      'created_at': 0,
      'updated_at': 0,
    });
    expect(restored.category, MemoryCategory.other);
  });
}
