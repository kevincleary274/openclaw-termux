import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import '../../models/goal.dart';

/// Storage contract for goals. The sqflite implementation lives here;
/// tests use an in-memory fake because sqflite needs platform channels and
/// cannot run under `flutter test` without a ffi backend.
abstract class GoalRepository {
  Future<void> init();
  Future<void> insert(Goal goal);
  Future<void> update(Goal goal);
  Future<void> delete(String id);
  Future<Goal?> getById(String id);
  Future<List<Goal>> listAll();
  Future<List<Goal>> search(String query);
  Future<List<Goal>> listByStatus(GoalStatus status);
  Future<void> deleteAll();
  Future<void> close();
}

/// sqflite-backed goal store. Milestones are stored as a JSON string in the
/// goals table so a goal stays one row.
///
/// Code-reviewed only: sqflite cannot run in `flutter test` here, so this
/// class needs a real-device pass before release.
class SqfliteGoalRepository implements GoalRepository {
  static const String databaseName = 'muse_like_goals.db';
  static const String tableName = 'goals';
  static const int databaseVersion = 1;

  Database? _db;

  Database get _database {
    final db = _db;
    if (db == null) {
      throw StateError('GoalRepository.init() must be called first');
    }
    return db;
  }

  String _encodeMilestones(List<Milestone> milestones) {
    return jsonEncode(milestones.map((m) => m.toMap()).toList());
  }

  List<Milestone> _decodeMilestones(String json) {
    final decoded = jsonDecode(json);
    if (decoded is! List) return [];
    return decoded
        .map((m) => Milestone.fromMap(Map<String, Object?>.from(m as Map)))
        .toList();
  }

  Goal _fromRow(Map<String, Object?> row) {
    final milestonesJson = row['milestones_json'] as String? ?? '[]';
    return Goal.fromMap(row, _decodeMilestones(milestonesJson));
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
            description TEXT NOT NULL,
            status TEXT NOT NULL,
            milestones_json TEXT NOT NULL,
            manual_progress REAL NOT NULL,
            notes TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL
          )
        ''');
        await db.execute(
          'CREATE INDEX idx_goals_status ON $tableName(status)',
        );
      },
    );
  }

  @override
  Future<void> insert(Goal goal) async {
    await _database.insert(
      tableName,
      goal.toMap(_encodeMilestones(goal.milestones)),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> update(Goal goal) async {
    await _database.update(
      tableName,
      goal.toMap(_encodeMilestones(goal.milestones)),
      where: 'id = ?',
      whereArgs: [goal.id],
    );
  }

  @override
  Future<void> delete(String id) async {
    await _database.delete(tableName, where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<Goal?> getById(String id) async {
    final rows = await _database.query(
      tableName,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _fromRow(rows.first);
  }

  @override
  Future<List<Goal>> listAll() async {
    final rows = await _database.query(
      tableName,
      orderBy: 'updated_at DESC',
    );
    return rows.map(_fromRow).toList();
  }

  @override
  Future<List<Goal>> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return listAll();
    final like = '%$trimmed%';
    final rows = await _database.query(
      tableName,
      where: 'title LIKE ? OR description LIKE ? OR notes LIKE ?',
      whereArgs: [like, like, like],
      orderBy: 'updated_at DESC',
    );
    return rows.map(_fromRow).toList();
  }

  @override
  Future<List<Goal>> listByStatus(GoalStatus status) async {
    final rows = await _database.query(
      tableName,
      where: 'status = ?',
      whereArgs: [status.name],
      orderBy: 'updated_at DESC',
    );
    return rows.map(_fromRow).toList();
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

/// Business logic for goals tracking. All storage goes through a
/// [GoalRepository], so tests inject an in-memory fake while the app uses
/// [SqfliteGoalRepository]. Goals data stays on-device.
class GoalsService {
  final GoalRepository _repository;
  final Uuid _uuid;

  GoalsService({GoalRepository? repository, Uuid? uuid})
      : _repository = repository ?? SqfliteGoalRepository(),
        _uuid = uuid ?? const Uuid();

  Future<void> init() => _repository.init();

  Future<Goal> add({
    required String title,
    String description = '',
    String notes = '',
  }) async {
    final trimmedTitle = title.trim();
    if (trimmedTitle.isEmpty) {
      throw ArgumentError('Goal title must not be empty');
    }
    final now = DateTime.now();
    final goal = Goal(
      id: _uuid.v4(),
      title: trimmedTitle,
      description: description.trim(),
      notes: notes.trim(),
      createdAt: now,
      updatedAt: now,
    );
    await _repository.insert(goal);
    return goal;
  }

  Future<Goal> edit(
    Goal goal, {
    String? title,
    String? description,
    GoalStatus? status,
    String? notes,
    double? manualProgress,
  }) async {
    final updated = goal.copyWith(
      title: title?.trim().isEmpty == true ? goal.title : title?.trim(),
      description: description?.trim(),
      status: status,
      notes: notes?.trim(),
      manualProgress: manualProgress?.clamp(0, 100),
      updatedAt: DateTime.now(),
    );
    await _repository.update(updated);
    return updated;
  }

  Future<void> remove(String id) => _repository.delete(id);

  Future<Goal?> get(String id) => _repository.getById(id);

  Future<List<Goal>> listAll() => _repository.listAll();

  Future<List<Goal>> search(String query) => _repository.search(query);

  Future<List<Goal>> listByStatus(GoalStatus status) =>
      _repository.listByStatus(status);

  Future<Goal> addMilestone(Goal goal, String title) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Milestone title must not be empty');
    }
    final updated = goal.copyWith(
      milestones: [
        ...goal.milestones,
        Milestone(id: _uuid.v4(), title: trimmed),
      ],
      updatedAt: DateTime.now(),
    );
    await _repository.update(updated);
    return updated;
  }

  Future<Goal> toggleMilestone(Goal goal, String milestoneId) async {
    final updated = goal.copyWith(
      milestones: goal.milestones
          .map(
            (m) => m.id == milestoneId ? m.copyWith(done: !m.done) : m,
          )
          .toList(),
      updatedAt: DateTime.now(),
    );
    await _repository.update(updated);
    return updated;
  }

  Future<Goal> removeMilestone(Goal goal, String milestoneId) async {
    final updated = goal.copyWith(
      milestones:
          goal.milestones.where((m) => m.id != milestoneId).toList(),
      updatedAt: DateTime.now(),
    );
    await _repository.update(updated);
    return updated;
  }

  Future<void> dispose() => _repository.close();
}
