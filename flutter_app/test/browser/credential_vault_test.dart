import 'package:flutter_test/flutter_test.dart';
import 'package:openclaw/services/browser_control/credential_vault.dart';

class FakeSecureStorageBackend implements SecureStorageBackend {
  final Map<String, String> entries = {};

  @override
  Future<void> write({required String key, required String value}) async {
    entries[key] = value;
  }

  @override
  Future<String?> read({required String key}) async => entries[key];

  @override
  Future<void> delete({required String key}) async {
    entries.remove(key);
  }

  @override
  Future<Map<String, String>> readAll() async =>
      Map<String, String>.from(entries);

  @override
  Future<void> deleteAll() async {
    entries.clear();
  }
}

void main() {
  group('CredentialVault save and exact-domain retrieval', () {
    late FakeSecureStorageBackend backend;
    late CredentialVault vault;

    setUp(() {
      backend = FakeSecureStorageBackend();
      vault = CredentialVault(backend: backend);
    });

    test('saves and retrieves a login for the exact domain', () async {
      await vault.saveLogin(
        domain: 'example.com',
        username: 'user@example.com',
        password: 's3cret',
      );
      final login =
          await vault.getLoginForUrl('https://example.com/login');
      expect(login, isNotNull);
      expect(login!.domain, 'example.com');
      expect(login.username, 'user@example.com');
      expect(login.password, 's3cret');
    });

    test('subdomains of the same registered domain match', () async {
      await vault.saveLogin(
        domain: 'example.com',
        username: 'u',
        password: 'p',
      );
      expect(
        await vault.getLoginForUrl('https://login.example.com/'),
        isNotNull,
      );
      expect(
        await vault.getLoginForUrl('https://a.b.example.com/'),
        isNotNull,
      );
    });

    test('a different registered domain never matches', () async {
      await vault.saveLogin(
        domain: 'example.com',
        username: 'u',
        password: 'p',
      );
      expect(
        await vault.getLoginForUrl('https://other.example/'),
        isNull,
      );
      expect(
        await vault.getLoginForUrl('https://example.org/'),
        isNull,
      );
    });

    test('lookalike domains never match', () async {
      await vault.saveLogin(
        domain: 'example.com',
        username: 'u',
        password: 'p',
      );
      expect(
        await vault.getLoginForUrl('https://evil-example.com/'),
        isNull,
      );
      expect(
        await vault.getLoginForUrl('https://example.com.evil.com/'),
        isNull,
      );
      expect(
        await vault.getLoginForUrl('https://example.com@evil.com/'),
        isNull,
      );
    });

    test('blocked domains never return a login', () async {
      await vault.saveLogin(
        domain: 'evil.example',
        username: 'u',
        password: 'p',
      );
      expect(
        await vault.getLoginForUrl('javascript:alert(1)'),
        isNull,
      );
      expect(
        await vault.getLoginForUrl(
          'https://verify-seed-phrase.evil.example',
        ),
        isNull,
      );
    });

    test('two-part suffix domains match on the full suffix', () async {
      await vault.saveLogin(
        domain: 'example.co.uk',
        username: 'u',
        password: 'p',
      );
      expect(
        await vault.getLoginForUrl('https://shop.example.co.uk/'),
        isNotNull,
      );
      expect(
        await vault.getLoginForUrl('https://example.co.uk.evil.com/'),
        isNull,
      );
    });

    test('domain keys are normalized to lowercase', () async {
      await vault.saveLogin(
        domain: 'Example.COM',
        username: 'u',
        password: 'p',
      );
      expect(
        await vault.getLoginForUrl('https://example.com/'),
        isNotNull,
      );
      expect(await vault.listDomains(), ['example.com']);
    });

    test('overwriting a login replaces the old one', () async {
      await vault.saveLogin(domain: 'example.com', username: 'u1', password: 'p1');
      await vault.saveLogin(domain: 'example.com', username: 'u2', password: 'p2');
      final login =
          await vault.getLoginForUrl('https://example.com/');
      expect(login!.username, 'u2');
      expect(login.password, 'p2');
      expect(await vault.listDomains(), ['example.com']);
    });
  });

  group('CredentialVault.canFill', () {
    late CredentialVault vault;

    setUp(() async {
      vault = CredentialVault(backend: FakeSecureStorageBackend());
      await vault.saveLogin(
        domain: 'example.com',
        username: 'u',
        password: 'p',
      );
    });

    test('allows an exact registered-domain match', () async {
      expect(
        await vault.canFill(
          storedDomain: 'example.com',
          currentUrl: 'https://login.example.com/signin',
        ),
        isTrue,
      );
    });

    test('refuses a mismatched domain', () async {
      expect(
        await vault.canFill(
          storedDomain: 'example.com',
          currentUrl: 'https://evil-example.com/',
        ),
        isFalse,
      );
    });

    test('refuses a blocked domain', () async {
      expect(
        await vault.canFill(
          storedDomain: 'example.com',
          currentUrl: 'javascript:alert(1)',
        ),
        isFalse,
      );
    });

    test('refuses a payment URL', () async {
      expect(
        await vault.canFill(
          storedDomain: 'example.com',
          currentUrl: 'https://example.com/checkout',
        ),
        isFalse,
      );
    });

    test('refuses when page text signals a payment form', () async {
      expect(
        await vault.canFill(
          storedDomain: 'example.com',
          currentUrl: 'https://example.com/account',
          pageText: 'Enter your card number and expiry date',
        ),
        isFalse,
      );
    });
  });

  group('CredentialVault payment-page refusal', () {
    late CredentialVault vault;

    setUp(() async {
      vault = CredentialVault(backend: FakeSecureStorageBackend());
      await vault.saveLogin(
        domain: 'shop.example',
        username: 'u',
        password: 'p',
      );
    });

    test('getLoginForUrl returns null on a checkout URL', () async {
      expect(
        await vault.getLoginForUrl('https://shop.example/checkout'),
        isNull,
      );
      expect(
        await vault.getLoginForUrl('https://shop.example/payment'),
        isNull,
      );
      expect(
        await vault.getLoginForUrl('https://checkout.shop.example/'),
        isNull,
      );
    });

    test('getLoginForUrl returns null on payment page content', () async {
      expect(
        await vault.getLoginForUrl(
          'https://shop.example/account',
          pageText: 'Card number, CVV, place order',
        ),
        isNull,
      );
    });

    test('getLoginForUrl works on a non-payment page', () async {
      expect(
        await vault.getLoginForUrl('https://shop.example/account'),
        isNotNull,
      );
    });
  });

  group('PaymentPageDetector', () {
    test('isPaymentUrl matches checkout and payment paths', () {
      expect(
        PaymentPageDetector.isPaymentUrl(
          Uri.parse('https://example.com/checkout'),
        ),
        isTrue,
      );
      expect(
        PaymentPageDetector.isPaymentUrl(
          Uri.parse('https://example.com/cart/payment?x=1'),
        ),
        isTrue,
      );
      expect(
        PaymentPageDetector.isPaymentUrl(
          Uri.parse('https://example.com/place-order'),
        ),
        isTrue,
      );
      expect(
        PaymentPageDetector.isPaymentUrl(
          Uri.parse('https://pay.example.com/'),
        ),
        isTrue,
      );
    });

    test('isPaymentUrl does not match ordinary pages', () {
      expect(
        PaymentPageDetector.isPaymentUrl(
          Uri.parse('https://example.com/account'),
        ),
        isFalse,
      );
      expect(
        PaymentPageDetector.isPaymentUrl(
          Uri.parse('https://example.com/payday-loans-info'),
        ),
        isFalse,
      );
    });

    test('looksLikePaymentContent matches card signals', () {
      expect(
        PaymentPageDetector.looksLikePaymentContent(
          'Enter your card number',
        ),
        isTrue,
      );
      expect(
        PaymentPageDetector.looksLikePaymentContent('CVV: ___'),
        isTrue,
      );
      expect(
        PaymentPageDetector.looksLikePaymentContent('Place order'),
        isTrue,
      );
      expect(
        PaymentPageDetector.looksLikePaymentContent(
          'Welcome back, sign in below',
        ),
        isFalse,
      );
    });
  });

  group('CredentialVault validation', () {
    late CredentialVault vault;

    setUp(() {
      vault = CredentialVault(backend: FakeSecureStorageBackend());
    });

    test('rejects domains with a scheme, path, or spaces', () async {
      expect(
        () => vault.saveLogin(
          domain: 'https://example.com',
          username: 'u',
          password: 'p',
        ),
        throwsArgumentError,
      );
      expect(
        () => vault.saveLogin(
          domain: 'example.com/login',
          username: 'u',
          password: 'p',
        ),
        throwsArgumentError,
      );
      expect(
        () => vault.saveLogin(
          domain: 'exa mple.com',
          username: 'u',
          password: 'p',
        ),
        throwsArgumentError,
      );
      expect(
        () => vault.saveLogin(
          domain: '',
          username: 'u',
          password: 'p',
        ),
        throwsArgumentError,
      );
    });

    test('rejects empty username or password', () async {
      expect(
        () => vault.saveLogin(
          domain: 'example.com',
          username: '',
          password: 'p',
        ),
        throwsArgumentError,
      );
      expect(
        () => vault.saveLogin(
          domain: 'example.com',
          username: 'u',
          password: '',
        ),
        throwsArgumentError,
      );
    });

    test('never stores values that look like card numbers', () async {
      // 4111... is the standard Visa test number and passes Luhn.
      expect(
        () => vault.saveLogin(
          domain: 'example.com',
          username: 'u',
          password: '4111111111111111',
        ),
        throwsArgumentError,
      );
      expect(
        () => vault.saveLogin(
          domain: 'example.com',
          username: '4111 1111 1111 1111',
          password: 'p',
        ),
        throwsArgumentError,
      );
    });
  });

  group('CredentialVault listing and deletion', () {
    late CredentialVault vault;

    setUp(() async {
      vault = CredentialVault(backend: FakeSecureStorageBackend());
      await vault.saveLogin(domain: 'b.example', username: 'u', password: 'p');
      await vault.saveLogin(domain: 'a.example', username: 'u', password: 'p');
    });

    test('listDomains returns sorted domains', () async {
      expect(await vault.listDomains(), ['a.example', 'b.example']);
    });

    test('hasLoginForUrl reports correctly', () async {
      expect(await vault.hasLoginForUrl('https://a.example/'), isTrue);
      expect(await vault.hasLoginForUrl('https://c.example/'), isFalse);
    });

    test('deleteLogin removes one login', () async {
      expect(await vault.deleteLogin('a.example'), isTrue);
      expect(await vault.deleteLogin('a.example'), isFalse);
      expect(await vault.listDomains(), ['b.example']);
    });

    test('deleteAllLogins removes only vault keys', () async {
      final backend = FakeSecureStorageBackend();
      backend.entries['unrelated_key'] = 'keep me';
      final vaultWithOther = CredentialVault(backend: backend);
      await vaultWithOther.saveLogin(
        domain: 'a.example',
        username: 'u',
        password: 'p',
      );
      await vaultWithOther.deleteAllLogins();
      expect(await vaultWithOther.listDomains(), isEmpty);
      expect(backend.entries['unrelated_key'], 'keep me');
    });
  });

  group('CredentialVault.looksLikeCardNumber', () {
    test('accepts Luhn-valid card numbers', () {
      expect(
        CredentialVault.looksLikeCardNumber('4111111111111111'),
        isTrue,
      );
      expect(
        CredentialVault.looksLikeCardNumber('4111-1111-1111-1111'),
        isTrue,
      );
      expect(
        CredentialVault.looksLikeCardNumber('5500005555555559'),
        isTrue,
      );
    });

    test('rejects non-card values', () {
      expect(CredentialVault.looksLikeCardNumber('1234567890123456'), isFalse);
      expect(CredentialVault.looksLikeCardNumber('1234'), isFalse);
      expect(CredentialVault.looksLikeCardNumber('not a card'), isFalse);
      expect(CredentialVault.looksLikeCardNumber('s3cret-p4ss'), isFalse);
      expect(CredentialVault.looksLikeCardNumber(''), isFalse);
    });
  });
}
