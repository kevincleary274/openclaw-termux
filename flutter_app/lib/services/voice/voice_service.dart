import 'dart:async';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

/// Voice state machine. Only one of listening/speaking is active at a
/// time; starting one stops the other.
enum VoiceState { idle, listening, speaking, error }

/// Supported speech locales. bn-BD is included for Bangla users; the OS
/// speech service must have the locale installed or recognition falls back
/// to the device default.
class VoiceLocales {
  static const String englishUs = 'en-US';
  static const String banglaBd = 'bn-BD';
  static const List<String> all = [englishUs, banglaBd];
}

/// Abstraction over speech_to_text so the state machine can be tested
/// with a fake. The real plugin needs a device.
abstract class SpeechEngine {
  Future<bool> initialize();
  Future<bool> get isAvailable;
  Future<void> listen({
    required void Function(String text, bool finalResult) onResult,
    required String localeId,
    required bool partialResults,
  });
  Future<void> stop();
  Future<void> cancel();
}

class SpeechToTextEngine implements SpeechEngine {
  final stt.SpeechToText _speech;

  SpeechToTextEngine({stt.SpeechToText? speech})
      : _speech = speech ?? stt.SpeechToText();

  @override
  Future<bool> initialize() => _speech.initialize();

  @override
  Future<bool> get isAvailable async => _speech.isAvailable;

  @override
  Future<void> listen({
    required void Function(String text, bool finalResult) onResult,
    required String localeId,
    required bool partialResults,
  }) async {
    await _speech.listen(
      onResult: (SpeechRecognitionResult result) {
        onResult(result.recognizedWords, result.finalResult);
      },
      listenOptions: stt.SpeechListenOptions(
        localeId: localeId,
        partialResults: partialResults,
      ),
    );
  }

  @override
  Future<void> stop() => _speech.stop();

  @override
  Future<void> cancel() => _speech.cancel();
}

/// Abstraction over flutter_tts so the state machine can be tested with
/// a fake. The real plugin needs a device.
abstract class TtsEngine {
  Future<void> setLanguage(String language);
  Future<void> setSpeechRate(double rate);
  Future<void> setPitch(double pitch);
  Future<void> speak(String text);
  Future<void> stop();
}

class FlutterTtsEngine implements TtsEngine {
  final FlutterTts _tts;

  FlutterTtsEngine({FlutterTts? tts}) : _tts = tts ?? FlutterTts();

  @override
  Future<void> setLanguage(String language) => _tts.setLanguage(language);

  @override
  Future<void> setSpeechRate(double rate) => _tts.setSpeechRate(rate);

  @override
  Future<void> setPitch(double pitch) => _tts.setPitch(pitch);

  @override
  Future<void> speak(String text) => _tts.speak(text);

  @override
  Future<void> stop() => _tts.stop();
}

/// Voice input (speech-to-text) and output (text-to-speech).
///
/// Privacy: audio is processed by the OS speech service on-device (or by
/// the OS vendor service the device is configured for). This service never
/// records audio to a file and never sends transcripts anywhere; the
/// transcript is returned to the caller, who decides what to do with it.
class VoiceService {
  final SpeechEngine _speech;
  final TtsEngine _tts;

  VoiceState _state = VoiceState.idle;
  String _localeId = VoiceLocales.englishUs;
  String _transcript = '';
  String? _errorMessage;
  double _speechRate = 0.5;
  double _pitch = 1.0;
  bool _initialized = false;

  final StreamController<String> _transcriptController =
      StreamController<String>.broadcast();
  final StreamController<VoiceState> _stateController =
      StreamController<VoiceState>.broadcast();

  VoiceService({SpeechEngine? speech, TtsEngine? tts})
      : _speech = speech ?? SpeechToTextEngine(),
        _tts = tts ?? FlutterTtsEngine();

  VoiceState get state => _state;
  String get localeId => _localeId;
  String get transcript => _transcript;
  String? get errorMessage => _errorMessage;
  double get speechRate => _speechRate;
  double get pitch => _pitch;
  bool get isListening => _state == VoiceState.listening;
  bool get isSpeaking => _state == VoiceState.speaking;

  /// Live transcript updates, including partial results while listening.
  Stream<String> get transcriptStream => _transcriptController.stream;

  /// State changes (idle/listening/speaking/error).
  Stream<VoiceState> get stateStream => _stateController.stream;

  Future<bool> init() async {
    if (_initialized) return true;
    try {
      final available = await _speech.initialize();
      if (!available) {
        _setError('Speech recognition is not available on this device');
        return false;
      }
      await _tts.setLanguage(_localeId);
      await _tts.setSpeechRate(_speechRate);
      await _tts.setPitch(_pitch);
      _initialized = true;
      _setState(VoiceState.idle);
      return true;
    } catch (e) {
      _setError('Voice init failed: $e');
      return false;
    }
  }

  Future<void> setLocale(String localeId) async {
    if (!VoiceLocales.all.contains(localeId)) {
      throw ArgumentError('Unsupported voice locale: $localeId');
    }
    _localeId = localeId;
    await _tts.setLanguage(localeId);
  }

  Future<void> setSpeechRate(double rate) async {
    _speechRate = rate.clamp(0.0, 1.0);
    await _tts.setSpeechRate(_speechRate);
  }

  Future<void> setPitch(double pitch) async {
    _pitch = pitch.clamp(0.5, 2.0);
    await _tts.setPitch(_pitch);
  }

  /// Starts listening. Partial results stream through [transcriptStream];
  /// the final result is also kept in [transcript]. Stops any ongoing
  /// speech first.
  Future<void> startListening() async {
    if (_state == VoiceState.listening) return;
    if (_state == VoiceState.speaking) {
      await stopSpeaking();
    }
    _errorMessage = null;
    _transcript = '';
    try {
      await _speech.listen(
        onResult: (text, finalResult) {
          _transcript = text;
          _transcriptController.add(text);
          if (finalResult) {
            _setState(VoiceState.idle);
          }
        },
        localeId: _localeId,
        partialResults: true,
      );
      _setState(VoiceState.listening);
    } catch (e) {
      _setError('Listening failed: $e');
    }
  }

  Future<void> stopListening() async {
    if (_state != VoiceState.listening) return;
    try {
      await _speech.stop();
    } finally {
      _setState(VoiceState.idle);
    }
  }

  /// Speaks [text] aloud. Stops any ongoing listening first.
  Future<void> speak(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    if (_state == VoiceState.listening) {
      await stopListening();
    }
    _errorMessage = null;
    try {
      _setState(VoiceState.speaking);
      await _tts.speak(trimmed);
      _setState(VoiceState.idle);
    } catch (e) {
      _setError('Speaking failed: $e');
    }
  }

  Future<void> stopSpeaking() async {
    if (_state != VoiceState.speaking) return;
    try {
      await _tts.stop();
    } finally {
      _setState(VoiceState.idle);
    }
  }

  void clearTranscript() {
    _transcript = '';
    _transcriptController.add('');
  }

  void _setState(VoiceState next) {
    _state = next;
    _stateController.add(next);
  }

  void _setError(String message) {
    _errorMessage = message;
    _setState(VoiceState.error);
  }

  Future<void> dispose() async {
    await _transcriptController.close();
    await _stateController.close();
  }
}
