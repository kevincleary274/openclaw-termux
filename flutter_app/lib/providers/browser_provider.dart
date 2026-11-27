import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/browser_step.dart';
import '../models/browser_tab.dart';
import '../services/browser_control/browser_agent.dart';
import '../services/browser_control/browser_engine.dart';
import '../services/browser_control/credential_vault.dart';
import '../services/browser_control/domain_verifier.dart';
import '../services/browser_control/tab_manager.dart';

/// One approval request waiting on the user, surfaced by the browser
/// screen as an approve/reject prompt.
class PendingApproval {
  final BrowserStep step;
  final String reason;
  final DateTime requestedAt;

  const PendingApproval({
    required this.step,
    required this.reason,
    required this.requestedAt,
  });
}

/// ChangeNotifier wiring the browser engine, tabs, vault, and agent for
/// the UI. The provider owns the engine lifecycle and the approval flow:
/// the agent asks for approval through [requestApproval], the screen shows
/// [pendingApproval], and the user answers with [resolvePendingApproval].
class BrowserProvider extends ChangeNotifier {
  /// How long an approval prompt waits before auto-refusing.
  static const Duration approvalTimeout = Duration(seconds: 120);

  final BrowserEngine _engine;
  final TabManager _tabManager;
  final CredentialVault _vault;
  late final BrowserAgent _agent;

  bool _initialized = false;
  bool _initializing = false;
  String? _errorMessage;
  String? _lastDownloadPath;
  String? _blockedMessage;
  bool _agentRunning = false;
  BrowserPlanResult? _lastPlanResult;
  PendingApproval? _pendingApproval;
  Completer<bool>? _approvalCompleter;
  Timer? _approvalTimer;

  BrowserProvider({
    BrowserEngine? engine,
    TabManager? tabManager,
    CredentialVault? vault,
    BrowserAgent? agent,
  })  : _engine = engine ?? BrowserEngine(),
        _tabManager = tabManager ?? TabManager(),
        _vault = vault ?? CredentialVault() {
    _agent = agent ??
        BrowserAgent(engine: _engine, vault: _vault);
  }

  BrowserEngine get engine => _engine;
  TabManager get tabManager => _tabManager;
  CredentialVault get vault => _vault;
  BrowserAgent get agent => _agent;

  bool get isInitialized => _initialized;
  String? get errorMessage => _errorMessage;
  String? get lastDownloadPath => _lastDownloadPath;
  String? get blockedMessage => _blockedMessage;
  bool get isAgentRunning => _agentRunning;
  BrowserPlanResult? get lastPlanResult => _lastPlanResult;
  PendingApproval? get pendingApproval => _pendingApproval;

  List<BrowserTab> get tabs => _tabManager.tabs;
  BrowserTab? get activeTab => _tabManager.activeTab;
  String? get activeTabId => _tabManager.activeTabId;

  String get currentUrl => _engine.currentUrlSync ?? browserHomeUrl;
  String? get currentTitle => _engine.currentTitleSync;
  DomainVerdict? get currentVerdict => _engine.currentVerdict;
  bool get isLoading => _engine.isLoading;
  int get loadProgress => _engine.loadProgress;

  /// Loads tabs and starts the engine. Safe to call twice.
  Future<void> init() async {
    if (_initialized || _initializing) return;
    _initializing = true;
    try {
      await _tabManager.load();
      _engine.onUrlChanged = (url) {
        final tab = _tabManager.activeTab;
        if (tab != null && tab.url != url) {
          _tabManager.recordNavigation(tab.id, url);
          unawaited(_tabManager.save());
        }
        notifyListeners();
      };
      _engine.onTitleChanged = (title) {
        final tab = _tabManager.activeTab;
        if (tab != null) {
          _tabManager.updateTitle(tab.id, title);
          unawaited(_tabManager.save());
        }
        notifyListeners();
      };
      _engine.onLoadingChanged = (_) => notifyListeners();
      _engine.onProgressChanged = (_) => notifyListeners();
      _engine.onBlockedNavigation = (url, reason) {
        _blockedMessage = 'Blocked $url: $reason';
        notifyListeners();
      };
      _engine.onDownloadComplete = (path) {
        _lastDownloadPath = path;
        notifyListeners();
      };
      _engine.onDownloadFailed = (url, error) {
        _errorMessage = 'Download failed for $url: $error';
        notifyListeners();
      };
      await _engine.init(
        initialUrl: _tabManager.activeTab?.url ?? browserHomeUrl,
      );
      BrowserEngineRegistry.register(_engine);
      _initialized = true;
      _errorMessage = null;
    } catch (e) {
      _errorMessage = 'Browser failed to start: $e';
    } finally {
      _initializing = false;
      notifyListeners();
    }
  }

  /// Navigates the active tab to address-bar [input].
  Future<void> navigateTo(String input) async {
    if (!_initialized) return;
    clearBlockedMessage();
    try {
      await _engine.navigate(input);
    } on BrowserBlockedException catch (e) {
      _blockedMessage = 'Blocked ${e.url}: ${e.reason}';
      notifyListeners();
    } catch (e) {
      _errorMessage = 'Navigation failed: $e';
      notifyListeners();
    }
  }

  Future<void> goBack() async {
    if (!_initialized) return;
    await _engine.goBack();
    notifyListeners();
  }

  Future<void> goForward() async {
    if (!_initialized) return;
    await _engine.goForward();
    notifyListeners();
  }

  Future<void> reload() async {
    if (!_initialized) return;
    await _engine.reload();
    notifyListeners();
  }

  /// Opens a new tab and loads [url] in it.
  Future<void> newTab({String url = browserHomeUrl}) async {
    final tab = _tabManager.createTab(url: url);
    if (tab == null) {
      _errorMessage = 'Tab limit reached (${TabManager.maxTabs} tabs)';
      notifyListeners();
      return;
    }
    await _tabManager.save();
    if (_initialized) await _engine.navigate(url);
    notifyListeners();
  }

  /// Closes a tab; when the active tab closes, its neighbour loads.
  Future<void> closeTab(String id) async {
    final wasActive = id == _tabManager.activeTabId;
    if (!_tabManager.closeTab(id)) return;
    await _tabManager.save();
    if (wasActive && _initialized) {
      final tab = _tabManager.activeTab;
      if (tab != null) await _engine.navigate(tab.url);
    }
    notifyListeners();
  }

  /// Switches to a tab and loads its URL.
  Future<void> switchTab(String id) async {
    if (!_tabManager.switchTab(id)) return;
    await _tabManager.save();
    if (_initialized) {
      final tab = _tabManager.activeTab;
      if (tab != null) await _engine.navigate(tab.url);
    }
    notifyListeners();
  }

  /// Runs a goal through the agent: a URL becomes a navigate step,
  /// anything else becomes a web search. Approval prompts surface via
  /// [pendingApproval].
  Future<void> runGoal(String goal) async {
    final plan = BrowserAgent.planFromGoal(goal);
    await runPlan(plan);
  }

  /// Runs an explicit plan through the agent.
  Future<void> runPlan(BrowserPlan plan) async {
    if (_agentRunning || !_initialized) return;
    _agentRunning = true;
    _lastPlanResult = null;
    notifyListeners();
    try {
      final result = await _agent.runPlan(
        plan,
        onApprovalRequired: requestApproval,
        onStepResult: (_) => notifyListeners(),
      );
      _lastPlanResult = result;
    } catch (e) {
      _errorMessage = 'Agent run failed: $e';
    } finally {
      _agentRunning = false;
      _clearPendingApproval();
      notifyListeners();
    }
  }

  /// Stops the running agent plan after the current step.
  void stopAgent() {
    _agent.stop();
    notifyListeners();
  }

  /// Agent approval entry point. Stores the prompt for the screen and
  /// waits for [resolvePendingApproval]. Auto-refuses after
  /// [approvalTimeout], and refuses immediately when a prompt is already
  /// waiting (approvals are strictly one at a time).
  Future<bool> requestApproval(BrowserStep step, String reason) {
    if (_approvalCompleter != null) return Future<bool>.value(false);
    final completer = Completer<bool>();
    _approvalCompleter = completer;
    _pendingApproval = PendingApproval(
      step: step,
      reason: reason,
      requestedAt: DateTime.now(),
    );
    _approvalTimer?.cancel();
    _approvalTimer = Timer(approvalTimeout, () {
      resolvePendingApproval(false);
    });
    notifyListeners();
    return completer.future;
  }

  /// Answers the waiting approval prompt.
  void resolvePendingApproval(bool approved) {
    _approvalTimer?.cancel();
    _approvalTimer = null;
    final completer = _approvalCompleter;
    _approvalCompleter = null;
    _pendingApproval = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete(approved);
    }
    notifyListeners();
  }

  void _clearPendingApproval() {
    _approvalTimer?.cancel();
    _approvalTimer = null;
    if (_approvalCompleter != null && !_approvalCompleter!.isCompleted) {
      _approvalCompleter!.complete(false);
    }
    _approvalCompleter = null;
    _pendingApproval = null;
  }

  /// Fills the saved login for the current page through the agent, which
  /// enforces approval, exact-domain matching, and payment-page refusal.
  Future<void> fillSavedLogin() async {
    if (_agentRunning || !_initialized) return;
    await runPlan(
      const BrowserPlan(
        goal: 'Fill saved login',
        steps: [BrowserStep.fillLogin()],
      ),
    );
  }

  /// Saves a login for the current page's registered domain.
  /// Throws [ArgumentError] for invalid input or card-like values.
  Future<void> saveLoginForCurrentPage({
    required String username,
    required String password,
  }) async {
    final host = Uri.tryParse(currentUrl)?.host ?? '';
    final registered = DomainVerifier.registeredDomain(host) ?? host;
    if (registered.isEmpty) {
      throw ArgumentError('Current page has no domain to save a login for');
    }
    await _vault.saveLogin(
      domain: registered,
      username: username,
      password: password,
    );
    notifyListeners();
  }

  Future<List<String>> savedLoginDomains() => _vault.listDomains();

  Future<bool> deleteSavedLogin(String domain) async {
    final deleted = await _vault.deleteLogin(domain);
    notifyListeners();
    return deleted;
  }

  void clearErrorMessage() {
    _errorMessage = null;
    notifyListeners();
  }

  void clearBlockedMessage() {
    _blockedMessage = null;
    notifyListeners();
  }

  void clearLastDownload() {
    _lastDownloadPath = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _approvalTimer?.cancel();
    _clearPendingApproval();
    _engine.dispose();
    super.dispose();
  }
}
