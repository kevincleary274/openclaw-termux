// Receive shared text/links from other apps (ACTION_SEND).
//
// Android side: MainActivity declares an ACTION_SEND intent filter for
// text/plain (see AndroidManifest.xml), ShareIntentHandler.kt collects
// the intents, and PrivilegeChannels.kt exposes them over the
// `openclaw_pro/share` method channel plus the
// `openclaw_pro/share_events` event channel.
//
// This Dart side drains pending items on start, listens for live shares,
// and queues them for the agent. Nothing is acted on automatically: the
// agent (or the user) pulls items from the queue.

import 'dart:async';

import 'package:flutter/services.dart';

/// One item shared into the app from another app.
class SharedItem {
  const SharedItem({
    required this.text,
    required this.mimeType,
    required this.receivedAt,
    this.sourcePackage,
  });

  factory SharedItem.fromMap(Map<String, dynamic> map) {
    return SharedItem(
      text: map['text'] as String? ?? '',
      mimeType: map['mimeType'] as String? ?? 'text/plain',
      receivedAt: DateTime.fromMillisecondsSinceEpoch(
        map['receivedAt'] as int? ?? 0,
      ),
      sourcePackage: map['sourcePackage'] as String?,
    );
  }

  /// The shared text (or link, as plain text).
  final String text;

  final String mimeType;
  final DateTime receivedAt;

  /// Package that shared the item, when Android reports it.
  final String? sourcePackage;

  Map<String, dynamic> toMap() {
    return {
      'text': text,
      'mimeType': mimeType,
      'receivedAt': receivedAt.millisecondsSinceEpoch,
      if (sourcePackage != null) 'sourcePackage': sourcePackage,
    };
  }
}

/// In-memory FIFO queue for shared items. Pure Dart, unit testable.
class ShareQueue {
  ShareQueue({this.maxItems = 100});

  final int maxItems;

  final List<SharedItem> _items = [];

  int get length => _items.length;
  bool get isEmpty => _items.isEmpty;

  /// All queued items, oldest first.
  List<SharedItem> get items => List.unmodifiable(_items);

  /// Add an item. When full, the oldest item drops off.
  void enqueue(SharedItem item) {
    _items.add(item);
    while (_items.length > maxItems) {
      _items.removeAt(0);
    }
  }

  /// Take the oldest item, or null when empty.
  SharedItem? takeNext() {
    if (_items.isEmpty) return null;
    return _items.removeAt(0);
  }

  /// Look at the oldest item without removing it.
  SharedItem? peek() => _items.isEmpty ? null : _items.first;

  void clear() => _items.clear();
}

class ShareService {
  ShareService({
    MethodChannel? channel,
    EventChannel? eventChannel,
    ShareQueue? queue,
  })  : _channel = channel ?? const MethodChannel(channelName),
        _eventChannel =
            eventChannel ?? const EventChannel(eventChannelName),
        queue = queue ?? ShareQueue();

  static const String channelName = 'openclaw_pro/share';
  static const String eventChannelName = 'openclaw_pro/share_events';

  final MethodChannel _channel;
  final EventChannel _eventChannel;

  /// Queue the agent pulls shared items from.
  final ShareQueue queue;

  final StreamController<SharedItem> _controller =
      StreamController<SharedItem>.broadcast();

  StreamSubscription<dynamic>? _subscription;
  bool _initialized = false;

  /// Fires for every shared item as it arrives.
  Stream<SharedItem> get onSharedItem => _controller.stream;

  /// Drain items shared while the app was closed, then listen live.
  /// Safe to call repeatedly.
  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    await drainPending();
    _subscription = _eventChannel.receiveBroadcastStream().listen(
      (event) {
        try {
          final item = SharedItem.fromMap(
            Map<String, dynamic>.from(event as Map),
          );
          queue.enqueue(item);
          _controller.add(item);
        } catch (_) {
          // A malformed share event is ignored, not fatal.
        }
      },
      onError: (_) {},
    );
  }

  /// Pull items that arrived while Dart was not listening yet.
  Future<List<SharedItem>> drainPending() async {
    List<dynamic>? result;
    try {
      result = await _channel.invokeMethod<List<dynamic>>(
        'getPendingSharedItems',
      );
    } on PlatformException {
      return [];
    } on MissingPluginException {
      return [];
    }
    if (result == null) return [];
    final items = result
        .map(
          (e) =>
              SharedItem.fromMap(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
    for (final item in items) {
      queue.enqueue(item);
      _controller.add(item);
    }
    return items;
  }

  /// Clear the native pending list without queueing the items.
  Future<void> clearPending() async {
    try {
      await _channel.invokeMethod<void>('clearPending');
    } on PlatformException {
      // Nothing to do: the native side is already unreachable.
    } on MissingPluginException {
      // Nothing to do: the native side is not wired yet.
    }
  }

  void dispose() {
    _subscription?.cancel();
    _controller.close();
  }
}
