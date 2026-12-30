/// Platform-locale number and date formatting with the English fallback
/// required by `docs/Envoy/branding.md` § Internationalization & Localization.
///
/// Widgets format dates, times, and counts through these helpers instead of
/// string concatenation or hard-coded patterns. An unsupported or malformed
/// locale tag resolves to English (`en`) rather than throwing.
library;

import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

/// Formats numbers and dates for one UI locale, falling back to English.
@immutable
class EnvoyLocaleFormatters {
  const EnvoyLocaleFormatters(this.locale);

  final Locale locale;

  /// Language tag supported by `intl`, falling back to [fallbackLanguageTag].
  String get resolvedLanguageTag => EnvoyFormatters.resolveLanguageTag(locale);

  /// Localized decimal number.
  String number(num value) => EnvoyFormatters.number(value, locale: locale);

  /// Localized calendar date for [value] in the device time zone.
  String date(DateTime value) => EnvoyFormatters.date(value, locale: locale);

  /// Localized date and time for [value] in the device time zone.
  String dateTime(DateTime value) =>
      EnvoyFormatters.dateTime(value, locale: locale);

  /// Badge count, showing [overflowLabel] past [max].
  String badgeCount(int count, {required String overflowLabel, int max = 99}) {
    return EnvoyFormatters.badgeCount(
      count,
      locale: locale,
      overflowLabel: overflowLabel,
      max: max,
    );
  }
}

/// Static locale formatting helpers shared across screens, widgets, and tests.
abstract final class EnvoyFormatters {
  /// English source language tag used when a locale is missing or unsupported.
  static const String fallbackLanguageTag = 'en';

  /// Resolves [locale] to an `intl`-supported language tag or English.
  static String resolveLanguageTag(Locale locale) {
    final String tag = locale.toLanguageTag();
    if (tag.isEmpty || tag == 'und') {
      return fallbackLanguageTag;
    }
    return Intl.verifiedLocale(
          tag,
          _isSupported,
          onFailure: (_) => fallbackLanguageTag,
        ) ??
        fallbackLanguageTag;
  }

  static bool _isSupported(String tag) {
    try {
      NumberFormat.decimalPattern(tag).format(1);
      DateFormat.yMMMd(tag).format(DateTime(2026, 1, 1));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Localized decimal number.
  static String number(num value, {required Locale locale}) {
    return NumberFormat.decimalPattern(resolveLanguageTag(locale))
        .format(value);
  }

  /// Localized calendar date.
  static String date(DateTime value, {required Locale locale}) {
    return DateFormat.yMMMd(resolveLanguageTag(locale)).format(value.toLocal());
  }

  /// Localized date and time.
  static String dateTime(DateTime value, {required Locale locale}) {
    return DateFormat.yMMMd(resolveLanguageTag(locale))
        .add_jm()
        .format(value.toLocal());
  }

  /// Badge count with the localized overflow label past [max].
  static String badgeCount(
    int count, {
    required Locale locale,
    required String overflowLabel,
    int max = 99,
  }) {
    if (count > max) {
      return overflowLabel;
    }
    return number(count, locale: locale);
  }
}
