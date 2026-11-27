import 'dart:io';
import 'package:flutter/foundation.dart';
import '../models/workspace_doc.dart';
import '../services/workspace/workspace_service.dart';

class WorkspaceProvider extends ChangeNotifier {
  final WorkspaceService _service;
  List<WorkspaceDoc> _docs = [];
  bool _loading = true;
  String? _error;
  String _query = '';

  WorkspaceProvider({WorkspaceService? service})
      : _service = service ?? WorkspaceService() {
    _init();
  }

  List<WorkspaceDoc> get docs => _docs;
  bool get loading => _loading;
  String? get error => _error;
  String get query => _query;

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
      _docs = _query.isEmpty
          ? await _service.listAll()
          : await _service.search(_query);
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

  Future<WorkspaceDoc> create({
    required String title,
    String content = '',
    WorkspaceTemplate template = WorkspaceTemplate.blank,
  }) async {
    final doc = await _service.create(
      title: title,
      content: content,
      template: template,
    );
    await refresh();
    return doc;
  }

  Future<void> update(
    WorkspaceDoc doc, {
    String? title,
    String? content,
  }) async {
    await _service.update(doc, title: title, content: content);
    await refresh();
  }

  Future<void> remove(String id) async {
    await _service.remove(id);
    await refresh();
  }

  Future<File> exportDoc(WorkspaceDoc doc, {Directory? targetDir}) {
    return _service.exportDoc(doc, targetDir: targetDir);
  }
}
