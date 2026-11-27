import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:openclaw/services/snapshot_redaction.dart';

void main() {
  group('redactSnapshotConfig', () {
    const fakeConfig = '''
{
  "gateway": {
    "port": 18789,
    "mode": "local",
    "auth": {
      "mode": "token",
      "token": "SECRET-GATEWAY-TOKEN-0123456789abcdef"
    },
    "nodes": {
      "commands": {
        "allow": ["camera.snap", "battery.status"]
      }
    }
  },
  "models": {
    "providers": {
      "anthropic": {
        "apiKey": "sk-ant-FAKE-KEY-1111",
        "model": "claude-sonnet-4-5"
      },
      "openai": {
        "apiKey": "sk-FAKE-KEY-2222",
        "model": "gpt-5"
      },
      "ollama": {
        "baseUrl": "http://127.0.0.1:11434",
        "model": "llama3"
      }
    }
  }
}
''';

    test('removes the gateway auth token and every provider apiKey', () {
      final redacted = redactSnapshotConfig(fakeConfig);
      expect(redacted, isNot(contains('SECRET-GATEWAY-TOKEN')));
      expect(redacted, isNot(contains('sk-ant-FAKE-KEY-1111')));
      expect(redacted, isNot(contains('sk-FAKE-KEY-2222')));
      expect(redacted, isNot(contains('apiKey')));
      // The auth map keeps its (non-secret) mode, but no token key.
      final config = jsonDecode(redacted) as Map<String, dynamic>;
      final auth =
          (config['gateway'] as Map<String, dynamic>)['auth']
              as Map<String, dynamic>;
      expect(auth.containsKey('token'), isFalse);
    });

    test('keeps non-secret config intact', () {
      final redacted = redactSnapshotConfig(fakeConfig);
      final config = jsonDecode(redacted) as Map<String, dynamic>;
      final gateway = config['gateway'] as Map<String, dynamic>;
      expect(gateway['port'], 18789);
      expect(gateway['mode'], 'local');
      expect((gateway['auth'] as Map<String, dynamic>)['mode'], 'token');
      final nodes = gateway['nodes'] as Map<String, dynamic>;
      expect(
        (nodes['commands'] as Map<String, dynamic>)['allow'],
        ['camera.snap', 'battery.status'],
      );
      final providers =
          (config['models'] as Map<String, dynamic>)['providers']
              as Map<String, dynamic>;
      expect(
        (providers['anthropic'] as Map<String, dynamic>)['model'],
        'claude-sonnet-4-5',
      );
      expect(
        (providers['openai'] as Map<String, dynamic>)['model'],
        'gpt-5',
      );
      expect(
        (providers['ollama'] as Map<String, dynamic>)['baseUrl'],
        'http://127.0.0.1:11434',
      );
    });

    test('removes a gateway auth password too', () {
      const withPassword =
          '{"gateway": {"auth": {"mode": "password", "password": "hunter2"}}}';
      final redacted = redactSnapshotConfig(withPassword);
      expect(redacted, isNot(contains('hunter2')));
      final config = jsonDecode(redacted) as Map<String, dynamic>;
      final auth =
          (config['gateway'] as Map<String, dynamic>)['auth']
              as Map<String, dynamic>;
      expect(auth.containsKey('password'), isFalse);
      expect(auth['mode'], 'password');
    });

    test('leaves a config without secrets unchanged in content', () {
      const clean =
          '{"gateway": {"port": 19000}, "models": {"providers": {}}}';
      final redacted = redactSnapshotConfig(clean);
      expect(jsonDecode(redacted), jsonDecode(clean));
    });

    test('fails closed on invalid or empty input', () {
      expect(redactSnapshotConfig(''), '{}');
      expect(redactSnapshotConfig('   '), '{}');
      expect(redactSnapshotConfig('not json at all'), '{}');
      expect(redactSnapshotConfig('{"token": "abc"'), '{}');
      expect(redactSnapshotConfig('[1, 2, 3]'), '{}');
    });
  });
}
