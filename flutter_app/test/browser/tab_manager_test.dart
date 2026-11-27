import 'package:flutter_test/flutter_test.dart';
import 'package:openclaw/models/browser_tab.dart';
import 'package:openclaw/services/browser_control/tab_manager.dart';

class FakeTabStore implements TabStore {
  String? savedJson;

  @override
  Future<String?> readTabs() async => savedJson;

  @override
  Future<void> writeTabs(String json) async {
    savedJson = json;
  }
}

void main() {
  group('TabManager load', () {
    test('empty store loads one fresh tab', () async {
      final manager = TabManager(store: FakeTabStore());
      await manager.load();
      expect(manager.isLoaded, isTrue);
      expect(manager.tabs.length, 1);
      expect(manager.tabs.first.url, browserHomeUrl);
      expect(manager.activeTab, isNotNull);
      expect(manager.activeTabId, manager.tabs.first.id);
    });

    test('corrupt JSON falls back to one fresh tab', () async {
      final store = FakeTabStore()..savedJson = '{not json';
      final manager = TabManager(store: store);
      await manager.load();
      expect(manager.tabs.length, 1);
      expect(manager.activeTab, isNotNull);
    });

    test('wrong-shaped JSON falls back to one fresh tab', () async {
      final store = FakeTabStore()..savedJson = '[]';
      final manager = TabManager(store: store);
      await manager.load();
      expect(manager.tabs.length, 1);
    });
  });

  group('TabManager CRUD', () {
    late TabManager manager;

    setUp(() async {
      manager = TabManager(store: FakeTabStore());
      await manager.load();
    });

    test('createTab adds a tab and makes it active', () {
      final tab = manager.createTab(url: 'https://example.com');
      expect(tab, isNotNull);
      expect(manager.tabs.length, 2);
      expect(manager.activeTabId, tab!.id);
      expect(manager.activeTab!.url, 'https://example.com');
    });

    test('createTab refuses past the limit', () {
      for (var i = 1; i < TabManager.maxTabs; i++) {
        expect(manager.createTab(), isNotNull);
      }
      expect(manager.tabs.length, TabManager.maxTabs);
      expect(manager.createTab(), isNull);
    });

    test('switchTab changes the active tab', () {
      final firstId = manager.activeTabId;
      final second = manager.createTab(url: 'https://example.com')!;
      expect(manager.switchTab(firstId!), isTrue);
      expect(manager.activeTabId, firstId);
      expect(manager.switchTab(second.id), isTrue);
      expect(manager.activeTabId, second.id);
    });

    test('switchTab returns false for an unknown id', () {
      expect(manager.switchTab('no-such-id'), isFalse);
    });

    test('closeTab removes the tab and activates a neighbour', () {
      final firstId = manager.activeTabId;
      final second = manager.createTab(url: 'https://example.com')!;
      final third = manager.createTab(url: 'https://example.org')!;
      expect(manager.closeTab(third.id), isTrue);
      expect(manager.activeTabId, second.id);
      expect(manager.closeTab(second.id), isTrue);
      expect(manager.activeTabId, firstId);
      expect(manager.tabs.length, 1);
    });

    test('closeTab returns false for an unknown id', () {
      expect(manager.closeTab('no-such-id'), isFalse);
    });

    test('closing the last tab opens a fresh one', () {
      final onlyId = manager.activeTabId!;
      expect(manager.closeTab(onlyId), isTrue);
      expect(manager.tabs.length, 1);
      expect(manager.tabs.first.id, isNot(onlyId));
      expect(manager.tabs.first.url, browserHomeUrl);
      expect(manager.activeTabId, manager.tabs.first.id);
    });
  });

  group('TabManager navigation and history', () {
    late TabManager manager;

    setUp(() async {
      manager = TabManager(store: FakeTabStore());
      await manager.load();
    });

    test('recordNavigation pushes history', () {
      final id = manager.activeTabId!;
      expect(
        manager.recordNavigation(id, 'https://example.com'),
        isTrue,
      );
      expect(
        manager.recordNavigation(id, 'https://example.com/page'),
        isTrue,
      );
      final tab = manager.activeTab!;
      expect(tab.url, 'https://example.com/page');
      expect(tab.history.length, 3);
      expect(tab.canGoBack, isTrue);
      expect(tab.canGoForward, isFalse);
    });

    test('recordNavigation returns false for an unknown id', () {
      expect(
        manager.recordNavigation('nope', 'https://example.com'),
        isFalse,
      );
    });

    test('goBackInTab and goForwardInTab walk history', () {
      final id = manager.activeTabId!;
      manager.recordNavigation(id, 'https://example.com');
      manager.recordNavigation(id, 'https://example.com/page');
      expect(manager.goBackInTab(id), 'https://example.com');
      expect(manager.goBackInTab(id), browserHomeUrl);
      expect(manager.goBackInTab(id), isNull);
      expect(manager.goForwardInTab(id), 'https://example.com');
      expect(manager.goForwardInTab(id), 'https://example.com/page');
      expect(manager.goForwardInTab(id), isNull);
    });

    test('navigating after going back drops forward history', () {
      final id = manager.activeTabId!;
      manager.recordNavigation(id, 'https://example.com');
      manager.recordNavigation(id, 'https://example.com/page');
      manager.goBackInTab(id);
      manager.recordNavigation(id, 'https://other.example');
      final tab = manager.activeTab!;
      expect(tab.canGoForward, isFalse);
      expect(tab.history, [
        browserHomeUrl,
        'https://example.com',
        'https://other.example',
      ]);
    });

    test('updateTitle changes only the title', () {
      final id = manager.activeTabId!;
      expect(manager.updateTitle(id, 'Hello'), isTrue);
      expect(manager.activeTab!.title, 'Hello');
      expect(manager.activeTab!.url, browserHomeUrl);
      expect(manager.updateTitle('nope', 'Hello'), isFalse);
    });

    test('per-tab history is independent', () {
      final firstId = manager.activeTabId!;
      final second = manager.createTab(url: 'https://example.com')!;
      manager.recordNavigation(second.id, 'https://example.com/a');
      manager.recordNavigation(firstId, 'https://other.example');
      final first =
          manager.tabs.firstWhere((tab) => tab.id == firstId);
      expect(first.history.length, 2);
      expect(second.id, isNot(firstId));
      expect(
        manager.tabs
            .firstWhere((tab) => tab.id == second.id)
            .history
            .length,
        2,
      );
    });
  });

  group('TabManager persistence round-trip', () {
    test('save then load restores tabs and the active tab', () async {
      final store = FakeTabStore();
      final manager = TabManager(store: store);
      await manager.load();
      final firstId = manager.activeTabId!;
      manager.recordNavigation(firstId, 'https://example.com');
      manager.updateTitle(firstId, 'Example');
      final second = manager.createTab(url: 'https://example.org')!;
      manager.recordNavigation(second.id, 'https://example.org/page');
      manager.switchTab(firstId);
      await manager.save();

      expect(store.savedJson, isNotNull);
      expect(store.savedJson, contains('example.com'));
      expect(store.savedJson, contains('example.org'));

      final restored = TabManager(store: store);
      await restored.load();
      expect(restored.tabs.length, 2);
      expect(restored.activeTabId, firstId);
      final restoredFirst = restored.tabs
          .firstWhere((tab) => tab.id == firstId);
      expect(restoredFirst.url, 'https://example.com');
      expect(restoredFirst.title, 'Example');
      expect(restoredFirst.history.length, 2);
      final restoredSecond = restored.tabs
          .firstWhere((tab) => tab.id == second.id);
      expect(restoredSecond.url, 'https://example.org/page');
      expect(restoredSecond.history.length, 2);
    });

    test('toJsonString matches what save writes', () async {
      final store = FakeTabStore();
      final manager = TabManager(store: store);
      await manager.load();
      await manager.save();
      expect(store.savedJson, manager.toJsonString());
    });
  });

  group('BrowserTab model', () {
    test('JSON round-trip preserves history', () {
      final tab = BrowserTab.fresh()
          .navigatedTo('https://example.com')
          .navigatedTo('https://example.com/page');
      final restored = BrowserTab.fromJson(tab.toJson());
      expect(restored.url, tab.url);
      expect(restored.history, tab.history);
      expect(restored.historyIndex, tab.historyIndex);
      expect(restored.id, tab.id);
    });

    test('fromJson tolerates missing fields', () {
      final tab = BrowserTab.fromJson(<String, dynamic>{});
      expect(tab.url, browserHomeUrl);
      expect(tab.history.length, 1);
    });

    test('displayHost returns the host or the raw URL', () {
      expect(
        BrowserTab(url: 'https://example.com/x').displayHost,
        'example.com',
      );
      expect(BrowserTab(url: 'not a url').displayHost, 'not a url');
    });
  });
}
