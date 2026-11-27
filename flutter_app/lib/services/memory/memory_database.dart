import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../../models/memory_entry.dart';

/// Storage contract for memory entries. The sqflite implementation lives
/// here; tests use an in-memory fake because sqflite needs platform
/// channels and cannot run under `flutter test` without a ffi backend.
abstract class MemoryRepository {
  Future<void> init();
  Future<void> insert(MemoryEntry entry);
  Future<void> update(MemoryEntry entry);
  Future<void> delete(String id);
  Future<MemoryEntry?> getById(String id);
  Future<List<MemoryEntry>> listAll();
  Future<List<MemoryEntry>> search(String query);
  Future<List<MemoryEntry>> listByCategory(MemoryCategory category);
  Future<void> deleteAll();
  Future<void> close();
}

/// sqflite-backed memory store. Database file lives in the app-private
/// databases directory, so memory data never leaves the device.
///
/// Code-reviewed only: sqflite cannot run in `flutter test` here, so this
/// class needs a real-device pass before release.
class SqfliteMemoryRepository implements MemoryRepository {
  static const String databaseName = 'muse_like_memory.db';
  static const String tableName = 'memory_entries';
  static const int databaseVersion = 1;

  Database? _db;

  Database get _database {
    final db = _db;
    if (db == null) {
      throw StateError('MemoryRepository.init() must be called first');
    }
    return db;
  }

  @override
  Future<void> init() async {
    if (_db != null) return;
    final dbPath = await getDatabasesPath();
    _db = await openDatabase(
      p.join(dbPath, databaseName),
      version: databaseVersion,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $tableName (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            content TEXT NOT NULL,
            category TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL
          )
        ''');
        await db.execute(
          'CREATE INDEX idx_memory_category ON $tableName(category)',
        );
        await db.execute(
          'CREATE INDEX idx_memory_updated ON $tableName(updated_at)',
        );
      },
    );
  }

  @override
  Future<void> insert(MemoryEntry entry) async {
    await _database.insert(
      tableName,
      entry.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> update(MemoryEntry entry) async {
    await _database.update(
      tableName,
      entry.toMap(),
      where: 'id = ?',
      whereArgs: [entry.id],
    );
  }

  @override
  Future<void> delete(String id) async {
    await _database.delete(tableName, where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<MemoryEntry?> getById(String id) async {
    final rows = await _database.query(
      tableName,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return MemoryEntry.fromMap(rows.first);
  }

  @override
  Future<List<MemoryEntry>> listAll() async {
    final rows = await _database.query(
      tableName,
      orderBy: 'updated_at DESC',
    );
    return rows.map(MemoryEntry.fromMap).toList();
  }

  @override
  Future<List<MemoryEntry>> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return listAll();
    final like = '%$trimmed%';
    final rows = await _database.query(
      tableName,
      where: 'title LIKE ? OR content LIKE ?',
      whereArgs: [like, like],
      orderBy: 'updated_at DESC',
    );
    return rows.map(MemoryEntry.fromMap).toList();
  }

  @override
  Future<List<MemoryEntry>> listByCategory(MemoryCategory category) async {
    final rows = await _database.query(
      tableName,
      where: 'category = ?',
      whereArgs: [category.name],
      orderBy: 'updated_at DESC',
    );
    return rows.map(MemoryEntry.fromMap).toList();
  }

  @override
  Future<void> deleteAll() async {
    await _database.delete(tableName);
  }

  @override
  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
