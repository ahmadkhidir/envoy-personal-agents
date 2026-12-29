import 'package:envoy/core/telemetry/telemetry.dart';
import 'package:flutter_test/flutter_test.dart';

const Map<String, Map<String, Object?>>
_validProperties = <String, Map<String, Object?>>{
  'account_created': <String, Object?>{'accountId': 'acc_123'},
  'friendship_invited': <String, Object?>{'friendshipId': 'fr_123'},
  'friendship_activated': <String, Object?>{'friendshipId': 'fr_123'},
  'owner_session_started': <String, Object?>{'ownerSessionId': 'os_123'},
  'owner_session_message_sent': <String, Object?>{'ownerSessionId': 'os_123'},
  'friend_thread_proposed': <String, Object?>{
    'friendThreadId': 'ft_123',
    'ownerSessionId': 'os_123',
  },
  'agent_joining_confirmed': <String, Object?>{
    'friendThreadId': 'ft_123',
    'personalAgentId': 'pa_123',
  },
  'agent_message_sent': <String, Object?>{
    'friendThreadId': 'ft_123',
    'threadMessageId': 'tm_123',
    'personalAgentId': 'pa_123',
  },
  'friend_thread_confirmed': <String, Object?>{'friendThreadId': 'ft_123'},
  'friend_thread_escalated': <String, Object?>{'friendThreadId': 'ft_123'},
  'agent_action_overridden': <String, Object?>{
    'actionLogEntryId': 'al_123',
    'overrideKind': 'edited',
  },
  'approval_decided': <String, Object?>{
    'approvalRequestId': 'ar_123',
    'decision': 'approved',
  },
  'connected_action_completed': <String, Object?>{
    'connectedActionId': 'ca_123',
    'status': 'executed',
  },
  'disclosure_failure_confirmed': <String, Object?>{
    'friendThreadId': 'ft_123',
    'threadMessageId': 'tm_123',
  },
  'model_step_completed': <String, Object?>{
    'featureId': 'FEAT-003',
    'modelUsageRecordId': 'mur_123',
    'correlation_id': 'corr-abc-123',
    'latency_ms': 42.5,
  },
  'onboarding_completed': <String, Object?>{'accountId': 'acc_123'},
  'notification_opened': <String, Object?>{
    'notificationId': 'ntf_123',
    'notificationKind': 'approvalRequest',
  },
  'account_settings_updated': <String, Object?>{
    'accountId': 'acc_123',
    'changedField': 'locale',
  },
  'privacy_request_submitted': <String, Object?>{
    'privacyRequestId': 'pr_123',
    'requestType': 'export',
  },
  'payment_method_connected': <String, Object?>{'paymentMethodId': 'pm_123'},
  'account_recovery_completed': <String, Object?>{'accountId': 'acc_123'},
  'legal_reacceptance_completed': <String, Object?>{
    'accountId': 'acc_123',
    'documentType': 'privacy',
  },
  'account_reactivated': <String, Object?>{'accountId': 'acc_123'},
};

Map<String, Object?> _eventFor(String eventName) {
  return <String, Object?>{
    'event_name': eventName,
    'event_id': 'evt_01HZX000000000000000000000',
    'occurred_at': '2026-12-29T00:00:00.000Z',
    'user_id': 'usr_pseudonymous_123',
    'anonymous_id': 'anon_123',
    'session_id': 'ses_123',
    'platform': 'ios',
    'app_version': '1.0.0',
    'locale': 'en-US',
    'properties': Map<String, Object?>.of(_validProperties[eventName]!),
  };
}

TelemetryValidationException? _captureException(Object? input) {
  try {
    validateTelemetryEvent(input);
    return null;
  } on TelemetryValidationException catch (error) {
    return error;
  }
}

void main() {
  group('telemetry event taxonomy (analytics.md § Event Taxonomy)', () {
    test('lists all 23 EVT-001..EVT-023 events with their anchors', () {
      expect(telemetryEventNames, hasLength(23));
      expect(telemetryEventAnchors.keys.toSet(), telemetryEventNames.toSet());
      for (var index = 0; index < telemetryEventNames.length; index++) {
        final String name = telemetryEventNames[index];
        expect(
          telemetryEventAnchors[name],
          'EVT-${(index + 1).toString().padLeft(3, '0')}',
        );
      }
      expect(telemetryEventAnchors.values.toSet(), hasLength(23));
    });

    test('uses snake_case past-tense event names', () {
      for (final String name in telemetryEventNames) {
        expect(telemetryEventNamePattern.hasMatch(name), isTrue, reason: name);
        expect(
          RegExp(r'^(create|invite|start|send|propose|confirm|decide)_')
              .hasMatch(name),
          isFalse,
          reason: name,
        );
      }
      expect(telemetryEventNamePattern.hasMatch('AccountCreated'), isFalse);
      expect(telemetryEventNamePattern.hasMatch('account create'), isFalse);
      expect(telemetryEventNamePattern.hasMatch('account'), isFalse);
    });

    test('requires every common envelope property on every event', () {
      expect(analyticsCommonProperties, <String>[
        'event_id',
        'occurred_at',
        'user_id',
        'anonymous_id',
        'session_id',
        'platform',
        'app_version',
        'locale',
      ]);

      for (final String field in analyticsCommonProperties) {
        final Map<String, Object?> input = _eventFor('account_created')
          ..remove(field);
        final TelemetryValidationException? error = _captureException(input);
        expect(error, isNotNull, reason: field);
        expect(
          error!.issues.map((TelemetryValidationIssue issue) => issue.path),
          contains(field),
        );
      }
    });

    test('rejects invalid envelope values', () {
      final List<({String label, String path, Map<String, Object?> override})>
      cases = <({String label, String path, Map<String, Object?> override})>[
        (
          label: 'non-UTC occurred_at offset',
          path: 'occurred_at',
          override: <String, Object?>{
            'occurred_at': '2026-12-29T02:00:00+02:00',
          },
        ),
        (
          label: 'missing timezone',
          path: 'occurred_at',
          override: <String, Object?>{'occurred_at': '2026-12-29T00:00:00'},
        ),
        (
          label: 'impossible calendar date',
          path: 'occurred_at',
          override: <String, Object?>{
            'occurred_at': '2026-02-30T00:00:00.000Z',
          },
        ),
        (
          label: 'email used as pseudo id',
          path: 'user_id',
          override: <String, Object?>{'user_id': 'owner@example.com'},
        ),
        (
          label: 'blank session id',
          path: 'session_id',
          override: <String, Object?>{'session_id': ''},
        ),
        (
          label: 'uppercase platform',
          path: 'platform',
          override: <String, Object?>{'platform': 'iOS'},
        ),
        (
          label: 'invalid locale',
          path: 'locale',
          override: <String, Object?>{'locale': 'english language'},
        ),
        (
          label: 'malformed app version',
          path: 'app_version',
          override: <String, Object?>{'app_version': '1.0.0 beta'},
        ),
        (
          label: 'non-object properties',
          path: 'properties',
          override: <String, Object?>{'properties': 'accountId=acc_123'},
        ),
        (
          label: 'unknown envelope property',
          path: 'extra',
          override: <String, Object?>{'extra': 'unexpected'},
        ),
      ];

      for (final ({String label, String path, Map<String, Object?> override})
          item
          in cases) {
        final error = _captureException(<String, Object?>{
          ..._eventFor('account_created'),
          ...item.override,
        });
        expect(error, isNotNull, reason: item.label);
        expect(
          error!.issues.map((TelemetryValidationIssue issue) => issue.path),
          contains(item.path),
          reason: item.label,
        );
      }
    });

    test('normalizes occurred_at to canonical UTC ISO-8601', () {
      final TelemetryEvent event = validateTelemetryEvent(<String, Object?>{
        ..._eventFor('account_created'),
        'occurred_at': '2026-12-29T00:00:00.123456789+00:00',
      });
      expect(event.occurredAt, '2026-12-29T00:00:00.123Z');
      expect(event.toJson()['occurred_at'], '2026-12-29T00:00:00.123Z');
    });

    test('accepts a schema-valid event for every taxonomy name', () {
      for (final String name in telemetryEventNames) {
        final TelemetryEvent event = validateTelemetryEvent(_eventFor(name));
        expect(event.eventName, name);
        expect(event.properties, _validProperties[name]);
      }
    });

    test('rejects unknown or incorrectly cased event names', () {
      for (final String eventName in <String>[
        'AccountCreated',
        'account_create',
        'account created',
        'account_deleted',
        '',
      ]) {
        final error = _captureException(<String, Object?>{
          ..._eventFor('account_created'),
          'event_name': eventName,
        });
        expect(error, isNotNull, reason: eventName);
        expect(
          error!.issues.map((TelemetryValidationIssue issue) => issue.path),
          contains('event_name'),
        );
      }
    });

    test('rejects missing, unknown, or invalid event-specific properties', () {
      final List<
        ({
          String label,
          String path,
          String eventName,
          Map<String, Object?> properties,
        })
      >
      cases =
          <
            ({
              String label,
              String path,
              String eventName,
              Map<String, Object?> properties,
            })
          >[
            (
              label: 'missing required property',
              path: 'properties.accountId',
              eventName: 'account_created',
              properties: <String, Object?>{},
            ),
            (
              label: 'unknown property',
              path: 'properties.friendshipId',
              eventName: 'account_created',
              properties: <String, Object?>{
                'accountId': 'acc_123',
                'friendshipId': 'fr_123',
              },
            ),
            (
              label: 'invalid enum',
              path: 'properties.overrideKind',
              eventName: 'agent_action_overridden',
              properties: <String, Object?>{
                'actionLogEntryId': 'al_123',
                'overrideKind': 'deleted',
              },
            ),
            (
              label: 'invalid notification kind',
              path: 'properties.notificationKind',
              eventName: 'notification_opened',
              properties: <String, Object?>{
                'notificationId': 'ntf_123',
                'notificationKind': 'unknownKind',
              },
            ),
            (
              label: 'invalid feature id',
              path: 'properties.featureId',
              eventName: 'model_step_completed',
              properties: <String, Object?>{
                'featureId': 'FEAT-3',
                'modelUsageRecordId': 'mur_123',
                'correlation_id': 'corr-abc-123',
                'latency_ms': 12.5,
              },
            ),
            (
              label: 'negative latency',
              path: 'properties.latency_ms',
              eventName: 'model_step_completed',
              properties: <String, Object?>{
                'featureId': 'FEAT-003',
                'modelUsageRecordId': 'mur_123',
                'correlation_id': 'corr-abc-123',
                'latency_ms': -1,
              },
            ),
            (
              label: 'non-finite latency',
              path: 'properties.latency_ms',
              eventName: 'model_step_completed',
              properties: <String, Object?>{
                'featureId': 'FEAT-003',
                'modelUsageRecordId': 'mur_123',
                'correlation_id': 'corr-abc-123',
                'latency_ms': double.nan,
              },
            ),
            (
              label: 'non-string required id',
              path: 'properties.accountId',
              eventName: 'account_created',
              properties: <String, Object?>{'accountId': 123},
            ),
          ];

      for (final ({
            String label,
            String path,
            String eventName,
            Map<String, Object?> properties,
          })
          item
          in cases) {
        final error = _captureException(<String, Object?>{
          ..._eventFor(item.eventName),
          'properties': item.properties,
        });
        expect(error, isNotNull, reason: item.label);
        expect(
          error!.issues.map((TelemetryValidationIssue issue) => issue.path),
          contains(item.path),
          reason: item.label,
        );
      }
    });

    test('rejects non-object envelopes and non-string property keys', () {
      expect(_captureException(<Object?>[1, 2, 3]), isNotNull);
      expect(_captureException(null), isNotNull);
      expect(_captureException('account_created'), isNotNull);

      final Map<String, Object?> nonStringProperties = _eventFor(
        'account_created',
      );
      nonStringProperties['properties'] = <Object?, Object?>{1: 'acc_123'};
      final error = _captureException(nonStringProperties);
      expect(error, isNotNull);
      expect(
        error!.issues.map((TelemetryValidationIssue issue) => issue.path),
        contains('properties'),
      );
    });
  });
}
