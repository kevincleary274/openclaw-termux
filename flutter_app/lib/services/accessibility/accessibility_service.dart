// UI automation facade: tap, swipe, type, back, home, open app.
//
// Dart side of the `openclaw_pro/accessibility` platform channel. The
// Kotlin side is AccessibilityAutomationService.kt (an
// AccessibilityService using dispatchGesture), which is UNVERIFIED:
// Kotlin cannot be compiled in this sandbox.
//
// Safety: this is the most powerful UI path in the app. An
// accessibility service can see the screen and tap anything, including
// banking apps and system dialogs. So every action needs THREE things:
//   1. The user opted in inside this app (stored toggle, default off).
//   2. The system accessibility service is actually enabled.
//   3. The approval gate allows this specific action (fails closed when
//      no gate is set).
// The user can revoke at any time from Android Settings > Accessibility
// or by flipping the toggle off in this app.

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Thrown when a UI automation action is not allowed to run.
class AccessibilityNotAllowedException implements Exception {
  const AccessibilityNotAllowedException(this.message);

  final String message;

  @override
  String toString() => 'AccessibilityNotAllowedException: $message';
}

/// Ask the user whether one UI action may run.
/// [description] is plain language, for example 'Tap at (540, 1200)'.
typedef AccessibilityApprovalGate = Future<bool> Function(
  String description,
);

class AccessibilityService {
  AccessibilityService({
    MethodChannel? channel,
    this.approvalGate,
    SharedPreferences? prefs,
  })  : _channel = channel ?? const MethodChannel(channelName),
        _prefs = prefs;

  static const String channelName = 'openclaw_pro/accessibility';

  /// SharedPreferences key for the in-app opt-in toggle. Default off.
  static const String optInPrefsKey = 'accessibility_optin';

  final MethodChannel _channel;

  /// Gate asked before every action. Null means deny everything.
  AccessibilityApprovalGate? approvalGate;

  final SharedPreferences? _prefs;

  Future<SharedPreferences> _preferences() async {
    return _prefs ?? await SharedPreferences.getInstance();
  }

  /// True when the user opted in inside this app.
  Future<bool> isOptedIn() async {
    final prefs = await _preferences();
    return prefs.getBool(optInPrefsKey) ?? false;
  }

  /// Set the in-app opt-in toggle. Turning it off disables all actions
  /// immediately; it does not change the system setting.
  Future<void> setOptedIn(bool value) async {
    final prefs = await _preferences();
    await prefs.setBool(optInPrefsKey, value);
  }

  /// True when the system accessibility service is enabled.
  Future<bool> isEnabled() async {
    try {
      final result = await _channel.invokeMethod<bool>('isEnabled');
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// True when actions can run: opted in AND system service enabled.
  Future<bool> isReady() async {
    if (!await isOptedIn()) return false;
    return isEnabled();
  }

  /// Open Android Accessibility settings so the user can enable or
  /// disable the service.
  Future<bool> openAccessibilitySettings() async {
    try {
      final result =
          await _channel.invokeMethod<bool>('openAccessibilitySettings');
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Tap at screen coordinates [x], [y] (physical pixels).
  Future<bool> tap(double x, double y) async {
    await _requireAllowed('Tap at (${x.round()}, ${y.round()})');
    return _invokeBool('tap', {'x': x, 'y': y});
  }

  /// Swipe from ([x1], [y1]) to ([x2], [y2]).
  Future<bool> swipe(
    double x1,
    double y1,
    double x2,
    double y2, {
    int durationMs = 300,
  }) async {
    await _requireAllowed(
      'Swipe from (${x1.round()}, ${y1.round()}) to '
      '(${x2.round()}, ${y2.round()})',
    );
    return _invokeBool('swipe', {
      'x1': x1,
      'y1': y1,
      'x2': x2,
      'y2': y2,
      'durationMs': durationMs,
    });
  }

  /// Type [text] into the currently focused input field.
  Future<bool> typeText(String text) async {
    await _requireAllowed('Type text into the focused field');
    return _invokeBool('typeText', {'text': text});
  }

  /// Press the system Back button.
  Future<bool> pressBack() async {
    await _requireAllowed('Press Back');
    return _invokeBool('pressBack', {});
  }

  /// Press the system Home button.
  Future<bool> pressHome() async {
    await _requireAllowed('Press Home');
    return _invokeBool('pressHome', {});
  }

  /// Open an app by package name.
  Future<bool> openApp(String packageName) async {
    await _requireAllowed('Open app $packageName');
    return _invokeBool('openApp', {'packageName': packageName});
  }

  /// The gate every action passes through. Throws when anything is off.
  Future<void> _requireAllowed(String description) async {
    if (!await isOptedIn()) {
      throw const AccessibilityNotAllowedException(
        'UI automation is not opted in. Enable it in Settings first.',
      );
    }
    if (!await isEnabled()) {
      throw const AccessibilityNotAllowedException(
        'The accessibility service is not enabled in Android Settings.',
      );
    }
    final gate = approvalGate;
    if (gate == null) {
      throw const AccessibilityNotAllowedException(
        'No approval handler is set, so UI actions are denied.',
      );
    }
    final allowed = await gate(description);
    if (!allowed) {
      throw const AccessibilityNotAllowedException(
        'The user declined this UI action.',
      );
    }
  }

  Future<bool> _invokeBool(String method, Map<String, dynamic> args) async {
    try {
      final result = await _channel.invokeMethod<bool>(method, args);
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
