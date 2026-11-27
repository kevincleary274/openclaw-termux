import 'package:flutter/foundation.dart';
import '../models/long_task.dart';
import '../services/tasks/long_task_service.dart';

class TasksProvider extends ChangeNotifier {
  final LongTaskService _service;
  List<LongTask> _tasks = [];
  bool _loading = true;
  String? _error;

  TasksProvider({LongTaskService? service})
      : _service = service ?? LongTaskService() {
    _init();
  }

  List<LongTask> get tasks => _tasks;
  bool get loading => _loading;
  String? get error => _error;
  bool get isRunning => _service.isRunning;

  Future<void> _init() async {
    try {
      await _service.init();
      await _service.restoreInterrupted();
      await refresh();
    } catch (e) {
      _error = e.toString();
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> refresh() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _tasks = await _service.listAll();
    } catch (e) {
      _error = e.toString();
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<LongTask> createFromPlan(TaskPlan plan) async {
    final task = await _service.createFromPlan(plan);
    await refresh();
    return task;
  }

  /// Starts a task and refreshes the list as steps complete. The returned
  /// future completes when the task finishes, pauses, or fails.
  Future<LongTask> start(String taskId) async {
    final task = await _service.start(
      taskId,
      onProgress: (_) => refresh(),
    );
    await refresh();
    return task;
  }

  Future<LongTask> resume(String taskId) async {
    final task = await _service.resume(
      taskId,
      onProgress: (_) => refresh(),
    );
    await refresh();
    return task;
  }

  void pause() {
    _service.pause();
  }

  void cancel() {
    _service.cancel();
  }

  Future<void> abandon(String id) async {
    await _service.abandon(id);
    await refresh();
  }

  Future<void> remove(String id) async {
    await _service.remove(id);
    await refresh();
  }
}
