import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import '../../models/long_task.dart';

/// Thrown when a single step fails. The worker catches it, marks the task
/// failed, and records the message.
class TaskStepException implements Exception {
  final String message;
  const TaskStepException(this.message);

  @override
  String toString() => 'TaskStepException($message)';
}

/// Storage contract for long tasks. The JSON-file implementation lives
/// here; tests use an in-memory fake or a temp directory.
abstract class LongTaskStore {
  Future<void> init();
  Future<void> save(LongTask task);
  Future<void> delete(String id);
  Future<LongTask?> getById(String id);
  Future<List<LongTask>> listAll();
  Future<void> deleteAll();
}

/// One JSON file per task inside an app-private directory. Per-task files
/// keep a mid-run save from clobbering other tasks.
class JsonFileLongTaskStore implements LongTaskStore {
  static const String subDirName = 'long_tasks';

  final Directory directory;

  JsonFileLongTaskStore({required this.directory});

  Directory get _tasksDir => Directory('${directory.path}/$subDirName');

  File _fileFor(String id) => File('${_tasksDir.path}/$id.json');

  @override
  Future<void> init() async {
    await _tasksDir.create(recursive: true);
  }

  @override
  Future<void> save(LongTask task) async {
    await _tasksDir.create(recursive: true);
    await _fileFor(task.id).writeAsString(jsonEncode(task.toMap()));
  }

  @override
  Future<void> delete(String id) async {
    final file = _fileFor(id);
    if (await file.exists()) {
      await file.delete();
    }
  }

  @override
  Future<LongTask?> getById(String id) async {
    final file = _fileFor(id);
    if (!await file.exists()) return null;
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return null;
      return LongTask.fromMap(Map<String, Object?>.from(decoded));
    } on FormatException {
      return null;
    }
  }

  @override
  Future<List<LongTask>> listAll() async {
    if (!await _tasksDir.exists()) return [];
    final tasks = <LongTask>[];
    await for (final entity in _tasksDir.list()) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      try {
        final decoded = jsonDecode(await entity.readAsString());
        if (decoded is Map) {
          tasks.add(LongTask.fromMap(Map<String, Object?>.from(decoded)));
        }
      } on FormatException {
        continue;
      }
    }
    tasks.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return tasks;
  }

  @override
  Future<void> deleteAll() async {
    if (await _tasksDir.exists()) {
      await _tasksDir.delete(recursive: true);
      await _tasksDir.create(recursive: true);
    }
  }
}

/// Result of one shell invocation.
class ShellResult {
  final int exitCode;
  final String stdout;
  final String stderr;

  const ShellResult({
    required this.exitCode,
    this.stdout = '',
    this.stderr = '',
  });
}

/// Runs shell commands. Abstracted so tests can substitute a fake.
/// The real implementation runs in the app sandbox shell, not inside proot.
abstract class ShellRunner {
  Future<ShellResult> run(String command);
}

class ProcessShellRunner implements ShellRunner {
  @override
  Future<ShellResult> run(String command) async {
    final result = await Process.run('sh', ['-c', command]);
    return ShellResult(
      exitCode: result.exitCode,
      stdout: result.stdout.toString(),
      stderr: result.stderr.toString(),
    );
  }
}

/// Completion/failure notifications for long tasks. Abstracted so tests
/// can substitute a fake.
abstract class TaskCompletionNotifier {
  Future<void> init();
  Future<void> show({
    required int id,
    required String title,
    required String body,
  });
}

class LocalTaskNotifier implements TaskCompletionNotifier {
  static const String channelId = 'muse_like_tasks';
  static const String channelName = 'Long tasks';

  final FlutterLocalNotificationsPlugin _plugin;

  LocalTaskNotifier({FlutterLocalNotificationsPlugin? plugin})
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
      channelDescription: 'Completion and failure alerts for long tasks',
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

/// Executes a [LongTask] step by step, sequentially, persisting state
/// after every step so the task survives an app restart.
///
/// Pause and cancel are cooperative: the worker checks the flags between
/// steps and during wait steps, so a request takes effect promptly but
/// never mid-step.
class TaskWorker {
  final LongTaskStore store;
  final http.Client httpClient;
  final ShellRunner shellRunner;
  final TaskCompletionNotifier notifier;

  /// Maximum characters of step output kept in the task record.
  static const int maxResultLength = 2000;

  bool _pauseRequested = false;
  bool _cancelRequested = false;
  bool _running = false;

  TaskWorker({
    required this.store,
    http.Client? httpClient,
    ShellRunner? shellRunner,
    TaskCompletionNotifier? notifier,
  })  : httpClient = httpClient ?? http.Client(),
        shellRunner = shellRunner ?? ProcessShellRunner(),
        notifier = notifier ?? LocalTaskNotifier();

  bool get isRunning => _running;

  void requestPause() => _pauseRequested = true;
  void requestCancel() => _cancelRequested = true;

  /// Runs [task] from its current step index to the end (or until pause,
  /// cancel, or failure). Returns the final task state.
  Future<LongTask> run(
    LongTask task, {
    void Function(LongTask progress)? onProgress,
  }) async {
    if (_running) {
      throw StateError('TaskWorker is already running a task');
    }
    _running = true;
    _pauseRequested = false;
    _cancelRequested = false;

    var current = task.copyWith(
      status: LongTaskStatus.running,
      clearError: true,
      updatedAt: DateTime.now(),
    );
    await store.save(current);
    onProgress?.call(current);

    try {
      for (var i = current.currentStepIndex; i < current.steps.length; i++) {
        if (_cancelRequested) {
          current = current.copyWith(
            status: LongTaskStatus.cancelled,
            currentStepIndex: i,
            updatedAt: DateTime.now(),
          );
          await store.save(current);
          onProgress?.call(current);
          return current;
        }
        if (_pauseRequested) {
          current = current.copyWith(
            status: LongTaskStatus.paused,
            currentStepIndex: i,
            updatedAt: DateTime.now(),
          );
          await store.save(current);
          onProgress?.call(current);
          return current;
        }

        final step = current.steps[i];
        try {
          final result = await _executeStep(step);
          final steps = List<TaskStep>.from(current.steps);
          steps[i] = step.copyWith(done: true, result: result);
          current = current.copyWith(
            steps: steps,
            currentStepIndex: i + 1,
            log: [
              ...current.log,
              '[${DateTime.now().toIso8601String()}] ${step.label}: done',
            ],
            updatedAt: DateTime.now(),
          );
        } on _StepInterrupted {
          // A wait step was cut short by pause/cancel. The step is not
          // done; re-enter the loop at the same index so the flag check
          // above pauses or cancels the task there.
          i--;
          continue;
        } on TaskStepException catch (e) {
          current = current.copyWith(
            status: LongTaskStatus.failed,
            currentStepIndex: i,
            errorMessage: e.message,
            log: [
              ...current.log,
              '[${DateTime.now().toIso8601String()}] ${step.label}: '
                  'failed - ${e.message}',
            ],
            updatedAt: DateTime.now(),
          );
          await store.save(current);
          onProgress?.call(current);
          await notifier.show(
            id: current.id.hashCode,
            title: current.name,
            body: 'Task failed at step "${step.label}": ${e.message}',
          );
          return current;
        }
        await store.save(current);
        onProgress?.call(current);
      }

      current = current.copyWith(
        status: LongTaskStatus.completed,
        currentStepIndex: current.steps.length,
        log: [
          ...current.log,
          '[${DateTime.now().toIso8601String()}] Task completed',
        ],
        updatedAt: DateTime.now(),
      );
      await store.save(current);
      onProgress?.call(current);
      await notifier.show(
        id: current.id.hashCode,
        title: current.name,
        body: 'Task completed successfully.',
      );
      return current;
    } finally {
      _running = false;
    }
  }

  Future<String> _executeStep(TaskStep step) async {
    switch (step.kind) {
      case TaskStepKind.shell:
        if (step.command.trim().isEmpty) {
          throw const TaskStepException('Shell step has no command');
        }
        final result = await shellRunner.run(step.command);
        final output = _truncate(
          '${result.stdout}${result.stderr.isEmpty ? '' : '\n${result.stderr}'}',
        );
        if (result.exitCode != 0) {
          throw TaskStepException(
            'Command exited with code ${result.exitCode}: $output',
          );
        }
        return output;
      case TaskStepKind.http:
        if (step.url.trim().isEmpty) {
          throw const TaskStepException('HTTP step has no URL');
        }
        final uri = Uri.tryParse(step.url.trim());
        if (uri == null) {
          throw TaskStepException('Invalid URL: ${step.url}');
        }
        final response = step.method.toUpperCase() == 'POST'
            ? await httpClient.post(uri, body: step.httpBody)
            : await httpClient.get(uri);
        final body = _truncate(response.body);
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw TaskStepException(
            'HTTP ${response.statusCode}: $body',
          );
        }
        return 'HTTP ${response.statusCode}: $body';
      case TaskStepKind.wait:
        final waitedFully = await _interruptibleWait(step.waitSeconds);
        if (!waitedFully) {
          throw const _StepInterrupted();
        }
        return 'Waited ${step.waitSeconds}s';
      case TaskStepKind.notification:
        await notifier.show(
          id: step.id.hashCode,
          title: step.label,
          body: step.message,
        );
        return 'Notification shown';
      case TaskStepKind.note:
        return step.message;
    }
  }

  /// Sleeps in short chunks so pause/cancel take effect during long waits.
  /// Returns false when the wait was cut short by a pause/cancel request.
  Future<bool> _interruptibleWait(int seconds) async {
    final total = Duration(seconds: seconds < 0 ? 0 : seconds);
    final deadline = DateTime.now().add(total);
    while (DateTime.now().isBefore(deadline)) {
      if (_pauseRequested || _cancelRequested) return false;
      final remaining = deadline.difference(DateTime.now());
      final chunk = remaining < const Duration(milliseconds: 100)
          ? remaining
          : const Duration(milliseconds: 100);
      await Future<void>.delayed(chunk);
    }
    return true;
  }

  static String _truncate(String value) {
    if (value.length <= maxResultLength) return value;
    return '${value.substring(0, maxResultLength)}... (truncated)';
  }
}

/// Internal signal: a wait step was cut short by pause/cancel. Caught by
/// the worker loop, never surfaced to the user.
class _StepInterrupted implements Exception {
  const _StepInterrupted();
}

/// Planner + worker facade. Plans become persisted tasks; the worker runs
/// them. Only one task runs at a time per service instance.
class LongTaskService {
  final LongTaskStore _store;
  final TaskWorker _worker;
  final Uuid _uuid;

  factory LongTaskService({
    LongTaskStore? store,
    TaskWorker? worker,
    Uuid? uuid,
  }) {
    // The service and its worker must share one store instance, so the
    // lazily-bound default is created once here.
    final effectiveStore = store ?? _LazyLongTaskStore();
    return LongTaskService._(
      store: effectiveStore,
      worker: worker ?? TaskWorker(store: effectiveStore),
      uuid: uuid ?? const Uuid(),
    );
  }

  LongTaskService._({
    required LongTaskStore store,
    required TaskWorker worker,
    required Uuid uuid,
  })  : _store = store,
        _worker = worker,
        _uuid = uuid;

  Future<void> init() async {
    if (_store is _LazyLongTaskStore) {
      final docs = await getApplicationDocumentsDirectory();
      _store.bind(
        JsonFileLongTaskStore(directory: docs),
      );
    }
    await _store.init();
  }

  /// Turns a user-authored plan into a persisted pending task.
  Future<LongTask> createFromPlan(TaskPlan plan) async {
    if (!plan.isValid) {
      throw ArgumentError('Task plan needs a name and at least one step');
    }
    final now = DateTime.now();
    final task = LongTask(
      id: _uuid.v4(),
      name: plan.name.trim(),
      status: LongTaskStatus.pending,
      steps: plan.steps,
      createdAt: now,
      updatedAt: now,
    );
    await _store.save(task);
    return task;
  }

  Future<LongTask> start(
    String taskId, {
    void Function(LongTask progress)? onProgress,
  }) async {
    final task = await _store.getById(taskId);
    if (task == null) {
      throw ArgumentError('No task with id $taskId');
    }
    if (task.status != LongTaskStatus.pending &&
        task.status != LongTaskStatus.paused) {
      throw StateError('Only pending or paused tasks can be started');
    }
    return _worker.run(task, onProgress: onProgress);
  }

  Future<LongTask> resume(
    String taskId, {
    void Function(LongTask progress)? onProgress,
  }) async {
    final task = await _store.getById(taskId);
    if (task == null) {
      throw ArgumentError('No task with id $taskId');
    }
    if (task.status != LongTaskStatus.paused) {
      throw StateError('Only paused tasks can be resumed');
    }
    return _worker.run(task, onProgress: onProgress);
  }

  void pause() => _worker.requestPause();

  void cancel() => _worker.requestCancel();

  /// Marks a paused or pending task as cancelled. Running tasks go
  /// through [cancel] instead, which the worker picks up between steps.
  Future<void> abandon(String taskId) async {
    final task = await _store.getById(taskId);
    if (task == null) return;
    if (task.status == LongTaskStatus.paused ||
        task.status == LongTaskStatus.pending) {
      await _store.save(
        task.copyWith(
          status: LongTaskStatus.cancelled,
          updatedAt: DateTime.now(),
        ),
      );
    }
  }

  bool get isRunning => _worker.isRunning;

  Future<List<LongTask>> listAll() => _store.listAll();

  Future<LongTask?> get(String id) => _store.getById(id);

  Future<void> remove(String id) async {
    final task = await _store.getById(id);
    if (task != null && task.status == LongTaskStatus.running) {
      throw StateError('Cannot delete a running task');
    }
    await _store.delete(id);
  }

  /// After an app restart, any task left in 'running' state was
  /// interrupted by the process dying. Move it to 'paused' so the user
  /// can resume from the last persisted step. Returns the number of
  /// tasks recovered.
  Future<int> restoreInterrupted() async {
    final tasks = await _store.listAll();
    var recovered = 0;
    for (final task in tasks) {
      if (task.status == LongTaskStatus.running) {
        await _store.save(
          task.copyWith(
            status: LongTaskStatus.paused,
            log: [
              ...task.log,
              '[${DateTime.now().toIso8601String()}] App restarted; '
                  'task paused for resume',
            ],
            updatedAt: DateTime.now(),
          ),
        );
        recovered++;
      }
    }
    return recovered;
  }

  Future<void> dispose() async {
    // Nothing to close: the JSON store is file-based.
  }
}

/// Lazily-bound store so the service can be constructed before
/// path_provider is ready (init() binds the real directory).
class _LazyLongTaskStore implements LongTaskStore {
  LongTaskStore? _inner;

  void bind(LongTaskStore store) => _inner = store;

  LongTaskStore get _delegate {
    final inner = _inner;
    if (inner == null) {
      throw StateError('LongTaskService.init() must be called first');
    }
    return inner;
  }

  @override
  Future<void> init() => _delegate.init();
  @override
  Future<void> save(LongTask task) => _delegate.save(task);
  @override
  Future<void> delete(String id) => _delegate.delete(id);
  @override
  Future<LongTask?> getById(String id) => _delegate.getById(id);
  @override
  Future<List<LongTask>> listAll() => _delegate.listAll();
  @override
  Future<void> deleteAll() => _delegate.deleteAll();
}
