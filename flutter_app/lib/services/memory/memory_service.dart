import 'dart:convert';
import 'package:uuid/uuid.dart';
import '../../models/memory_entry.dart';
import 'memory_database.dart';

/// Business logic for persistent memory. All storage goes through a
/// [MemoryRepository], so tests inject an in-memory fake while the app uses
/// [SqfliteMemoryRepository].
///
/// Memory data stays on-device. Export produces a JSON string only when the
/// user asks for it, and import reads only a file the user picked.
class MemoryService {
  final MemoryRepository _repository;
  final Uuid _uuid;

  MemoryService({MemoryRepository? repository, Uuid? uuid})
      : _repository = repository ?? SqfliteMemoryRepository(),
        _uuid = uuid ?? const Uuid();

  Future<void> init() => _repository.init();

  Future<MemoryEntry> add({
    required String title,
    required String content,
    MemoryCategory category = MemoryCategory.note,
  }) async {
    final trimmedTitle = title.trim();
    final trimmedContent = content.trim();
    if (trimmedTitle.isEmpty) {
      throw ArgumentError('Memory title must not be empty');
    }
    if (trimmedContent.isEmpty) {
      throw ArgumentError('Memory content must not be empty');
    }
    final now = DateTime.now();
    final entry = MemoryEntry(
      id: _uuid.v4(),
      title: trimmedTitle,
      content: trimmedContent,
      category: category,
      createdAt: now,
      updatedAt: now,
    );
    await _repository.insert(entry);
    return entry;
  }

  Future<MemoryEntry> edit(
    MemoryEntry entry, {
    String? title,
    String? content,
    MemoryCategory? category,
  }) async {
    final updated = entry.copyWith(
      title: title?.trim().isEmpty == true ? entry.title : title?.trim(),
      content:
          content?.trim().isEmpty == true ? entry.content : content?.trim(),
      category: category,
      updatedAt: DateTime.now(),
    );
    await _repository.update(updated);
    return updated;
  }

  Future<void> remove(String id) => _repository.delete(id);

  Future<MemoryEntry?> get(String id) => _repository.getById(id);

  Future<List<MemoryEntry>> listAll() => _repository.listAll();

  Future<List<MemoryEntry>> search(String query) =>
      _repository.search(query);

  Future<List<MemoryEntry>> listByCategory(MemoryCategory category) =>
      _repository.listByCategory(category);

  /// Deletes every memory entry. User-initiated only; there is no automatic
  /// wipe anywhere in the app.
  Future<void> wipeAll() => _repository.deleteAll();

  /// Exports all entries as a JSON array string. Caller decides where the
  /// string goes (file picker / share sheet); nothing is uploaded.
  Future<String> exportJson() async {
    final entries = await _repository.listAll();
    final list = entries.map((e) => e.toJson()).toList();
    return const JsonEncoder.withIndent('  ').convert(list);
  }

  /// Imports entries from a JSON array string produced by [exportJson].
  /// Entries with ids that already exist are replaced. Returns the number
  /// of entries imported. Throws [FormatException] on bad input.
  Future<int> importJson(String json) async {
    final decoded = jsonDecode(json);
    if (decoded is! List) {
      throw const FormatException('Expected a JSON array of memory entries');
    }
    var count = 0;
    for (final item in decoded) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Expected each entry to be an object');
      }
      final entry = MemoryEntry.fromJson(
        Map<String, Object?>.from(item),
      );
      await _repository.insert(entry);
      count++;
    }
    return count;
  }

  Future<void> dispose() => _repository.close();
}
