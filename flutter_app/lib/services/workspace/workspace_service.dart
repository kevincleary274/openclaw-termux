import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import '../../models/workspace_doc.dart';

/// Markdown documents in an app-private workspace directory.
///
/// Documents stay on-device. Export writes a copy to a file the user
/// chooses to share; there is no upload anywhere in this service.
///
/// [exportDoc] returns the exported file so the UI can hand it to the
/// system share sheet (share_plus); the file is already written, so a
/// failed share still leaves a usable export on disk.
class WorkspaceService {
  static const String workspaceDirName = 'workspace';

  final Directory? _directoryOverride;
  final Uuid _uuid;
  Directory? _workspaceDir;

  WorkspaceService({Directory? directory, Uuid? uuid})
      : _directoryOverride = directory,
        _uuid = uuid ?? const Uuid();

  Future<Directory> _dir() async {
    final cached = _workspaceDir;
    if (cached != null) return cached;
    Directory dir;
    if (_directoryOverride != null) {
      dir = _directoryOverride;
    } else {
      final docs = await getApplicationDocumentsDirectory();
      dir = Directory('${docs.path}/$workspaceDirName');
    }
    await dir.create(recursive: true);
    _workspaceDir = dir;
    return dir;
  }

  Future<void> init() async {
    await _dir();
  }

  /// Starter content for a built-in template.
  static String templateContent(WorkspaceTemplate template, String title) {
    switch (template) {
      case WorkspaceTemplate.note:
        return '# $title\n\nWrite your note here.\n';
      case WorkspaceTemplate.plan:
        return '# $title\n\n## Goal\n\n## Steps\n\n1. \n2. \n3. \n\n## Notes\n\n';
      case WorkspaceTemplate.checklist:
        return '# $title\n\n- [ ] First item\n- [ ] Second item\n- [ ] Third item\n';
      case WorkspaceTemplate.blank:
        return '# $title\n\n';
    }
  }

  Future<WorkspaceDoc> create({
    required String title,
    String content = '',
    WorkspaceTemplate template = WorkspaceTemplate.blank,
  }) async {
    final trimmedTitle = title.trim();
    if (trimmedTitle.isEmpty) {
      throw ArgumentError('Document title must not be empty');
    }
    final now = DateTime.now();
    final doc = WorkspaceDoc(
      id: _uuid.v4(),
      title: trimmedTitle,
      content: content.isEmpty
          ? templateContent(template, trimmedTitle)
          : content,
      createdAt: now,
      updatedAt: now,
    );
    await _writeDoc(doc);
    return doc;
  }

  Future<WorkspaceDoc> update(
    WorkspaceDoc doc, {
    String? title,
    String? content,
  }) async {
    final updated = doc.copyWith(
      title: title?.trim().isEmpty == true ? doc.title : title?.trim(),
      content: content,
      updatedAt: DateTime.now(),
    );
    // A title change changes the file name; remove the old file first.
    if (updated.fileName != doc.fileName) {
      final dir = await _dir();
      final oldFile = File('${dir.path}/${doc.fileName}');
      if (await oldFile.exists()) {
        await oldFile.delete();
      }
    }
    await _writeDoc(updated);
    return updated;
  }

  Future<void> remove(String id) async {
    final doc = await get(id);
    if (doc == null) return;
    final dir = await _dir();
    final file = File('${dir.path}/${doc.fileName}');
    if (await file.exists()) {
      await file.delete();
    }
  }

  Future<WorkspaceDoc?> get(String id) async {
    final docs = await listAll();
    for (final doc in docs) {
      if (doc.id == id) return doc;
    }
    return null;
  }

  Future<List<WorkspaceDoc>> listAll() async {
    final dir = await _dir();
    final docs = <WorkspaceDoc>[];
    await for (final entity in dir.list()) {
      if (entity is! File || !entity.path.endsWith('.md')) continue;
      final doc = await _readFile(entity);
      if (doc != null) docs.add(doc);
    }
    docs.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return docs;
  }

  Future<List<WorkspaceDoc>> search(String query) async {
    final trimmed = query.trim().toLowerCase();
    if (trimmed.isEmpty) return listAll();
    final docs = await listAll();
    return docs
        .where(
          (d) =>
              d.title.toLowerCase().contains(trimmed) ||
              d.content.toLowerCase().contains(trimmed),
        )
        .toList();
  }

  /// Writes a copy of the doc to [targetDir] (or the workspace dir when
  /// null) and returns the exported file. The caller decides what to do
  /// with it; nothing is uploaded.
  Future<File> exportDoc(WorkspaceDoc doc, {Directory? targetDir}) async {
    final dir = targetDir ?? await _dir();
    await dir.create(recursive: true);
    final file = File('${dir.path}/${doc.fileName}');
    await file.writeAsString(doc.content);
    return file;
  }

  Future<void> _writeDoc(WorkspaceDoc doc) async {
    final dir = await _dir();
    final file = File('${dir.path}/${doc.fileName}');
    // The id, title, and timestamps live in a small front-matter header
    // so a doc survives a round trip through the file system. The title
    // is stored explicitly because content may not start with a heading.
    final safeTitle = doc.title.replaceAll('\n', ' ');
    final header = '<!-- id: ${doc.id} -->\n'
        '<!-- title: $safeTitle -->\n'
        '<!-- created: ${doc.createdAt.millisecondsSinceEpoch} -->\n'
        '<!-- updated: ${doc.updatedAt.millisecondsSinceEpoch} -->\n';
    await file.writeAsString('$header${doc.content}');
  }

  Future<WorkspaceDoc?> _readFile(File file) async {
    try {
      final raw = await file.readAsString();
      final lines = raw.split('\n');
      String? id;
      String? title;
      int? createdMs;
      int? updatedMs;
      var contentStart = 0;
      for (var i = 0; i < lines.length && i < 4; i++) {
        final line = lines[i];
        final idMatch = RegExp(r'<!-- id: (.+) -->').firstMatch(line);
        final titleMatch = RegExp(r'<!-- title: (.+) -->').firstMatch(line);
        final createdMatch =
            RegExp(r'<!-- created: (\d+) -->').firstMatch(line);
        final updatedMatch =
            RegExp(r'<!-- updated: (\d+) -->').firstMatch(line);
        if (idMatch != null) {
          id = idMatch.group(1);
          contentStart = i + 1;
        } else if (titleMatch != null) {
          title = titleMatch.group(1);
          contentStart = i + 1;
        } else if (createdMatch != null) {
          createdMs = int.tryParse(createdMatch.group(1)!);
          contentStart = i + 1;
        } else if (updatedMatch != null) {
          updatedMs = int.tryParse(updatedMatch.group(1)!);
          contentStart = i + 1;
        }
      }
      final content = lines.sublist(contentStart).join('\n');
      final stat = await file.stat();
      final resolvedTitle = title ??
          _titleFromContent(content) ??
          file.path.split('/').last.replaceAll('.md', '');
      return WorkspaceDoc(
        id: id ?? _uuid.v4(),
        title: resolvedTitle,
        content: content,
        createdAt: createdMs == null
            ? stat.modified
            : DateTime.fromMillisecondsSinceEpoch(createdMs),
        updatedAt: updatedMs == null
            ? stat.modified
            : DateTime.fromMillisecondsSinceEpoch(updatedMs),
      );
    } catch (_) {
      return null;
    }
  }

  static String? _titleFromContent(String content) {
    for (final line in content.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.startsWith('# ')) {
        return trimmed.substring(2).trim();
      }
    }
    return null;
  }
}
