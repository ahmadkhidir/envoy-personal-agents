/// Shared Envoy localization catalog, delegate list, and context access.
///
/// The shared catalog lives in `lib/l10n/app_en.arb` and is generated into
/// `lib/l10n/generated/app_localizations.dart` by `flutter gen-l10n`
/// (`l10n.yaml`). Shared widgets under `lib/widgets/` read every user-facing
/// string from [EnvoyLocalizations] through [EnvoyL10nContext.l10n]; they never
/// inline copy (`docs/Envoy/branding.md` § Internationalization &
/// Localization, NFR-027).
///
/// **Per-feature ARB convention.** Each feature owns its own copy in
/// `lib/features/<feature>/l10n/<feature>_en.arb` and generates its own
/// delegate into `lib/features/<feature>/l10n/generated/` with:
///
/// ```text
/// dart run lib/l10n/generate_feature_l10n.dart lib/features/<feature>
/// ```
///
/// The generator stages a throwaway project so the root `l10n.yaml` stays
/// untouched; it defaults to `<feature>_localizations.dart` and
/// `<Feature>Localizations` and accepts `--template`, `--output-file`, and
/// `--class` overrides. The feature imports and exports its generated
/// delegate, then the app shell registers it with
/// [envoyLocalizationsDelegates]. The root catalog keeps only cross-feature
/// shell, control, state, legal-overlay, illustration, motion, and disclosure
/// copy.
///
/// English is the launch and fallback locale: an unsupported locale resolves
/// to `en` so the English source string renders instead of failing. Dates,
/// numbers, and lists format through [EnvoyFormatters] on platform locale
/// APIs with the same English fallback.
library;

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;

import 'formatters.dart';
import 'generated/app_localizations.dart';

export 'formatters.dart';
export 'generated/app_localizations.dart';
export 'locale_options.dart';

/// Locales supported by the shared catalog.
const List<Locale> envoySupportedLocales = EnvoyLocalizations.supportedLocales;

/// Shared localization delegates for the app shell.
///
/// The app shell combines this list with every feature delegate and registers
/// it on `MaterialApp`/`MaterialApp.router`.
final List<LocalizationsDelegate<dynamic>> envoyLocalizationsDelegates =
    List<LocalizationsDelegate<dynamic>>.unmodifiable(
      <LocalizationsDelegate<dynamic>>[
        EnvoyLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
    );

/// Read the shared Envoy catalog from [BuildContext].
extension EnvoyL10nContext on BuildContext {
  /// Shared catalog generated from `lib/l10n/app_en.arb`.
  EnvoyLocalizations get l10n => EnvoyLocalizations.of(this);

  /// Platform locale formatted numbers and dates with English fallback.
  EnvoyLocaleFormatters get formats =>
      EnvoyLocaleFormatters(Localizations.localeOf(this));
}
