import 'package:flutter/foundation.dart';
import '../models/goal.dart';
import '../services/goals/goals_service.dart';

class GoalsProvider extends ChangeNotifier {
  final GoalsService _service;
  List<Goal> _goals = [];
  bool _loading = true;
  String? _error;
  String _query = '';
  GoalStatus? _statusFilter;

  GoalsProvider({GoalsService? service})
      : _service = service ?? GoalsService() {
    _init();
  }

  List<Goal> get goals => _goals;
  bool get loading => _loading;
  String? get error => _error;
  String get query => _query;
  GoalStatus? get statusFilter => _statusFilter;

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
      if (_query.isNotEmpty) {
        _goals = await _service.search(_query);
      } else if (_statusFilter != null) {
        _goals = await _service.listByStatus(_statusFilter!);
      } else {
        _goals = await _service.listAll();
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> setQuery(String query) async {
    _query = query;
    await refresh();
  }

  Future<void> setStatusFilter(GoalStatus? status) async {
    _statusFilter = status;
    await refresh();
  }

  Future<Goal> add({
    required String title,
    String description = '',
    String notes = '',
  }) async {
    final goal = await _service.add(
      title: title,
      description: description,
      notes: notes,
    );
    await refresh();
    return goal;
  }

  Future<void> edit(
    Goal goal, {
    String? title,
    String? description,
    GoalStatus? status,
    String? notes,
    double? manualProgress,
  }) async {
    await _service.edit(
      goal,
      title: title,
      description: description,
      status: status,
      notes: notes,
      manualProgress: manualProgress,
    );
    await refresh();
  }

  Future<void> remove(String id) async {
    await _service.remove(id);
    await refresh();
  }

  Future<void> addMilestone(Goal goal, String title) async {
    await _service.addMilestone(goal, title);
    await refresh();
  }

  Future<void> toggleMilestone(Goal goal, String milestoneId) async {
    await _service.toggleMilestone(goal, milestoneId);
    await refresh();
  }

  Future<void> removeMilestone(Goal goal, String milestoneId) async {
    await _service.removeMilestone(goal, milestoneId);
    await refresh();
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }
}
