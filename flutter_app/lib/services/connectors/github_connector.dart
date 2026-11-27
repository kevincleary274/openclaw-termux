import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'connector.dart';

/// One GitHub search hit (repository or user).
class GitHubHit {
  final String name;
  final String description;
  final String url;
  final int stars;

  const GitHubHit({
    required this.name,
    required this.description,
    required this.url,
    this.stars = 0,
  });

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'name': name,
      'description': description,
      'url': url,
      'stars': stars,
    };
  }
}

/// Worked example integration: public GitHub API search for repositories
/// and users. No key is required; unauthenticated search is rate limited
/// to 10 requests per minute per IP.
///
/// An optional personal access token raises the limit. The token is
/// stored only in flutter_secure_storage (never logged, never exported)
/// and is sent only to api.github.com.
class GitHubConnector implements Connector {
  static const String apiHost = 'api.github.com';
  static const String tokenStorageKey = 'github_token';
  static const int maxResults = 10;

  final http.Client _client;
  final FlutterSecureStorage _secureStorage;

  GitHubConnector({
    http.Client? client,
    FlutterSecureStorage? secureStorage,
  })  : _client = client ?? http.Client(),
        _secureStorage = secureStorage ?? const FlutterSecureStorage();

  @override
  String get id => 'github';

  @override
  String get name => 'GitHub';

  @override
  String get description =>
      'Search public GitHub repositories and users (optional token for '
      'higher rate limits).';

  @override
  Future<bool> get isConfigured async => true;

  @override
  List<String> get capabilities => ['search', 'read_only'];

  /// Stores a personal access token in secure storage. The token value is
  /// never logged.
  Future<void> setToken(String token) async {
    final trimmed = token.trim();
    if (trimmed.isEmpty) {
      await _secureStorage.delete(key: tokenStorageKey);
    } else {
      await _secureStorage.write(key: tokenStorageKey, value: trimmed);
    }
  }

  Future<void> clearToken() async {
    await _secureStorage.delete(key: tokenStorageKey);
  }

  Future<bool> get hasToken async {
    final token = await _secureStorage.read(key: tokenStorageKey);
    return token != null && token.isNotEmpty;
  }

  /// Input: {'query': String, 'type': 'repositories'|'users'}.
  /// Output data: {'query': String, 'type': String,
  /// 'total_count': int, 'results': List<Map>}.
  @override
  Future<ConnectorResult> execute(Map<String, Object?> input) async {
    final query = (input['query'] as String?)?.trim() ?? '';
    if (query.isEmpty) {
      return const ConnectorResult.failure('Search query must not be empty');
    }
    final type = (input['type'] as String?)?.trim() ?? 'repositories';
    if (type != 'repositories' && type != 'users') {
      return const ConnectorResult.failure(
        'Type must be "repositories" or "users"',
      );
    }
    try {
      final headers = <String, String>{
        'Accept': 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
      };
      final token = await _secureStorage.read(key: tokenStorageKey);
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
      final uri = Uri.https(apiHost, '/search/$type', {
        'q': query,
        'per_page': '$maxResults',
      });
      final response = await _client.get(uri, headers: headers).timeout(
            const Duration(seconds: 15),
          );
      if (response.statusCode == 403) {
        return const ConnectorResult.failure(
          'GitHub rate limit reached. Add a personal token or wait a minute.',
        );
      }
      if (response.statusCode != 200) {
        return ConnectorResult.failure(
          'GitHub search failed with HTTP ${response.statusCode}',
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        return const ConnectorResult.failure(
          'Unexpected GitHub response format',
        );
      }
      final hits = parseResults(decoded, type);
      return ConnectorResult.success(<String, Object?>{
        'query': query,
        'type': type,
        'total_count': decoded['total_count'] as int? ?? hits.length,
        'results': hits.map((h) => h.toMap()).toList(),
      });
    } on FormatException {
      return const ConnectorResult.failure(
        'Could not parse the GitHub response',
      );
    } catch (e) {
      return ConnectorResult.failure('GitHub search failed: $e');
    }
  }

  /// Parses a GitHub search response into hits. Exposed for tests.
  static List<GitHubHit> parseResults(
    Map<String, dynamic> json,
    String type,
  ) {
    final hits = <GitHubHit>[];
    final items = json['items'];
    if (items is! List) return hits;
    for (final item in items) {
      if (hits.length >= maxResults) break;
      if (item is! Map<String, dynamic>) continue;
      if (type == 'users') {
        hits.add(
          GitHubHit(
            name: item['login'] as String? ?? '',
            description: item['type'] as String? ?? '',
            url: item['html_url'] as String? ?? '',
          ),
        );
      } else {
        hits.add(
          GitHubHit(
            name: item['full_name'] as String? ?? '',
            description: item['description'] as String? ?? '',
            url: item['html_url'] as String? ?? '',
            stars: item['stargazers_count'] as int? ?? 0,
          ),
        );
      }
    }
    return hits;
  }
}
