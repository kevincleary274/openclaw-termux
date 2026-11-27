/// A single persistent memory entry: a fact, preference, or note the user
/// asked the app to remember.
///
/// Memory data stays on-device. It is never sent to any AI provider
/// automatically; only the user's prompt plus explicitly approved context
/// leaves the device.
enum MemoryCategory { fact, preference, note, other }

extension MemoryCategoryLabel on MemoryCategory {
  String get storageName => name;

  static MemoryCategory fromStorageName(String value) {
    return MemoryCategory.values.firstWhere(
      (c) => c.name == value,
      orElse: () => MemoryCategory.other,
    );
  }
}

class MemoryEntry {
  final String id;
  final String title;
  final String content;
  final MemoryCategory category;
  final DateTime createdAt;
  final DateTime updatedAt;

  const MemoryEntry({
    required this.id,
    required this.title,
    required this.content,
    this.category = MemoryCategory.note,
    required this.createdAt,
    required this.updatedAt,
  });

  MemoryEntry copyWith({
    String? id,
    String? title,
    String? content,
    MemoryCategory? category,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return MemoryEntry(
      id: id ?? this.id,
      title: title ?? this.title,
      content: content ?? this.content,
      category: category ?? this.category,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'id': id,
      'title': title,
      'content': content,
      'category': category.name,
      'created_at': createdAt.millisecondsSinceEpoch,
      'updated_at': updatedAt.millisecondsSinceEpoch,
    };
  }

  static MemoryEntry fromMap(Map<String, Object?> map) {
    return MemoryEntry(
      id: map['id'] as String,
      title: map['title'] as String,
      content: map['content'] as String,
      category: MemoryCategoryLabel.fromStorageName(
        map['category'] as String? ?? 'other',
      ),
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        map['created_at'] as int,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        map['updated_at'] as int,
      ),
    );
  }

  Map<String, Object?> toJson() => toMap();

  static MemoryEntry fromJson(Map<String, Object?> json) => fromMap(json);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MemoryEntry &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;
}
