import 'dart:async';
import 'package:flutter/foundation.dart';
import '../services/voice/voice_service.dart';

class VoiceProvider extends ChangeNotifier {
  final VoiceService _service;
  StreamSubscription<VoiceState>? _stateSub;
  StreamSubscription<String>? _transcriptSub;
  bool _available = false;
  bool _loading = true;

  VoiceProvider({VoiceService? service})
      : _service = service ?? VoiceService() {
    _stateSub = _service.stateStream.listen((_) => notifyListeners());
    _transcriptSub =
        _service.transcriptStream.listen((_) => notifyListeners());
    _init();
  }

  VoiceState get state => _service.state;
  String get localeId => _service.localeId;
  String get transcript => _service.transcript;
  String? get errorMessage => _service.errorMessage;
  double get speechRate => _service.speechRate;
  double get pitch => _service.pitch;
  bool get isListening => _service.isListening;
  bool get isSpeaking => _service.isSpeaking;
  bool get available => _available;
  bool get loading => _loading;

  Future<void> _init() async {
    _available = await _service.init();
    _loading = false;
    notifyListeners();
  }

  Future<void> setLocale(String localeId) async {
    await _service.setLocale(localeId);
    notifyListeners();
  }

  Future<void> setSpeechRate(double rate) async {
    await _service.setSpeechRate(rate);
    notifyListeners();
  }

  Future<void> setPitch(double pitch) async {
    await _service.setPitch(pitch);
    notifyListeners();
  }

  Future<void> startListening() async {
    await _service.startListening();
    notifyListeners();
  }

  Future<void> stopListening() async {
    await _service.stopListening();
    notifyListeners();
  }

  Future<void> speak(String text) async {
    await _service.speak(text);
    notifyListeners();
  }

  Future<void> stopSpeaking() async {
    await _service.stopSpeaking();
    notifyListeners();
  }

  void clearTranscript() {
    _service.clearTranscript();
    notifyListeners();
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _transcriptSub?.cancel();
    _service.dispose();
    super.dispose();
  }
}
