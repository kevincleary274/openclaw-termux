// Clipboard read/write/history using Flutter's Clipboard API.
//
// No native code is needed: Flutter's Clipboard covers read and write
// while the app is in the foreground. Android 10+ blocks background
// clipboard reads, so reads only work while this app is visible; that
// is an OS limit, not something this service works around.
//
// History is kept on-device only (SharedPreferences, capped) and never
// leaves the phone. Clipboard content can include passwords and tokens,
// so history entries are never logged.

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One clipboard history entry.
class ClipboardHistoryEntry {
  const ClipboardHistoryEntry({
    required this.text,
    required this.timestamp,
  });

  factory ClipboardHistoryEntry.fromMap(Map<String, dynamic> map) {
    return ClipboardHistoryEntry(
      text: map['text'] as String? ?? '',
      timestamp: DateTime.fromMillisecondsSinceEpoch(
        map['timestamp'] as int? ?? 0,
      ),
    );
  }

  final String text;
  final DateTime timestamp;

  Map<String, dynamic> toMap() {
    return {
      'text': text,
      'timestamp': timestamp.millisecondsSinceEpoch,
    };
  }
}

class ClipboardService {
  ClipboardService({SharedPreferences? prefs}) : _prefs = prefs;

  static const String _prefsKey = 'clipboard_history_v1';

  /// History cap. Oldest entries drop off first.
  static const int maxHistoryEntries = 50;

  final SharedPreferences? _prefs;

  final List<ClipboardHistoryEntry> _history = [];
  bool _historyLoaded = false;

  /// History, newest first. Empty until [loadHistory] has run.
  List<ClipboardHistoryEntry> get history => List.unmodifiable(_history);

  Future<SharedPreferences> _preferences() async {
    return _prefs ?? await SharedPreferences.getInstance();
  }

  /// Load persisted history into memory. Safe to call repeatedly.
  Future<void> loadHistory() async {
    if (_historyLoaded) return;
    _historyLoaded = true;
    final prefs = await _preferences();
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      _history
        ..clear()
        ..addAll(
          decoded.map(
            (e) => ClipboardHistoryEntry.fromMap(
              Map<String, dynamic>.from(e as Map),
            ),
          ),
        );
    } catch (_) {
      // Corrupt history is not worth crashing over; start fresh.
      _history.clear();
    }
  }

  Future<void> _persistHistory() async {
    final prefs = await _preferences();
    final encoded = jsonEncode(_history.map((e) => e.toMap()).toList());
    await prefs.setString(_prefsKey, encoded);
  }

  /// Read the current clipboard text. Returns null when empty or when
  /// the OS refuses (for example while the app is in the background).
  /// Set [recordHistory] to false for reads the user did not ask to keep.
  Future<String?> readText({bool recordHistory = true}) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.isEmpty) return null;
    if (recordHistory) await _record(text);
    return text;
  }

  /// Write [text] to the clipboard.
  Future<void> writeText(String text, {bool recordHistory = true}) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (recordHistory) await _record(text);
  }

  Future<void> _record(String text) async {
    await loadHistory();
    if (_history.isNotEmpty && _history.first.text == text) return;
    _history.insert(
      0,
      ClipboardHistoryEntry(text: text, timestamp: DateTime.now()),
    );
    while (_history.length > maxHistoryEntries) {
      _history.removeLast();
    }
    await _persistHistory();
  }

  /// Remove one history entry by index (newest first).
  Future<void> removeEntry(int index) async {
    await loadHistory();
    if (index < 0 || index >= _history.length) return;
    _history.removeAt(index);
    await _persistHistory();
  }

  /// Clear all history, in memory and in storage.
  Future<void> clearHistory() async {
    _history.clear();
    final prefs = await _preferences();
    await prefs.remove(_prefsKey);
  }
}
