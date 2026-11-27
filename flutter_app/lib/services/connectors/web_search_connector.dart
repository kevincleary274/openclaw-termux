import 'dart:convert';
import 'package:http/http.dart' as http;
import 'connector.dart';

/// One web search hit.
class WebSearchHit {
  final String title;
  final String snippet;
  final String url;

  const WebSearchHit({
    required this.title,
    required this.snippet,
    required this.url,
  });

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'title': title,
      'snippet': snippet,
      'url': url,
    };
  }
}

/// Built-in web search using the DuckDuckGo Instant Answer API.
/// No API key required. The API returns an instant answer plus related
/// topics; it is not a full web index, so results are brief by design.
/// Returns up to [maxResults] hits.
class WebSearchConnector implements Connector {
  static const String apiHost = 'api.duckduckgo.com';
  static const int maxResults = 8;

  final http.Client _client;

  WebSearchConnector({http.Client? client})
      : _client = client ?? http.Client();

  @override
  String get id => 'web_search';

  @override
  String get name => 'Web Search';

  @override
  String get description =>
      'Search the web via DuckDuckGo Instant Answers (no API key).';

  @override
  Future<bool> get isConfigured async => true;

  @override
  List<String> get capabilities => ['search', 'read_only'];

  /// Input: {'query': String}. Output data: {'query': String,
  /// 'abstract': String, 'results': List<Map>}.
  @override
  Future<ConnectorResult> execute(Map<String, Object?> input) async {
    final query = (input['query'] as String?)?.trim() ?? '';
    if (query.isEmpty) {
      return const ConnectorResult.failure('Search query must not be empty');
    }
    try {
      final uri = Uri.https(apiHost, '/', {
        'q': query,
        'format': 'json',
        'no_html': '1',
        'skip_disambig': '1',
      });
      final response = await _client.get(uri).timeout(
            const Duration(seconds: 15),
          );
      if (response.statusCode != 200) {
        return ConnectorResult.failure(
          'Search failed with HTTP ${response.statusCode}',
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        return const ConnectorResult.failure(
          'Unexpected search response format',
        );
      }
      final hits = parseResults(decoded);
      return ConnectorResult.success(<String, Object?>{
        'query': query,
        'abstract': decoded['AbstractText'] as String? ?? '',
        'results': hits.map((h) => h.toMap()).toList(),
      });
    } on FormatException {
      return const ConnectorResult.failure(
        'Could not parse the search response',
      );
    } catch (e) {
      return ConnectorResult.failure('Search failed: $e');
    }
  }

  /// Parses DuckDuckGo Instant Answer JSON into hits. Exposed for tests.
  /// RelatedTopics may nest groups with a 'Topics' list; both shapes are
  /// handled.
  static List<WebSearchHit> parseResults(Map<String, dynamic> json) {
    final hits = <WebSearchHit>[];
    final abstractText = json['AbstractText'] as String? ?? '';
    final abstractUrl = json['AbstractURL'] as String? ?? '';
    if (abstractText.isNotEmpty) {
      hits.add(
        WebSearchHit(
          title: json['Heading'] as String? ?? 'Answer',
          snippet: abstractText,
          url: abstractUrl,
        ),
      );
    }
    final topics = json['RelatedTopics'];
    if (topics is List) {
      for (final topic in topics) {
        if (hits.length >= maxResults) break;
        if (topic is! Map<String, dynamic>) continue;
        final nested = topic['Topics'];
        if (nested is List) {
          for (final child in nested) {
            if (hits.length >= maxResults) break;
            if (child is Map<String, dynamic>) {
              final hit = _hitFromTopic(child);
              if (hit != null) hits.add(hit);
            }
          }
        } else {
          final hit = _hitFromTopic(topic);
          if (hit != null) hits.add(hit);
        }
      }
    }
    return hits;
  }

  static WebSearchHit? _hitFromTopic(Map<String, dynamic> topic) {
    final text = topic['Text'] as String? ?? '';
    final url = topic['FirstURL'] as String? ?? '';
    if (text.isEmpty) return null;
    final dashIndex = text.indexOf(' - ');
    final title =
        dashIndex > 0 ? text.substring(0, dashIndex) : text;
    final snippet =
        dashIndex > 0 ? text.substring(dashIndex + 3) : text;
    return WebSearchHit(title: title, snippet: snippet, url: url);
  }
}
