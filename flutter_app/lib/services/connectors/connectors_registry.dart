import 'connector.dart';
import 'github_connector.dart';
import 'web_search_connector.dart';

/// Registry of available connectors. The app registers the built-ins at
/// startup; new connectors register themselves here the same way.
///
/// The registry holds no state beyond the connector list, so it is safe
/// to create fresh instances in tests.
class ConnectorsRegistry {
  final Map<String, Connector> _connectors = {};

  ConnectorsRegistry();

  /// A registry pre-loaded with the built-in connectors.
  factory ConnectorsRegistry.withBuiltIns() {
    final registry = ConnectorsRegistry();
    registry.register(WebSearchConnector());
    registry.register(GitHubConnector());
    return registry;
  }

  void register(Connector connector) {
    _connectors[connector.id] = connector;
  }

  void unregister(String id) {
    _connectors.remove(id);
  }

  Connector? get(String id) => _connectors[id];

  List<Connector> listAll() => _connectors.values.toList(growable: false);

  List<String> listIds() => _connectors.keys.toList(growable: false);

  bool contains(String id) => _connectors.containsKey(id);

  /// Runs the connector with [id], or returns a failure result when no
  /// such connector is registered.
  Future<ConnectorResult> execute(
    String id,
    Map<String, Object?> input,
  ) async {
    final connector = _connectors[id];
    if (connector == null) {
      return ConnectorResult.failure('Unknown connector: $id');
    }
    return connector.execute(input);
  }
}
