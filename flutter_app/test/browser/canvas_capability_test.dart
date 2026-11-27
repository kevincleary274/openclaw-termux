import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:openclaw/services/browser_control/browser_engine.dart';
import 'package:openclaw/services/browser_control/domain_verifier.dart';
import 'package:openclaw/services/capabilities/canvas_capability.dart';

class FakeCanvasEngine implements BrowserEngineInterface {
  @override
  bool isReady = true;

  @override
  String? currentUrlSync = 'https://example.com/';

  @override
  String? currentTitleSync = 'Example';

  @override
  DomainVerdict? currentVerdict;

  Object? evalResult = 'eval-ok';
  Uint8List? screenshotBytes;
  final List<String> navigatedUrls = [];
  final List<String> evaluatedScripts = [];

  @override
  Future<void> navigate(String url) async {
    navigatedUrls.add(url);
    currentUrlSync = url;
  }

  @override
  Future<void> goBack() async {}

  @override
  Future<void> goForward() async {}

  @override
  Future<void> reload() async {}

  @override
  Future<void> runJavaScript(String script) async {
    evaluatedScripts.add(script);
  }

  @override
  Future<Object?> evaluateJavaScript(String script) async {
    evaluatedScripts.add(script);
    return evalResult;
  }

  @override
  Future<Uint8List> takeScreenshot() async {
    if (screenshotBytes == null) throw BrowserScreenshotUnsupported();
    return screenshotBytes!;
  }

  @override
  Future<String?> get currentTitle async => currentTitleSync;

  @override
  Future<String?> get currentUrl async => currentUrlSync;

  @override
  Future<bool> get canGoBack async => false;

  @override
  Future<bool> get canGoForward async => false;
}

void main() {
  group('CanvasCapability identity', () {
    test('name and commands match the node registration', () {
      final capability = CanvasCapability();
      expect(capability.name, 'canvas');
      expect(capability.commands, ['navigate', 'eval', 'snapshot']);
    });

    test('no OS permission is needed', () async {
      final capability = CanvasCapability();
      expect(await capability.checkPermission(), isTrue);
      expect(await capability.requestPermission(), isTrue);
    });
  });

  group('CanvasCapability.navigate', () {
    test('navigates and returns url and title', () async {
      final engine = FakeCanvasEngine();
      final capability = CanvasCapability(engine: engine);
      final frame = await capability.handle(
        'canvas.navigate',
        {'url': 'https://example.com/page'},
      );
      expect(frame.isOk, isTrue);
      expect(frame.payload?['url'], 'https://example.com/page');
      expect(frame.payload?['title'], 'Example');
      expect(engine.navigatedUrls, ['https://example.com/page']);
    });

    test('accepts the bare command name', () async {
      final engine = FakeCanvasEngine();
      final capability = CanvasCapability(engine: engine);
      final frame = await capability.handle(
        'navigate',
        {'url': 'https://example.com'},
      );
      expect(frame.isOk, isTrue);
    });

    test('warns on http but still navigates', () async {
      final engine = FakeCanvasEngine();
      final capability = CanvasCapability(engine: engine);
      final frame = await capability.handle(
        'canvas.navigate',
        {'url': 'http://example.com'},
      );
      expect(frame.isOk, isTrue);
      expect(frame.payload?['warning'], contains('not encrypted'));
    });

    test('refuses blocked domains', () async {
      final engine = FakeCanvasEngine();
      final capability = CanvasCapability(engine: engine);
      final frame = await capability.handle(
        'canvas.navigate',
        {'url': 'https://verify-seed-phrase.evil.example'},
      );
      expect(frame.isError, isTrue);
      expect(frame.error?['code'], 'DOMAIN_BLOCKED');
      expect(engine.navigatedUrls, isEmpty);
    });

    test('refuses blocked schemes', () async {
      final engine = FakeCanvasEngine();
      final capability = CanvasCapability(engine: engine);
      final frame = await capability.handle(
        'canvas.navigate',
        {'url': 'javascript:alert(1)'},
      );
      expect(frame.isError, isTrue);
      expect(frame.error?['code'], 'DOMAIN_BLOCKED');
    });

    test('requires a url parameter', () async {
      final capability = CanvasCapability(engine: FakeCanvasEngine());
      final frame = await capability.handle('canvas.navigate', {});
      expect(frame.isError, isTrue);
      expect(frame.error?['code'], 'INVALID_PARAMS');
    });

    test('reports honestly when no engine is running', () async {
      BrowserEngineRegistry.reset();
      final capability = CanvasCapability();
      final frame = await capability.handle(
        'canvas.navigate',
        {'url': 'https://example.com'},
      );
      expect(frame.isError, isTrue);
      expect(frame.error?['code'], 'CANVAS_UNAVAILABLE');
    });
  });

  group('CanvasCapability.eval', () {
    test('evaluates and returns the result', () async {
      final engine = FakeCanvasEngine()..evalResult = 42;
      final capability = CanvasCapability(engine: engine);
      final frame = await capability.handle(
        'canvas.eval',
        {'script': '1 + 41'},
      );
      expect(frame.isOk, isTrue);
      expect(frame.payload?['result'], 42);
      expect(frame.payload?['url'], 'https://example.com/');
      expect(engine.evaluatedScripts, ['1 + 41']);
    });

    test('accepts the js parameter alias', () async {
      final capability = CanvasCapability(engine: FakeCanvasEngine());
      final frame = await capability.handle(
        'canvas.eval',
        {'js': 'document.title'},
      );
      expect(frame.isOk, isTrue);
    });

    test('requires a script parameter', () async {
      final capability = CanvasCapability(engine: FakeCanvasEngine());
      final frame = await capability.handle('canvas.eval', {});
      expect(frame.isError, isTrue);
      expect(frame.error?['code'], 'INVALID_PARAMS');
    });

    test('reports honestly when no engine is running', () async {
      BrowserEngineRegistry.reset();
      final capability = CanvasCapability();
      final frame = await capability.handle(
        'canvas.eval',
        {'script': '1'},
      );
      expect(frame.isError, isTrue);
      expect(frame.error?['code'], 'CANVAS_UNAVAILABLE');
    });
  });

  group('CanvasCapability.snapshot', () {
    test('returns base64 PNG when the engine supports it', () async {
      final engine = FakeCanvasEngine()
        ..screenshotBytes = Uint8List.fromList([9, 8, 7]);
      final capability = CanvasCapability(engine: engine);
      final frame = await capability.handle('canvas.snapshot', {});
      expect(frame.isOk, isTrue);
      expect(frame.payload?['format'], 'png');
      expect(
        base64Decode(frame.payload?['base64'] as String),
        [9, 8, 7],
      );
    });

    test('reports unsupported honestly when the engine cannot shoot', () async {
      final capability = CanvasCapability(engine: FakeCanvasEngine());
      final frame = await capability.handle('canvas.snapshot', {});
      expect(frame.isError, isTrue);
      expect(frame.error?['code'], 'SNAPSHOT_UNSUPPORTED');
    });
  });

  group('CanvasCapability unknown commands', () {
    test('returns UNKNOWN_COMMAND', () async {
      final capability = CanvasCapability(engine: FakeCanvasEngine());
      final frame = await capability.handle('canvas.dance', {});
      expect(frame.isError, isTrue);
      expect(frame.error?['code'], 'UNKNOWN_COMMAND');
    });
  });
}
