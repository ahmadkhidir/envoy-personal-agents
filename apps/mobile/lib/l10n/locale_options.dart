/// Account locale options for locale select fields
/// (`docs/Envoy/branding.md` § Internationalization & Localization; NFR-027).
library;

import 'generated/app_localizations.dart';

/// One selectable account locale option with an owner-readable label.
class EnvoyLocaleOption {
  const EnvoyLocaleOption({required this.value, required this.label});

  final String value;
  final String label;
}

/// Default account locale tag when no platform or stored tag is available.
const String defaultEnvoyLocaleTag = 'en-US';

/// Launch locale options for the US and EU English markets.
List<EnvoyLocaleOption> envoyLocaleOptions(EnvoyLocalizations l10n) {
  return <EnvoyLocaleOption>[
    EnvoyLocaleOption(
      value: 'en-US',
      label: l10n.localeOptionEnglishUnitedStates,
    ),
    EnvoyLocaleOption(
      value: 'en-GB',
      label: l10n.localeOptionEnglishUnitedKingdom,
    ),
    EnvoyLocaleOption(value: 'en-IE', label: l10n.localeOptionEnglishIreland),
  ];
}

/// Launch locale options plus [currentTag] when it is a stored or device
/// locale outside the standard list, so the select field keeps its value.
List<EnvoyLocaleOption> envoyLocaleOptionsFor(
  EnvoyLocalizations l10n,
  String? currentTag,
) {
  final List<EnvoyLocaleOption> options = envoyLocaleOptions(l10n);
  final String tag = currentTag?.trim() ?? '';
  if (tag.isEmpty ||
      options.any((EnvoyLocaleOption option) => option.value == tag)) {
    return options;
  }
  return <EnvoyLocaleOption>[
    ...options,
    EnvoyLocaleOption(value: tag, label: tag),
  ];
}
