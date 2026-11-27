/// URL safety checks for the browser and the agent.
///
/// Pure Dart: no platform calls, so it is fully unit-testable.
/// Nothing here ever fetches a URL; it only inspects the string.
enum DomainSafety {
  /// No problem found.
  safe,

  /// Usable, but the user should see a warning.
  warn,

  /// Must not be loaded, and credentials must never be entered.
  blocked,
}

/// The verdict for one URL.
class DomainVerdict {
  final DomainSafety safety;
  final String? reason;
  final Uri? uri;
  final String? host;

  const DomainVerdict({
    required this.safety,
    this.reason,
    this.uri,
    this.host,
  });

  const DomainVerdict.safe({Uri? uri, String? host})
      : this(safety: DomainSafety.safe, uri: uri, host: host);

  const DomainVerdict.warn(String reason, {Uri? uri, String? host})
      : this(safety: DomainSafety.warn, reason: reason, uri: uri, host: host);

  const DomainVerdict.blocked(String reason, {Uri? uri, String? host})
      : this(
          safety: DomainSafety.blocked,
          reason: reason,
          uri: uri,
          host: host,
        );

  bool get isSafe => safety == DomainSafety.safe;
  bool get isWarn => safety == DomainSafety.warn;
  bool get isBlocked => safety == DomainSafety.blocked;
}

class DomainVerifier {
  DomainVerifier._();

  /// Schemes the browser is allowed to load. Everything else is blocked.
  static const Set<String> allowedSchemes = {'http', 'https'};

  /// Host substrings that match known scam patterns. This is a small
  /// built-in list, not a reputation service: it catches the obvious
  /// seed-phrase and giveaway lures and can grow without a network call.
  static const List<String> blockedHostPatterns = [
    'seed-phrase',
    'seedphrase',
    'verify-wallet',
    'wallet-verify',
    'wallet-connect-verify',
    'free-crypto',
    'double-bitcoin',
    'double-your-crypto',
    'crypto-giveaway',
    'metamask-verify',
    'metamask-support',
    'account-suspended-verify',
    'apple-id-locked',
    'unblock-account-verify',
  ];

  /// Well-known brands. When one appears as a subdomain label of some other
  /// registrable domain (paypal.com.evil.example), the URL is almost always
  /// a lookalike, so it earns a warning.
  static const Set<String> knownBrands = {
    'google',
    'gmail',
    'paypal',
    'facebook',
    'instagram',
    'amazon',
    'apple',
    'microsoft',
    'outlook',
    'github',
    'netflix',
    'binance',
    'coinbase',
    'metamask',
    'whatsapp',
    'telegram',
    'yahoo',
    'adobe',
    'dropbox',
    'steam',
    'openai',
    'chatgpt',
    'bkash',
    'nagad',
    'rocket',
  };

  /// Two-part public suffixes the naive registered-domain split must keep
  /// together. Deliberately small: only the suffixes this app's users are
  /// likely to meet. Anything unknown falls back to last-two-labels.
  static const Set<String> twoPartSuffixes = {
    'co.uk',
    'org.uk',
    'ac.uk',
    'gov.uk',
    'com.au',
    'net.au',
    'org.au',
    'co.jp',
    'co.in',
    'com.br',
    'com.bd',
    'co.bd',
    'com.tr',
    'com.pk',
    'co.za',
    'com.mx',
    'com.ar',
    'com.pl',
    'com.ru',
  };

  /// Labels that look like a top-level domain. When one shows up in the
  /// middle of a host (example.com.evil.example) it is a TLD trick.
  static const Set<String> tldLikeLabels = {
    'com',
    'net',
    'org',
    'edu',
    'gov',
    'io',
    'co',
    'app',
    'dev',
  };

  /// More than this many labels in a host earns a warning.
  static const int maxLabelsBeforeWarning = 5;

  /// Full verdict for a raw URL string.
  static DomainVerdict verify(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) {
      return const DomainVerdict.blocked('URL is empty');
    }
    if (trimmed.contains(RegExp(r'\s'))) {
      return const DomainVerdict.blocked(
        'URL contains whitespace',
      );
    }
    if (trimmed.contains('%00')) {
      return const DomainVerdict.blocked(
        'URL contains a null-byte escape (%00)',
      );
    }
    // Encoded dots or slashes hide the real host from the reader.
    final lower = trimmed.toLowerCase();
    if (lower.contains('%2e') || lower.contains('%252e')) {
      return const DomainVerdict.blocked(
        'URL hides its host behind encoded dots',
      );
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null) {
      return const DomainVerdict.blocked('URL could not be parsed');
    }
    // Dart's Uri percent-encodes non-ASCII host characters, so the parsed
    // host never shows them. Check the raw host here instead.
    final hostMatch = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://([^/?#:]+)')
        .firstMatch(trimmed);
    final rawHost = hostMatch?.group(1);
    if (rawHost != null && rawHost.runes.any((rune) => rune > 127)) {
      final hasAsciiLetters = rawHost.runes.any(
        (rune) =>
            (rune >= 0x61 && rune <= 0x7A) || (rune >= 0x41 && rune <= 0x5A),
      );
      return DomainVerdict.warn(
        hasAsciiLetters
            ? 'Mixed-script host - possible lookalike characters'
            : 'Non-ASCII host - check the real address',
        uri: uri,
        host: uri.host,
      );
    }
    return verifyUri(uri, rawInput: trimmed);
  }

  /// Full verdict for an already parsed URI.
  static DomainVerdict verifyUri(Uri uri, {String? rawInput}) {
    final scheme = uri.scheme.toLowerCase();
    if (!allowedSchemes.contains(scheme)) {
      return DomainVerdict.blocked(
        'Scheme "$scheme" is not allowed',
        uri: uri,
      );
    }
    final host = uri.host.toLowerCase();
    if (host.isEmpty) {
      return DomainVerdict.blocked('URL has no host', uri: uri);
    }
    if (uri.userInfo.isNotEmpty) {
      // https://google.com@evil.example looks like google.com but is not.
      return DomainVerdict.blocked(
        'URL contains a username before "@" that hides the real host',
        uri: uri,
        host: host,
      );
    }
    if (rawInput != null && rawInput.contains('@') && uri.host.isNotEmpty) {
      // Belt and braces: any '@' in the authority section is deceptive.
      final authority = rawInput.split('/').length > 2
          ? rawInput.split('/')[2]
          : rawInput;
      if (authority.contains('@')) {
        return DomainVerdict.blocked(
          'URL contains "@" in the authority section',
          uri: uri,
          host: host,
        );
      }
    }

    // Loopback is the local gateway dashboard: always safe.
    if (isLoopbackHost(host)) {
      return DomainVerdict.safe(uri: uri, host: host);
    }

    for (final pattern in blockedHostPatterns) {
      if (host.contains(pattern)) {
        return DomainVerdict.blocked(
          'Host matches a known scam pattern ("$pattern")',
          uri: uri,
          host: host,
        );
      }
    }

    final labels = host.split('.');

    // Punycode / IDN lookalikes.
    if (labels.any((label) => label.startsWith('xn--'))) {
      return DomainVerdict.warn(
        'Internationalized domain name (punycode) - check the real address',
        uri: uri,
        host: host,
      );
    }
    // A percent-encoded host is an IDN the parser already encoded, or an
    // attempt to hide the real host behind escapes.
    if (host.contains('%')) {
      return DomainVerdict.warn(
        'Host contains percent-encoded characters - check the real address',
        uri: uri,
        host: host,
      );
    }
    if (host.runes.any((rune) => rune > 127)) {
      final hasAsciiLetters = host.runes.any(
        (rune) =>
            (rune >= 0x61 && rune <= 0x7A) || (rune >= 0x41 && rune <= 0x5A),
      );
      return DomainVerdict.warn(
        hasAsciiLetters
            ? 'Mixed-script host - possible lookalike characters'
            : 'Non-ASCII host - check the real address',
        uri: uri,
        host: host,
      );
    }

    // IP-literal hosts: no domain reputation applies, and the address is
    // easy to confuse with a real site.
    if (isIpLiteral(host)) {
      return DomainVerdict.warn(
        'Host is a raw IP address, not a domain name',
        uri: uri,
        host: host,
      );
    }

    // A well-known brand as a subdomain of another domain.
    final registered = registeredDomain(host);
    if (registered != null) {
      final prefixLabels = labels.sublist(0, labels.length - 2);
      for (final label in prefixLabels) {
        // Strip separators so paypal-login.evil.example also matches, and
        // match brands contained in a longer label (paypallogin).
        final cleaned = label.replaceAll(RegExp(r'[^a-z0-9]'), '');
        for (final brand in knownBrands) {
          if (cleaned.contains(brand)) {
            return DomainVerdict.warn(
              'Host uses "$brand" as a subdomain of $registered - '
              'it is not the real $brand site',
              uri: uri,
              host: host,
            );
          }
        }
      }
    }

    // A TLD-like label in the middle of the host, e.g. example.com.evil.com.
    if (labels.length > 2) {
      final middle = labels.sublist(0, labels.length - 2);
      for (final label in middle) {
        if (tldLikeLabels.contains(label)) {
          return DomainVerdict.warn(
            'Host contains ".$label" in the middle - a misleading '
            'address trick',
            uri: uri,
            host: host,
          );
        }
      }
    }

    if (labels.length > maxLabelsBeforeWarning) {
      return DomainVerdict.warn(
        'Host has an unusual number of subdomains',
        uri: uri,
        host: host,
      );
    }

    if (scheme == 'http') {
      return DomainVerdict.warn(
        'Connection is not encrypted (http)',
        uri: uri,
        host: host,
      );
    }

    return DomainVerdict.safe(uri: uri, host: host);
  }

  /// True for localhost and loopback IP addresses.
  static bool isLoopbackHost(String host) {
    final lower = host.toLowerCase().trim();
    if (lower == 'localhost' || lower == '[::1]' || lower == '::1') {
      return true;
    }
    if (lower.startsWith('127.')) {
      final parts = lower.split('.');
      return parts.length == 4 &&
          parts.every((part) {
            final value = int.tryParse(part);
            return value != null && value >= 0 && value <= 255;
          });
    }
    return false;
  }

  /// True when [host] is an IP literal: dotted IPv4, IPv6, or an
  /// obfuscated numeric form (decimal, hex, or octal integer).
  static bool isIpLiteral(String host) {
    final lower = host.toLowerCase().trim();
    if (lower.isEmpty) return false;
    // IPv6: contains a colon (brackets optional here, Uri strips them).
    if (lower.contains(':')) return true;
    // Dotted quad of decimal numbers.
    final quad = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$');
    final match = quad.firstMatch(lower);
    if (match != null) {
      for (var i = 1; i <= 4; i++) {
        final value = int.tryParse(match.group(i)!);
        if (value == null || value > 255) return false;
      }
      return true;
    }
    // Single integer forms: decimal (http://2130706433/), hex (0x7f000001),
    // or octal. Browsers resolve all of these to an IP address.
    if (RegExp(r'^\d+$').hasMatch(lower)) return true;
    if (RegExp(r'^0x[0-9a-f]+$').hasMatch(lower)) return true;
    if (RegExp(r'^0[0-7]+$').hasMatch(lower)) return true;
    // Short forms like 127.1 (two numeric parts) also resolve as IPs.
    final parts = lower.split('.');
    if (parts.length >= 2 &&
        parts.every((part) => RegExp(r'^\d+$').hasMatch(part))) {
      return true;
    }
    return false;
  }

  /// The registrable domain (last two labels, or three for known two-part
  /// public suffixes). Returns null when the host has fewer than two labels
  /// or is an IP literal.
  static String? registeredDomain(String host) {
    final lower = host.toLowerCase().trim();
    if (lower.isEmpty || isIpLiteral(lower) || isLoopbackHost(lower)) {
      return null;
    }
    final labels = lower.split('.');
    if (labels.length < 2) return null;
    final lastTwo = labels.sublist(labels.length - 2).join('.');
    if (twoPartSuffixes.contains(lastTwo) && labels.length >= 3) {
      return labels.sublist(labels.length - 3).join('.');
    }
    return lastTwo;
  }

  /// True when both hosts belong to the same registrable domain.
  /// IP literals and loopback hosts only match themselves exactly.
  static bool isSameRegisteredDomain(String a, String b) {
    final lowerA = a.toLowerCase().trim();
    final lowerB = b.toLowerCase().trim();
    if (lowerA == lowerB) return true;
    if (isIpLiteral(lowerA) || isIpLiteral(lowerB)) return false;
    if (isLoopbackHost(lowerA) || isLoopbackHost(lowerB)) return false;
    final regA = registeredDomain(lowerA);
    final regB = registeredDomain(lowerB);
    if (regA == null || regB == null) return false;
    return regA == regB;
  }
}
