import 'content.dart';
import 'errors.dart';

/// Analytics event taxonomy from `docs/Envoy/analytics.md` § Event Taxonomy.
///
/// Event names are `object_action` in snake_case, past tense for a completed
/// fact. The mobile dispatcher carries the complete taxonomy so envelopes match
/// the Core Service schema; defining an event here never emits it.
final RegExp telemetryEventNamePattern = RegExp(
  r'^[a-z][a-z0-9]*(?:_[a-z][a-z0-9]*)+$',
);

/// All 23 event names declared for EVT-001 to EVT-023.
const List<String> telemetryEventNames = <String>[
  'account_created',
  'friendship_invited',
  'friendship_activated',
  'owner_session_started',
  'owner_session_message_sent',
  'friend_thread_proposed',
  'agent_joining_confirmed',
  'agent_message_sent',
  'friend_thread_confirmed',
  'friend_thread_escalated',
  'agent_action_overridden',
  'approval_decided',
  'connected_action_completed',
  'disclosure_failure_confirmed',
  'model_step_completed',
  'onboarding_completed',
  'notification_opened',
  'account_settings_updated',
  'privacy_request_submitted',
  'payment_method_connected',
  'account_recovery_completed',
  'legal_reacceptance_completed',
  'account_reactivated',
];

/// Specification anchors for each taxonomy event, keyed by event name.
const Map<String, String> telemetryEventAnchors = <String, String>{
  'account_created': 'EVT-001',
  'friendship_invited': 'EVT-002',
  'friendship_activated': 'EVT-003',
  'owner_session_started': 'EVT-004',
  'owner_session_message_sent': 'EVT-005',
  'friend_thread_proposed': 'EVT-006',
  'agent_joining_confirmed': 'EVT-007',
  'agent_message_sent': 'EVT-008',
  'friend_thread_confirmed': 'EVT-009',
  'friend_thread_escalated': 'EVT-010',
  'agent_action_overridden': 'EVT-011',
  'approval_decided': 'EVT-012',
  'connected_action_completed': 'EVT-013',
  'disclosure_failure_confirmed': 'EVT-014',
  'model_step_completed': 'EVT-015',
  'onboarding_completed': 'EVT-016',
  'notification_opened': 'EVT-017',
  'account_settings_updated': 'EVT-018',
  'privacy_request_submitted': 'EVT-019',
  'payment_method_connected': 'EVT-020',
  'account_recovery_completed': 'EVT-021',
  'legal_reacceptance_completed': 'EVT-022',
  'account_reactivated': 'EVT-023',
};

/// Common properties required on every event, in envelope order.
const List<String> analyticsCommonProperties = <String>[
  'event_id',
  'occurred_at',
  'user_id',
  'anonymous_id',
  'session_id',
  'platform',
  'app_version',
  'locale',
];

final RegExp _identifierPattern = RegExp(
  r'^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$',
);
final RegExp _platformPattern = RegExp(r'^[a-z][a-z0-9_-]{0,31}$');
final RegExp _appVersionPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9.+_-]{0,63}$');
final RegExp _localePattern = RegExp(r'^[A-Za-z]{2,3}(?:-[A-Za-z0-9]{2,8})*$');
final RegExp _featureIdPattern = RegExp(r'^FEAT-[0-9]{3}$');
final RegExp _categoricalPattern = RegExp(r'^[A-Za-z][A-Za-z0-9_-]{0,63}$');
final RegExp _utcTimestampPattern = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(?:\.(\d{1,9}))?(?:Z|\+00:00)$',
);

const Set<String> _envelopeKeys = <String>{
  'event_name',
  'event_id',
  'occurred_at',
  'user_id',
  'anonymous_id',
  'session_id',
  'platform',
  'app_version',
  'locale',
  'properties',
};

enum _PropertyKind {
  identifier,
  featureId,
  latencyMs,
  categorical,
  enumeration,
}

class _PropertySpec {
  const _PropertySpec.identifier()
    : kind = _PropertyKind.identifier,
      allowedValues = const <String>[];

  const _PropertySpec.featureId()
    : kind = _PropertyKind.featureId,
      allowedValues = const <String>[];

  const _PropertySpec.latencyMs()
    : kind = _PropertyKind.latencyMs,
      allowedValues = const <String>[];

  const _PropertySpec.categorical()
    : kind = _PropertyKind.categorical,
      allowedValues = const <String>[];

  const _PropertySpec.enumeration(List<String> values)
    : kind = _PropertyKind.enumeration,
      allowedValues = values;

  final _PropertyKind kind;
  final List<String> allowedValues;

  String? validate(Object? value) {
    switch (kind) {
      case _PropertyKind.identifier:
        if (value is String && _identifierPattern.hasMatch(value)) {
          return null;
        }
        return 'Must be a pseudonymous identifier of 1 to 128 characters '
            'without whitespace or "@".';
      case _PropertyKind.featureId:
        if (value is String && _featureIdPattern.hasMatch(value)) {
          return null;
        }
        return 'Must be a feature id such as FEAT-003.';
      case _PropertyKind.latencyMs:
        if (value is num && value.isFinite && value >= 0) {
          return null;
        }
        return 'Must be a finite non-negative number.';
      case _PropertyKind.categorical:
        if (value is String && _categoricalPattern.hasMatch(value)) {
          return null;
        }
        return 'Must be a categorical token.';
      case _PropertyKind.enumeration:
        if (value is String && allowedValues.contains(value)) {
          return null;
        }
        return 'Must be one of: ${allowedValues.join(', ')}.';
    }
  }
}

const _PropertySpec _identifier = _PropertySpec.identifier();
const _PropertySpec _featureId = _PropertySpec.featureId();
const _PropertySpec _latencyMs = _PropertySpec.latencyMs();
const _PropertySpec _categorical = _PropertySpec.categorical();
const _PropertySpec _overrideKind = _PropertySpec.enumeration(<String>[
  'edited',
  'reversed',
  'blocked',
]);
const _PropertySpec _approvalDecision = _PropertySpec.enumeration(<String>[
  'approved',
  'denied',
]);
const _PropertySpec _connectedActionStatus = _PropertySpec.enumeration(<String>[
  'executed',
  'failed',
]);
const _PropertySpec _privacyRequestType = _PropertySpec.enumeration(<String>[
  'access',
  'export',
  'correction',
  'erasure',
]);
const _PropertySpec _legalDocumentType = _PropertySpec.enumeration(<String>[
  'terms',
  'privacy',
  'aiDisclosure',
]);
const _PropertySpec _notificationKind = _PropertySpec.enumeration(<String>[
  'friendInvitation',
  'joinRequest',
  'negotiationOutcome',
  'approvalRequest',
  'actionResult',
  'safety',
  'system',
]);

/// Strict per-event payload definitions from `docs/Envoy/analytics.md`
/// § Event Taxonomy (EVT-001 to EVT-023).
const Map<String, Map<String, _PropertySpec>>
_eventProperties = <String, Map<String, _PropertySpec>>{
  'account_created': <String, _PropertySpec>{'accountId': _identifier},
  'friendship_invited': <String, _PropertySpec>{'friendshipId': _identifier},
  'friendship_activated': <String, _PropertySpec>{'friendshipId': _identifier},
  'owner_session_started': <String, _PropertySpec>{
    'ownerSessionId': _identifier,
  },
  'owner_session_message_sent': <String, _PropertySpec>{
    'ownerSessionId': _identifier,
  },
  'friend_thread_proposed': <String, _PropertySpec>{
    'friendThreadId': _identifier,
    'ownerSessionId': _identifier,
  },
  'agent_joining_confirmed': <String, _PropertySpec>{
    'friendThreadId': _identifier,
    'personalAgentId': _identifier,
  },
  'agent_message_sent': <String, _PropertySpec>{
    'friendThreadId': _identifier,
    'threadMessageId': _identifier,
    'personalAgentId': _identifier,
  },
  'friend_thread_confirmed': <String, _PropertySpec>{
    'friendThreadId': _identifier,
  },
  'friend_thread_escalated': <String, _PropertySpec>{
    'friendThreadId': _identifier,
  },
  'agent_action_overridden': <String, _PropertySpec>{
    'actionLogEntryId': _identifier,
    'overrideKind': _overrideKind,
  },
  'approval_decided': <String, _PropertySpec>{
    'approvalRequestId': _identifier,
    'decision': _approvalDecision,
  },
  'connected_action_completed': <String, _PropertySpec>{
    'connectedActionId': _identifier,
    'status': _connectedActionStatus,
  },
  'disclosure_failure_confirmed': <String, _PropertySpec>{
    'friendThreadId': _identifier,
    'threadMessageId': _identifier,
  },
  'model_step_completed': <String, _PropertySpec>{
    'featureId': _featureId,
    'modelUsageRecordId': _identifier,
    'correlation_id': _identifier,
    'latency_ms': _latencyMs,
  },
  'onboarding_completed': <String, _PropertySpec>{'accountId': _identifier},
  'notification_opened': <String, _PropertySpec>{
    'notificationId': _identifier,
    'notificationKind': _notificationKind,
  },
  'account_settings_updated': <String, _PropertySpec>{
    'accountId': _identifier,
    'changedField': _categorical,
  },
  'privacy_request_submitted': <String, _PropertySpec>{
    'privacyRequestId': _identifier,
    'requestType': _privacyRequestType,
  },
  'payment_method_connected': <String, _PropertySpec>{
    'paymentMethodId': _identifier,
  },
  'account_recovery_completed': <String, _PropertySpec>{
    'accountId': _identifier,
  },
  'legal_reacceptance_completed': <String, _PropertySpec>{
    'accountId': _identifier,
    'documentType': _legalDocumentType,
  },
  'account_reactivated': <String, _PropertySpec>{'accountId': _identifier},
};

/// Validated and normalized telemetry event envelope.
///
/// `occurredAt` is a canonical UTC ISO-8601 string ending in `Z`, and
/// `properties` is an unmodifiable map of tested primitive values.
class TelemetryEvent {
  TelemetryEvent({
    required this.eventName,
    required this.eventId,
    required this.occurredAt,
    required this.userId,
    required this.anonymousId,
    required this.sessionId,
    required this.platform,
    required this.appVersion,
    required this.locale,
    required Map<String, Object?> properties,
  }) : properties = Map<String, Object?>.unmodifiable(properties);

  final String eventName;
  final String eventId;
  final String occurredAt;
  final String userId;
  final String anonymousId;
  final String sessionId;
  final String platform;
  final String appVersion;
  final String locale;
  final Map<String, Object?> properties;

  /// JSON-ready envelope matching the Core Service analytics event schema.
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'event_name': eventName,
      'event_id': eventId,
      'occurred_at': occurredAt,
      'user_id': userId,
      'anonymous_id': anonymousId,
      'session_id': sessionId,
      'platform': platform,
      'app_version': appVersion,
      'locale': locale,
      'properties': properties,
    };
  }
}

String _validateRequiredString({
  required Map<String, Object?> input,
  required String key,
  required RegExp pattern,
  required String patternMessage,
  required List<TelemetryValidationIssue> issues,
  int? maxLength,
}) {
  if (!input.containsKey(key) || input[key] == null) {
    issues.add(
      TelemetryValidationIssue(
        path: key,
        message: 'Required property is missing.',
      ),
    );
    return '';
  }
  final Object? raw = input[key];
  if (raw is! String) {
    issues.add(
      TelemetryValidationIssue(path: key, message: 'Must be a string.'),
    );
    return '';
  }
  if (maxLength != null && raw.length > maxLength) {
    issues.add(
      TelemetryValidationIssue(
        path: key,
        message: 'Must be $maxLength characters or fewer.',
      ),
    );
    return '';
  }
  if (!pattern.hasMatch(raw)) {
    issues.add(TelemetryValidationIssue(path: key, message: patternMessage));
    return '';
  }
  return raw;
}

String _normalizeUtcTimestamp(
  Object? raw,
  List<TelemetryValidationIssue> issues,
) {
  if (raw == null) {
    issues.add(
      const TelemetryValidationIssue(
        path: 'occurred_at',
        message: 'Required property is missing.',
      ),
    );
    return '';
  }
  if (raw is! String) {
    issues.add(
      const TelemetryValidationIssue(
        path: 'occurred_at',
        message: 'Must be an ISO-8601 UTC timestamp string.',
      ),
    );
    return '';
  }
  final RegExpMatch? match = _utcTimestampPattern.firstMatch(raw);
  if (match == null) {
    issues.add(
      const TelemetryValidationIssue(
        path: 'occurred_at',
        message: 'Must be an ISO-8601 UTC timestamp ending in Z or +00:00.',
      ),
    );
    return '';
  }

  final int year = int.parse(match.group(1)!);
  final int month = int.parse(match.group(2)!);
  final int day = int.parse(match.group(3)!);
  final int hour = int.parse(match.group(4)!);
  final int minute = int.parse(match.group(5)!);
  final int second = int.parse(match.group(6)!);
  final DateTime parsed = DateTime.utc(year, month, day, hour, minute, second);
  final bool validCalendarDate =
      month >= 1 &&
      month <= 12 &&
      day >= 1 &&
      hour <= 23 &&
      minute <= 59 &&
      second <= 59 &&
      parsed.year == year &&
      parsed.month == month &&
      parsed.day == day;
  if (!validCalendarDate) {
    issues.add(
      const TelemetryValidationIssue(
        path: 'occurred_at',
        message: 'Must be a valid calendar timestamp.',
      ),
    );
    return '';
  }

  final String? fraction = match.group(7);
  final int milliseconds = fraction == null
      ? 0
      : int.parse(fraction.padRight(3, '0').substring(0, 3));
  String twoDigits(int value) => value.toString().padLeft(2, '0');
  return '${year.toString().padLeft(4, '0')}-${twoDigits(month)}-'
      '${twoDigits(day)}T${twoDigits(hour)}:${twoDigits(minute)}:'
      '${twoDigits(second)}.${milliseconds.toString().padLeft(3, '0')}Z';
}

TelemetryEvent _parseValidEvent({
  required String eventName,
  required String eventId,
  required String occurredAt,
  required String userId,
  required String anonymousId,
  required String sessionId,
  required String platform,
  required String appVersion,
  required String locale,
  required Map<String, Object?> properties,
}) {
  return TelemetryEvent(
    eventName: eventName,
    eventId: eventId,
    occurredAt: occurredAt,
    userId: userId,
    anonymousId: anonymousId,
    sessionId: sessionId,
    platform: platform,
    appVersion: appVersion,
    locale: locale,
    properties: properties,
  );
}

/// Validate a raw analytics event against the common envelope required by
/// `docs/Envoy/analytics.md` § Event Taxonomy, the EVT-001..EVT-023 payload
/// taxonomy, and the content-exclusion rules in § Analytics Data Governance.
///
/// Returns the normalized event or throws [TelemetryValidationException].
TelemetryEvent validateTelemetryEvent(Object? input) {
  final List<TelemetryValidationIssue> contentIssues =
      findForbiddenAnalyticsContent(input);
  if (contentIssues.isNotEmpty) {
    throw TelemetryValidationException(contentIssues);
  }

  if (input is! Map) {
    throw TelemetryValidationException(<TelemetryValidationIssue>[
      const TelemetryValidationIssue(
        path: '(event)',
        message: 'Must be a JSON object.',
      ),
    ]);
  }

  final List<TelemetryValidationIssue> issues = <TelemetryValidationIssue>[];
  final Map<String, Object?> map = <String, Object?>{};
  for (final MapEntry<Object?, Object?> entry in input.entries) {
    final Object? rawKey = entry.key;
    if (rawKey is! String) {
      issues.add(
        const TelemetryValidationIssue(
          path: '(event)',
          message: 'Property names must be strings.',
        ),
      );
      continue;
    }
    map[rawKey] = entry.value;
  }

  for (final String key in map.keys) {
    if (!_envelopeKeys.contains(key)) {
      issues.add(
        TelemetryValidationIssue(
          path: key,
          message: 'Unknown event envelope property.',
        ),
      );
    }
  }

  String eventName = '';
  final Object? rawEventName = map['event_name'];
  if (!map.containsKey('event_name') || rawEventName == null) {
    issues.add(
      const TelemetryValidationIssue(
        path: 'event_name',
        message: 'Required property is missing.',
      ),
    );
  } else if (rawEventName is! String) {
    issues.add(
      const TelemetryValidationIssue(
        path: 'event_name',
        message: 'Must be a string.',
      ),
    );
  } else if (!telemetryEventNamePattern.hasMatch(rawEventName)) {
    issues.add(
      const TelemetryValidationIssue(
        path: 'event_name',
        message: 'Must be snake_case object_action in the past tense.',
      ),
    );
  } else if (!telemetryEventNames.contains(rawEventName)) {
    issues.add(
      const TelemetryValidationIssue(
        path: 'event_name',
        message: 'Unknown analytics event name.',
      ),
    );
  } else {
    eventName = rawEventName;
  }

  final String eventId = _validateRequiredString(
    input: map,
    key: 'event_id',
    pattern: _identifierPattern,
    patternMessage:
        'Must be a pseudonymous identifier of 1 to 128 characters '
        'without whitespace or "@".',
    issues: issues,
  );
  final String occurredAt = _normalizeUtcTimestamp(map['occurred_at'], issues);
  final String userId = _validateRequiredString(
    input: map,
    key: 'user_id',
    pattern: _identifierPattern,
    patternMessage:
        'Must be a pseudonymous identifier of 1 to 128 characters '
        'without whitespace or "@".',
    issues: issues,
  );
  final String anonymousId = _validateRequiredString(
    input: map,
    key: 'anonymous_id',
    pattern: _identifierPattern,
    patternMessage:
        'Must be a pseudonymous identifier of 1 to 128 characters '
        'without whitespace or "@".',
    issues: issues,
  );
  final String sessionId = _validateRequiredString(
    input: map,
    key: 'session_id',
    pattern: _identifierPattern,
    patternMessage:
        'Must be a pseudonymous identifier of 1 to 128 characters '
        'without whitespace or "@".',
    issues: issues,
  );
  final String platform = _validateRequiredString(
    input: map,
    key: 'platform',
    pattern: _platformPattern,
    patternMessage: 'Must be a lowercase platform identifier.',
    issues: issues,
  );
  final String appVersion = _validateRequiredString(
    input: map,
    key: 'app_version',
    pattern: _appVersionPattern,
    patternMessage: 'Must be an app version of 1 to 64 characters.',
    issues: issues,
  );
  final String locale = _validateRequiredString(
    input: map,
    key: 'locale',
    pattern: _localePattern,
    patternMessage: 'Must be a locale tag such as en-US.',
    issues: issues,
    maxLength: 20,
  );

  Map<String, Object?>? parsedProperties;
  final Object? rawProperties = map['properties'];
  if (!map.containsKey('properties') || rawProperties == null) {
    issues.add(
      const TelemetryValidationIssue(
        path: 'properties',
        message: 'Required property is missing.',
      ),
    );
  } else if (rawProperties is! Map) {
    issues.add(
      const TelemetryValidationIssue(
        path: 'properties',
        message: 'Must be an object.',
      ),
    );
  } else {
    final Map<String, Object?> properties = <String, Object?>{};
    for (final MapEntry<Object?, Object?> entry in rawProperties.entries) {
      final Object? rawKey = entry.key;
      if (rawKey is! String) {
        issues.add(
          const TelemetryValidationIssue(
            path: 'properties',
            message: 'Property names must be strings.',
          ),
        );
        continue;
      }
      properties[rawKey] = entry.value;
    }

    final Map<String, _PropertySpec>? definition = _eventProperties[eventName];
    if (definition != null) {
      for (final String key in properties.keys) {
        if (!definition.containsKey(key)) {
          issues.add(
            TelemetryValidationIssue(
              path: 'properties.$key',
              message: 'Unknown event-specific property.',
            ),
          );
        }
      }
      final Map<String, Object?> accepted = <String, Object?>{};
      for (final MapEntry<String, _PropertySpec> entry in definition.entries) {
        final String key = entry.key;
        if (!properties.containsKey(key) || properties[key] == null) {
          issues.add(
            TelemetryValidationIssue(
              path: 'properties.$key',
              message: 'Required event-specific property is missing.',
            ),
          );
          continue;
        }
        final Object? value = properties[key];
        final String? message = entry.value.validate(value);
        if (message != null) {
          issues.add(
            TelemetryValidationIssue(path: 'properties.$key', message: message),
          );
          continue;
        }
        accepted[key] = value;
      }
      parsedProperties = accepted;
    } else {
      parsedProperties = properties;
    }
  }

  if (issues.isNotEmpty) {
    throw TelemetryValidationException(issues);
  }

  return _parseValidEvent(
    eventName: eventName,
    eventId: eventId,
    occurredAt: occurredAt,
    userId: userId,
    anonymousId: anonymousId,
    sessionId: sessionId,
    platform: platform,
    appVersion: appVersion,
    locale: locale,
    properties: parsedProperties!,
  );
}
