import 'dart:convert';

/// Redacts credentials from an openclaw.json config string before it is
/// written into a snapshot.
///
/// Snapshots land in shared storage ($sdcard/Download) where any app with
/// storage access can read them, so they must never contain secrets. The
/// raw openclaw.json holds the gateway auth token
/// (`gateway.auth.token`) and every provider API key
/// (`models.providers.<name>.apiKey`).
///
/// This function strips exactly those secret fields and keeps all other
/// config (ports, model choices, node policy, provider base URLs) so a
/// restored snapshot still describes the setup. Restoring a redacted
/// snapshot means re-entering the gateway token and provider keys; that
/// is the price of not leaking them, and the snapshot note says so.
///
/// Invalid or empty input returns '{}' rather than passing the input
/// through: an unparsable blob might still contain a token, and failing
/// closed is the only safe choice.
String redactSnapshotConfig(String openclawJson) {
  if (openclawJson.trim().isEmpty) return '{}';
  Object? decoded;
  try {
    decoded = jsonDecode(openclawJson);
  } catch (_) {
    return '{}';
  }
  if (decoded is! Map<String, dynamic>) return '{}';

  // Deep-copy so the caller's parsed config is never mutated.
  final config =
      jsonDecode(jsonEncode(decoded)) as Map<String, dynamic>;

  // Gateway auth: the token (and a password, if auth mode is password)
  // are credentials. The auth mode itself is not secret and is kept.
  final gateway = config['gateway'];
  if (gateway is Map<String, dynamic>) {
    final auth = gateway['auth'];
    if (auth is Map<String, dynamic>) {
      auth.remove('token');
      auth.remove('password');
    }
  }

  // Provider API keys: every provider entry may carry an apiKey.
  final models = config['models'];
  if (models is Map<String, dynamic>) {
    final providers = models['providers'];
    if (providers is Map<String, dynamic>) {
      for (final entry in providers.values) {
        if (entry is Map<String, dynamic>) {
          entry.remove('apiKey');
        }
      }
    }
  }

  return jsonEncode(config);
}
