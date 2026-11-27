import 'package:uuid/uuid.dart';

const _uuid = Uuid();

/// Default page for a fresh tab.
const String browserHomeUrl = 'https://duckduckgo.com';

/// One browser tab: its current page plus its own back/forward history.
///
/// History is a plain list of URLs with an index pointing at the current
/// entry, so back/forward inside a tab never touches the other tabs.
class BrowserTab {
  final String id;
  final String url;
  final String title;
  final List<String> history;
  final int historyIndex;
  final DateTime createdAt;
  final DateTime updatedAt;

  BrowserTab({
    String? id,
    required this.url,
    this.title = '',
    List<String>? history,
    int? historyIndex,
    DateTime? createdAt,
    DateTime? updatedAt,
  })  : id = id ?? _uuid.v4(),
        history = history ?? <String>[url],
        historyIndex = historyIndex ?? 0,
        createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  /// A fresh tab on the home page.
  factory BrowserTab.fresh({String url = browserHomeUrl, String title = ''}) {
    return BrowserTab(url: url, title: title);
  }

  bool get canGoBack => historyIndex > 0;
  bool get canGoForward => historyIndex < history.length - 1;

  String? get backUrl => canGoBack ? history[historyIndex - 1] : null;
  String? get forwardUrl =>
      canGoForward ? history[historyIndex + 1] : null;

  /// The host shown in the address bar, or the raw URL when it has no host.
  String get displayHost {
    final parsed = Uri.tryParse(url);
    if (parsed == null || parsed.host.isEmpty) return url;
    return parsed.host;
  }

  /// Returns a copy navigated to [newUrl], dropping any forward history.
  BrowserTab navigatedTo(String newUrl, {String? newTitle}) {
    final nextHistory = history.sublist(0, historyIndex + 1);
    if (nextHistory.isEmpty || nextHistory.last != newUrl) {
      nextHistory.add(newUrl);
    }
    return copyWith(
      url: newUrl,
      title: newTitle ?? title,
      history: nextHistory,
      historyIndex: nextHistory.length - 1,
      updatedAt: DateTime.now(),
    );
  }

  /// Returns a copy moved one step back in this tab's history.
  BrowserTab steppedBack() {
    if (!canGoBack) return this;
    final index = historyIndex - 1;
    return copyWith(
      url: history[index],
      historyIndex: index,
      updatedAt: DateTime.now(),
    );
  }

  /// Returns a copy moved one step forward in this tab's history.
  BrowserTab steppedForward() {
    if (!canGoForward) return this;
    final index = historyIndex + 1;
    return copyWith(
      url: history[index],
      historyIndex: index,
      updatedAt: DateTime.now(),
    );
  }

  BrowserTab copyWith({
    String? id,
    String? url,
    String? title,
    List<String>? history,
    int? historyIndex,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return BrowserTab(
      id: id ?? this.id,
      url: url ?? this.url,
      title: title ?? this.title,
      history: history ?? List<String>.from(this.history),
      historyIndex: historyIndex ?? this.historyIndex,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'url': url,
      'title': title,
      'history': history,
      'historyIndex': historyIndex,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory BrowserTab.fromJson(Map<String, dynamic> json) {
    final rawHistory = json['history'];
    final history = rawHistory is List
        ? rawHistory.map((entry) => entry.toString()).toList()
        : <String>[];
    final url = json['url'] as String? ?? browserHomeUrl;
    if (history.isEmpty) history.add(url);
    var index = json['historyIndex'] as int? ?? history.length - 1;
    if (index < 0) index = 0;
    if (index >= history.length) index = history.length - 1;
    return BrowserTab(
      id: json['id'] as String?,
      url: url,
      title: json['title'] as String? ?? '',
      history: history,
      historyIndex: index,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is BrowserTab &&
      other.id == id &&
      other.url == url &&
      other.title == title;

  @override
  int get hashCode => Object.hash(id, url, title);
}
