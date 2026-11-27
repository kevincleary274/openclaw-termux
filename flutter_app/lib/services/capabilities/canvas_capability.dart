import 'dart:convert';
import 'dart:typed_data';

import '../../models/node_frame.dart';
import '../browser_control/browser_engine.dart';
import '../browser_control/domain_verifier.dart';
import 'capability_handler.dart';

/// Canvas capability: drives the in-app browser WebView from the gateway.
///
/// Commands (registered as `canvas.navigate`, `canvas.eval`,
/// `canvas.snapshot` by NodeProvider):
///
/// - `navigate` {url}: loads a URL in the browser engine. The URL is
///   verified first; blocked domains are refused with DOMAIN_BLOCKED.
/// - `eval` {script}: evaluates JavaScript in the current page and returns
///   the result. The result is converted to a JSON-safe value.
/// - `snapshot`: captures a PNG screenshot of the current page and returns
///   it base64-encoded. Returns SNAPSHOT_UNSUPPORTED until the native
///   capture channel lands (webview_flutter 4.14.1 has no screenshot API).
///
/// The engine comes from constructor injection (tests) or from
/// [BrowserEngineRegistry] (production, registered by BrowserProvider when
/// the browser screen starts). When no engine is available the commands
/// return CANVAS_UNAVAILABLE instead of faking success.
///
/// Permission model: no Android runtime permission is needed for a
/// WebView, so check/request always return true, matching the previous
/// stub and the battery capability. The safety gate here is domain
/// verification on navigate, not an OS permission.
class CanvasCapability extends CapabilityHandler {
  final BrowserEngineInterface? _injectedEngine;

  CanvasCapability({BrowserEngineInterface? engine})
      : _injectedEngine = engine;

  @override
  String get name => 'canvas';

  @override
  List<String> get commands => ['navigate', 'eval', 'snapshot'];

  @override
  Future<bool> checkPermission() async => true;

  @override
  Future<bool> requestPermission() async => true;

  BrowserEngineInterface? get _engine =>
      _injectedEngine ?? BrowserEngineRegistry.current;

  @override
  Future<NodeFrame> handle(String command, Map<String, dynamic> params) async {
    // NodeService dispatches the full dotted name (canvas.navigate);
    // accept the bare name too so direct callers keep working.
    final short = command.startsWith('$name.')
        ? command.substring(name.length + 1)
        : command;
    switch (short) {
      case 'navigate':
        return _navigate(params);
      case 'eval':
        return _eval(params);
      case 'snapshot':
        return _snapshot();
      default:
        return NodeFrame.response('', error: {
          'code': 'UNKNOWN_COMMAND',
          'message': 'Unknown canvas command: $command',
        });
    }
  }

  NodeFrame _noEngine() {
    return NodeFrame.response('', error: {
      'code': 'CANVAS_UNAVAILABLE',
      'message':
          'No browser engine is running. Open the browser screen first so '
          'the WebView exists, then retry the canvas command.',
    });
  }

  Future<NodeFrame> _navigate(Map<String, dynamic> params) async {
    final rawUrl = params['url'];
    if (rawUrl is! String || rawUrl.trim().isEmpty) {
      return NodeFrame.response('', error: {
        'code': 'INVALID_PARAMS',
        'message': 'canvas.navigate needs a "url" string parameter',
      });
    }
    final url = BrowserEngine.normalizeUrl(rawUrl);
    final verdict = DomainVerifier.verify(url);
    if (verdict.isBlocked) {
      return NodeFrame.response('', error: {
        'code': 'DOMAIN_BLOCKED',
        'message': verdict.reason ?? 'Blocked domain',
      });
    }
    final engine = _engine;
    if (engine == null || !engine.isReady) return _noEngine();
    try {
      await engine.navigate(url);
      final title = await engine.currentTitle;
      return NodeFrame.response('', payload: {
        'url': engine.currentUrlSync ?? url,
        'title': title ?? '',
        if (verdict.isWarn) 'warning': verdict.reason,
      });
    } on BrowserBlockedException catch (e) {
      return NodeFrame.response('', error: {
        'code': 'DOMAIN_BLOCKED',
        'message': e.reason,
      });
    } catch (e) {
      return NodeFrame.response('', error: {
        'code': 'CANVAS_ERROR',
        'message': '$e',
      });
    }
  }

  Future<NodeFrame> _eval(Map<String, dynamic> params) async {
    final script = params['script'] ?? params['js'];
    if (script is! String || script.isEmpty) {
      return NodeFrame.response('', error: {
        'code': 'INVALID_PARAMS',
        'message': 'canvas.eval needs a "script" string parameter',
      });
    }
    final engine = _engine;
    if (engine == null || !engine.isReady) return _noEngine();
    try {
      final result = await engine.evaluateJavaScript(script);
      return NodeFrame.response('', payload: {
        'result': _jsonSafe(result),
        'url': engine.currentUrlSync ?? '',
      });
    } catch (e) {
      return NodeFrame.response('', error: {
        'code': 'CANVAS_ERROR',
        'message': '$e',
      });
    }
  }

  Future<NodeFrame> _snapshot() async {
    final engine = _engine;
    if (engine == null || !engine.isReady) return _noEngine();
    try {
      final Uint8List bytes = await engine.takeScreenshot();
      return NodeFrame.response('', payload: {
        'base64': base64Encode(bytes),
        'format': 'png',
        'url': engine.currentUrlSync ?? '',
      });
    } on BrowserScreenshotUnsupported {
      return NodeFrame.response('', error: {
        'code': 'SNAPSHOT_UNSUPPORTED',
        'message':
            'WebView screenshot capture failed: the native channel did not '
            'return pixels. Open the browser first and try again; the '
            'channel is unverified until a device pass '
            '(see WebViewScreenshot.kt).',
      });
    } catch (e) {
      return NodeFrame.response('', error: {
        'code': 'CANVAS_ERROR',
        'message': '$e',
      });
    }
  }

  /// Converts a JS evaluation result into a JSON-safe value for the node
  /// frame payload. Primitives pass through; anything else becomes its
  /// string form so the frame always encodes.
  static Object? _jsonSafe(Object? value) {
    if (value == null ||
        value is String ||
        value is num ||
        value is bool) {
      return value;
    }
    if (value is Map) {
      final out = <String, dynamic>{};
      value.forEach((key, entry) {
        out[key.toString()] = _jsonSafe(entry);
      });
      return out;
    }
    if (value is List) {
      return value.map(_jsonSafe).toList();
    }
    return value.toString();
  }
}
