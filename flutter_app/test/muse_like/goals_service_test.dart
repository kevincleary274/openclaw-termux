import 'package:flutter_test/flutter_test.dart';
import 'package:openclaw/models/goal.dart';
import 'package:openclaw/services/goals/goals_service.dart';

/// In-memory fake: sqflite needs platform channels and cannot run under
/// `flutter test` without a ffi backend, so all service logic is tested
/// against this fake. The sqflite implementation is code-reviewed only.
class FakeGoalRepository implements GoalRepository {
  final Map<String, Goal> _goals = {};

  @override
  Future<void> init() async {}

  @override
  Future<void> insert(Goal goal) async {
    _goals[goal.id] = goal;
  }

  @override
  Future<void> update(Goal goal) async {
    _goals[goal.id] = goal;
  }

  @override
  Future<void> delete(String id) async {
    _goals.remove(id);
  }

  @override
  Future<Goal?> getById(String id) async => _goals[id];

  @override
  Future<List<Goal>> listAll() async {
    final list = _goals.values.toList();
    list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  @override
  Future<List<Goal>> search(String query) async {
    final trimmed = query.trim().toLowerCase();
    if (trimmed.isEmpty) return listAll();
    final list = _goals.values
        .where(
          (g) =>
              g.title.toLowerCase().contains(trimmed) ||
              g.description.toLowerCase().contains(trimmed) ||
              g.notes.toLowerCase().contains(trimmed),
        )
        .toList();
    list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  @override
  Future<List<Goal>> listByStatus(GoalStatus status) async {
    final list = _goals.values.where((g) => g.status == status).toList();
    list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  @override
  Future<void> deleteAll() async {
    _goals.clear();
  }

  @override
  Future<void> close() async {}
}

void main() {
  late GoalsService service;

  setUp(() {
    service = GoalsService(repository: FakeGoalRepository());
  });

  test('add stores a goal with active status by default', () async {
    final goal = await service.add(
      title: 'Learn Bengali',
      description: 'Reach conversational level',
      notes: 'Use the app daily',
    );
    expect(goal.id, isNotEmpty);
    expect(goal.status, GoalStatus.active);
    expect(goal.description, 'Reach conversational level');
    expect(goal.notes, 'Use the app daily');
    expect(goal.milestones, isEmpty);
    expect(goal.progressPercent, 0);

    final fetched = await service.get(goal.id);
    expect(fetched, isNotNull);
  });

  test('add rejects empty title', () async {
    await expectLater(service.add(title: '   '), throwsArgumentError);
  });

  test('edit updates fields and status', () async {
    final goal = await service.add(title: 'Old');
    final updated = await service.edit(
      goal,
      title: 'New',
      status: GoalStatus.paused,
      manualProgress: 40,
    );
    expect(updated.title, 'New');
    expect(updated.status, GoalStatus.paused);
    expect(updated.progressPercent, 40);
  });

  test('manual progress is clamped to 0-100', () async {
    final goal = await service.add(title: 'G');
    final over = await service.edit(goal, manualProgress: 150);
    expect(over.progressPercent, 100);
    final under = await service.edit(goal, manualProgress: -20);
    expect(under.progressPercent, 0);
  });

  test('progress comes from milestones when they exist', () async {
    var goal = await service.add(title: 'G', notes: '');
    goal = await service.addMilestone(goal, 'Step 1');
    goal = await service.addMilestone(goal, 'Step 2');
    expect(goal.progressPercent, 0);
    expect(goal.completedMilestones, 0);

    goal = await service.toggleMilestone(goal, goal.milestones.first.id);
    expect(goal.progressPercent, 50);
    expect(goal.completedMilestones, 1);

    goal = await service.toggleMilestone(goal, goal.milestones.last.id);
    expect(goal.progressPercent, 100);
  });

  test('milestones override manual progress', () async {
    var goal = await service.add(title: 'G');
    goal = await service.edit(goal, manualProgress: 90);
    expect(goal.progressPercent, 90);
    goal = await service.addMilestone(goal, 'Only step');
    expect(goal.progressPercent, 0);
  });

  test('addMilestone rejects empty title', () async {
    final goal = await service.add(title: 'G');
    await expectLater(
      service.addMilestone(goal, '   '),
      throwsArgumentError,
    );
  });

  test('toggleMilestone flips one milestone only', () async {
    var goal = await service.add(title: 'G');
    goal = await service.addMilestone(goal, 'A');
    goal = await service.addMilestone(goal, 'B');
    final firstId = goal.milestones.first.id;
    goal = await service.toggleMilestone(goal, firstId);
    expect(goal.milestones.first.done, isTrue);
    expect(goal.milestones.last.done, isFalse);
    goal = await service.toggleMilestone(goal, firstId);
    expect(goal.milestones.first.done, isFalse);
  });

  test('removeMilestone drops the milestone', () async {
    var goal = await service.add(title: 'G');
    goal = await service.addMilestone(goal, 'A');
    goal = await service.addMilestone(goal, 'B');
    goal = await service.removeMilestone(goal, goal.milestones.first.id);
    expect(goal.milestones.length, 1);
    expect(goal.milestones.first.title, 'B');
  });

  test('remove deletes the goal', () async {
    final goal = await service.add(title: 'Temp');
    await service.remove(goal.id);
    expect(await service.get(goal.id), isNull);
  });

  test('search matches title, description, and notes', () async {
    await service.add(title: 'Run a marathon', description: '42 km');
    await service.add(title: 'Read books', notes: 'marathon reading list');
    await service.add(title: 'Cook', description: 'learn pasta');

    final results = await service.search('marathon');
    expect(results.length, 2);
    expect(await service.search('pasta'), hasLength(1));
    expect(await service.search('missing'), isEmpty);
  });

  test('listByStatus filters correctly', () async {
    final a = await service.add(title: 'A');
    await service.add(title: 'B');
    await service.edit(a, status: GoalStatus.done);

    expect(await service.listByStatus(GoalStatus.done), hasLength(1));
    expect(await service.listByStatus(GoalStatus.active), hasLength(1));
    expect(await service.listByStatus(GoalStatus.paused), isEmpty);
  });

  test('Goal map round-trip preserves milestones via JSON', () {
    final now = DateTime.now();
    final goal = Goal(
      id: 'g1',
      title: 'T',
      status: GoalStatus.paused,
      milestones: const [
        Milestone(id: 'm1', title: 'One', done: true),
        Milestone(id: 'm2', title: 'Two'),
      ],
      manualProgress: 25,
      notes: 'n',
      createdAt: now,
      updatedAt: now,
    );
    final restored = Goal.fromMap(
      goal.toMap('[{"id":"m1","title":"One","done":1},'
          '{"id":"m2","title":"Two","done":0}]'),
      const [
        Milestone(id: 'm1', title: 'One', done: true),
        Milestone(id: 'm2', title: 'Two'),
      ],
    );
    expect(restored.id, 'g1');
    expect(restored.status, GoalStatus.paused);
    expect(restored.milestones.length, 2);
    expect(restored.progressPercent, 50);
  });

  test('Milestone map round-trip', () {
    const milestone = Milestone(id: 'm', title: 'M', done: true);
    final restored = Milestone.fromMap(milestone.toMap());
    expect(restored.id, 'm');
    expect(restored.done, isTrue);
  });
}
