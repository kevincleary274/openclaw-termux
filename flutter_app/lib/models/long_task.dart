/// A long-running multi-step task: a plan of ordered steps executed
/// sequentially by [TaskWorker], with state persisted so the task survives
/// an app restart.
///
/// Shell steps run in the app sandbox shell (not inside proot) unless the
/// command itself enters proot. Commands are user-authored and run only when
/// the user starts the task.
enum LongTaskStatus { pending, running, paused, completed, failed, cancelled }

extension LongTaskStatusStorage on LongTaskStatus {
  static LongTaskStatus fromStorageName(String value) {
    return LongTaskStatus.values.firstWhere(
      (s) => s.name == value,
      orElse: () => LongTaskStatus.pending,
    );
  }
}

enum TaskStepKind { shell, http, wait, notification, note }

extension TaskStepKindStorage on TaskStepKind {
  static TaskStepKind fromStorageName(String value) {
    return TaskStepKind.values.firstWhere(
      (k) => k.name == value,
      orElse: () => TaskStepKind.note,
    );
  }
}

class TaskStep {
  final String id;
  final String label;
  final TaskStepKind kind;

  /// Shell command text for [TaskStepKind.shell].
  final String command;

  /// URL for [TaskStepKind.http].
  final String url;

  /// HTTP method for [TaskStepKind.http] (GET or POST).
  final String method;

  /// Optional POST body for [TaskStepKind.http].
  final String httpBody;

  /// Seconds to wait for [TaskStepKind.wait].
  final int waitSeconds;

  /// Message text for [TaskStepKind.notification] and [TaskStepKind.note].
  final String message;

  /// Output captured when the step ran (stdout, HTTP status/body, or note).
  final String? result;

  /// True once the step has run successfully.
  final bool done;

  const TaskStep({
    required this.id,
    required this.label,
    this.kind = TaskStepKind.note,
    this.command = '',
    this.url = '',
    this.method = 'GET',
    this.httpBody = '',
    this.waitSeconds = 0,
    this.message = '',
    this.result,
    this.done = false,
  });

  TaskStep copyWith({
    String? id,
    String? label,
    TaskStepKind? kind,
    String? command,
    String? url,
    String? method,
    String? httpBody,
    int? waitSeconds,
    String? message,
    String? result,
    bool clearResult = false,
    bool? done,
  }) {
    return TaskStep(
      id: id ?? this.id,
      label: label ?? this.label,
      kind: kind ?? this.kind,
      command: command ?? this.command,
      url: url ?? this.url,
      method: method ?? this.method,
      httpBody: httpBody ?? this.httpBody,
      waitSeconds: waitSeconds ?? this.waitSeconds,
      message: message ?? this.message,
      result: clearResult ? null : (result ?? this.result),
      done: done ?? this.done,
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'id': id,
      'label': label,
      'kind': kind.name,
      'command': command,
      'url': url,
      'method': method,
      'http_body': httpBody,
      'wait_seconds': waitSeconds,
      'message': message,
      'result': result,
      'done': done ? 1 : 0,
    };
  }

  static TaskStep fromMap(Map<String, Object?> map) {
    return TaskStep(
      id: map['id'] as String,
      label: map['label'] as String,
      kind: TaskStepKindStorage.fromStorageName(
        map['kind'] as String? ?? 'note',
      ),
      command: map['command'] as String? ?? '',
      url: map['url'] as String? ?? '',
      method: map['method'] as String? ?? 'GET',
      httpBody: map['http_body'] as String? ?? '',
      waitSeconds: map['wait_seconds'] as int? ?? 0,
      message: map['message'] as String? ?? '',
      result: map['result'] as String?,
      done: (map['done'] as int? ?? 0) == 1,
    );
  }
}

/// A plan is the user-authored recipe; starting it creates a [LongTask].
class TaskPlan {
  final String name;
  final List<TaskStep> steps;

  const TaskPlan({required this.name, this.steps = const []});

  bool get isValid => name.trim().isNotEmpty && steps.isNotEmpty;
}

class LongTask {
  final String id;
  final String name;
  final LongTaskStatus status;
  final List<TaskStep> steps;
  final int currentStepIndex;
  final List<String> log;
  final String? errorMessage;
  final DateTime createdAt;
  final DateTime updatedAt;

  const LongTask({
    required this.id,
    required this.name,
    this.status = LongTaskStatus.pending,
    this.steps = const [],
    this.currentStepIndex = 0,
    this.log = const [],
    this.errorMessage,
    required this.createdAt,
    required this.updatedAt,
  });

  double get progressPercent {
    if (steps.isEmpty) return 0;
    final doneCount = steps.where((s) => s.done).length;
    return doneCount / steps.length * 100;
  }

  bool get isActive =>
      status == LongTaskStatus.running || status == LongTaskStatus.paused;

  bool get isFinished =>
      status == LongTaskStatus.completed ||
      status == LongTaskStatus.failed ||
      status == LongTaskStatus.cancelled;

  LongTask copyWith({
    String? id,
    String? name,
    LongTaskStatus? status,
    List<TaskStep>? steps,
    int? currentStepIndex,
    List<String>? log,
    String? errorMessage,
    bool clearError = false,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return LongTask(
      id: id ?? this.id,
      name: name ?? this.name,
      status: status ?? this.status,
      steps: steps ?? this.steps,
      currentStepIndex: currentStepIndex ?? this.currentStepIndex,
      log: log ?? this.log,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'id': id,
      'name': name,
      'status': status.name,
      'steps': steps.map((s) => s.toMap()).toList(),
      'current_step_index': currentStepIndex,
      'log': log,
      'error_message': errorMessage,
      'created_at': createdAt.millisecondsSinceEpoch,
      'updated_at': updatedAt.millisecondsSinceEpoch,
    };
  }

  static LongTask fromMap(Map<String, Object?> map) {
    final rawSteps = map['steps'] as List? ?? [];
    return LongTask(
      id: map['id'] as String,
      name: map['name'] as String,
      status: LongTaskStatusStorage.fromStorageName(
        map['status'] as String? ?? 'pending',
      ),
      steps: rawSteps
          .map((s) => TaskStep.fromMap(Map<String, Object?>.from(s as Map)))
          .toList(),
      currentStepIndex: map['current_step_index'] as int? ?? 0,
      log: (map['log'] as List? ?? []).map((e) => e.toString()).toList(),
      errorMessage: map['error_message'] as String?,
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
      other is LongTask && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
