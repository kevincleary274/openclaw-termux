/// A markdown document stored in the app-private workspace directory.
///
/// Workspace documents stay on-device. Sharing/export is user-initiated only.
enum WorkspaceTemplate { note, plan, checklist, blank }

class WorkspaceDoc {
  final String id;
  final String title;
  final String content;
  final DateTime createdAt;
  final DateTime updatedAt;

  const WorkspaceDoc({
    required this.id,
    required this.title,
    this.content = '',
    required this.createdAt,
    required this.updatedAt,
  });

  WorkspaceDoc copyWith({
    String? id,
    String? title,
    String? content,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return WorkspaceDoc(
      id: id ?? this.id,
      title: title ?? this.title,
      content: content ?? this.content,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// File name inside the workspace directory. The id prefix keeps names
  /// unique even when two docs share a title.
  String get fileName {
    final slug = title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\u0980-\u09FF]+'), '-')
        .replaceAll(RegExp(r'-+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
    final base = slug.isEmpty ? 'doc' : slug;
    return '${id}_$base.md';
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'id': id,
      'title': title,
      'content': content,
      'created_at': createdAt.millisecondsSinceEpoch,
      'updated_at': updatedAt.millisecondsSinceEpoch,
    };
  }

  static WorkspaceDoc fromMap(Map<String, Object?> map) {
    return WorkspaceDoc(
      id: map['id'] as String,
      title: map['title'] as String,
      content: map['content'] as String? ?? '',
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
      other is WorkspaceDoc &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;
}
