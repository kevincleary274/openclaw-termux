// ADB mode: status checks and user-facing pairing guidance.
//
// This app NEVER executes code over ADB itself. ADB matters here for two
// reasons only:
//   1. Wireless debugging is how Shizuku starts without a PC.
//   2. A one-time PC `adb` command is the other way to start Shizuku.
//
// So this service only reads debugging status (through the
// `openclaw_pro/adb` channel, implemented in PrivilegeChannels.kt) and
// hands the user the steps to pair. The pairing itself happens in
// Android Settings and the Shizuku app, not in this code.

import 'package:flutter/services.dart';

/// ADB debugging status read from Settings.Global.
class AdbStatus {
  const AdbStatus({
    required this.usbDebuggingEnabled,
    required this.wirelessDebuggingEnabled,
  });

  factory AdbStatus.fromMap(Map<String, dynamic> map) {
    return AdbStatus(
      usbDebuggingEnabled: map['usbDebuggingEnabled'] as bool? ?? false,
      wirelessDebuggingEnabled:
          map['wirelessDebuggingEnabled'] as bool? ?? false,
    );
  }

  /// Settings.Global ADB_ENABLED.
  final bool usbDebuggingEnabled;

  /// Settings.Global ADB_WIFI_ENABLED (Android 11+).
  final bool wirelessDebuggingEnabled;

  bool get anyDebuggingEnabled =>
      usbDebuggingEnabled || wirelessDebuggingEnabled;
}

class AdbService {
  AdbService({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'openclaw_pro/adb';

  final MethodChannel _channel;

  /// Current ADB status. Returns all-false when the channel is missing
  /// (for example on a build without the native side wired yet).
  Future<AdbStatus> getStatus() async {
    try {
      final result =
          await _channel.invokeMethod<Map<dynamic, dynamic>>('getStatus');
      if (result == null) {
        return const AdbStatus(
          usbDebuggingEnabled: false,
          wirelessDebuggingEnabled: false,
        );
      }
      return AdbStatus.fromMap(Map<String, dynamic>.from(result));
    } on PlatformException {
      return const AdbStatus(
        usbDebuggingEnabled: false,
        wirelessDebuggingEnabled: false,
      );
    } on MissingPluginException {
      return const AdbStatus(
        usbDebuggingEnabled: false,
        wirelessDebuggingEnabled: false,
      );
    }
  }

  /// True when wireless debugging is currently on.
  Future<bool> isWirelessDebuggingEnabled() async {
    final status = await getStatus();
    return status.wirelessDebuggingEnabled;
  }

  /// Open Android Developer options so the user can toggle debugging.
  Future<bool> openDeveloperSettings() async {
    try {
      final result =
          await _channel.invokeMethod<bool>('openDeveloperSettings');
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// User-facing guide: pair wireless debugging (Android 11+).
  static const String pairingGuideWireless = '''
Pair wireless debugging (Android 11+):

1. Settings > About phone > tap Build number 7 times to enable
   Developer options (if not already on).
2. Settings > System > Developer options > turn on Wireless debugging.
3. Tap Wireless debugging > Pair device with pairing code. Android
   shows a 6-digit code, an IP address and a pairing port.
4. In the Shizuku app: Start > Start via Wireless debugging > Pairing,
   then enter the code shown on this screen.
5. Shizuku pairs and its server starts. This app can then use it.

Notes:
- The pairing port and the connection port are different numbers;
  the Shizuku app handles that for you.
- Wireless debugging turns itself off after some reboots and when
  the Wi-Fi network changes. Re-pair when that happens.
- Leave USB debugging off unless you need the PC method; fewer open
  debug paths is safer.''';

  /// User-facing guide: USB debugging for the one-time PC method.
  static const String pairingGuideUsb = '''
USB debugging for the one-time PC method:

1. Settings > About phone > tap Build number 7 times to enable
   Developer options (if not already on).
2. Settings > System > Developer options > turn on USB debugging.
3. Connect the phone to the PC with a USB cable.
4. Accept the "Allow USB debugging?" prompt on the phone. Tick
   "Always allow from this computer" only for your own PC.
5. On the PC, check the connection: adb devices
6. Use the Shizuku app's one-time start command (shown in the
   Shizuku app), then disconnect the cable.

Note: turn USB debugging back off afterwards unless you use it
regularly. An unlocked phone with USB debugging on trusts any PC
it has been paired with.''';
}
