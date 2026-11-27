import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openclaw/services/connectors/connector.dart';
import 'package:openclaw/services/connectors/connectors_registry.dart';
import 'package:openclaw/services/connectors/github_connector.dart';
import 'package:openclaw/services/connectors/web_search_connector.dart';

const String _secureStorageChannel =
    'plugins.it_nomads.com/flutter_secure_storage';

/// In-memory stand-in for flutter_secure_storage, wired through the
/// method channel so GitHubConnector can be tested without a device.
class _SecureStorageMock {
  final Map<String, String> values = {};

  void install() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel(_secureStorageChannel),
      (MethodCall call) async {
        final args = call.arguments as Map? ?? {};
        final key = args['key'] as String?;
        switch (call.method) {
          case 'read':
            return values[key];
          case 'write':
            if (key != null) {
              values[key] = args['value'] as String? ?? '';
            }
            return null;
          case 'delete':
            values.remove(key);
            return null;
          default:
            return null;
        }
      },
    );
  }
}

class _EchoConnector implements Connector {
  @override
  String get id => 'echo';

  @override
  String get name => 'Echo';

  @override
  String get description => 'Echoes its input back for tests.';

  @override
  Future<bool> get isConfigured async => true;

  @override
  List<String> get capabilities => ['test'];

  @override
  Future<ConnectorResult> execute(Map<String, Object?> input) async {
    return ConnectorResult.success(Map<String, Object?>.from(input));
  }
}

const String _duckResponse = '''
{
  "Heading": "Flutter",
  "AbstractText": "Flutter is an open-source UI framework by Google.",
  "AbstractURL": "https://flutter.dev",
  "RelatedTopics": [
    {
      "Text": "Dart - Dart is the programming language for Flutter",
      "FirstURL": "https://dart.dev"
    },
    {
      "Name": "Frameworks",
      "Topics": [
        {
          "Text": "React Native - A framework by Meta",
          "FirstURL": "https://reactnative.dev"
        }
      ]
    },
    {
      "Text": "",
      "FirstURL": "https://empty.example"
    }
  ]
}
''';

const String _githubReposResponse = '''
{
  "total_count": 2,
  "items": [
    {
      "full_name": "flutter/flutter",
      "description": "Flutter makes it easy and fast to build beautiful apps.",
      "html_url": "https://github.com/flutter/flutter",
      "stargazers_count": 160000
    },
    {
      "full_name": "dart-lang/sdk",
      "description": "The Dart SDK",
      "html_url": "https://github.com/dart-lang/sdk",
      "stargazers_count": 9000
    }
  ]
}
''';

const String _githubUsersResponse = '''
{
  "total_count": 1,
  "items": [
    {
      "login": "octocat",
      "type": "User",
      "html_url": "https://github.com/octocat"
    }
  ]
}
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final secureStorage = _SecureStorageMock();
  secureStorage.install();

  setUp(() {
    secureStorage.values.clear();
  });

  group('WebSearchConnector', () {
    test('parses abstract and related topics', () {
      final hits = WebSearchConnector.parseResults(
        jsonDecode(_duckResponse) as Map<String, dynamic>,
      );
      expect(hits.length, 3);
      expect(hits.first.title, 'Flutter');
      expect(hits.first.snippet, contains('open-source UI framework'));
      expect(hits[1].title, 'Dart');
      expect(hits[1].url, 'https://dart.dev');
      // Nested group topics are flattened.
      expect(hits[2].title, 'React Native');
    });

    test('parseResults handles empty response', () {
      expect(WebSearchConnector.parseResults({}), isEmpty);
      expect(
        WebSearchConnector.parseResults({'RelatedTopics': 'not a list'}),
        isEmpty,
      );
    });

    test('execute returns hits on success', () async {
      var requestedUrl = '';
      final client = MockClient((request) async {
        requestedUrl = request.url.toString();
        return http.Response(_duckResponse, 200);
      });
      final connector = WebSearchConnector(client: client);
      final result = await connector.execute({'query': 'flutter'});

      expect(result.success, isTrue);
      expect(result.data['query'], 'flutter');
      expect(
        result.data['abstract'],
        contains('open-source UI framework'),
      );
      final results = result.data['results'] as List;
      expect(results.length, 3);
      expect(requestedUrl, contains('api.duckduckgo.com'));
      expect(requestedUrl, contains('q=flutter'));
      expect(requestedUrl, contains('format=json'));
    });

    test('execute rejects empty query', () async {
      final connector = WebSearchConnector(
        client: MockClient((_) async => http.Response('', 200)),
      );
      final result = await connector.execute({'query': '   '});
      expect(result.success, isFalse);
      expect(result.error, contains('must not be empty'));
    });

    test('execute reports HTTP errors without throwing', () async {
      final connector = WebSearchConnector(
        client: MockClient((_) async => http.Response('bad', 500)),
      );
      final result = await connector.execute({'query': 'flutter'});
      expect(result.success, isFalse);
      expect(result.error, contains('500'));
    });

    test('execute reports bad JSON without throwing', () async {
      final connector = WebSearchConnector(
        client: MockClient((_) async => http.Response('not json', 200)),
      );
      final result = await connector.execute({'query': 'flutter'});
      expect(result.success, isFalse);
    });

    test('isConfigured is true (no key needed)', () async {
      final connector = WebSearchConnector(
        client: MockClient((_) async => http.Response('', 200)),
      );
      expect(await connector.isConfigured, isTrue);
      expect(connector.capabilities, contains('read_only'));
    });
  });

  group('GitHubConnector', () {
    test('parses repository results', () {
      final hits = GitHubConnector.parseResults(
        jsonDecode(_githubReposResponse) as Map<String, dynamic>,
        'repositories',
      );
      expect(hits.length, 2);
      expect(hits.first.name, 'flutter/flutter');
      expect(hits.first.stars, 160000);
      expect(hits.last.url, 'https://github.com/dart-lang/sdk');
    });

    test('parses user results', () {
      final hits = GitHubConnector.parseResults(
        jsonDecode(_githubUsersResponse) as Map<String, dynamic>,
        'users',
      );
      expect(hits.length, 1);
      expect(hits.first.name, 'octocat');
      expect(hits.first.description, 'User');
    });

    test('execute searches repositories without a token', () async {
      Map<String, String>? seenHeaders;
      final client = MockClient((request) async {
        seenHeaders = request.headers;
        return http.Response(_githubReposResponse, 200);
      });
      final connector = GitHubConnector(client: client);
      final result = await connector.execute({'query': 'flutter'});

      expect(result.success, isTrue);
      expect(result.data['type'], 'repositories');
      expect(result.data['total_count'], 2);
      final results = result.data['results'] as List;
      expect(results.length, 2);
      expect(seenHeaders, isNotNull);
      expect(seenHeaders!['Authorization'], isNull);
    });

    test('execute sends the stored token when present', () async {
      Map<String, String>? seenHeaders;
      final client = MockClient((request) async {
        seenHeaders = request.headers;
        return http.Response(_githubReposResponse, 200);
      });
      final connector = GitHubConnector(client: client);
      await connector.setToken('ghp_test_token');
      expect(await connector.hasToken, isTrue);

      final result = await connector.execute({'query': 'flutter'});
      expect(result.success, isTrue);
      expect(seenHeaders!['Authorization'], 'Bearer ghp_test_token');

      await connector.clearToken();
      expect(await connector.hasToken, isFalse);
    });

    test('execute searches users when type is users', () async {
      String? seenPath;
      final client = MockClient((request) async {
        seenPath = request.url.path;
        return http.Response(_githubUsersResponse, 200);
      });
      final connector = GitHubConnector(client: client);
      final result = await connector.execute({
        'query': 'octocat',
        'type': 'users',
      });
      expect(result.success, isTrue);
      expect(seenPath, '/search/users');
      final results = result.data['results'] as List;
      expect(results.first['name'], 'octocat');
    });

    test('execute rejects bad type and empty query', () async {
      final connector = GitHubConnector(
        client: MockClient((_) async => http.Response('', 200)),
      );
      final badType = await connector.execute({
        'query': 'x',
        'type': 'issues',
      });
      expect(badType.success, isFalse);
      final empty = await connector.execute({'query': ''});
      expect(empty.success, isFalse);
    });

    test('execute explains rate limiting on 403', () async {
      final connector = GitHubConnector(
        client: MockClient((_) async => http.Response('limited', 403)),
      );
      final result = await connector.execute({'query': 'flutter'});
      expect(result.success, isFalse);
      expect(result.error, contains('rate limit'));
    });
  });

  group('ConnectorsRegistry', () {
    test('withBuiltIns registers web search and GitHub', () {
      final registry = ConnectorsRegistry.withBuiltIns();
      expect(registry.contains('web_search'), isTrue);
      expect(registry.contains('github'), isTrue);
      expect(registry.listIds().length, 2);
      expect(registry.get('web_search'), isA<WebSearchConnector>());
      expect(registry.get('github'), isA<GitHubConnector>());
    });

    test('register/get/unregister round-trip', () {
      final registry = ConnectorsRegistry();
      expect(registry.listAll(), isEmpty);
      registry.register(_EchoConnector());
      expect(registry.contains('echo'), isTrue);
      expect(registry.get('echo')!.name, 'Echo');
      registry.unregister('echo');
      expect(registry.contains('echo'), isFalse);
    });

    test('register replaces a connector with the same id', () {
      final registry = ConnectorsRegistry();
      registry.register(_EchoConnector());
      registry.register(_EchoConnector());
      expect(registry.listAll().length, 1);
    });

    test('execute routes to the connector', () async {
      final registry = ConnectorsRegistry();
      registry.register(_EchoConnector());
      final result = await registry.execute('echo', {'ping': 'pong'});
      expect(result.success, isTrue);
      expect(result.data['ping'], 'pong');
    });

    test('execute of unknown connector fails gracefully', () async {
      final registry = ConnectorsRegistry();
      final result = await registry.execute('nope', {});
      expect(result.success, isFalse);
      expect(result.error, contains('Unknown connector'));
    });
  });
}
