/// Static guidance, crisis resources, and display labels for Screen 16
/// Safety & Help (`docs/Envoy/screens/16-safety-help.md`, `FEAT-011`).
library;

import '../../../core/contracts/contracts.dart';

/// Static support inbox for Screen 16 Contact support.
///
/// Route wiring may supply a platform opener; the controller copies this
/// address when no opener is injected.
const String safetySupportAddress = 'support@envoy.app';

/// One static safety guidance article shown on Screen 16.
class SafetyHelpArticle {
  const SafetyHelpArticle({required this.title, required this.body});

  final String title;
  final String body;
}

/// Guidance on agent disclosure, consent, blocking, and reporting
/// (`docs/Envoy/screens/16-safety-help.md` Help resources list, `FEAT-011`).
const List<SafetyHelpArticle> safetyHelpArticles = <SafetyHelpArticle>[
  SafetyHelpArticle(
    title: 'Agent disclosure',
    body:
        'Every personal agent message names the acting personal agent and '
        'carries an AI marker. If a message does not identify the agent, '
        'report it from the conversation where it happened.',
  ),
  SafetyHelpArticle(
    title: 'Consent',
    body:
        'Personal agent contact requires both owners to consent. You can '
        'withdraw consent at any time, and contact stops for that friendship '
        'or thread.',
  ),
  SafetyHelpArticle(
    title: 'Blocking',
    body:
        'Blocking stops future personal agent contact with that owner right '
        'away. If you unblock them later, both of you must consent again '
        'before agent contact can resume.',
  ),
  SafetyHelpArticle(
    title: 'Reporting',
    body:
        'Report a message, thread, connection, or logged action from where it '
        'happened. Only that reported item is included, never unrelated '
        'sessions, and its status appears here.',
  ),
];

/// Supported crisis-resource regions declared for launch.
enum SafetyCrisisRegion { unitedStates, europeanUnion, defaultRegions }

/// One crisis contact line inside a regional group.
class SafetyCrisisLine {
  const SafetyCrisisLine({required this.label, required this.detail});

  final String label;
  final String detail;
}

/// One regional group of crisis resources.
class SafetyCrisisGroup {
  const SafetyCrisisGroup({required this.heading, required this.lines});

  final String heading;
  final List<SafetyCrisisLine> lines;
}

/// Resolved crisis resources for the owner's account locale.
class SafetyCrisisResources {
  const SafetyCrisisResources({
    required this.region,
    required this.groups,
    this.locale,
  });

  final SafetyCrisisRegion region;
  final List<SafetyCrisisGroup> groups;
  final String? locale;

  /// True when the locale did not resolve to a supported region and the
  /// default United States and European Union resources are shown.
  bool get isDefaultFallback => region == SafetyCrisisRegion.defaultRegions;

  /// Heading that names whether resources matched the owner's locale.
  String get heading {
    switch (region) {
      case SafetyCrisisRegion.unitedStates:
        return 'Crisis resources for the United States';
      case SafetyCrisisRegion.europeanUnion:
        return 'Crisis resources for the European Union';
      case SafetyCrisisRegion.defaultRegions:
        return 'Default crisis resources';
    }
  }
}

const Set<String> _euRegionCodes = <String>{
  'AT',
  'BE',
  'BG',
  'HR',
  'CY',
  'CZ',
  'DK',
  'EE',
  'FI',
  'FR',
  'DE',
  'GR',
  'HU',
  'IE',
  'IT',
  'LV',
  'LT',
  'LU',
  'MT',
  'NL',
  'PL',
  'PT',
  'RO',
  'SK',
  'SI',
  'ES',
  'SE',
  'EU',
};

const SafetyCrisisGroup _unitedStatesGroup = SafetyCrisisGroup(
  heading: 'United States',
  lines: <SafetyCrisisLine>[
    SafetyCrisisLine(label: 'Immediate danger', detail: 'Call 911.'),
    SafetyCrisisLine(
      label: 'Suicide & Crisis Lifeline',
      detail: 'Call or text 988, any time, day or night.',
    ),
  ],
);

const SafetyCrisisGroup _europeanUnionGroup = SafetyCrisisGroup(
  heading: 'European Union',
  lines: <SafetyCrisisLine>[
    SafetyCrisisLine(
      label: 'Immediate danger',
      detail: 'Call 112 for emergency help anywhere in the European Union.',
    ),
    SafetyCrisisLine(
      label: 'Emotional support',
      detail:
          'Call 116 123 where available in your country for a listening line.',
    ),
  ],
);

/// Resolves the owner's account locale to United States or European Union
/// crisis resources, falling back to both defaults when unsupported
/// (`FEAT-011`; Screen 16 Crisis resources unavailable state).
SafetyCrisisResources resolveSafetyCrisisResources(String? locale) {
  final String? regionCode = _regionCode(locale);
  if (regionCode == 'US') {
    return SafetyCrisisResources(
      region: SafetyCrisisRegion.unitedStates,
      groups: const <SafetyCrisisGroup>[_unitedStatesGroup],
      locale: locale,
    );
  }
  if (regionCode != null && _euRegionCodes.contains(regionCode)) {
    return SafetyCrisisResources(
      region: SafetyCrisisRegion.europeanUnion,
      groups: const <SafetyCrisisGroup>[_europeanUnionGroup],
      locale: locale,
    );
  }
  return SafetyCrisisResources(
    region: SafetyCrisisRegion.defaultRegions,
    groups: const <SafetyCrisisGroup>[_unitedStatesGroup, _europeanUnionGroup],
    locale: locale,
  );
}

String? _regionCode(String? locale) {
  if (locale == null) {
    return null;
  }
  final String normalized = locale.trim().replaceAll('_', '-');
  if (normalized.isEmpty) {
    return null;
  }
  final List<String> subtags = normalized.split('-');
  if (subtags.length < 2) {
    return null;
  }
  for (var index = subtags.length - 1; index > 0; index--) {
    final String subtag = subtags[index];
    if (subtag.length == 2) {
      return subtag.toUpperCase();
    }
  }
  return null;
}

/// Owner-facing report reason label (`SafetyReport.reasonCode`, C-054).
String safetyReportReasonLabel(SafetyReportReason? reason) {
  switch (reason) {
    case SafetyReportReason.impersonation:
      return 'Impersonation';
    case SafetyReportReason.unwantedContact:
      return 'Unwanted contact';
    case SafetyReportReason.harmfulContent:
      return 'Harmful content';
    case SafetyReportReason.spam:
      return 'Spam';
    case SafetyReportReason.other:
    case null:
      return 'Other';
  }
}

/// Owner-facing report status label (`SafetyReport.status`, C-054).
String safetyReportStatusLabel(SafetyReportStatus status) {
  switch (status) {
    case SafetyReportStatus.open:
      return 'Open';
    case SafetyReportStatus.actioned:
      return 'Actioned';
    case SafetyReportStatus.dismissed:
      return 'Dismissed';
  }
}
