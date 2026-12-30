/// Locale and region crisis resource resolution for Screen 16 `/safety`
/// (`docs/Envoy/screens/16-safety-help.md`; `FEAT-011`; `C-011`).
///
/// The owner account locale from `C-011` maps to United States or European
/// Union crisis resources. A locale that does not resolve to either supported
/// region falls back to both default regions and lets the screen show the
/// crisisUnavailable treatment with Contact support.
library;

/// Supported crisis resource regions.
enum CrisisRegion { unitedStates, europeanUnion }

/// Stable crisis resource identities mapped to localized copy by the feature.
enum CrisisResourceId {
  us988Lifeline,
  usCrisisTextLine,
  euEmergency112,
  euEmotionalSupport116123,
}

/// One crisis resource belonging to a supported [CrisisRegion].
class CrisisResource {
  const CrisisResource({required this.id, required this.region});

  final CrisisResourceId id;
  final CrisisRegion region;
}

const List<CrisisResource> unitedStatesCrisisResources = <CrisisResource>[
  CrisisResource(
    id: CrisisResourceId.us988Lifeline,
    region: CrisisRegion.unitedStates,
  ),
  CrisisResource(
    id: CrisisResourceId.usCrisisTextLine,
    region: CrisisRegion.unitedStates,
  ),
];

const List<CrisisResource> europeanUnionCrisisResources = <CrisisResource>[
  CrisisResource(
    id: CrisisResourceId.euEmergency112,
    region: CrisisRegion.europeanUnion,
  ),
  CrisisResource(
    id: CrisisResourceId.euEmotionalSupport116123,
    region: CrisisRegion.europeanUnion,
  ),
];

/// Default resources shown when the account locale matches no region.
const List<CrisisResource> defaultCrisisResources = <CrisisResource>[
  ...unitedStatesCrisisResources,
  ...europeanUnionCrisisResources,
];

/// European Union member state region subtags (plus the `EU` grouping code).
const Set<String> _euRegionCodes = <String>{
  'at',
  'be',
  'bg',
  'hr',
  'cy',
  'cz',
  'dk',
  'ee',
  'fi',
  'fr',
  'de',
  'gr',
  'hu',
  'ie',
  'it',
  'lv',
  'lt',
  'lu',
  'mt',
  'nl',
  'pl',
  'pt',
  'ro',
  'sk',
  'si',
  'es',
  'se',
  'eu',
};

/// Resolves the supported crisis regions for an account locale such as
/// `en-US`, `en_US`, or `de-DE`.
///
/// A missing, malformed, or unsupported locale resolves to both supported
/// regions as the declared fallback.
Set<CrisisRegion> resolveCrisisRegions(String? accountLocale) {
  final String? region = _regionSubtag(accountLocale);
  if (region == 'us') {
    return const <CrisisRegion>{CrisisRegion.unitedStates};
  }
  if (region != null && _euRegionCodes.contains(region)) {
    return const <CrisisRegion>{CrisisRegion.europeanUnion};
  }
  return const <CrisisRegion>{
    CrisisRegion.unitedStates,
    CrisisRegion.europeanUnion,
  };
}

/// Whether [accountLocale] resolves to exactly one supported region.
bool isCrisisLocaleSupported(String? accountLocale) {
  return resolveCrisisRegions(accountLocale).length == 1;
}

/// Ordered crisis resources for [accountLocale], defaulting to both regions.
List<CrisisResource> crisisResourcesForLocale(String? accountLocale) {
  final Set<CrisisRegion> regions = resolveCrisisRegions(accountLocale);
  return List<CrisisResource>.unmodifiable(<CrisisResource>[
    if (regions.contains(CrisisRegion.unitedStates))
      ...unitedStatesCrisisResources,
    if (regions.contains(CrisisRegion.europeanUnion))
      ...europeanUnionCrisisResources,
  ]);
}

String? _regionSubtag(String? accountLocale) {
  if (accountLocale == null) {
    return null;
  }
  final String trimmed = accountLocale.trim();
  if (trimmed.isEmpty) {
    return null;
  }
  final List<String> parts = trimmed
      .split(RegExp(r'[-_.]'))
      .where((String part) => part.isNotEmpty)
      .toList();
  for (var index = 1; index < parts.length; index++) {
    final String part = parts[index];
    if (part.length == 1) {
      // BCP 47 extension singleton: remaining subtags are not a region.
      break;
    }
    if (part.length == 2 && RegExp(r'^[A-Za-z]{2}$').hasMatch(part)) {
      return part.toLowerCase();
    }
    if (part.length == 3 && RegExp(r'^[0-9]{3}$').hasMatch(part)) {
      return part;
    }
  }
  return null;
}
