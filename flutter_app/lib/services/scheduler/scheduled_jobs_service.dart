import 'dart:convert';
import 'dart:io';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import 'package:workmanager/workmanager.dart';
import '../../models/scheduled_job.dart';

/// Thrown when a job fails validation. [messageKey] is an [AppStrings] key
/// so screens can show a localised message.
class JobValidationError implements Exception {
  final String messageKey;
  const JobValidationError(this.messageKey);

  @override
  String toString() => 'JobValidationError($messageKey)';
}

/// Storage contract for scheduled jobs. The JSON-file implementation lives
/// here; tests use an in-memory fake or a temp directory.
abstract class ScheduledJobStore {
  Future<void> init();
  Future<void> save(ScheduledJob job);
  Future<void> delete(String id);
  Future<ScheduledJob?> getById(String id);
  Future<List<ScheduledJob>> listAll();
  Future<void> deleteAll();
}

/// JSON-file job store inside the app-private documents directory.
/// Jobs are small, so one file holding a JSON array is enough.
class JsonFileScheduledJobStore implements ScheduledJobStore {
  static const String fileName = 'scheduled_jobs.json';

  final Directory directory;

  JsonFileScheduledJobStore({required this.directory});

  File get _file => File('${directory.path}/$fileName');

  Future<List<ScheduledJob>> _readAll() async {
    if (!await _file.exists()) return [];
    try {
      final decoded = jsonDecode(await _file.readAsString());
      if (decoded is! List) return [];
      return decoded
          .map(
            (e) => ScheduledJob.fromMap(Map<String, Object?>.from(e as Map)),
          )
          .toList();
    } on FormatException {
      return [];
    }
  }

  Future<void> _writeAll(List<ScheduledJob> jobs) async {
    final encoded = jsonEncode(jobs.map((j) => j.toMap()).toList());
    await _file.writeAsString(encoded);
  }

  @override
  Future<void> init() async {
    await directory.create(recursive: true);
  }

  @override
  Future<void> save(ScheduledJob job) async {
    final jobs = await _readAll();
    final index = jobs.indexWhere((j) => j.id == job.id);
    if (index >= 0) {
      jobs[index] = job;
    } else {
      jobs.add(job);
    }
    await _writeAll(jobs);
  }

  @override
  Future<void> delete(String id) async {
    final jobs = await _readAll();
    jobs.removeWhere((j) => j.id == id);
    await _writeAll(jobs);
  }

  @override
  Future<ScheduledJob?> getById(String id) async {
    final jobs = await _readAll();
    for (final job in jobs) {
      if (job.id == id) return job;
    }
    return null;
  }

  @override
  Future<List<ScheduledJob>> listAll() async {
    final jobs = await _readAll();
    jobs.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return jobs;
  }

  @override
  Future<void> deleteAll() async {
    if (await _file.exists()) {
      await _file.delete();
    }
  }
}

/// Thin wrapper around Workmanager so tests can substitute a fake.
/// The real implementation needs a device; scheduling behaviour is
/// code-reviewed and must be verified on a real device.
abstract class JobSchedulerBackend {
  Future<void> initialize();
  Future<void> registerOneOff(ScheduledJob job);
  Future<void> registerPeriodic(ScheduledJob job);
  Future<void> cancel(String jobId);
  Future<void> cancelAll();
}

class WorkmanagerBackend implements JobSchedulerBackend {
  @override
  Future<void> initialize() async {
    await Workmanager().initialize(museLikeCallbackDispatcher);
  }

  @override
  Future<void> registerOneOff(ScheduledJob job) async {
    final delay = job.runAt!.difference(DateTime.now());
    await Workmanager().registerOneOffTask(
      job.id,
      ScheduledJobsService.taskName,
      inputData: job.toWorkmanagerInput(),
      initialDelay: delay.isNegative ? Duration.zero : delay,
    );
  }

  @override
  Future<void> registerPeriodic(ScheduledJob job) async {
    await Workmanager().registerPeriodicTask(
      job.id,
      ScheduledJobsService.taskName,
      frequency: job.interval!,
      inputData: job.toWorkmanagerInput(),
    );
  }

  @override
  Future<void> cancel(String jobId) async {
    await Workmanager().cancelByUniqueName(jobId);
  }

  @override
  Future<void> cancelAll() async {
    await Workmanager().cancelAll();
  }
}

/// Thin wrapper around flutter_local_notifications so tests can
/// substitute a fake.
abstract class JobNotifier {
  Future<void> init();
  Future<void> show({
    required int id,
    required String title,
    required String body,
  });
}

class LocalJobNotifier implements JobNotifier {
  static const String channelId = 'muse_like_jobs';
  static const String channelName = 'Scheduled jobs';

  final FlutterLocalNotificationsPlugin _plugin;

  LocalJobNotifier({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  @override
  Future<void> init() async {
    const androidSettings = AndroidInitializationSettings('ic_launcher');
    const settings = InitializationSettings(android: androidSettings);
    await _plugin.initialize(settings: settings);
  }

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: 'Results from scheduled jobs and long tasks',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    );
    const details = NotificationDetails(android: androidDetails);
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: details,
    );
  }
}

/// Background job scheduling built on Workmanager.
///
/// REAL ANDROID LIMITS (also in the handoff doc):
/// - Periodic jobs run at most every 15 minutes. Workmanager throws for
///   shorter intervals, so [validate] rejects them first.
/// - Doze mode and App Standby defer jobs. A job scheduled for 09:00 may
///   run later when the device has been idle.
/// - Exact alarms need the SCHEDULE_EXACT_ALARM permission (Android 12+)
///   and still are not guaranteed during Doze. This service does not use
///   exact alarms; one-off jobs use Workmanager initialDelay.
/// - Battery optimization (and aggressive OEM task killers) can stop
///   background work entirely. The user may need to exempt the app.
/// - Workmanager persists jobs across reboots; RECEIVE_BOOT_COMPLETED is
///   declared by the plugin itself, no app action needed.
class ScheduledJobsService {
  static const String taskName = 'muse_like_job';
  static const Duration minimumPeriodicInterval = Duration(minutes: 15);

  final ScheduledJobStore _store;
  final JobSchedulerBackend _backend;
  final JobNotifier _notifier;
  final Uuid _uuid;

  ScheduledJobsService({
    ScheduledJobStore? store,
    JobSchedulerBackend? backend,
    JobNotifier? notifier,
    Uuid? uuid,
  })  : _store = store ?? _defaultStore(),
        _backend = backend ?? WorkmanagerBackend(),
        _notifier = notifier ?? LocalJobNotifier(),
        _uuid = uuid ?? const Uuid();

  static ScheduledJobStore _defaultStore() {
    // Created lazily in init(); placeholder replaced before use.
    return _LazyJobStore();
  }

  Future<void> init() async {
    if (_store is _LazyJobStore) {
      final docs = await getApplicationDocumentsDirectory();
      _store.bind(
        JsonFileScheduledJobStore(directory: docs),
      );
    }
    await _store.init();
    await _backend.initialize();
    await _notifier.init();
  }

  /// Validates a job definition. Throws [JobValidationError] with an
  /// AppStrings key on the first problem found.
  static void validate(ScheduledJob job) {
    if (job.name.trim().isEmpty) {
      throw const JobValidationError('jobNameHint');
    }
    if (job.isPeriodic) {
      final interval = job.interval;
      if (interval == null || interval < minimumPeriodicInterval) {
        throw const JobValidationError('intervalTooShort');
      }
    } else {
      final runAt = job.runAt;
      if (runAt == null) {
        throw const JobValidationError('pickDateTime');
      }
      if (runAt.isBefore(DateTime.now())) {
        throw const JobValidationError('runAtPast');
      }
    }
    if (job.kind == ScheduledJobKind.notification &&
        job.title.trim().isEmpty &&
        job.body.trim().isEmpty) {
      throw const JobValidationError('notificationBodyHint');
    }
    if (job.kind != ScheduledJobKind.notification &&
        job.payload.trim().isEmpty) {
      throw const JobValidationError('payloadHint');
    }
  }

  Future<ScheduledJob> create({
    required String name,
    ScheduledJobKind kind = ScheduledJobKind.notification,
    String title = '',
    String body = '',
    String payload = '',
    bool isPeriodic = false,
    Duration? interval,
    DateTime? runAt,
  }) async {
    final job = ScheduledJob(
      id: _uuid.v4(),
      name: name.trim(),
      kind: kind,
      title: title.trim(),
      body: body.trim(),
      payload: payload.trim(),
      isPeriodic: isPeriodic,
      interval: interval,
      runAt: runAt,
      createdAt: DateTime.now(),
    );
    validate(job);
    await _store.save(job);
    await _register(job);
    return job;
  }

  Future<ScheduledJob> update(ScheduledJob job) async {
    validate(job);
    await _backend.cancel(job.id);
    await _store.save(job);
    await _register(job);
    return job;
  }

  Future<void> remove(String id) async {
    await _backend.cancel(id);
    await _store.delete(id);
  }

  Future<void> setEnabled(ScheduledJob job, bool enabled) async {
    final updated = job.copyWith(enabled: enabled);
    await _store.save(updated);
    if (enabled) {
      await _register(updated);
    } else {
      await _backend.cancel(updated.id);
    }
  }

  Future<void> markRan(String id) async {
    final job = await _store.getById(id);
    if (job == null) return;
    await _store.save(job.copyWith(lastRunAt: DateTime.now()));
  }

  Future<List<ScheduledJob>> listAll() => _store.listAll();

  Future<ScheduledJob?> get(String id) => _store.getById(id);

  Future<void> _register(ScheduledJob job) async {
    if (!job.enabled) return;
    if (job.isPeriodic) {
      await _backend.registerPeriodic(job);
    } else {
      await _backend.registerOneOff(job);
    }
  }

  /// Called from the background isolate to record a run. Best-effort: a
  /// failure here must never crash the dispatcher.
  static Future<void> recordRunInBackground(String jobId) async {
    try {
      final docs = await getApplicationDocumentsDirectory();
      final store = JsonFileScheduledJobStore(directory: docs);
      final job = await store.getById(jobId);
      if (job != null) {
        await store.save(job.copyWith(lastRunAt: DateTime.now()));
      }
    } catch (_) {
      // Background bookkeeping must not fail the job itself.
    }
  }
}

/// Lazily-bound store so the service can be constructed before
/// path_provider is ready (init() binds the real directory).
class _LazyJobStore implements ScheduledJobStore {
  ScheduledJobStore? _inner;

  void bind(ScheduledJobStore store) => _inner = store;

  ScheduledJobStore get _delegate {
    final inner = _inner;
    if (inner == null) {
      throw StateError('ScheduledJobsService.init() must be called first');
    }
    return inner;
  }

  @override
  Future<void> init() => _delegate.init();
  @override
  Future<void> save(ScheduledJob job) => _delegate.save(job);
  @override
  Future<void> delete(String id) => _delegate.delete(id);
  @override
  Future<ScheduledJob?> getById(String id) => _delegate.getById(id);
  @override
  Future<List<ScheduledJob>> listAll() => _delegate.listAll();
  @override
  Future<void> deleteAll() => _delegate.deleteAll();
}

/// Workmanager background entry point. MUST be a top-level function and
/// MUST be annotated so the Dart compiler keeps it (tree-shaking would
/// otherwise remove it because nothing in the app calls it directly).
///
/// The integrator wires this in main.dart:
/// ```dart
/// Workmanager().initialize(museLikeCallbackDispatcher);
/// ```
/// (ScheduledJobsService.init does the same call; either path works, but
/// only one initialize call should run.)
@pragma('vm:entry-point')
void museLikeCallbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      final input = Map<String, Object?>.from(inputData ?? {});
      final job = ScheduledJob.fromWorkmanagerInput(
        input,
        createdAt: DateTime.now(),
      );
      final notifier = LocalJobNotifier();
      await notifier.init();

      switch (job.kind) {
        case ScheduledJobKind.notification:
          await notifier.show(
            id: job.id.hashCode,
            title: job.title.isEmpty ? job.name : job.title,
            body: job.body,
          );
        case ScheduledJobKind.gatewayCommand:
          // The gateway control API is not reachable from this isolate
          // without a running gateway. Queue the command in a pending file
          // the gateway side can pick up, and tell the user it ran.
          await _queueGatewayCommand(job);
          await notifier.show(
            id: job.id.hashCode,
            title: job.name,
            body: 'Command queued: ${job.payload}',
          );
        case ScheduledJobKind.workflowNote:
          await _appendJobLog(job);
          await notifier.show(
            id: job.id.hashCode,
            title: job.name,
            body: 'Note saved to the job log.',
          );
      }

      await ScheduledJobsService.recordRunInBackground(job.id);
      return true;
    } catch (_) {
      // Returning false tells Workmanager the task failed; it may retry
      // per its own backoff policy.
      return false;
    }
  });
}

Future<void> _queueGatewayCommand(ScheduledJob job) async {
  final docs = await getApplicationDocumentsDirectory();
  final file = File('${docs.path}/pending_gateway_commands.json');
  List<Map<String, Object?>> pending = [];
  if (await file.exists()) {
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is List) {
        pending = decoded
            .map((e) => Map<String, Object?>.from(e as Map))
            .toList();
      }
    } on FormatException {
      pending = [];
    }
  }
  pending.add(<String, Object?>{
    'job_id': job.id,
    'job_name': job.name,
    'command': job.payload,
    'queued_at': DateTime.now().toIso8601String(),
  });
  await file.writeAsString(jsonEncode(pending));
}

Future<void> _appendJobLog(ScheduledJob job) async {
  final docs = await getApplicationDocumentsDirectory();
  final file = File('${docs.path}/job_log.md');
  final stamp = DateTime.now().toIso8601String();
  await file.writeAsString(
    '\n## ${job.name} - $stamp\n\n${job.payload}\n',
    mode: FileMode.append,
  );
}
