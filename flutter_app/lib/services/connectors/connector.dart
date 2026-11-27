/// Result of one connector execution. Connectors never throw for
/// expected failures (network error, bad input, API error); they return a
/// failed [ConnectorResult] instead so the UI can show the message.
class ConnectorResult {
  final bool success;
  final Map<String, Object?> data;
  final String? error;

  const ConnectorResult.success(this.data)
      : success = true,
        error = null;

  const ConnectorResult.failure(this.error)
      : success = false,
        data = const {};
}

/// A connector is one external capability the agent can call: web search,
/// GitHub, and anything added later. Connectors are read-only by default;
/// a connector that writes somewhere must say so in its description and
/// capabilities.
abstract class Connector {
  /// Stable id, e.g. 'web_search'. Used as the registry key.
  String get id;

  /// Human-readable name shown in the UI.
  String get name;

  /// One-line description shown in the UI.
  String get description;

  /// True when the connector is ready to use (no missing config).
  /// Keyless connectors return true immediately.
  Future<bool> get isConfigured;

  /// Capability strings, e.g. ['search', 'read_only'].
  List<String> get capabilities;

  /// Runs the connector. [input] keys are connector-specific; see each
  /// connector's docs. Never throws for expected failures.
  Future<ConnectorResult> execute(Map<String, Object?> input);
}
