import 'package:flutter/foundation.dart';
import '../models/memory_entry.dart';
import '../services/memory/memory_service.dart';

class MemoryProvider extends ChangeNotifier {
  final MemoryService _service;
  List<MemoryEntry> _entries = [];
  bool _loading = true;
  String? _error;
  String _query = '';
  MemoryCategory? _categoryFilter;

  MemoryProvider({MemoryService? service})
      : _service = service ?? MemoryService() {
    _init();
  }

  List<MemoryEntry> get entries => _entries;
  bool get loading => _loading;
  String? get error => _error;
  String get query => _query;
  MemoryCategory? get categoryFilter => _categoryFilter;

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
        _entries = await _service.search(_query);
      } else if (_categoryFilter != null) {
        _entries = await _service.listByCategory(_categoryFilter!);
      } else {
        _entries = await _service.listAll();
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

  Future<void> setCategoryFilter(MemoryCategory? category) async {
    _categoryFilter = category;
    await refresh();
  }

  Future<MemoryEntry> add({
    required String title,
    required String content,
    MemoryCategory category = MemoryCategory.note,
  }) async {
    final entry = await _service.add(
      title: title,
      content: content,
      category: category,
    );
    await refresh();
    return entry;
  }

  Future<void> edit(
    MemoryEntry entry, {
    String? title,
    String? content,
    MemoryCategory? category,
  }) async {
    await _service.edit(
      entry,
      title: title,
      content: content,
      category: category,
    );
    await refresh();
  }

  Future<void> remove(String id) async {
    await _service.remove(id);
    await refresh();
  }

  Future<void> wipeAll() async {
    await _service.wipeAll();
    await refresh();
  }

  Future<String> exportJson() => _service.exportJson();

  Future<int> importJson(String json) async {
    final count = await _service.importJson(json);
    await refresh();
    return count;
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }
}
