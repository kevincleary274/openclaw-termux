import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../models/browser_tab.dart';
import 'domain_verifier.dart';

/// Thrown when a navigation is refused because the domain is blocked.
class BrowserBlockedException implements Exception {
  final String url;
  final String reason;

  const BrowserBlockedException(this.url, this.reason);

  @override
  String toString() => 'BrowserBlockedException: $reason ($url)';
}

/// Thrown by [BrowserEngineInterface.takeScreenshot] when no pixel
/// screenshot can be produced.
///
/// webview_flutter 4.14.1 exposes no screenshot API on any platform, so
/// the fork captures pixels through a small native MethodChannel
/// (`openclaw_pro/webview_screenshot`, see WebViewScreenshot.kt), which
/// copies the visible WebView with PixelCopy. This error is thrown when
/// that channel is missing (old build, unit tests) or the capture fails
/// (no WebView visible). Callers must not fake a screenshot: the agent
/// falls back to a DOM snapshot and says so in the step result.
///
/// The native channel is UNVERIFIED: it has never been compiled or run
/// (no Gradle build in the fork sandbox) and needs a device pass.
class BrowserScreenshotUnsupported extends UnsupportedError {
  BrowserScreenshotUnsupported([String? cause])
      : super(
          'WebView screenshot capture is unavailable. '
          'webview_flutter 4.14.1 has no screenshot API; the native '
          'capture channel did not return pixels'
          '${cause == null ? '.' : ': $cause'}',
        );
}

/// The engine surface the agent and the canvas capability use.
/// [BrowserEngine] implements it with a real WebView; tests use a fake.
abstract class BrowserEngineInterface {
  bool get isReady;
  String? get currentUrlSync;
  String? get currentTitleSync;
  DomainVerdict? get currentVerdict;

  Future<void> navigate(String url);
  Future<void> goBack();
  Future<void> goForward();
  Future<void> reload();
  Future<void> runJavaScript(String script);
  Future<Object?> evaluateJavaScript(String script);
  Future<Uint8List> takeScreenshot();
  Future<String?> get currentTitle;
  Future<String?> get currentUrl;
  Future<bool> get canGoBack;
  Future<bool> get canGoForward;
}

/// Holds the live engine so the canvas capability can find it without the
/// UI layer passing references through the node provider. The browser
/// provider registers its engine on init and unregisters on dispose.
class BrowserEngineRegistry {
  BrowserEngineRegistry._();

  static BrowserEngine? _current;

  static BrowserEngine? get current => _current;

  static void register(BrowserEngine engine) {
    _current = engine;
  }

  static void unregister(BrowserEngine engine) {
    if (identical(_current, engine)) _current = null;
  }

  /// Test helper: clears the registry.
  static void reset() {
    _current = null;
  }
}

/// WebViewController wrapper: navigation, JavaScript, cookies, downloads,
/// and domain verification on every navigation request.
///
/// The constructor does no platform work; call [init] before use so unit
/// tests can construct the object without a WebView platform. Pure helpers
/// ([normalizeUrl], [looksLikeDownloadUrl], [sanitizeFileName]) are static
/// and fully unit-tested.
class BrowserEngine implements BrowserEngineInterface {
  /// File extensions treated as downloads and fetched with [http] instead
  /// of being loaded in the WebView.
  static const Set<String> downloadExtensions = {
    'apk',
    'zip',
    'rar',
    '7z',
    'tar',
    'gz',
    'pdf',
    'doc',
    'docx',
    'xls',
    'xlsx',
    'ppt',
    'pptx',
    'exe',
    'msi',
    'dmg',
    'iso',
    'mp3',
    'mp4',
    'mkv',
    'avi',
    'mov',
    'wav',
    'ogg',
    'epub',
    'mobi',
  };

  /// Downloads larger than this are refused before any bytes are saved.
  static const int maxDownloadBytes = 100 * 1024 * 1024;

  final http.Client _httpClient;

  /// Native screenshot channel (WebViewScreenshot.kt). The channel object
  /// itself does no platform work until a method is invoked, so it is safe
  /// to construct in unit tests; invokeMethod throws MissingPluginException
  /// there and takeScreenshot maps that to BrowserScreenshotUnsupported.
  static const MethodChannel _screenshotChannel =
      MethodChannel('openclaw_pro/webview_screenshot');

  // Created in init(), not in the constructor: constructing a
  // WebViewCookieManager touches WebViewPlatform.instance, which does not
  // exist in unit tests. The constructor must stay platform-free.
  WebViewCookieManager? _cookieManager;

  WebViewController? _controller;
  bool _initialized = false;
  String? _currentUrl;
  String? _currentTitle;
  String? _userAgentOverride;
  DomainVerdict? _currentVerdict;
  bool _isLoading = false;
  int _loadProgress = 0;

  /// Fired when the current URL changes (navigation started or finished).
  void Function(String url)? onUrlChanged;

  /// Fired when the page title changes.
  void Function(String title)? onTitleChanged;

  /// Fired when the loading indicator should show or hide.
  void Function(bool isLoading)? onLoadingChanged;

  /// Fired with load progress 0-100.
  void Function(int progress)? onProgressChanged;

  /// Fired when a navigation is blocked by the domain verifier.
  void Function(String url, String reason)? onBlockedNavigation;

  /// Fired when a download finishes, with the saved file path.
  void Function(String filePath)? onDownloadComplete;

  /// Fired when a download fails.
  void Function(String url, String error)? onDownloadFailed;

  /// Fired for non-http(s) URLs (tel:, mailto:, intent:) so the UI can
  /// offer to open them externally instead of loading them in the WebView.
  void Function(String url)? onExternalUrl;

  BrowserEngine({http.Client? httpClient})
      : _httpClient = httpClient ?? http.Client();

  /// The underlying controller, for the WebViewWidget. Null until [init].
  WebViewController? get controller => _controller;

  @override
  bool get isReady => _initialized && _controller != null;

  @override
  String? get currentUrlSync => _currentUrl;

  @override
  String? get currentTitleSync => _currentTitle;

  @override
  DomainVerdict? get currentVerdict => _currentVerdict;

  bool get isLoading => _isLoading;
  int get loadProgress => _loadProgress;

  /// Cookie manager access for the UI and the agent.
  /// Throws [StateError] until [init] has run.
  WebViewCookieManager get cookieManager {
    final manager = _cookieManager;
    if (manager == null) {
      throw StateError('BrowserEngine is not initialized; call init() first');
    }
    return manager;
  }

  /// The active user-agent override, or null when the WebView default is
  /// in use. webview_flutter exposes no getter, so the override is tracked
  /// here.
  String? get userAgentOverride => _userAgentOverride;

  /// Creates the controller and wires the navigation delegate. Safe to
  /// call twice; the second call is a no-op.
  Future<void> init({String? initialUrl, String? userAgent}) async {
    if (_initialized) return;
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: _onNavigationRequest,
          onPageStarted: (url) {
            _setLoading(true);
            _updateUrl(url);
          },
          onPageFinished: (url) {
            _setLoading(false);
            _updateUrl(url);
          },
          onProgress: (progress) {
            _loadProgress = progress;
            onProgressChanged?.call(progress);
          },
          onWebResourceError: (error) {
            _setLoading(false);
          },
          onUrlChange: (change) {
            if (change.url != null) _updateUrl(change.url!);
          },
        ),
      );
    // DOM storage is enabled by default on Android WebView through the
    // plugin; webview_flutter 4.14.1 exposes no Dart setter for it.
    _controller = controller;
    _cookieManager = WebViewCookieManager();
    _initialized = true;
    if (userAgent != null && userAgent.isNotEmpty) {
      await setUserAgent(userAgent);
    }
    if (initialUrl != null && initialUrl.isNotEmpty) {
      await navigate(initialUrl);
    }
  }

  Future<NavigationDecision> _onNavigationRequest(
    NavigationRequest request,
  ) async {
    final url = request.url;
    if (looksLikeDownloadUrl(url)) {
      unawaited(_handleDownload(url));
      return NavigationDecision.prevent;
    }
    final uri = Uri.tryParse(url);
    if (uri == null) return NavigationDecision.prevent;
    if (uri.scheme != 'http' && uri.scheme != 'https') {
      onExternalUrl?.call(url);
      return NavigationDecision.prevent;
    }
    final verdict = DomainVerifier.verifyUri(uri);
    if (verdict.isBlocked) {
      onBlockedNavigation?.call(url, verdict.reason ?? 'Blocked domain');
      return NavigationDecision.prevent;
    }
    return NavigationDecision.navigate;
  }

  void _updateUrl(String url) {
    _currentUrl = url;
    _currentVerdict = DomainVerifier.verify(url);
    onUrlChanged?.call(url);
  }

  void _setLoading(bool loading) {
    if (_isLoading == loading) return;
    _isLoading = loading;
    onLoadingChanged?.call(loading);
  }

  Future<void> _handleDownload(String url) async {
    try {
      final path = await downloadFile(url);
      onDownloadComplete?.call(path);
    } catch (e) {
      onDownloadFailed?.call(url, '$e');
    }
  }

  void _requireReady() {
    if (!isReady) {
      throw StateError('BrowserEngine is not initialized; call init() first');
    }
  }

  @override
  Future<void> navigate(String url) async {
    _requireReady();
    final normalized = normalizeUrl(url);
    final verdict = DomainVerifier.verify(normalized);
    if (verdict.isBlocked) {
      onBlockedNavigation?.call(normalized, verdict.reason ?? 'Blocked');
      throw BrowserBlockedException(
        normalized,
        verdict.reason ?? 'Blocked domain',
      );
    }
    _updateUrl(normalized);
    await _controller!.loadRequest(Uri.parse(normalized));
  }

  @override
  Future<void> goBack() async {
    _requireReady();
    if (await _controller!.canGoBack()) {
      await _controller!.goBack();
    }
  }

  @override
  Future<void> goForward() async {
    _requireReady();
    if (await _controller!.canGoForward()) {
      await _controller!.goForward();
    }
  }

  @override
  Future<void> reload() async {
    _requireReady();
    await _controller!.reload();
  }

  @override
  Future<void> runJavaScript(String script) async {
    _requireReady();
    await _controller!.runJavaScript(script);
  }

  @override
  Future<Object?> evaluateJavaScript(String script) async {
    _requireReady();
    final result = await _controller!.runJavaScriptReturningResult(script);
    return result;
  }

  @override
  Future<Uint8List> takeScreenshot() async {
    // webview_flutter 4.14.1 has no screenshot API; the fork captures
    // pixels through the native channel (WebViewScreenshot.kt, PixelCopy).
    // UNVERIFIED until a device pass: any failure here stays an honest
    // unsupported error so callers fall back to a DOM snapshot.
    try {
      final bytes = await _screenshotChannel
          .invokeMethod<Uint8List>('captureScreenshot');
      if (bytes == null || bytes.isEmpty) {
        throw BrowserScreenshotUnsupported('empty capture');
      }
      return bytes;
    } on MissingPluginException {
      // No native handler registered (old build, or unit tests).
      throw BrowserScreenshotUnsupported();
    } on PlatformException catch (e) {
      throw BrowserScreenshotUnsupported(e.message);
    }
  }

  @override
  Future<String?> get currentTitle async {
    _requireReady();
    final title = await _controller!.getTitle();
    if (title != null && title.isNotEmpty) {
      _currentTitle = title;
      onTitleChanged?.call(title);
    }
    return _currentTitle;
  }

  @override
  Future<String?> get currentUrl async {
    _requireReady();
    final url = await _controller!.currentUrl();
    if (url != null && url.isNotEmpty) _updateUrl(url);
    return _currentUrl;
  }

  @override
  Future<bool> get canGoBack async {
    if (!isReady) return false;
    return _controller!.canGoBack();
  }

  @override
  Future<bool> get canGoForward async {
    if (!isReady) return false;
    return _controller!.canGoForward();
  }

  /// Sets a custom user agent, or restores the WebView default when
  /// [userAgent] is null.
  Future<void> setUserAgent(String? userAgent) async {
    _requireReady();
    _userAgentOverride = userAgent;
    await _controller!.setUserAgent(userAgent);
  }

  /// Clears all WebView cookies.
  Future<bool> clearCookies() {
    _requireReady();
    return cookieManager.clearCookies();
  }

  /// Clears the WebView cache and local storage.
  Future<void> clearBrowsingData() async {
    _requireReady();
    await _controller!.clearCache();
    await _controller!.clearLocalStorage();
    await cookieManager.clearCookies();
  }

  /// Downloads [url] with [http] and saves it under the app documents
  /// Downloads directory (never shared storage). Returns the saved path.
  /// Pass [directory] to override the target folder (used by tests).
  Future<String> downloadFile(
    String url, {
    Directory? directory,
    String? fileName,
  }) async {
    final verdict = DomainVerifier.verify(url);
    if (verdict.isBlocked) {
      throw BrowserBlockedException(url, verdict.reason ?? 'Blocked domain');
    }
    final uri = Uri.parse(url);
    final response = await _httpClient.get(uri);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException(
        'Download failed with HTTP ${response.statusCode}',
        uri: uri,
      );
    }
    final bytes = response.bodyBytes;
    if (bytes.length > maxDownloadBytes) {
      throw HttpException('Download exceeds the size limit', uri: uri);
    }
    final targetDir = directory ?? await _downloadsDirectory();
    await targetDir.create(recursive: true);
    final name = sanitizeFileName(
      fileName ?? _fileNameFromUrl(uri) ?? 'download',
    );
    var file = File('${targetDir.path}/$name');
    var counter = 1;
    while (await file.exists()) {
      counter++;
      final dot = name.lastIndexOf('.');
      final stem = dot > 0 ? name.substring(0, dot) : name;
      final ext = dot > 0 ? name.substring(dot) : '';
      file = File('${targetDir.path}/$stem-$counter$ext');
    }
    await file.writeAsBytes(bytes);
    return file.path;
  }

  Future<Directory> _downloadsDirectory() async {
    final docs = await getApplicationDocumentsDirectory();
    return Directory('${docs.path}/Downloads');
  }

  static String? _fileNameFromUrl(Uri uri) {
    final segments = uri.pathSegments;
    if (segments.isEmpty) return null;
    final last = segments.last;
    return last.isEmpty ? null : last;
  }

  /// Normalizes address-bar input: trims, adds https:// to bare hosts,
  /// and turns anything that looks like a search query into a DuckDuckGo
  /// search URL. Input that already carries a scheme is returned as-is so
  /// the domain verifier can refuse blocked schemes (javascript:, data:,
  /// file:) instead of silently turning them into a search. Host:port
  /// input (example.com:8080, localhost:8080) is not a scheme and still
  /// gains https://.
  static String normalizeUrl(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return browserHomeUrl;
    // A full scheme:// URL is returned as-is, including blocked schemes,
    // so the domain verifier gets the final say.
    if (trimmed.contains('://')) return trimmed;
    final schemeMatch =
        RegExp(r'^([a-zA-Z][a-zA-Z0-9+.-]*):(.*)$').firstMatch(trimmed);
    if (schemeMatch != null) {
      final scheme = schemeMatch.group(1)!;
      final rest = schemeMatch.group(2)!;
      // host:port or host/path: the part after the colon starts with a
      // digit or a slash, so this is not a scheme at all.
      if (rest.startsWith(RegExp(r'[0-9/]'))) return 'https://$trimmed';
      // A dotted "scheme" is really a host (example.com:foo).
      if (scheme.contains('.')) return 'https://$trimmed';
      return trimmed;
    }
    if (trimmed.contains(' ')) {
      return 'https://duckduckgo.com/?q=${Uri.encodeQueryComponent(trimmed)}';
    }
    // A bare host (has a dot, no spaces) gets https://.
    if (trimmed.contains('.') && !trimmed.contains('/')) {
      return 'https://$trimmed';
    }
    if (trimmed.contains('/') && !trimmed.contains(' ')) {
      final hostPart = trimmed.split('/').first;
      if (hostPart.contains('.')) return 'https://$trimmed';
    }
    return 'https://duckduckgo.com/?q=${Uri.encodeQueryComponent(trimmed)}';
  }

  /// True when [url] looks like a file download: a known file extension,
  /// or an explicit download query parameter.
  static bool looksLikeDownloadUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    final query = uri.queryParameters;
    if (query['download'] == '1' || query['download'] == 'true') {
      return true;
    }
    final segments = uri.pathSegments;
    if (segments.isEmpty) return false;
    final last = segments.last.toLowerCase();
    final dot = last.lastIndexOf('.');
    if (dot <= 0 || dot == last.length - 1) return false;
    final ext = last.substring(dot + 1);
    return downloadExtensions.contains(ext);
  }

  /// Strips path separators and control characters from a file name so a
  /// hostile Content-Disposition or URL can never escape the Downloads dir.
  static String sanitizeFileName(String name) {
    var clean = name
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_')
        .trim();
    // Dot-only names and leading dots could hide files or climb directories.
    while (clean.startsWith('.')) {
      clean = clean.substring(1);
    }
    if (clean.isEmpty) return 'download';
    if (clean.length > 120) clean = clean.substring(0, 120);
    return clean;
  }

  void dispose() {
    BrowserEngineRegistry.unregister(this);
  }
}
