// State for the privilege settings screen.
//
// Holds one status per privilege path, the opt-in toggles (persisted,
// default off), and the approval handler the screen wires to a dialog.
// The provider never approves anything on its own: until the screen
// sets [approvalHandler], every caution-rated action is denied.
//
// Wiring (for the integrator): register with
//   ChangeNotifierProvider(create: (_) => PrivilegeProvider()),
// in lib/app.dart next to the other providers.

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/accessibility/accessibility_service.dart';
import '../services/notifications/notification_listener_service.dart';
import '../services/privilege/adb_service.dart';
import '../services/privilege/app_control_service.dart';
import '../services/privilege/danger_check.dart';
import '../services/privilege/clipboard_service.dart';
import '../services/privilege/privilege_service.dart';
import '../services/privilege/privilege_types.dart';
import '../services/privilege/root_service.dart';
import '../services/privilege/share_service.dart';
import '../services/privilege/shizuku_service.dart';
import '../services/storage/safe_storage_service.dart';

/// The nine privilege paths shown on the settings screen.
enum PrivilegePath {
  shizuku,
  adb,
  root,
  accessibility,
  notifications,
  allFiles,
  appControl,
  share,
  clipboard,
}

extension PrivilegePathInfo on PrivilegePath {
  String get title {
    switch (this) {
      case PrivilegePath.shizuku:
        return 'Shizuku';
      case PrivilegePath.adb:
        return 'ADB debugging';
      case PrivilegePath.root:
        return 'Root access';
      case PrivilegePath.accessibility:
        return 'UI automation (accessibility)';
      case PrivilegePath.notifications:
        return 'Notification listener';
      case PrivilegePath.allFiles:
        return 'All-files access';
      case PrivilegePath.appControl:
        return 'App control';
      case PrivilegePath.share:
        return 'Share to agent';
      case PrivilegePath.clipboard:
        return 'Clipboard';
    }
  }

  /// Plain-language explanation of what enabling this path exposes.
  String get explanation {
    switch (this) {
      case PrivilegePath.shizuku:
        return 'Shell-level commands (uid 2000) through the Shizuku app: '
            'package and settings management without root. Needs the '
            'Shizuku app running; it does not survive a reboot on its own.';
      case PrivilegePath.adb:
        return 'Shows whether ADB debugging is on. The app itself never '
            'runs code over ADB; this only unlocks the Shizuku setup path.';
      case PrivilegePath.root:
        return 'Full root access (uid 0) when a su binary is present. The '
            'agent can read or change anything. The danger blocklist still '
            'applies, and every risky command still needs your approval.';
      case PrivilegePath.accessibility:
        return 'Lets the agent tap, swipe and type on your behalf in any '
            'app, including banking apps and system dialogs. Every single '
            'action asks you first. Revoke any time in Android Settings.';
      case PrivilegePath.notifications:
        return 'Lets the agent read your notifications (message text '
            'included) and react with rules you define. Everything stays '
            'on this device.';
      case PrivilegePath.allFiles:
        return 'Lets the agent read and write files outside its own folder, '
            'only inside folders you approve. Deletes never follow '
            'symlinks and never leave an approved folder.';
      case PrivilegePath.appControl:
        return 'Lets the agent launch apps, open their settings pages, and '
            'list installed apps. Uninstalling always asks you first and '
            'never touches this app or system-critical packages.';
      case PrivilegePath.share:
        return 'Other apps can share text and links into the agent with '
            'the Android share sheet. Shared items wait in a queue; '
            'nothing is acted on automatically.';
      case PrivilegePath.clipboard:
        return 'Lets the agent read and write the clipboard while the app '
            'is in the foreground, with an on-device history. Android '
            'blocks clipboard reads while the app is in the background.';
    }
  }

  /// SharedPreferences key for this path's opt-in toggle.
  String get optInKey => 'privilege_optin_${name.toLowerCase()}';
}

/// Status of one privilege path.
class PrivilegePathState {
  const PrivilegePathState({
    required this.available,
    required this.enabled,
    required this.status,
    this.detail,
  });

  const PrivilegePathState.unknown()
      : available = false,
        enabled = false,
        status = 'Checking...',
        detail = null;

  /// True when the underlying capability is present (server running,
  /// permission held, service enabled, ...).
  final bool available;

  /// True when the user opted in to this path inside the app.
  final bool enabled;

  /// Short status line, for example 'Ready' or 'Not installed'.
  final String status;

  /// Optional second line with more detail.
  final String? detail;
}

class PrivilegeProvider extends ChangeNotifier {
  PrivilegeProvider({
    PrivilegeService? privilegeService,
    ShizukuService? shizukuService,
    AdbService? adbService,
    RootService? rootService,
    AccessibilityService? accessibilityService,
    NotificationListenerService? notificationService,
    SafeStorageService? storageService,
    AppControlService? appControlService,
    ShareService? shareService,
    ClipboardService? clipboardService,
    SharedPreferences? prefs,
  })  : _privilegeService = privilegeService ?? PrivilegeService(),
        _shizukuService = shizukuService ?? ShizukuService(),
        _adbService = adbService ?? AdbService(),
        _rootService = rootService ?? RootService(),
        _accessibilityService =
            accessibilityService ?? AccessibilityService(),
        _notificationService =
            notificationService ?? NotificationListenerService(),
        _storageService = storageService ?? SafeStorageService(),
        _appControlService = appControlService ?? AppControlService(),
        _shareService = shareService ?? ShareService(),
        _clipboardService = clipboardService ?? ClipboardService(),
        _prefs = prefs;

  final PrivilegeService _privilegeService;
  final ShizukuService _shizukuService;
  final AdbService _adbService;
  final RootService _rootService;
  final AccessibilityService _accessibilityService;
  final NotificationListenerService _notificationService;
  final SafeStorageService _storageService;
  final AppControlService _appControlService;
  final ShareService _shareService;
  final ClipboardService _clipboardService;
  final SharedPreferences? _prefs;

  final Map<PrivilegePath, PrivilegePathState> _states = {
    for (final path in PrivilegePath.values)
      path: const PrivilegePathState.unknown(),
  };

  PrivilegeLevel _level = PrivilegeLevel.none;
  bool _refreshing = false;
  String? _lastError;

  /// Current privilege level (none / adb / shizuku / root).
  PrivilegeLevel get level => _level;

  bool get isRefreshing => _refreshing;
  String? get lastError => _lastError;

  PrivilegePathState stateFor(PrivilegePath path) =>
      _states[path] ?? const PrivilegePathState.unknown();

  /// The approval handler the screen sets (a dialog). Until it is set,
  /// caution-rated actions are denied. Setting it wires it through to
  /// the privilege service and the accessibility gate.
  set approvalHandler(PrivilegeApprovalHandler? handler) {
    _privilegeService.approvalHandler = handler;
    _accessibilityService.approvalGate = handler == null
        ? null
        : (description) async {
            return handler(
              PrivilegeApprovalRequest(
                command: description,
                rating: DangerRating.caution,
                reason: 'UI automation action.',
                level: _level,
                description: description,
              ),
            );
          };
  }

  Future<SharedPreferences> _preferences() async {
    return _prefs ?? await SharedPreferences.getInstance();
  }

  /// True when the user opted in to [path]. Default false for all paths.
  Future<bool> isOptedIn(PrivilegePath path) async {
    final prefs = await _preferences();
    return prefs.getBool(path.optInKey) ?? false;
  }

  /// Set the opt-in toggle for [path] and refresh the display state.
  Future<void> setOptedIn(PrivilegePath path, bool value) async {
    final prefs = await _preferences();
    await prefs.setBool(path.optInKey, value);
    if (path == PrivilegePath.accessibility) {
      await _accessibilityService.setOptedIn(value);
    }
    await refresh();
  }

  /// Re-check every path. Each path is guarded separately so one broken
  /// channel cannot hide the other eight.
  Future<void> refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    _lastError = null;
    notifyListeners();

    try {
      _level = await _privilegeService.detectLevel().catchError(
            (_) => PrivilegeLevel.none,
          );
    } catch (_) {
      _level = PrivilegeLevel.none;
    }

    await _refreshShizuku();
    await _refreshAdb();
    await _refreshRoot();
    await _refreshAccessibility();
    await _refreshNotifications();
    await _refreshAllFiles();
    await _refreshAppControl();
    await _refreshShare();
    await _refreshClipboard();

    _refreshing = false;
    notifyListeners();
  }

  void _setState(PrivilegePath path, PrivilegePathState state) {
    _states[path] = state;
  }

  Future<bool> _optIn(PrivilegePath path) async {
    try {
      return await isOptedIn(path);
    } catch (_) {
      return false;
    }
  }

  Future<void> _refreshShizuku() async {
    try {
      final installed = await _shizukuService.isShizukuAppInstalled();
      if (!installed) {
        _setState(
          PrivilegePath.shizuku,
          PrivilegePathState(
            available: false,
            enabled: await _optIn(PrivilegePath.shizuku),
            status: 'Shizuku app not installed',
            detail: 'Install Shizuku from the Play Store to use this path.',
          ),
        );
        return;
      }
      final available = await _shizukuService.isAvailable();
      if (!available) {
        _setState(
          PrivilegePath.shizuku,
          PrivilegePathState(
            available: false,
            enabled: await _optIn(PrivilegePath.shizuku),
            status: 'Server not running',
            detail: 'Start the server from the Shizuku app.',
          ),
        );
        return;
      }
      final granted = await _shizukuService.isPermissionGranted();
      _setState(
        PrivilegePath.shizuku,
        PrivilegePathState(
          available: granted,
          enabled: await _optIn(PrivilegePath.shizuku),
          status: granted ? 'Ready' : 'Permission not granted',
          detail: granted
              ? 'Shell-level commands are available.'
              : 'Grant the permission when Shizuku asks.',
        ),
      );
    } catch (e) {
      _setState(
        PrivilegePath.shizuku,
        PrivilegePathState(
          available: false,
          enabled: false,
          status: 'Check failed',
          detail: e.toString(),
        ),
      );
    }
  }

  Future<void> _refreshAdb() async {
    try {
      final status = await _adbService.getStatus();
      _setState(
        PrivilegePath.adb,
        PrivilegePathState(
          available: status.anyDebuggingEnabled,
          enabled: await _optIn(PrivilegePath.adb),
          status: status.wirelessDebuggingEnabled
              ? 'Wireless debugging on'
              : status.usbDebuggingEnabled
                  ? 'USB debugging on'
                  : 'Debugging off',
          detail: status.anyDebuggingEnabled
              ? 'Shizuku can start over wireless debugging.'
              : 'Turn on wireless debugging to set up Shizuku.',
        ),
      );
    } catch (e) {
      _setState(
        PrivilegePath.adb,
        PrivilegePathState(
          available: false,
          enabled: false,
          status: 'Check failed',
          detail: e.toString(),
        ),
      );
    }
  }

  Future<void> _refreshRoot() async {
    try {
      final detection = await _rootService.detect();
      _setState(
        PrivilegePath.root,
        PrivilegePathState(
          available: detection.isRooted,
          enabled: await _optIn(PrivilegePath.root),
          status: detection.isRooted ? 'Root detected' : 'Not rooted',
          detail: detection.isRooted
              ? detection.signals.join('; ')
              : 'No su binary found. See the rooting guide to root this '
                  'phone (optional, at your own risk).',
        ),
      );
    } catch (e) {
      _setState(
        PrivilegePath.root,
        PrivilegePathState(
          available: false,
          enabled: false,
          status: 'Check failed',
          detail: e.toString(),
        ),
      );
    }
  }

  Future<void> _refreshAccessibility() async {
    try {
      final enabled = await _accessibilityService.isEnabled();
      final optedIn = await _accessibilityService.isOptedIn();
      _setState(
        PrivilegePath.accessibility,
        PrivilegePathState(
          available: enabled,
          enabled: optedIn,
          status: enabled ? 'Service enabled' : 'Service not enabled',
          detail: enabled
              ? 'The agent can tap and type when you approve each action.'
              : 'Enable it in Android Settings > Accessibility.',
        ),
      );
    } catch (e) {
      _setState(
        PrivilegePath.accessibility,
        PrivilegePathState(
          available: false,
          enabled: false,
          status: 'Check failed',
          detail: e.toString(),
        ),
      );
    }
  }

  Future<void> _refreshNotifications() async {
    try {
      final enabled = await _notificationService.isEnabled();
      _setState(
        PrivilegePath.notifications,
        PrivilegePathState(
          available: enabled,
          enabled: await _optIn(PrivilegePath.notifications),
          status: enabled ? 'Listener enabled' : 'Listener not enabled',
          detail: enabled
              ? '${_notificationService.rules.length} rule(s) configured.'
              : 'Enable notification access in Android Settings.',
        ),
      );
    } catch (e) {
      _setState(
        PrivilegePath.notifications,
        PrivilegePathState(
          available: false,
          enabled: false,
          status: 'Check failed',
          detail: e.toString(),
        ),
      );
    }
  }

  Future<void> _refreshAllFiles() async {
    try {
      final granted = await _storageService.hasAllFilesAccess();
      final roots = await _storageService.approvedRoots();
      _setState(
        PrivilegePath.allFiles,
        PrivilegePathState(
          available: granted,
          enabled: await _optIn(PrivilegePath.allFiles),
          status: granted ? 'All-files access granted' : 'Not granted',
          detail: roots.isEmpty
              ? 'No folders approved yet.'
              : '${roots.length} folder(s) approved.',
        ),
      );
    } catch (e) {
      _setState(
        PrivilegePath.allFiles,
        PrivilegePathState(
          available: false,
          enabled: false,
          status: 'Check failed',
          detail: e.toString(),
        ),
      );
    }
  }

  Future<void> _refreshAppControl() async {
    try {
      final apps = await _appControlService.listInstalledApps();
      _setState(
        PrivilegePath.appControl,
        PrivilegePathState(
          available: true,
          enabled: await _optIn(PrivilegePath.appControl),
          status: 'Ready',
          detail: '${apps.length} app(s) visible to the agent.',
        ),
      );
    } catch (e) {
      _setState(
        PrivilegePath.appControl,
        PrivilegePathState(
          available: false,
          enabled: false,
          status: 'Check failed',
          detail: e.toString(),
        ),
      );
    }
  }

  Future<void> _refreshShare() async {
    _setState(
      PrivilegePath.share,
      PrivilegePathState(
        available: true,
        enabled: await _optIn(PrivilegePath.share),
        status: 'Ready',
        detail: '${_shareService.queue.length} item(s) queued.',
      ),
    );
  }

  Future<void> _refreshClipboard() async {
    try {
      await _clipboardService.loadHistory();
      _setState(
        PrivilegePath.clipboard,
        PrivilegePathState(
          available: true,
          enabled: await _optIn(PrivilegePath.clipboard),
          status: 'Ready',
          detail:
              '${_clipboardService.history.length} history entr(ies) kept on-device.',
        ),
      );
    } catch (e) {
      _setState(
        PrivilegePath.clipboard,
        PrivilegePathState(
          available: false,
          enabled: false,
          status: 'Check failed',
          detail: e.toString(),
        ),
      );
    }
  }

  // Actions the screen calls.

  Future<bool> requestShizukuPermission() async {
    final granted = await _shizukuService.requestPermission();
    await refresh();
    return granted;
  }

  Future<bool> openShizukuApp() => _shizukuService.openShizukuApp();

  Future<bool> openDeveloperSettings() =>
      _adbService.openDeveloperSettings();

  Future<bool> openAccessibilitySettings() =>
      _accessibilityService.openAccessibilitySettings();

  Future<bool> openNotificationSettings() =>
      _notificationService.openListenerSettings();

  Future<bool> requestAllFilesAccess() async {
    final granted = await _storageService.requestAllFilesAccess();
    await refresh();
    return granted;
  }

  Future<List<String>> approvedStorageRoots() =>
      _storageService.approvedRoots();

  Future<String> addStorageRoot(String path) async {
    final root = await _storageService.addApprovedRoot(path);
    await refresh();
    return root;
  }

  Future<void> removeStorageRoot(String path) async {
    await _storageService.removeApprovedRoot(path);
    await refresh();
  }

  /// Run a privileged command through the facade. The screen must have
  /// set [approvalHandler] first, or caution commands are denied.
  Future<CommandResult> runPrivilegedCommand(
    String command, {
    String? description,
  }) {
    return _privilegeService.runPrivilegedCommand(
      command,
      description: description,
    );
  }
}
