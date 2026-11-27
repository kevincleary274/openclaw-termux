// Notification listener facade + small rules engine.
//
// Dart side of the `openclaw_pro/notifications` method channel and the
// `openclaw_pro/notification_events` event channel. The Kotlin side is
// NotificationCaptureService.kt (a NotificationListenerService), which
// is UNVERIFIED: Kotlin cannot be compiled in this sandbox.
//
// Privacy: notification content can include message text, codes and
// sender names. Captured notifications stay on-device in a capped
// in-memory list. A rule can only log them, show a local note, or fire
// a workflow hook the user configured; nothing is uploaded by this
// service. The listener is opt-in and the user can revoke it at any
// time from Android Settings > Notifications > Device and app
// notifications (Notification access).
//
// Rules engine (pure Dart, unit tested): a rule matches when ALL of its
// non-empty filters match (AND). An empty filter matches everything.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One captured notification.
class CapturedNotification {
  const CapturedNotification({
    required this.packageName,
    required this.title,
    required this.text,
    required this.postedAt,
    this.key,
  });

  factory CapturedNotification.fromMap(Map<String, dynamic> map) {
    return CapturedNotification(
      packageName: map['packageName'] as String? ?? '',
      title: map['title'] as String? ?? '',
      text: map['text'] as String? ?? '',
      postedAt: DateTime.fromMillisecondsSinceEpoch(
        map['postedAt'] as int? ?? 0,
      ),
      key: map['key'] as String?,
    );
  }

  final String packageName;
  final String title;
  final String text;
  final DateTime postedAt;

  /// Android notification key, when the native side provides one.
  final String? key;

  Map<String, dynamic> toMap() {
    return {
      'packageName': packageName,
      'title': title,
      'text': text,
      'postedAt': postedAt.millisecondsSinceEpoch,
      if (key != null) 'key': key,
    };
  }
}

/// What a matching rule does.
enum NotificationRuleAction {
  /// Record the match in the in-memory action log.
  log,

  /// Show a local note to the user (via [NotificationListenerService.onNote]).
  showNote,

  /// Fire a workflow hook (via [NotificationListenerService.onWorkflowTrigger]).
  triggerWorkflow,
}

/// One matching rule.
class NotificationRule {
  const NotificationRule({
    required this.id,
    required this.name,
    this.packageFilter,
    this.titleContains,
    this.textContains,
    this.action = NotificationRuleAction.log,
    this.workflowHook,
  });

  factory NotificationRule.fromMap(Map<String, dynamic> map) {
    return NotificationRule(
      id: map['id'] as String? ?? '',
      name: map['name'] as String? ?? '',
      packageFilter: map['packageFilter'] as String?,
      titleContains: map['titleContains'] as String?,
      textContains: map['textContains'] as String?,
      action: NotificationRuleAction.values.firstWhere(
        (a) => a.name == (map['action'] as String? ?? 'log'),
        orElse: () => NotificationRuleAction.log,
      ),
      workflowHook: map['workflowHook'] as String?,
    );
  }

  final String id;
  final String name;

  /// Exact package match, for example com.whatsapp. Null matches all.
  final String? packageFilter;

  /// Case-insensitive substring match on the title. Null matches all.
  final String? titleContains;

  /// Case-insensitive substring match on the text. Null matches all.
  final String? textContains;

  final NotificationRuleAction action;

  /// Hook name fired when [action] is triggerWorkflow.
  final String? workflowHook;

  /// True when every non-empty filter matches [notification].
  bool matches(CapturedNotification notification) {
    if (packageFilter != null &&
        packageFilter!.isNotEmpty &&
        notification.packageName != packageFilter) {
      return false;
    }
    if (titleContains != null &&
        titleContains!.isNotEmpty &&
        !notification.title
            .toLowerCase()
            .contains(titleContains!.toLowerCase())) {
      return false;
    }
    if (textContains != null &&
        textContains!.isNotEmpty &&
        !notification.text
            .toLowerCase()
            .contains(textContains!.toLowerCase())) {
      return false;
    }
    return true;
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      if (packageFilter != null) 'packageFilter': packageFilter,
      if (titleContains != null) 'titleContains': titleContains,
      if (textContains != null) 'textContains': textContains,
      'action': action.name,
      if (workflowHook != null) 'workflowHook': workflowHook,
    };
  }
}

/// Pure rules engine: which rules match one notification.
class NotificationRuleEngine {
  NotificationRuleEngine._();

  static List<NotificationRule> match(
    CapturedNotification notification,
    List<NotificationRule> rules,
  ) {
    return rules.where((rule) => rule.matches(notification)).toList();
  }
}

/// One fired rule, kept in the action log.
class NotificationRuleMatch {
  const NotificationRuleMatch({
    required this.rule,
    required this.notification,
    required this.firedAt,
  });

  final NotificationRule rule;
  final CapturedNotification notification;
  final DateTime firedAt;
}

/// Fired when a rule with action triggerWorkflow matches.
/// [hook] is the rule's workflowHook name.
typedef WorkflowHookCallback = Future<void> Function(
  String hook,
  CapturedNotification notification,
);

class NotificationListenerService {
  NotificationListenerService({
    MethodChannel? channel,
    EventChannel? eventChannel,
    SharedPreferences? prefs,
  })  : _channel = channel ?? const MethodChannel(channelName),
        _eventChannel =
            eventChannel ?? const EventChannel(eventChannelName),
        _prefs = prefs;

  static const String channelName = 'openclaw_pro/notifications';
  static const String eventChannelName = 'openclaw_pro/notification_events';
  static const String _rulesPrefsKey = 'notification_rules_v1';

  /// Cap for the in-memory action log.
  static const int maxLogEntries = 200;

  final MethodChannel _channel;
  final EventChannel _eventChannel;
  final SharedPreferences? _prefs;

  final List<NotificationRule> _rules = [];
  final List<NotificationRuleMatch> _actionLog = [];
  final List<CapturedNotification> _recent = [];

  final StreamController<CapturedNotification> _controller =
      StreamController<CapturedNotification>.broadcast();

  StreamSubscription<dynamic>? _subscription;
  bool _initialized = false;
  bool _rulesLoaded = false;

  /// Fires for every captured notification.
  Stream<CapturedNotification> get onNotification => _controller.stream;

  /// Rules currently loaded (empty until [loadRules] has run).
  List<NotificationRule> get rules => List.unmodifiable(_rules);

  /// Fired rule matches, newest first.
  List<NotificationRuleMatch> get actionLog => List.unmodifiable(_actionLog);

  /// Recently captured notifications, newest first.
  List<CapturedNotification> get recent => List.unmodifiable(_recent);

  /// Called when a rule with action showNote matches.
  void Function(NotificationRule rule, CapturedNotification notification)?
      onNote;

  /// Called when a rule with action triggerWorkflow matches.
  WorkflowHookCallback? onWorkflowTrigger;

  Future<SharedPreferences> _preferences() async {
    return _prefs ?? await SharedPreferences.getInstance();
  }

  /// True when the notification listener is enabled in Android Settings.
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

  /// Open Android Notification access settings.
  Future<bool> openListenerSettings() async {
    try {
      final result =
          await _channel.invokeMethod<bool>('openListenerSettings');
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Fetch notifications captured by the native side.
  Future<List<CapturedNotification>> getRecentNotifications({
    int limit = 50,
  }) async {
    List<dynamic>? result;
    try {
      result = await _channel.invokeMethod<List<dynamic>>(
        'getRecent',
        {'limit': limit},
      );
    } on PlatformException {
      return [];
    } on MissingPluginException {
      return [];
    }
    if (result == null) return [];
    return result
        .map(
          (e) => CapturedNotification.fromMap(
            Map<String, dynamic>.from(e as Map),
          ),
        )
        .toList();
  }

  /// Clear the native captured list and the local recent list.
  Future<void> clearCaptured() async {
    _recent.clear();
    try {
      await _channel.invokeMethod<void>('clearCaptured');
    } on PlatformException {
      // Nothing to do: the native side is already unreachable.
    } on MissingPluginException {
      // Nothing to do: the native side is not wired yet.
    }
  }

  /// Load rules from storage and start listening for live notifications.
  /// Safe to call repeatedly.
  Future<void> initialize() async {
    await loadRules();
    if (_initialized) return;
    _initialized = true;
    _subscription = _eventChannel.receiveBroadcastStream().listen(
      (event) {
        try {
          final notification = CapturedNotification.fromMap(
            Map<String, dynamic>.from(event as Map),
          );
          _recent.insert(0, notification);
          while (_recent.length > maxLogEntries) {
            _recent.removeLast();
          }
          _controller.add(notification);
          evaluate(notification);
        } catch (_) {
          // A malformed notification event is ignored, not fatal.
        }
      },
      onError: (_) {},
    );
  }

  /// Run the rules engine over one notification and dispatch actions.
  /// Returns the rules that matched.
  List<NotificationRule> evaluate(CapturedNotification notification) {
    final matched = NotificationRuleEngine.match(notification, _rules);
    for (final rule in matched) {
      _actionLog.insert(
        0,
        NotificationRuleMatch(
          rule: rule,
          notification: notification,
          firedAt: DateTime.now(),
        ),
      );
      while (_actionLog.length > maxLogEntries) {
        _actionLog.removeLast();
      }
      switch (rule.action) {
        case NotificationRuleAction.log:
          break;
        case NotificationRuleAction.showNote:
          onNote?.call(rule, notification);
          break;
        case NotificationRuleAction.triggerWorkflow:
          final hook = rule.workflowHook;
          final callback = onWorkflowTrigger;
          if (hook != null && hook.isNotEmpty && callback != null) {
            unawaited(callback(hook, notification));
          }
          break;
      }
    }
    return matched;
  }

  /// Load rules from storage. Safe to call repeatedly.
  Future<void> loadRules() async {
    if (_rulesLoaded) return;
    _rulesLoaded = true;
    final prefs = await _preferences();
    final raw = prefs.getString(_rulesPrefsKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      _rules
        ..clear()
        ..addAll(
          decoded.map(
            (e) => NotificationRule.fromMap(
              Map<String, dynamic>.from(e as Map),
            ),
          ),
        );
    } catch (_) {
      _rules.clear();
    }
  }

  Future<void> _persistRules() async {
    final prefs = await _preferences();
    final encoded = jsonEncode(_rules.map((r) => r.toMap()).toList());
    await prefs.setString(_rulesPrefsKey, encoded);
  }

  Future<void> addRule(NotificationRule rule) async {
    await loadRules();
    _rules.removeWhere((r) => r.id == rule.id);
    _rules.add(rule);
    await _persistRules();
  }

  Future<void> removeRule(String id) async {
    await loadRules();
    _rules.removeWhere((r) => r.id == id);
    await _persistRules();
  }

  void dispose() {
    _subscription?.cancel();
    _controller.close();
  }
}
