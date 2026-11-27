import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'domain_verifier.dart';

/// Storage behind the vault. The real implementation uses
/// flutter_secure_storage (Android Keystore-backed); tests use an
/// in-memory fake. Passwords are never stored in plain SharedPreferences.
abstract class SecureStorageBackend {
  Future<void> write({required String key, required String value});
  Future<String?> read({required String key});
  Future<void> delete({required String key});
  Future<Map<String, String>> readAll();
  Future<void> deleteAll();
}

/// flutter_secure_storage-backed implementation.
class FlutterSecureStorageBackend implements SecureStorageBackend {
  final FlutterSecureStorage _storage;

  FlutterSecureStorageBackend({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  @override
  Future<void> write({required String key, required String value}) {
    return _storage.write(key: key, value: value);
  }

  @override
  Future<String?> read({required String key}) {
    return _storage.read(key: key);
  }

  @override
  Future<void> delete({required String key}) {
    return _storage.delete(key: key);
  }

  @override
  Future<Map<String, String>> readAll() {
    return _storage.readAll();
  }

  @override
  Future<void> deleteAll() {
    return _storage.deleteAll();
  }
}

/// One saved login, keyed by its exact registered domain.
class SavedLogin {
  final String domain;
  final String username;
  final String password;
  final DateTime updatedAt;

  const SavedLogin({
    required this.domain,
    required this.username,
    required this.password,
    required this.updatedAt,
  });

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'domain': domain,
      'username': username,
      'password': password,
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory SavedLogin.fromJson(Map<String, dynamic> json) {
    return SavedLogin(
      domain: json['domain'] as String? ?? '',
      username: json['username'] as String? ?? '',
      password: json['password'] as String? ?? '',
      updatedAt:
          DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
              DateTime.now(),
    );
  }
}

/// Detects payment/checkout pages from URL and page-content signals.
/// Used to refuse credential auto-fill on payment pages: a login form on
/// a checkout page is exactly where stolen credentials get reused.
class PaymentPageDetector {
  PaymentPageDetector._();

  /// URL path/query fragments that mark a payment or checkout page.
  static const List<String> paymentUrlSignals = [
    '/checkout',
    '/payment',
    '/pay/',
    '/pay?',
    'checkout=',
    'payment=',
    '/billing',
    '/buy-now',
    '/place-order',
    '/confirm-order',
    '/complete-purchase',
    '/secure-payment',
  ];

  /// Host prefixes that mark a payment page.
  static const List<String> paymentHostSignals = [
    'checkout.',
    'pay.',
    'payment.',
    'payments.',
    'secure-checkout.',
  ];

  /// Page-text phrases that mark a payment form. Any single strong signal
  /// is enough to refuse a fill.
  static const List<String> paymentContentSignals = [
    'card number',
    'credit card number',
    'debit card number',
    'expiry date',
    'expiration date',
    'cvv',
    'cvc code',
    'security code',
    'billing address',
    'place order',
    'complete purchase',
    'confirm payment',
    'pay now',
    'cardholder name',
    'name on card',
  ];

  static bool isPaymentUrl(Uri uri) {
    final host = uri.host.toLowerCase();
    for (final signal in paymentHostSignals) {
      if (host.startsWith(signal)) return true;
    }
    final pathAndQuery =
        '${uri.path}?${uri.query}'.toLowerCase();
    for (final signal in paymentUrlSignals) {
      if (pathAndQuery.contains(signal)) return true;
    }
    return false;
  }

  static bool looksLikePaymentContent(String text) {
    final lower = text.toLowerCase();
    for (final signal in paymentContentSignals) {
      if (lower.contains(signal)) return true;
    }
    return false;
  }

  static bool isPaymentPage({required Uri url, String? pageText}) {
    if (isPaymentUrl(url)) return true;
    if (pageText != null && pageText.isNotEmpty) {
      return looksLikePaymentContent(pageText);
    }
    return false;
  }
}

/// Saved logins in secure storage, keyed by exact registered domain.
///
/// Safety rules, enforced here and nowhere else:
/// - A login is only ever returned for the exact registered domain it was
///   saved under. Subdomains of the same registered domain match;
///   lookalike domains never do.
/// - Credential auto-fill is refused on payment/checkout pages.
/// - Payment/card fields are never stored and never filled.
/// - Passwords are never logged. Nothing in this file prints a credential.
class CredentialVault {
  static const String keyPrefix = 'browser_login_';

  final SecureStorageBackend _backend;

  CredentialVault({SecureStorageBackend? backend})
      : _backend = backend ?? FlutterSecureStorageBackend();

  static String keyForDomain(String domain) =>
      '$keyPrefix${domain.toLowerCase().trim()}';

  static String domainFromKey(String key) =>
      key.startsWith(keyPrefix) ? key.substring(keyPrefix.length) : key;

  /// Saves a login under [domain] (a bare host, no scheme or path).
  /// Throws [ArgumentError] for an invalid domain, an empty username or
  /// password, or a value that looks like a payment card number.
  Future<void> saveLogin({
    required String domain,
    required String username,
    required String password,
  }) async {
    final cleanDomain = domain.toLowerCase().trim();
    if (cleanDomain.isEmpty ||
        cleanDomain.contains('/') ||
        cleanDomain.contains(':') ||
        cleanDomain.contains('@') ||
        cleanDomain.contains(' ')) {
      throw ArgumentError('Domain must be a bare host like example.com');
    }
    if (username.isEmpty) {
      throw ArgumentError('Username must not be empty');
    }
    if (password.isEmpty) {
      throw ArgumentError('Password must not be empty');
    }
    if (looksLikeCardNumber(username) || looksLikeCardNumber(password)) {
      throw ArgumentError(
        'Card numbers are never stored in the credential vault',
      );
    }
    final entry = SavedLogin(
      domain: cleanDomain,
      username: username,
      password: password,
      updatedAt: DateTime.now(),
    );
    await _backend.write(
      key: keyForDomain(cleanDomain),
      value: jsonEncode(entry.toJson()),
    );
  }

  /// Returns the saved login for the current page URL, or null.
  /// Only an exact registered-domain match returns a login: the stored
  /// domain must equal the current page's registered domain. Blocked
  /// domains and payment pages always return null.
  Future<SavedLogin?> getLoginForUrl(
    String currentUrl, {
    String? pageText,
  }) async {
    final verdict = DomainVerifier.verify(currentUrl);
    if (verdict.isBlocked || verdict.uri == null) return null;
    final uri = verdict.uri!;
    if (PaymentPageDetector.isPaymentPage(url: uri, pageText: pageText)) {
      return null;
    }
    final host = uri.host.toLowerCase();
    final registered = DomainVerifier.registeredDomain(host) ?? host;
    final raw = await _backend.read(key: keyForDomain(registered));
    if (raw == null || raw.isEmpty) return null;
    try {
      final entry =
          SavedLogin.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      // Double-check the stored domain still matches exactly.
      if (entry.domain.toLowerCase() != registered) return null;
      return entry;
    } catch (_) {
      return null;
    }
  }

  /// Whether a fill of the login stored under [storedDomain] is allowed on
  /// the page at [currentUrl]. False on any domain mismatch, any blocked
  /// verdict, or any payment-page signal.
  Future<bool> canFill({
    required String storedDomain,
    required String currentUrl,
    String? pageText,
  }) async {
    final verdict = DomainVerifier.verify(currentUrl);
    if (verdict.isBlocked || verdict.uri == null) return false;
    final uri = verdict.uri!;
    if (PaymentPageDetector.isPaymentPage(url: uri, pageText: pageText)) {
      return false;
    }
    final host = uri.host.toLowerCase();
    final registered = DomainVerifier.registeredDomain(host) ?? host;
    return storedDomain.toLowerCase().trim() == registered;
  }

  /// Whether the page at [currentUrl] currently has a saved login.
  Future<bool> hasLoginForUrl(String currentUrl) async {
    return (await getLoginForUrl(currentUrl)) != null;
  }

  /// All domains with a saved login, sorted alphabetically.
  Future<List<String>> listDomains() async {
    final all = await _backend.readAll();
    final domains = <String>[];
    for (final key in all.keys) {
      if (key.startsWith(keyPrefix)) {
        domains.add(domainFromKey(key));
      }
    }
    domains.sort();
    return domains;
  }

  /// Deletes the login for [domain]. Returns true when one existed.
  Future<bool> deleteLogin(String domain) async {
    final key = keyForDomain(domain);
    final existing = await _backend.read(key: key);
    if (existing == null) return false;
    await _backend.delete(key: key);
    return true;
  }

  /// Deletes every saved login (vault keys only, nothing else in storage).
  Future<void> deleteAllLogins() async {
    final domains = await listDomains();
    for (final domain in domains) {
      await _backend.delete(key: keyForDomain(domain));
    }
  }

  /// True when [value] looks like a payment card number: 13-19 digits
  /// (spaces and dashes allowed) that pass the Luhn check.
  static bool looksLikeCardNumber(String value) {
    final digits = value.replaceAll(RegExp(r'[\s-]'), '');
    if (!RegExp(r'^\d{13,19}$').hasMatch(digits)) return false;
    return _passesLuhn(digits);
  }

  static bool _passesLuhn(String digits) {
    var sum = 0;
    var doubleNext = false;
    for (var i = digits.length - 1; i >= 0; i--) {
      var digit = int.parse(digits[i]);
      if (doubleNext) {
        digit *= 2;
        if (digit > 9) digit -= 9;
      }
      sum += digit;
      doubleNext = !doubleNext;
    }
    return sum % 10 == 0;
  }
}
