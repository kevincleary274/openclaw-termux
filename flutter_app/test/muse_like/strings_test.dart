import 'package:flutter_test/flutter_test.dart';
import 'package:openclaw/l10n/strings.dart';

void main() {
  test('every English key has a Bangla translation', () {
    final missing = <String>[];
    for (final key in AppStrings.allKeys) {
      if (!AppStrings.hasTranslation(key, 'bn')) {
        missing.add(key);
      }
    }
    expect(missing, isEmpty, reason: 'Missing Bangla strings: $missing');
  });

  test('Bangla translations are not empty and not English copies', () {
    AppStrings.setLocale('bn');
    var distinct = 0;
    for (final key in AppStrings.allKeys) {
      final bn = AppStrings.t(key);
      expect(bn, isNotEmpty, reason: 'Empty Bangla string for $key');
      expect(bn, isNot(key), reason: 'Missing Bangla string for $key');
      // A few keys are legitimately identical (e.g. 'English').
      AppStrings.setLocale('en');
      final en = AppStrings.t(key);
      AppStrings.setLocale('bn');
      if (bn != en) distinct++;
    }
    // Most strings must actually differ between locales.
    expect(distinct, greaterThan(AppStrings.allKeys.length - 5));
  });

  test('t() falls back to English for unknown keys', () {
    AppStrings.setLocale('bn');
    expect(AppStrings.t('definitely_not_a_key'), 'definitely_not_a_key');
  });

  test('setLocale ignores unsupported locales', () {
    AppStrings.setLocale('en');
    AppStrings.setLocale('fr');
    expect(AppStrings.locale, 'en');
    AppStrings.setLocale('bn');
    expect(AppStrings.locale, 'bn');
    AppStrings.setLocale('en');
  });

  test('supported locales are en and bn', () {
    expect(LocaleSettings.supportedLocales, ['en', 'bn']);
    expect(LocaleSettings.defaultLocale, 'en');
  });
}
