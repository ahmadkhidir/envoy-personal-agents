import 'package:envoy/core/telemetry/telemetry.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _eventWithProperty(String key, Object? value) {
  return <String, Object?>{
    'event_name': 'account_created',
    'event_id': 'evt_1',
    'occurred_at': '2026-12-29T00:00:00.000Z',
    'user_id': 'usr_pseudonymous_123',
    'anonymous_id': 'anon_123',
    'session_id': 'ses_123',
    'platform': 'ios',
    'app_version': '1.0.0',
    'locale': 'en-US',
    'properties': <String, Object?>{'accountId': 'acc_123', key: value},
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
  group(
    'telemetry content exclusion (analytics.md § Analytics Data Governance)',
    () {
      test('rejects every forbidden content key on an event', () {
        const List<String> forbiddenKeys = <String>[
          'message',
          'messageBody',
          'message_body',
          'body',
          'content',
          'text',
          'threadPurpose',
          'purpose',
          'memoryText',
          'memory',
          'reportDescription',
          'summary',
          'email',
          'emailAddress',
          'name',
          'displayName',
          'fullName',
          'pushToken',
          'access_token',
          'password',
          'secret',
          'authorization',
          'credential',
          'phoneNumber',
          'addressLine1',
          'cardNumber',
        ];

        for (final String key in forbiddenKeys) {
          final error = _captureException(_eventWithProperty(key, 'sensitive'));
          expect(error, isNotNull, reason: key);
          expect(
            error!.issues.any(
              (TelemetryValidationIssue issue) =>
                  issue.path == 'properties.$key' &&
                  issue.message.contains('forbidden content key'),
            ),
            isTrue,
            reason: key,
          );
          expect(error.toString(), isNot(contains('sensitive')));
        }
      });

      test('rejects forbidden keys nested inside arrays and objects', () {
        final List<TelemetryValidationIssue> issues =
            findForbiddenAnalyticsContent(
              _eventWithProperty('nested', <Object?>[
                <String, Object?>{'messageBody': 'private text'},
                <String, Object?>{'ownerEmail': 'a@b.com'},
              ]),
            );
        expect(
          issues.map((TelemetryValidationIssue issue) => issue.path),
          containsAll(<String>[
            'properties.nested[0].messageBody',
            'properties.nested[1].ownerEmail',
          ]),
        );
      });

      test('rejects forbidden content keys at the top level', () {
        final Map<String, Object?> input = <String, Object?>{
          'event_name': 'account_created',
          'event_id': 'evt_1',
          'occurred_at': '2026-12-29T00:00:00.000Z',
          'user_id': 'usr_pseudonymous_123',
          'anonymous_id': 'anon_123',
          'session_id': 'ses_123',
          'platform': 'ios',
          'app_version': '1.0.0',
          'locale': 'en-US',
          'properties': <String, Object?>{'accountId': 'acc_123'},
          'email': 'owner@example.com',
        };
        final error = _captureException(input);
        expect(error, isNotNull);
        expect(
          error!.issues.map((TelemetryValidationIssue issue) => issue.path),
          contains('email'),
        );
        expect(error.toString(), isNot(contains('owner@example.com')));
      });

      test(
        'rejects email addresses, bearer credentials, and JWTs in values',
        () {
          final error = _captureException(
            _eventWithProperty('accountId', 'owner@example.com'),
          );
          expect(error, isNotNull);
          expect(
            error!.issues.any(
              (TelemetryValidationIssue issue) =>
                  issue.path == 'properties.accountId' &&
                  issue.message.contains('email'),
            ),
            isTrue,
          );
          expect(error.toString(), isNot(contains('owner@example.com')));

          const String jwt =
              'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjMifQ.signature';
          for (final String value in <String>['Bearer $jwt', jwt]) {
            final Map<String, Object?> input = <String, Object?>{
              ..._eventWithProperty('accountId', 'acc_123'),
              'event_name': 'notification_opened',
              'properties': <String, Object?>{
                'notificationId': value,
                'notificationKind': 'system',
              },
            };
            final credentialError = _captureException(input);
            expect(credentialError, isNotNull, reason: value);
            expect(
              credentialError!.issues.any(
                (TelemetryValidationIssue issue) =>
                    issue.path == 'properties.notificationId' &&
                    (issue.message.contains('credentials') ||
                        issue.message.contains('tokens')),
              ),
              isTrue,
              reason: value,
            );
            expect(credentialError.toString(), isNot(contains(jwt)));
          }
        },
      );

      test('allows taxonomy keys that contain safe id words', () {
        final Map<String, Object?> input = <String, Object?>{
          'event_name': 'agent_message_sent',
          'event_id': 'evt_1',
          'occurred_at': '2026-12-29T00:00:00.000Z',
          'user_id': 'usr_pseudonymous_123',
          'anonymous_id': 'anon_123',
          'session_id': 'ses_123',
          'platform': 'android',
          'app_version': '1.2.3',
          'locale': 'en-US',
          'properties': <String, Object?>{
            'friendThreadId': 'ft_123',
            'threadMessageId': 'tm_123',
            'personalAgentId': 'pa_123',
          },
        };
        expect(findForbiddenAnalyticsContent(input), isEmpty);
        final TelemetryEvent event = validateTelemetryEvent(input);
        expect(event.properties, input['properties']);
      });

      test(
        'terminates on cyclic nested payloads without flagging safe keys',
        () {
          final Map<String, Object?> cyclic = <String, Object?>{
            'accountId': 'acc_123',
          };
          cyclic['self'] = cyclic;
          final List<TelemetryValidationIssue> issues =
              findForbiddenAnalyticsContent(
                _eventWithProperty('nested', cyclic),
              );
          expect(issues, isEmpty);
        },
      );
    },
  );
}
