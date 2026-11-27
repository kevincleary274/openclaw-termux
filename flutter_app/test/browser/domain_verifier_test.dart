import 'package:flutter_test/flutter_test.dart';
import 'package:openclaw/services/browser_control/domain_verifier.dart';

void main() {
  group('DomainVerifier.verify valid URLs', () {
    test('valid https is safe', () {
      final verdict = DomainVerifier.verify('https://example.com/path?q=1');
      expect(verdict.isSafe, isTrue);
      expect(verdict.host, 'example.com');
    });

    test('valid https with subdomain is safe', () {
      expect(
        DomainVerifier.verify('https://login.example.com').isSafe,
        isTrue,
      );
    });

    test('valid https with port is safe', () {
      expect(
        DomainVerifier.verify('https://example.com:8443/').isSafe,
        isTrue,
      );
    });

    test('http warns about encryption', () {
      final verdict = DomainVerifier.verify('http://example.com');
      expect(verdict.isWarn, isTrue);
      expect(verdict.reason, contains('not encrypted'));
    });

    test('localhost over http is safe (local gateway)', () {
      expect(DomainVerifier.verify('http://localhost:18789').isSafe, isTrue);
      expect(DomainVerifier.verify('http://127.0.0.1:18789').isSafe, isTrue);
      expect(DomainVerifier.verify('http://127.0.0.1').isSafe, isTrue);
      expect(DomainVerifier.verify('http://[::1]:18789').isSafe, isTrue);
    });
  });

  group('DomainVerifier.verify blocked schemes and malformed URLs', () {
    test('javascript: is blocked', () {
      final verdict = DomainVerifier.verify('javascript:alert(1)');
      expect(verdict.isBlocked, isTrue);
    });

    test('data: is blocked', () {
      expect(DomainVerifier.verify('data:text/html,<h1>x</h1>').isBlocked,
          isTrue);
    });

    test('file: is blocked', () {
      expect(DomainVerifier.verify('file:///etc/passwd').isBlocked, isTrue);
    });

    test('ftp: is blocked', () {
      expect(DomainVerifier.verify('ftp://example.com/file').isBlocked,
          isTrue);
    });

    test('intent: is blocked', () {
      expect(
        DomainVerifier.verify(
          'intent://scan/#Intent;scheme=zxing;end',
        ).isBlocked,
        isTrue,
      );
    });

    test('empty URL is blocked', () {
      expect(DomainVerifier.verify('').isBlocked, isTrue);
      expect(DomainVerifier.verify('   ').isBlocked, isTrue);
    });

    test('URL with whitespace is blocked', () {
      expect(
        DomainVerifier.verify('https://exa mple.com').isBlocked,
        isTrue,
      );
    });

    test('null-byte escape is blocked', () {
      expect(
        DomainVerifier.verify('https://example.com%00.evil.com').isBlocked,
        isTrue,
      );
    });

    test('encoded dots are blocked', () {
      expect(
        DomainVerifier.verify('https://example%2ecom').isBlocked,
        isTrue,
      );
    });

    test('URL without a host is blocked', () {
      expect(DomainVerifier.verify('https:///path-only').isBlocked, isTrue);
    });

    test('userinfo @ trick is blocked', () {
      final verdict =
          DomainVerifier.verify('https://google.com@evil.example');
      expect(verdict.isBlocked, isTrue);
      expect(verdict.reason, contains('@'));
    });
  });

  group('DomainVerifier.verify IP-literal hosts', () {
    test('public IPv4 warns', () {
      final verdict = DomainVerifier.verify('https://8.8.8.8/');
      expect(verdict.isWarn, isTrue);
      expect(verdict.reason, contains('IP address'));
    });

    test('private IPv4 warns', () {
      expect(DomainVerifier.verify('https://192.168.1.1/').isWarn, isTrue);
    });

    test('decimal integer IP warns', () {
      expect(DomainVerifier.verify('https://2130706433/').isWarn, isTrue);
    });

    test('hex integer IP warns', () {
      expect(DomainVerifier.verify('https://0x7f000001/').isWarn, isTrue);
    });

    test('non-loopback IPv6 warns', () {
      expect(DomainVerifier.verify('https://[2001:db8::1]/').isWarn, isTrue);
    });
  });

  group('DomainVerifier.verify punycode and lookalikes', () {
    test('punycode host warns', () {
      final verdict = DomainVerifier.verify('https://xn--pple-43d.com');
      expect(verdict.isWarn, isTrue);
      expect(verdict.reason, contains('punycode'));
    });

    test('non-ASCII host warns', () {
      expect(DomainVerifier.verify('https://exämple.com').isWarn, isTrue);
    });

    test('percent-encoded host warns via verifyUri', () {
      final verdict = DomainVerifier.verifyUri(
        Uri.parse('https://ex%C3%A4mple.com'),
      );
      expect(verdict.isWarn, isTrue);
      expect(verdict.reason, contains('percent-encoded'));
    });

    test('brand as subdomain of another domain warns', () {
      final verdict =
          DomainVerifier.verify('https://paypal.com.evil.example');
      expect(verdict.isWarn, isTrue);
      expect(verdict.reason, contains('paypal'));
    });

    test('brand with separator as subdomain warns', () {
      expect(
        DomainVerifier.verify('https://paypal-login.evil.example').isWarn,
        isTrue,
      );
    });

    test('real brand domain does not warn', () {
      expect(DomainVerifier.verify('https://www.paypal.com').isSafe, isTrue);
      expect(DomainVerifier.verify('https://paypal.com').isSafe, isTrue);
    });

    test('TLD in the middle of the host warns', () {
      final verdict =
          DomainVerifier.verify('https://example.com.evil.example');
      expect(verdict.isWarn, isTrue);
      expect(verdict.reason, contains('middle'));
    });

    test('two-part suffix is not a TLD trick', () {
      expect(DomainVerifier.verify('https://example.co.uk').isSafe, isTrue);
      expect(DomainVerifier.verify('https://example.com.au').isSafe, isTrue);
    });

    test('excessive subdomains warn', () {
      expect(
        DomainVerifier.verify('https://a.b.c.d.e.f.example.com').isWarn,
        isTrue,
      );
    });

    test('a few subdomains do not warn', () {
      expect(
        DomainVerifier.verify('https://a.b.example.com').isSafe,
        isTrue,
      );
    });
  });

  group('DomainVerifier.verify blocklist', () {
    test('seed-phrase host is blocked', () {
      expect(
        DomainVerifier.verify('https://verify-seed-phrase.evil.example')
            .isBlocked,
        isTrue,
      );
    });

    test('free-crypto host is blocked', () {
      expect(
        DomainVerifier.verify('https://free-crypto-giveaway.example')
            .isBlocked,
        isTrue,
      );
    });

    test('wallet-verify host is blocked', () {
      expect(
        DomainVerifier.verify('https://wallet-verify.evil.example')
            .isBlocked,
        isTrue,
      );
    });

    test('ordinary host is not blocklisted', () {
      expect(
        DomainVerifier.verify('https://my-wallet.example').isSafe,
        isTrue,
      );
    });
  });

  group('DomainVerifier.registeredDomain', () {
    test('strips subdomains', () {
      expect(
        DomainVerifier.registeredDomain('login.example.com'),
        'example.com',
      );
      expect(
        DomainVerifier.registeredDomain('a.b.example.com'),
        'example.com',
      );
    });

    test('keeps two-part suffixes together', () {
      expect(
        DomainVerifier.registeredDomain('example.co.uk'),
        'example.co.uk',
      );
      expect(
        DomainVerifier.registeredDomain('shop.example.co.uk'),
        'example.co.uk',
      );
      expect(
        DomainVerifier.registeredDomain('example.com.bd'),
        'example.com.bd',
      );
    });

    test('returns null for IPs, loopback, and bare hosts', () {
      expect(DomainVerifier.registeredDomain('8.8.8.8'), isNull);
      expect(DomainVerifier.registeredDomain('localhost'), isNull);
      expect(DomainVerifier.registeredDomain('127.0.0.1'), isNull);
      expect(DomainVerifier.registeredDomain('example'), isNull);
      expect(DomainVerifier.registeredDomain(''), isNull);
    });

    test('is case-insensitive', () {
      expect(
        DomainVerifier.registeredDomain('LOGIN.Example.COM'),
        'example.com',
      );
    });
  });

  group('DomainVerifier.isSameRegisteredDomain', () {
    test('subdomains of the same domain match', () {
      expect(
        DomainVerifier.isSameRegisteredDomain(
          'login.example.com',
          'example.com',
        ),
        isTrue,
      );
      expect(
        DomainVerifier.isSameRegisteredDomain(
          'a.example.com',
          'b.example.com',
        ),
        isTrue,
      );
    });

    test('lookalike domains do not match', () {
      expect(
        DomainVerifier.isSameRegisteredDomain(
          'evil-example.com',
          'example.com',
        ),
        isFalse,
      );
      expect(
        DomainVerifier.isSameRegisteredDomain(
          'example.com.evil.com',
          'example.com',
        ),
        isFalse,
      );
      expect(
        DomainVerifier.isSameRegisteredDomain(
          'example.org',
          'example.com',
        ),
        isFalse,
      );
    });

    test('IP literals only match themselves', () {
      expect(
        DomainVerifier.isSameRegisteredDomain('8.8.8.8', '8.8.8.8'),
        isTrue,
      );
      expect(
        DomainVerifier.isSameRegisteredDomain('8.8.8.8', '8.8.4.4'),
        isFalse,
      );
    });
  });

  group('DomainVerifier.isIpLiteral', () {
    test('detects IPv4, IPv6, and numeric forms', () {
      expect(DomainVerifier.isIpLiteral('8.8.8.8'), isTrue);
      expect(DomainVerifier.isIpLiteral('2001:db8::1'), isTrue);
      expect(DomainVerifier.isIpLiteral('2130706433'), isTrue);
      expect(DomainVerifier.isIpLiteral('0x7f000001'), isTrue);
      expect(DomainVerifier.isIpLiteral('127.1'), isTrue);
    });

    test('rejects domain names', () {
      expect(DomainVerifier.isIpLiteral('example.com'), isFalse);
      expect(DomainVerifier.isIpLiteral('8x8.example'), isFalse);
      expect(DomainVerifier.isIpLiteral(''), isFalse);
    });

    test('rejects out-of-range quads', () {
      expect(DomainVerifier.isIpLiteral('999.1.1.1'), isFalse);
    });
  });

  group('DomainVerifier.isLoopbackHost', () {
    test('detects loopback forms', () {
      expect(DomainVerifier.isLoopbackHost('localhost'), isTrue);
      expect(DomainVerifier.isLoopbackHost('127.0.0.1'), isTrue);
      expect(DomainVerifier.isLoopbackHost('127.0.0.2'), isTrue);
      expect(DomainVerifier.isLoopbackHost('::1'), isTrue);
      expect(DomainVerifier.isLoopbackHost('[::1]'), isTrue);
    });

    test('rejects non-loopback hosts', () {
      expect(DomainVerifier.isLoopbackHost('128.0.0.1'), isFalse);
      expect(DomainVerifier.isLoopbackHost('example.com'), isFalse);
      expect(DomainVerifier.isLoopbackHost('127.0.0'), isFalse);
    });
  });
}
