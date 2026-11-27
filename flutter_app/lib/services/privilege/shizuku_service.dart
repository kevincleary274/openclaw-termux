// Shizuku mode (no root): shell-level commands through the Shizuku binder.
//
// Dart side of the `openclaw_pro/shizuku` platform channel. The Kotlin
// side lives in ShizukuBridge.kt + ShizukuCommandService.kt and is
// UNVERIFIED: Kotlin cannot be compiled in this sandbox, so the channel
// contract below is what a device/CI build must confirm.
//
// How Shizuku works, in brief:
// - The user installs the Shizuku app (moe.shizuku.privileged.api) and
//   starts its server once, either over wireless ADB pairing (no PC
//   needed on Android 11+) or with a one-time `adb` command from a PC.
// - This app then asks Shizuku for permission once; Shizuku shows its
//   own authorization dialog.
// - Commands run inside a Shizuku user service as shell (uid 2000):
//   enough for `pm`, `appops`, `settings` and similar, not full root.
// - The Shizuku server does NOT survive a reboot by itself. It restarts
//   only if the Shizuku app's start-on-boot is enabled (which itself
//   needs wireless debugging to stay on), otherwise the user starts it
//   again from the Shizuku app after each reboot.
//
// The danger check runs here too, so a blocked command is refused even
// if a caller bypasses PrivilegeService.

import 'package:flutter/services.dart';

import 'danger_check.dart';
import 'privilege_types.dart';

class ShizukuService {
  ShizukuService({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'openclaw_pro/shizuku';

  final MethodChannel _channel;

  /// True when the Shizuku server is running and reachable.
  Future<bool> isAvailable() async {
    try {
      final result = await _channel.invokeMethod<bool>('isAvailable');
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Shizuku server version, or -1 when the server is not reachable.
  Future<int> getServerVersion() async {
    try {
      final result = await _channel.invokeMethod<int>('getServerVersion');
      return result ?? -1;
    } on PlatformException {
      return -1;
    } on MissingPluginException {
      return -1;
    }
  }

  /// True when the Shizuku app is installed on the device.
  Future<bool> isShizukuAppInstalled() async {
    try {
      final result =
          await _channel.invokeMethod<bool>('isShizukuAppInstalled');
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// True when this app is already authorized by Shizuku.
  Future<bool> isPermissionGranted() async {
    try {
      final result =
          await _channel.invokeMethod<bool>('isPermissionGranted');
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// True when commands can run right now: server up and permission held.
  Future<bool> isReady() async {
    if (!await isAvailable()) return false;
    return isPermissionGranted();
  }

  /// Ask Shizuku for permission. Shows Shizuku's own dialog.
  /// Returns true when the user granted it.
  Future<bool> requestPermission() async {
    try {
      final result = await _channel.invokeMethod<bool>('requestPermission');
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Open the Shizuku app (or its Play Store page when not installed).
  Future<bool> openShizukuApp() async {
    try {
      final result = await _channel.invokeMethod<bool>('openShizukuApp');
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Run [command] as shell (uid 2000) through the Shizuku binder.
  ///
  /// The danger check runs first: blocked commands throw
  /// [BlockedCommandException]. Caution commands need approval: either
  /// pass [approvalAlreadyGranted] (only PrivilegeService may do that,
  /// after it obtained approval itself) or the call throws
  /// [ApprovalDeniedException]. Direct callers must route through
  /// PrivilegeService instead.
  Future<CommandResult> executeCommand(
    String command, {
    bool approvalAlreadyGranted = false,
  }) async {
    final check = validateCommand(command);
    if (check.isBlocked) {
      throw BlockedCommandException(
        check.reason,
        matchedRule: check.matchedRule ?? 'unknown',
      );
    }
    if (check.needsApproval && !approvalAlreadyGranted) {
      throw const ApprovalDeniedException(
        'This command needs approval. Run it through PrivilegeService.',
      );
    }
    final result = await _channel.invokeMethod<Map<dynamic, dynamic>>(
      'executeCommand',
      {'command': command.trim()},
    );
    if (result == null) {
      throw const PrivilegeException(
        'Shizuku returned no result for the command.',
      );
    }
    final parsed = CommandResult.fromMap(Map<String, dynamic>.from(result));
    return CommandResult(
      stdout: parsed.stdout,
      stderr: parsed.stderr,
      exitCode: parsed.exitCode,
      levelLabel: PrivilegeLevel.shizuku.label,
    );
  }

  /// Pure validation shared with the tests: danger check only.
  static DangerCheckResult validateCommand(String command) {
    return DangerCheck.check(command);
  }

  /// The argv the Kotlin user service passes to Runtime.exec.
  /// Commands always run through `sh -c` so shell syntax works.
  static List<String> buildShellArgv(String command) {
    return ['sh', '-c', command.trim()];
  }

  /// User-facing setup guide: wireless ADB pairing (no PC needed).
  static const String setupGuideWireless = '''
Shizuku setup with wireless debugging (no PC needed):

1. Install the Shizuku app from the Play Store
   (moe.shizuku.privileged.api).
2. On this phone: Settings > Developer options > turn on
   Wireless debugging.
3. In the Shizuku app: tap Start > Start via Wireless debugging.
4. Tap Pairing: Android shows a pairing code and port.
5. Enter the code in the Shizuku prompt. Shizuku pairs and starts.
6. Back in this app, grant the Shizuku permission when asked.

Note: wireless debugging turns itself off after some reboots and
when the Wi-Fi network changes. If Shizuku stops working, repeat
steps 2-5. The Shizuku app has a start-on-boot option that restarts
the server automatically when wireless debugging is still on.''';

  /// User-facing setup guide: one-time ADB command from a PC.
  static const String setupGuidePc = '''
Shizuku setup with a PC (one-time command):

1. Install the Shizuku app from the Play Store.
2. On this phone: Settings > Developer options > turn on USB debugging.
3. Connect the phone to the PC with a USB cable and accept the
   debugging prompt on the phone.
4. On the PC, run: adb shell sh /sdcard/Android/data/moe.shizuku.privileged.api/start.sh
   (The Shizuku app shows the exact command for its version.)
5. Back in this app, grant the Shizuku permission when asked.

Note: this only starts the server until the next reboot. After a
reboot, repeat step 4, or use the wireless debugging method with
the Shizuku app's start-on-boot option.''';

  /// Short note shown on the privilege screen.
  static const String startOnBootNote =
      'Shizuku does not survive a reboot on its own. Enable start-on-boot '
      'in the Shizuku app (needs wireless debugging left on), or start it '
      'again from the Shizuku app after rebooting.';
}
