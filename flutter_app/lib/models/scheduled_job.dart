/// A scheduled background job.
///
/// Real Android limits (also documented in ScheduledJobsService):
/// - Periodic jobs run at most every 15 minutes (WorkManager minimum).
/// - Doze mode and App Standby can defer any job.
/// - Exact timing needs SCHEDULE_EXACT_ALARM and still is not guaranteed
///   while the device is in Doze.
/// - Battery optimization can stop background work entirely on some OEMs.
enum ScheduledJobKind {
  /// Show a local notification with [ScheduledJob.title] and [ScheduledJob.body].
  notification,

  /// Ask the gateway to run a command. The command text lives in
  /// [ScheduledJob.payload]. Execution is best-effort: when the gateway is
  /// not reachable the run is recorded in the job log and the user is
  /// notified instead of failing silently.
  gatewayCommand,

  /// Append a note to the workspace job log. The note text lives in
  /// [ScheduledJob.payload].
  workflowNote,
}

extension ScheduledJobKindStorage on ScheduledJobKind {
  static ScheduledJobKind fromStorageName(String value) {
    return ScheduledJobKind.values.firstWhere(
      (k) => k.name == value,
      orElse: () => ScheduledJobKind.notification,
    );
  }
}

class ScheduledJob {
  final String id;
  final String name;
  final ScheduledJobKind kind;

  /// Notification title for [ScheduledJobKind.notification] jobs.
  final String title;

  /// Notification body for [ScheduledJobKind.notification] jobs.
  final String body;

  /// Command text (gatewayCommand) or note text (workflowNote).
  final String payload;

  /// True for a repeating job, false for a one-off job.
  final bool isPeriodic;

  /// Repeat interval for periodic jobs. Must be at least 15 minutes.
  final Duration? interval;

  /// When a one-off job should run. Null for periodic jobs.
  final DateTime? runAt;

  final bool enabled;
  final DateTime createdAt;
  final DateTime? lastRunAt;

  const ScheduledJob({
    required this.id,
    required this.name,
    this.kind = ScheduledJobKind.notification,
    this.title = '',
    this.body = '',
    this.payload = '',
    this.isPeriodic = false,
    this.interval,
    this.runAt,
    this.enabled = true,
    required this.createdAt,
    this.lastRunAt,
  });

  ScheduledJob copyWith({
    String? id,
    String? name,
    ScheduledJobKind? kind,
    String? title,
    String? body,
    String? payload,
    bool? isPeriodic,
    Duration? interval,
    bool clearInterval = false,
    DateTime? runAt,
    bool clearRunAt = false,
    bool? enabled,
    DateTime? createdAt,
    DateTime? lastRunAt,
    bool clearLastRunAt = false,
  }) {
    return ScheduledJob(
      id: id ?? this.id,
      name: name ?? this.name,
      kind: kind ?? this.kind,
      title: title ?? this.title,
      body: body ?? this.body,
      payload: payload ?? this.payload,
      isPeriodic: isPeriodic ?? this.isPeriodic,
      interval: clearInterval ? null : (interval ?? this.interval),
      runAt: clearRunAt ? null : (runAt ?? this.runAt),
      enabled: enabled ?? this.enabled,
      createdAt: createdAt ?? this.createdAt,
      lastRunAt: clearLastRunAt ? null : (lastRunAt ?? this.lastRunAt),
    );
  }

  /// Next expected run, computed from the schedule. For one-off jobs this is
  /// [runAt]; for periodic jobs it is [lastRunAt] + [interval], or now +
  /// [interval] when the job has never run.
  DateTime? get nextRunAt {
    if (!isPeriodic) return runAt;
    if (interval == null) return null;
    final base = lastRunAt ?? DateTime.now();
    return base.add(interval!);
  }

  /// Data handed to Workmanager as inputData. Must stay JSON-safe and small.
  Map<String, Object?> toWorkmanagerInput() {
    return <String, Object?>{
      'job_id': id,
      'job_name': name,
      'kind': kind.name,
      'title': title,
      'body': body,
      'payload': payload,
    };
  }

  static ScheduledJob fromWorkmanagerInput(
    Map<String, Object?> input, {
    required DateTime createdAt,
  }) {
    return ScheduledJob(
      id: input['job_id'] as String? ?? '',
      name: input['job_name'] as String? ?? '',
      kind: ScheduledJobKindStorage.fromStorageName(
        input['kind'] as String? ?? 'notification',
      ),
      title: input['title'] as String? ?? '',
      body: input['body'] as String? ?? '',
      payload: input['payload'] as String? ?? '',
      createdAt: createdAt,
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'id': id,
      'name': name,
      'kind': kind.name,
      'title': title,
      'body': body,
      'payload': payload,
      'is_periodic': isPeriodic ? 1 : 0,
      'interval_minutes': interval?.inMinutes,
      'run_at': runAt?.millisecondsSinceEpoch,
      'enabled': enabled ? 1 : 0,
      'created_at': createdAt.millisecondsSinceEpoch,
      'last_run_at': lastRunAt?.millisecondsSinceEpoch,
    };
  }

  static ScheduledJob fromMap(Map<String, Object?> map) {
    final intervalMinutes = map['interval_minutes'] as int?;
    final runAtMs = map['run_at'] as int?;
    final lastRunAtMs = map['last_run_at'] as int?;
    return ScheduledJob(
      id: map['id'] as String,
      name: map['name'] as String,
      kind: ScheduledJobKindStorage.fromStorageName(
        map['kind'] as String? ?? 'notification',
      ),
      title: map['title'] as String? ?? '',
      body: map['body'] as String? ?? '',
      payload: map['payload'] as String? ?? '',
      isPeriodic: (map['is_periodic'] as int? ?? 0) == 1,
      interval: intervalMinutes == null
          ? null
          : Duration(minutes: intervalMinutes),
      runAt: runAtMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(runAtMs),
      enabled: (map['enabled'] as int? ?? 1) == 1,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        map['created_at'] as int,
      ),
      lastRunAt: lastRunAtMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(lastRunAtMs),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ScheduledJob &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;
}
