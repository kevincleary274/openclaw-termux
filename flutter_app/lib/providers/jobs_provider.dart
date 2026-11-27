import 'package:flutter/foundation.dart';
import '../models/scheduled_job.dart';
import '../services/scheduler/scheduled_jobs_service.dart';

class JobsProvider extends ChangeNotifier {
  final ScheduledJobsService _service;
  List<ScheduledJob> _jobs = [];
  bool _loading = true;
  String? _error;

  JobsProvider({ScheduledJobsService? service})
      : _service = service ?? ScheduledJobsService() {
    _init();
  }

  List<ScheduledJob> get jobs => _jobs;
  bool get loading => _loading;
  String? get error => _error;

  Future<void> _init() async {
    try {
      await _service.init();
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
      _jobs = await _service.listAll();
    } catch (e) {
      _error = e.toString();
    } finally {
      _loading = false;
      notifyListeners();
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
    final job = await _service.create(
      name: name,
      kind: kind,
      title: title,
      body: body,
      payload: payload,
      isPeriodic: isPeriodic,
      interval: interval,
      runAt: runAt,
    );
    await refresh();
    return job;
  }

  Future<void> update(ScheduledJob job) async {
    await _service.update(job);
    await refresh();
  }

  Future<void> remove(String id) async {
    await _service.remove(id);
    await refresh();
  }

  Future<void> setEnabled(ScheduledJob job, bool enabled) async {
    await _service.setEnabled(job, enabled);
    await refresh();
  }
}
