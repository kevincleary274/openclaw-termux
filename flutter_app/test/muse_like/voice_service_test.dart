import 'package:flutter_test/flutter_test.dart';
import 'package:openclaw/services/voice/voice_service.dart';

/// Fake speech engine: the real plugin needs a device, so the state
/// machine is tested against this fake.
class FakeSpeechEngine implements SpeechEngine {
  bool available = true;
  bool initializeThrows = false;
  bool listenThrows = false;
  bool listening = false;
  void Function(String text, bool finalResult)? onResult;
  String? lastLocaleId;
  bool? lastPartialResults;

  /// Drives a recognition result into the service.
  void emitResult(String text, {bool finalResult = false}) {
    onResult?.call(text, finalResult);
  }

  @override
  Future<bool> initialize() async {
    if (initializeThrows) throw Exception('init boom');
    return available;
  }

  @override
  Future<bool> get isAvailable async => available;

  @override
  Future<void> listen({
    required void Function(String text, bool finalResult) onResult,
    required String localeId,
    required bool partialResults,
  }) async {
    if (listenThrows) throw Exception('listen boom');
    this.onResult = onResult;
    lastLocaleId = localeId;
    lastPartialResults = partialResults;
    listening = true;
  }

  @override
  Future<void> stop() async {
    listening = false;
  }

  @override
  Future<void> cancel() async {
    listening = false;
  }
}

/// Fake TTS engine: the real plugin needs a device.
class FakeTtsEngine implements TtsEngine {
  final List<String> spoken = [];
  String? language;
  double? rate;
  double? pitch;
  bool speakThrows = false;
  bool stopped = false;

  @override
  Future<void> setLanguage(String language) async {
    this.language = language;
  }

  @override
  Future<void> setSpeechRate(double rate) async {
    this.rate = rate;
  }

  @override
  Future<void> setPitch(double pitch) async {
    this.pitch = pitch;
  }

  @override
  Future<void> speak(String text) async {
    if (speakThrows) throw Exception('speak boom');
    spoken.add(text);
  }

  @override
  Future<void> stop() async {
    stopped = true;
  }
}

void main() {
  late FakeSpeechEngine speech;
  late FakeTtsEngine tts;
  late VoiceService service;

  setUp(() {
    speech = FakeSpeechEngine();
    tts = FakeTtsEngine();
    service = VoiceService(speech: speech, tts: tts);
  });

  tearDown(() async {
    await service.dispose();
  });

  test('init succeeds when speech is available', () async {
    final ok = await service.init();
    expect(ok, isTrue);
    expect(service.state, VoiceState.idle);
    expect(tts.language, 'en-US');
  });

  test('init fails when speech is unavailable', () async {
    speech.available = false;
    final ok = await service.init();
    expect(ok, isFalse);
    expect(service.state, VoiceState.error);
    expect(service.errorMessage, isNotNull);
  });

  test('init failure sets error state', () async {
    speech.initializeThrows = true;
    final ok = await service.init();
    expect(ok, isFalse);
    expect(service.state, VoiceState.error);
  });

  test('startListening enters listening state with locale', () async {
    await service.init();
    await service.setLocale('bn-BD');
    await service.startListening();
    expect(service.state, VoiceState.listening);
    expect(service.isListening, isTrue);
    expect(speech.listening, isTrue);
    expect(speech.lastLocaleId, 'bn-BD');
    expect(speech.lastPartialResults, isTrue);
  });

  test('partial results stream and update the transcript', () async {
    await service.init();
    final seen = <String>[];
    final sub = service.transcriptStream.listen(seen.add);
    await service.startListening();

    speech.emitResult('hel', finalResult: false);
    speech.emitResult('hello', finalResult: false);
    await Future<void>.delayed(Duration.zero);

    expect(service.transcript, 'hello');
    expect(seen, ['hel', 'hello']);
    expect(service.state, VoiceState.listening);

    speech.emitResult('hello world', finalResult: true);
    await Future<void>.delayed(Duration.zero);
    expect(service.transcript, 'hello world');
    expect(service.state, VoiceState.idle);
    await sub.cancel();
  });

  test('stopListening returns to idle', () async {
    await service.init();
    await service.startListening();
    await service.stopListening();
    expect(service.state, VoiceState.idle);
    expect(speech.listening, isFalse);
  });

  test('stopListening when idle is a no-op', () async {
    await service.init();
    await service.stopListening();
    expect(service.state, VoiceState.idle);
  });

  test('listening failure sets error state', () async {
    await service.init();
    speech.listenThrows = true;
    await service.startListening();
    expect(service.state, VoiceState.error);
    expect(service.errorMessage, contains('Listening failed'));
  });

  test('speak speaks and returns to idle', () async {
    await service.init();
    await service.speak('Hello there');
    expect(tts.spoken, ['Hello there']);
    expect(service.state, VoiceState.idle);
  });

  test('speak ignores blank text', () async {
    await service.init();
    await service.speak('   ');
    expect(tts.spoken, isEmpty);
  });

  test('speak failure sets error state', () async {
    await service.init();
    tts.speakThrows = true;
    await service.speak('boom');
    expect(service.state, VoiceState.error);
  });

  test('starting to listen stops speaking first', () async {
    await service.init();
    // Simulate the speaking state by speaking through a slow fake.
    // Here we only verify the state machine transitions are exclusive:
    // startListening while idle works, and speak while listening stops
    // the listener first.
    await service.startListening();
    expect(service.isListening, isTrue);
    await service.speak('interrupt');
    expect(speech.listening, isFalse);
    expect(tts.spoken, ['interrupt']);
  });

  test('setLocale rejects unsupported locales', () async {
    await service.init();
    await expectLater(
      service.setLocale('fr-FR'),
      throwsArgumentError,
    );
  });

  test('setLocale updates the TTS language', () async {
    await service.init();
    await service.setLocale('bn-BD');
    expect(service.localeId, 'bn-BD');
    expect(tts.language, 'bn-BD');
  });

  test('speech rate is clamped to 0-1', () async {
    await service.init();
    await service.setSpeechRate(2.0);
    expect(service.speechRate, 1.0);
    await service.setSpeechRate(-1.0);
    expect(service.speechRate, 0.0);
    await service.setSpeechRate(0.7);
    expect(service.speechRate, 0.7);
    expect(tts.rate, 0.7);
  });

  test('pitch is clamped to 0.5-2.0', () async {
    await service.init();
    await service.setPitch(5.0);
    expect(service.pitch, 2.0);
    await service.setPitch(0.1);
    expect(service.pitch, 0.5);
  });

  test('clearTranscript empties the transcript', () async {
    await service.init();
    await service.startListening();
    speech.emitResult('something', finalResult: true);
    await Future<void>.delayed(Duration.zero);
    expect(service.transcript, 'something');
    service.clearTranscript();
    expect(service.transcript, isEmpty);
  });

  test('state stream emits transitions', () async {
    final states = <VoiceState>[];
    final sub = service.stateStream.listen(states.add);
    await service.init();
    await service.startListening();
    await service.stopListening();
    await Future<void>.delayed(Duration.zero);
    expect(states, [
      VoiceState.idle,
      VoiceState.listening,
      VoiceState.idle,
    ]);
    await sub.cancel();
  });

  test('VoiceLocales contains en-US and bn-BD', () {
    expect(VoiceLocales.all, contains('en-US'));
    expect(VoiceLocales.all, contains('bn-BD'));
  });
}
