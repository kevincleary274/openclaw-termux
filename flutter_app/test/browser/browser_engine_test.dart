import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openclaw/services/browser_control/browser_engine.dart';

void main() {
  // takeScreenshot() calls a MethodChannel, which needs the binding even
  // though no native handler is registered in tests (the call then throws
  // MissingPluginException, mapped to BrowserScreenshotUnsupported).
  TestWidgetsFlutterBinding.ensureInitialized();

  group('BrowserEngine.normalizeUrl', () {
    test('empty input returns the home page', () {
      expect(
        BrowserEngine.normalizeUrl(''),
        'https://duckduckgo.com',
      );
      expect(
        BrowserEngine.normalizeUrl('   '),
        'https://duckduckgo.com',
      );
    });

    test('full URLs pass through', () {
      expect(
        BrowserEngine.normalizeUrl('https://example.com/x'),
        'https://example.com/x',
      );
      expect(
        BrowserEngine.normalizeUrl('http://example.com'),
        'http://example.com',
      );
    });

    test('bare hosts gain https', () {
      expect(
        BrowserEngine.normalizeUrl('example.com'),
        'https://example.com',
      );
      expect(
        BrowserEngine.normalizeUrl('sub.example.com/path'),
        'https://sub.example.com/path',
      );
    });

    test('queries become a search URL', () {
      // Uri.encodeQueryComponent encodes spaces as '+'.
      expect(
        BrowserEngine.normalizeUrl('flutter news today'),
        'https://duckduckgo.com/?q=flutter+news+today',
      );
      expect(
        BrowserEngine.normalizeUrl('flutter'),
        'https://duckduckgo.com/?q=flutter',
      );
    });

    test('blocked schemes are preserved for the verifier', () {
      expect(
        BrowserEngine.normalizeUrl('javascript:alert(1)'),
        'javascript:alert(1)',
      );
      expect(
        BrowserEngine.normalizeUrl('data:text/html,hi'),
        'data:text/html,hi',
      );
      expect(
        BrowserEngine.normalizeUrl('file:///etc/passwd'),
        'file:///etc/passwd',
      );
    });

    test('host:port input gains https', () {
      expect(
        BrowserEngine.normalizeUrl('example.com:8080'),
        'https://example.com:8080',
      );
      expect(
        BrowserEngine.normalizeUrl('localhost:8080/path'),
        'https://localhost:8080/path',
      );
    });

    test('input is trimmed', () {
      expect(
        BrowserEngine.normalizeUrl('  example.com  '),
        'https://example.com',
      );
    });
  });

  group('BrowserEngine.looksLikeDownloadUrl', () {
    test('matches known file extensions', () {
      expect(
        BrowserEngine.looksLikeDownloadUrl('https://example.com/app.apk'),
        isTrue,
      );
      expect(
        BrowserEngine.looksLikeDownloadUrl('https://example.com/doc.PDF'),
        isTrue,
      );
      expect(
        BrowserEngine.looksLikeDownloadUrl('https://example.com/a.zip?x=1'),
        isTrue,
      );
      expect(
        BrowserEngine.looksLikeDownloadUrl('https://example.com/song.mp3'),
        isTrue,
      );
    });

    test('matches explicit download parameters', () {
      expect(
        BrowserEngine.looksLikeDownloadUrl(
          'https://example.com/file?download=1',
        ),
        isTrue,
      );
      expect(
        BrowserEngine.looksLikeDownloadUrl(
          'https://example.com/file?download=true',
        ),
        isTrue,
      );
    });

    test('does not match ordinary pages', () {
      expect(
        BrowserEngine.looksLikeDownloadUrl('https://example.com/'),
        isFalse,
      );
      expect(
        BrowserEngine.looksLikeDownloadUrl('https://example.com/page.html'),
        isFalse,
      );
      expect(
        BrowserEngine.looksLikeDownloadUrl('https://example.com/image.png'),
        isFalse,
      );
      expect(BrowserEngine.looksLikeDownloadUrl('not a url'), isFalse);
    });
  });

  group('BrowserEngine.sanitizeFileName', () {
    test('strips path separators', () {
      // Slashes become '_' and the leading dots are then stripped.
      expect(
        BrowserEngine.sanitizeFileName('../../etc/passwd'),
        '_.._etc_passwd',
      );
      expect(
        BrowserEngine.sanitizeFileName('a/b\\c.txt'),
        'a_b_c.txt',
      );
    });

    test('strips leading dots and illegal characters', () {
      expect(BrowserEngine.sanitizeFileName('.hidden'), 'hidden');
      expect(BrowserEngine.sanitizeFileName('a<b>c:d'), 'a_b_c_d');
    });

    test('falls back for empty names and truncates long ones', () {
      expect(BrowserEngine.sanitizeFileName('...'), 'download');
      expect(BrowserEngine.sanitizeFileName(''), 'download');
      final long = 'x' * 200;
      expect(BrowserEngine.sanitizeFileName(long).length, 120);
    });

    test('keeps ordinary names unchanged', () {
      expect(
        BrowserEngine.sanitizeFileName('report-2026.pdf'),
        'report-2026.pdf',
      );
    });
  });

  group('BrowserEngine.downloadFile', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('browser_dl_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('saves bytes under the target directory', () async {
      final client = MockClient((request) async {
        return http.Response.bytes([1, 2, 3], 200);
      });
      final engine = BrowserEngine(httpClient: client);
      final path = await engine.downloadFile(
        'https://example.com/file.zip',
        directory: tempDir,
      );
      expect(path, startsWith(tempDir.path));
      expect(path, endsWith('file.zip'));
      final bytes = await File(path).readAsBytes();
      expect(bytes, [1, 2, 3]);
    });

    test('second download with the same name gets a suffix', () async {
      final client = MockClient((request) async {
        return http.Response.bytes([9], 200);
      });
      final engine = BrowserEngine(httpClient: client);
      final first = await engine.downloadFile(
        'https://example.com/file.zip',
        directory: tempDir,
      );
      final second = await engine.downloadFile(
        'https://example.com/file.zip',
        directory: tempDir,
      );
      expect(first, isNot(second));
      expect(second, endsWith('file-2.zip'));
    });

    test('refuses blocked domains', () async {
      final client = MockClient((request) async {
        return http.Response.bytes([1], 200);
      });
      final engine = BrowserEngine(httpClient: client);
      expect(
        () => engine.downloadFile(
          'https://verify-seed-phrase.evil.example/file.zip',
          directory: tempDir,
        ),
        throwsA(isA<BrowserBlockedException>()),
      );
    });

    test('throws on HTTP errors', () async {
      final client = MockClient((request) async {
        return http.Response('missing', 404);
      });
      final engine = BrowserEngine(httpClient: client);
      expect(
        () => engine.downloadFile(
          'https://example.com/file.zip',
          directory: tempDir,
        ),
        throwsA(isA<HttpException>()),
      );
    });
  });

  group('BrowserEngine lazy platform use', () {
    test('constructing the engine needs no WebView platform', () {
      final engine = BrowserEngine();
      expect(engine.isReady, isFalse);
      expect(engine.currentUrlSync, isNull);
      expect(engine.controller, isNull);
    });

    test('cookie manager throws before init', () {
      final engine = BrowserEngine();
      expect(() => engine.cookieManager, throwsStateError);
    });
  });

  group('BrowserEngine takeScreenshot', () {
    test('throws an honest unsupported error', () {
      final engine = BrowserEngine();
      expect(
        () => engine.takeScreenshot(),
        throwsA(isA<BrowserScreenshotUnsupported>()),
      );
    });
  });

  group('BrowserEngineRegistry', () {
    tearDown(BrowserEngineRegistry.reset);

    test('register and unregister round-trip', () {
      expect(BrowserEngineRegistry.current, isNull);
      final engine = BrowserEngine();
      BrowserEngineRegistry.register(engine);
      expect(BrowserEngineRegistry.current, same(engine));
      BrowserEngineRegistry.unregister(engine);
      expect(BrowserEngineRegistry.current, isNull);
    });

    test('unregister ignores a different engine', () {
      final first = BrowserEngine();
      final second = BrowserEngine();
      BrowserEngineRegistry.register(first);
      BrowserEngineRegistry.unregister(second);
      expect(BrowserEngineRegistry.current, same(first));
    });

    test('dispose unregisters the engine', () {
      final engine = BrowserEngine();
      BrowserEngineRegistry.register(engine);
      engine.dispose();
      expect(BrowserEngineRegistry.current, isNull);
    });
  });

  group('BrowserScreenshotUnsupported', () {
    test('message names the missing API', () {
      final error = BrowserScreenshotUnsupported();
      expect(error.message, contains('webview_flutter'));
    });
  });
}
