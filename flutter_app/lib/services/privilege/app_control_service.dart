// App control: launch, list, open settings, uninstall.
//
// Launch, list and open-settings go through the `openclaw_pro/app_control`
// platform channel (PackageManager intents in PrivilegeChannels.kt).
//
// Uninstall is different: it runs `pm uninstall` through a privileged
// shell (Shizuku or root) via PrivilegeService, and it ALWAYS needs
// explicit user approval plus the danger check, even though the command
// itself rates Safe. The app refuses to uninstall itself or a small
// denylist of system-critical packages.

import 'package:flutter/services.dart';

import 'danger_check.dart';
import 'privilege_service.dart';
import 'privilege_types.dart';

/// One installed app, as reported by PackageManager.
class InstalledApp {
  const InstalledApp({
    required this.packageName,
    required this.label,
    required this.versionName,
    required this.isSystemApp,
  });

  factory InstalledApp.fromMap(Map<String, dynamic> map) {
    return InstalledApp(
      packageName: map['packageName'] as String? ?? '',
      label: map['label'] as String? ?? '',
      versionName: map['versionName'] as String? ?? '',
      isSystemApp: map['isSystemApp'] as bool? ?? false,
    );
  }

  final String packageName;
  final String label;
  final String versionName;
  final bool isSystemApp;
}

class AppControlService {
  AppControlService({
    MethodChannel? channel,
    PrivilegeService? privilegeService,
  })  : _channel = channel ?? const MethodChannel(channelName),
        _privilegeService = privilegeService ?? PrivilegeService();

  static const String channelName = 'openclaw_pro/app_control';

  /// This app's own package. Never uninstallable through this service.
  static const String ownPackage = 'com.nxg.openclawproot';

  /// System-critical packages the agent must never uninstall.
  static const Set<String> uninstallDenylist = {
    'android',
    'com.android.systemui',
    'com.android.settings',
    'com.android.phone',
    'com.google.android.gms',
    'com.google.android.gsf',
    'com.google.android.gsf.login',
  };

  static final RegExp _packagePattern =
      RegExp(r'^[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z][a-zA-Z0-9_]*)*$');

  final MethodChannel _channel;
  final PrivilegeService _privilegeService;

  /// List installed apps. System apps are included only when
  /// [includeSystem] is true.
  Future<List<InstalledApp>> listInstalledApps({
    bool includeSystem = false,
  }) async {
    final result = await _channel.invokeMethod<List<dynamic>>(
      'listInstalledApps',
      {'includeSystem': includeSystem},
    );
    if (result == null) return [];
    return result
        .map((e) => InstalledApp.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  /// Launch an app by package name. Returns false when the package has
  /// no launch intent.
  Future<bool> launchApp(String packageName) async {
    _requireValidPackage(packageName);
    final result = await _channel.invokeMethod<bool>(
      'launchApp',
      {'packageName': packageName},
    );
    return result ?? false;
  }

  /// Open an app's system settings page (App info).
  Future<bool> openAppSettings(String packageName) async {
    _requireValidPackage(packageName);
    final result = await _channel.invokeMethod<bool>(
      'openAppSettings',
      {'packageName': packageName},
    );
    return result ?? false;
  }

  /// Uninstall an app for the current user via a privileged shell.
  ///
  /// ALWAYS needs explicit approval through [approvalHandler] (or the
  /// PrivilegeService's own handler): there is no silent path. The
  /// command also passes the danger check. Throws [PrivilegeException]
  /// for invalid or denylisted packages, [ApprovalDeniedException] when
  /// approval is missing or declined, and [BlockedCommandException] if
  /// the built command ever rates Blocked (defense in depth).
  Future<CommandResult> uninstallApp(
    String packageName, {
    PrivilegeApprovalHandler? approvalHandler,
  }) async {
    _requireValidPackage(packageName);
    if (packageName == ownPackage) {
      throw const PrivilegeException(
        'Refusing to uninstall this app itself.',
      );
    }
    if (uninstallDenylist.contains(packageName)) {
      throw PrivilegeException(
        'Refusing to uninstall system-critical package $packageName.',
      );
    }

    final command = buildUninstallCommand(packageName);
    final check = DangerCheck.check(command);
    if (check.isBlocked) {
      throw BlockedCommandException(
        check.reason,
        matchedRule: check.matchedRule ?? 'unknown',
      );
    }

    // Uninstall always needs explicit approval, whatever the rating.
    final handler = approvalHandler ?? _privilegeService.approvalHandler;
    if (handler == null) {
      throw const ApprovalDeniedException(
        'Uninstalling an app needs explicit approval, but no approval '
        'handler is set.',
      );
    }
    final allowed = await handler(
      PrivilegeApprovalRequest(
        command: command,
        rating: check.rating,
        reason: 'Uninstall $packageName for the current user. The app '
            'can be reinstalled from the Play Store, but its data is gone.',
        level: PrivilegeLevel.shizuku,
        description: 'Uninstall $packageName',
      ),
    );
    if (!allowed) {
      throw ApprovalDeniedException(
        'The user declined to uninstall $packageName.',
      );
    }

    return _privilegeService.runPrivilegedCommand(
      command,
      description: 'Uninstall $packageName',
    );
  }

  /// Build the uninstall command. `--user 0` removes the app for the
  /// current user only; a factory reset or `pm install-existing` brings
  /// a system app back.
  static String buildUninstallCommand(String packageName) {
    return 'pm uninstall --user 0 $packageName';
  }

  /// True when [packageName] looks like a real Android package name.
  static bool isValidPackageName(String packageName) {
    return _packagePattern.hasMatch(packageName);
  }

  static void _requireValidPackage(String packageName) {
    if (!isValidPackageName(packageName)) {
      throw PrivilegeException('Invalid package name: $packageName.');
    }
  }
}
