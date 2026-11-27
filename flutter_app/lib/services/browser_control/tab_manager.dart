import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../models/browser_tab.dart';

/// Storage behind tab persistence. The real implementation writes JSON to
/// SharedPreferences; tests use an in-memory fake.
abstract class TabStore {
  Future<String?> readTabs();
  Future<void> writeTabs(String json);
}

/// SharedPreferences-backed tab store.
class SharedPreferencesTabStore implements TabStore {
  static const String storageKey = 'browser_tabs_v1';

  @override
  Future<String?> readTabs() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(storageKey);
  }

  @override
  Future<void> writeTabs(String json) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(storageKey, json);
  }
}

/// Multi-tab state: create/close/switch tabs, per-tab history, and
/// persist/restore through a [TabStore].
///
/// Pure Dart logic apart from the injected store, so it is fully testable.
/// The manager always keeps at least one tab: closing the last tab opens a
/// fresh one instead of leaving the browser empty.
class TabManager {
  static const int maxTabs = 20;

  final TabStore _store;

  final List<BrowserTab> _tabs = [];
  String? _activeTabId;
  bool _loaded = false;

  TabManager({TabStore? store})
      : _store = store ?? SharedPreferencesTabStore();

  List<BrowserTab> get tabs => List<BrowserTab>.unmodifiable(_tabs);

  String? get activeTabId => _activeTabId;

  BrowserTab? get activeTab {
    if (_activeTabId == null) return null;
    for (final tab in _tabs) {
      if (tab.id == _activeTabId) return tab;
    }
    return null;
  }

  bool get isLoaded => _loaded;

  /// Loads persisted tabs. Corrupt or missing data falls back to one
  /// fresh tab; loading never throws.
  Future<void> load() async {
    _tabs.clear();
    _activeTabId = null;
    try {
      final raw = await _store.readTabs();
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final rawTabs = decoded['tabs'];
          if (rawTabs is List) {
            for (final entry in rawTabs) {
              if (entry is Map<String, dynamic>) {
                _tabs.add(BrowserTab.fromJson(entry));
              }
            }
          }
          final savedActive = decoded['activeTabId'] as String?;
          if (savedActive != null &&
              _tabs.any((tab) => tab.id == savedActive)) {
            _activeTabId = savedActive;
          }
        }
      }
    } catch (_) {
      // Corrupt JSON: fall through to the fresh-tab fallback below.
      _tabs.clear();
      _activeTabId = null;
    }
    if (_tabs.isEmpty) {
      final fresh = BrowserTab.fresh();
      _tabs.add(fresh);
      _activeTabId = fresh.id;
    }
    _activeTabId ??= _tabs.first.id;
    _loaded = true;
  }

  /// Persists the current tabs and active tab id as JSON.
  Future<void> save() async {
    final payload = <String, dynamic>{
      'version': 1,
      'activeTabId': _activeTabId,
      'tabs': _tabs.map((tab) => tab.toJson()).toList(),
    };
    await _store.writeTabs(jsonEncode(payload));
  }

  /// Creates a tab, makes it active, and returns it.
  /// Returns null when the tab limit is reached.
  BrowserTab? createTab({String url = browserHomeUrl, String title = ''}) {
    if (_tabs.length >= maxTabs) return null;
    final tab = BrowserTab(url: url, title: title);
    _tabs.add(tab);
    _activeTabId = tab.id;
    return tab;
  }

  /// Closes the tab with [id]. Returns false when no such tab exists.
  /// Closing the last tab replaces it with a fresh one.
  bool closeTab(String id) {
    final index = _tabs.indexWhere((tab) => tab.id == id);
    if (index == -1) return false;
    final wasActive = _tabs[index].id == _activeTabId;
    _tabs.removeAt(index);
    if (_tabs.isEmpty) {
      final fresh = BrowserTab.fresh();
      _tabs.add(fresh);
      _activeTabId = fresh.id;
      return true;
    }
    if (wasActive) {
      final next = index < _tabs.length ? index : _tabs.length - 1;
      _activeTabId = _tabs[next].id;
    }
    return true;
  }

  /// Makes the tab with [id] active. Returns false when it does not exist.
  bool switchTab(String id) {
    if (_tabs.any((tab) => tab.id == id)) {
      _activeTabId = id;
      return true;
    }
    return false;
  }

  /// Records a navigation in the tab with [id], pushing [url] onto its
  /// history. Returns false when the tab does not exist.
  bool recordNavigation(String id, String url, {String? title}) {
    final index = _tabs.indexWhere((tab) => tab.id == id);
    if (index == -1) return false;
    _tabs[index] = _tabs[index].navigatedTo(url, newTitle: title);
    return true;
  }

  /// Updates a tab's title without touching its history.
  /// Returns false when the tab does not exist.
  bool updateTitle(String id, String title) {
    final index = _tabs.indexWhere((tab) => tab.id == id);
    if (index == -1) return false;
    _tabs[index] = _tabs[index].copyWith(
      title: title,
      updatedAt: DateTime.now(),
    );
    return true;
  }

  /// Moves the tab with [id] one step back in its history and returns the
  /// URL to load, or null when there is no back history.
  String? goBackInTab(String id) {
    final index = _tabs.indexWhere((tab) => tab.id == id);
    if (index == -1) return null;
    final tab = _tabs[index];
    if (!tab.canGoBack) return null;
    _tabs[index] = tab.steppedBack();
    return _tabs[index].url;
  }

  /// Moves the tab with [id] one step forward in its history and returns
  /// the URL to load, or null when there is no forward history.
  String? goForwardInTab(String id) {
    final index = _tabs.indexWhere((tab) => tab.id == id);
    if (index == -1) return null;
    final tab = _tabs[index];
    if (!tab.canGoForward) return null;
    _tabs[index] = tab.steppedForward();
    return _tabs[index].url;
  }

  /// Serializes the current state to the same JSON shape [load] reads.
  /// Exposed for tests and for export paths; [save] uses it too.
  String toJsonString() {
    final payload = <String, dynamic>{
      'version': 1,
      'activeTabId': _activeTabId,
      'tabs': _tabs.map((tab) => tab.toJson()).toList(),
    };
    return jsonEncode(payload);
  }
}
