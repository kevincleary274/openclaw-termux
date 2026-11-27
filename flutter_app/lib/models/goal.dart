/// A goal or project the user is tracking, with optional milestones.
///
/// Goals data stays on-device. It is never sent to any AI provider
/// automatically.
enum GoalStatus { active, paused, done }

extension GoalStatusStorage on GoalStatus {
  static GoalStatus fromStorageName(String value) {
    return GoalStatus.values.firstWhere(
      (s) => s.name == value,
      orElse: () => GoalStatus.active,
    );
  }
}

class Milestone {
  final String id;
  final String title;
  final bool done;

  const Milestone({
    required this.id,
    required this.title,
    this.done = false,
  });

  Milestone copyWith({String? id, String? title, bool? done}) {
    return Milestone(
      id: id ?? this.id,
      title: title ?? this.title,
      done: done ?? this.done,
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'id': id,
      'title': title,
      'done': done ? 1 : 0,
    };
  }

  static Milestone fromMap(Map<String, Object?> map) {
    return Milestone(
      id: map['id'] as String,
      title: map['title'] as String,
      done: (map['done'] as int? ?? 0) == 1,
    );
  }
}

class Goal {
  final String id;
  final String title;
  final String description;
  final GoalStatus status;
  final List<Milestone> milestones;
  final double manualProgress;
  final String notes;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Goal({
    required this.id,
    required this.title,
    this.description = '',
    this.status = GoalStatus.active,
    this.milestones = const [],
    this.manualProgress = 0,
    this.notes = '',
    required this.createdAt,
    required this.updatedAt,
  });

  /// Progress as a percent 0-100. When milestones exist, progress is the
  /// share of completed milestones; otherwise the stored manual value wins.
  double get progressPercent {
    if (milestones.isEmpty) return manualProgress.clamp(0, 100);
    final doneCount = milestones.where((m) => m.done).length;
    return doneCount / milestones.length * 100;
  }

  int get completedMilestones => milestones.where((m) => m.done).length;

  Goal copyWith({
    String? id,
    String? title,
    String? description,
    GoalStatus? status,
    List<Milestone>? milestones,
    double? manualProgress,
    String? notes,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Goal(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      status: status ?? this.status,
      milestones: milestones ?? this.milestones,
      manualProgress: manualProgress ?? this.manualProgress,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// Milestones are stored as a JSON string in the goals table so a goal
  /// stays one row. The repository encodes/decodes them; see GoalsService.
  Map<String, Object?> toMap(String milestonesJson) {
    return <String, Object?>{
      'id': id,
      'title': title,
      'description': description,
      'status': status.name,
      'milestones_json': milestonesJson,
      'manual_progress': manualProgress,
      'notes': notes,
      'created_at': createdAt.millisecondsSinceEpoch,
      'updated_at': updatedAt.millisecondsSinceEpoch,
    };
  }

  static Goal fromMap(
    Map<String, Object?> map,
    List<Milestone> milestones,
  ) {
    return Goal(
      id: map['id'] as String,
      title: map['title'] as String,
      description: map['description'] as String? ?? '',
      status: GoalStatusStorage.fromStorageName(
        map['status'] as String? ?? 'active',
      ),
      milestones: milestones,
      manualProgress: (map['manual_progress'] as num?)?.toDouble() ?? 0,
      notes: map['notes'] as String? ?? '',
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        map['created_at'] as int,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        map['updated_at'] as int,
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Goal && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
