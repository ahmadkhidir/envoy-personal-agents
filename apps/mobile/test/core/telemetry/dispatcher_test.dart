import 'dart:math';

import 'package:envoy/core/telemetry/telemetry.dart';
import 'package:flutter_test/flutter_test.dart';

const TelemetryContext _context = TelemetryContext(
  userId: 'usr_pseudonymous_123',
  anonymousId: 'anon_123',
  sessionId: 'ses_123',
  platform: 'ios',
  appVersion: '1.0.0',
  locale: 'en-US',
);

final DateTime _fixedTime = DateTime.utc(2026, 12, 29, 12, 34, 56, 789);

class _CapturingSink implements TelemetrySink {
  final List<TelemetryDispatchRecord> records = <TelemetryDispatchRecord>[];
  bool available = true;
  int? acceptLimit;

  @override
  Future<void> write(TelemetryDispatchRecord record) {
    final int? limit = acceptLimit;
    if (!available || (limit != null && records.length >= limit)) {
      return Future<void>.error(StateError('sink offline'));
    }
    records.add(record);
    return Future<void>.value();
  }
}

class _AsyncSink implements TelemetrySink {
  bool completed = false;

  @override
  Future<void> write(TelemetryDispatchRecord record) async {
    await Future<void>.value();
    completed = true;
  }
}

class _FailingBuffer implements TelemetryOfflineBuffer {
  @override
  void add(TelemetryDispatchRecord record) {
    throw StateError('buffer unavailable');
  }

  @override
  List<TelemetryDispatchRecord> drain() {
    throw StateError('buffer unavailable');
  }
}

TelemetryDispatcher _dispatcher(
  _CapturingSink sink, {
  TelemetryOfflineBuffer? offlineBuffer,
  String eventId = 'evt-fixed-1',
}) {
  return TelemetryDispatcher(
    sink: sink,
    offlineBuffer: offlineBuffer,
    clock: () => _fixedTime,
    idGenerator: () => eventId,
  );
}

Future<TelemetryValidationException?> _captureDispatchError(
  Future<Object?> future,
) async {
  try {
    await future;
    return null;
  } on TelemetryValidationException catch (error) {
    return error;
  }
}

void main() {
  group('mobile telemetry dispatcher (analytics.md, NFR-040, C-055)', () {
    test('builds a schema-valid envelope with every common property', () async {
      final _CapturingSink sink = _CapturingSink();
      final TelemetryDispatcher dispatcher = _dispatcher(sink);

      final TelemetryDispatchResult result = await dispatcher.dispatch(
        eventName: 'approval_decided',
        properties: <String, Object?>{
          'approvalRequestId': 'ar_123',
          'decision': 'approved',
        },
        context: _context,
        correlationId: 'corr-abc-123',
      );

      expect(result.delivered, isTrue);
      expect(result.buffered, isFalse);
      expect(result.correlationId, 'corr-abc-123');
      expect(sink.records, hasLength(1));
      expect(sink.records.single.correlationId, 'corr-abc-123');

      final TelemetryEvent event = result.event;
      expect(event.eventName, 'approval_decided');
      expect(telemetryEventAnchors[event.eventName], 'EVT-012');
      expect(event.toJson(), <String, Object?>{
        'event_name': 'approval_decided',
        'event_id': 'evt-fixed-1',
        'occurred_at': '2026-12-29T12:34:56.789Z',
        'user_id': 'usr_pseudonymous_123',
        'anonymous_id': 'anon_123',
        'session_id': 'ses_123',
        'platform': 'ios',
        'app_version': '1.0.0',
        'locale': 'en-US',
        'properties': <String, Object?>{
          'approvalRequestId': 'ar_123',
          'decision': 'approved',
        },
      });
      expect(event.toJson().keys, containsAll(analyticsCommonProperties));
      expect(findForbiddenAnalyticsContent(event.toJson()), isEmpty);
    });

    test(
      'normalizes explicit occurredAt to UTC and accepts a custom id',
      () async {
        final _CapturingSink sink = _CapturingSink();
        final TelemetryDispatcher dispatcher = _dispatcher(sink);

        final TelemetryDispatchResult result = await dispatcher.dispatch(
          eventName: 'account_created',
          properties: <String, Object?>{'accountId': 'acc_123'},
          context: _context,
          correlationId: 'corr-custom',
          occurredAt: DateTime.parse('2026-12-29T02:00:00+02:00'),
          eventId: 'evt-custom-1',
        );

        expect(result.event.occurredAt, '2026-12-29T00:00:00.000Z');
        expect(result.event.eventId, 'evt-custom-1');
      },
    );

    test('awaits an asynchronous sink before reporting delivery', () async {
      final _AsyncSink sink = _AsyncSink();
      final TelemetryDispatcher dispatcher = TelemetryDispatcher(
        sink: sink,
        clock: () => _fixedTime,
        idGenerator: () => 'evt-async',
      );

      final TelemetryDispatchResult result = await dispatcher.dispatch(
        eventName: 'account_created',
        properties: <String, Object?>{'accountId': 'acc_123'},
        context: _context,
        correlationId: 'corr-async',
      );

      expect(sink.completed, isTrue);
      expect(result.delivered, isTrue);
    });

    test('generates schema-valid UUID v4 event ids by default', () {
      final RegExp uuidV4 = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      );
      final String generated = generateTelemetryEventId(Random(7));
      expect(uuidV4.hasMatch(generated), isTrue);
      expect(generateTelemetryEventId(Random(7)), generated);

      final Map<String, Object?> envelope = <String, Object?>{
        'event_name': 'account_created',
        'event_id': generated,
        'occurred_at': '2026-12-29T00:00:00.000Z',
        'user_id': 'usr_pseudonymous_123',
        'anonymous_id': 'anon_123',
        'session_id': 'ses_123',
        'platform': 'android',
        'app_version': '1.0.0',
        'locale': 'en-US',
        'properties': <String, Object?>{'accountId': 'acc_123'},
      };
      expect(validateTelemetryEvent(envelope).eventId, generated);
    });

    test(
      'rejects missing or invalid correlation ids without calling the sink',
      () async {
        for (final String correlationId in <String>['', '   ', 'x' * 129]) {
          final _CapturingSink sink = _CapturingSink();
          final TelemetryDispatcher dispatcher = _dispatcher(sink);

          final TelemetryValidationException? error =
              await _captureDispatchError(
                dispatcher.dispatch(
                  eventName: 'account_created',
                  properties: <String, Object?>{'accountId': 'acc_123'},
                  context: _context,
                  correlationId: correlationId,
                ),
              );

          expect(error, isNotNull, reason: correlationId);
          expect(
            error!.issues.every(
              (TelemetryValidationIssue issue) => issue.path == 'correlationId',
            ),
            isTrue,
          );
          expect(sink.records, isEmpty);
        }
      },
    );

    test(
      'rejects invalid events and forbidden content before the sink',
      () async {
        final _CapturingSink sink = _CapturingSink();
        final TelemetryDispatcher dispatcher = _dispatcher(sink);

        Future<TelemetryValidationException?> dispatchApproval({
          TelemetryContext context = _context,
          Map<String, Object?> properties = const <String, Object?>{
            'approvalRequestId': 'ar_123',
            'decision': 'approved',
          },
        }) {
          return _captureDispatchError(
            dispatcher.dispatch(
              eventName: 'approval_decided',
              properties: properties,
              context: context,
              correlationId: 'corr-1',
            ),
          );
        }

        final TelemetryValidationException? missingUserId =
            await dispatchApproval(
              context: const TelemetryContext(
                userId: '',
                anonymousId: 'anon_123',
                sessionId: 'ses_123',
                platform: 'ios',
                appVersion: '1.0.0',
                locale: 'en-US',
              ),
            );
        expect(missingUserId, isNotNull);
        expect(
          missingUserId!.issues.map(
            (TelemetryValidationIssue issue) => issue.path,
          ),
          contains('user_id'),
        );

        final TelemetryValidationException? missingProperty =
            await dispatchApproval(
              properties: <String, Object?>{'approvalRequestId': 'ar_123'},
            );
        expect(missingProperty, isNotNull);
        expect(
          missingProperty!.issues.map(
            (TelemetryValidationIssue issue) => issue.path,
          ),
          contains('properties.decision'),
        );

        final TelemetryValidationException? forbiddenContent =
            await dispatchApproval(
              properties: <String, Object?>{
                'approvalRequestId': 'ar_123',
                'decision': 'approved',
                'messageBody': 'please approve this',
              },
            );
        expect(forbiddenContent, isNotNull);
        expect(
          forbiddenContent!.issues.any(
            (TelemetryValidationIssue issue) =>
                issue.path == 'properties.messageBody' &&
                issue.message.contains('forbidden content key'),
          ),
          isTrue,
        );
        expect(
          forbiddenContent.toString(),
          isNot(contains('please approve this')),
        );

        final TelemetryValidationException? emailValue = await dispatchApproval(
          properties: <String, Object?>{
            'approvalRequestId': 'owner@example.com',
            'decision': 'approved',
          },
        );
        expect(emailValue, isNotNull);
        expect(
          emailValue!.issues.any(
            (TelemetryValidationIssue issue) =>
                issue.path == 'properties.approvalRequestId' &&
                issue.message.contains('email'),
          ),
          isTrue,
        );
        expect(sink.records, isEmpty);
      },
    );

    test('propagates correlation id to model_step_completed and rejects a mismatch', () async {
      final _CapturingSink sink = _CapturingSink();
      final TelemetryDispatcher dispatcher = _dispatcher(sink);
      const Map<String, Object?> properties = <String, Object?>{
        'featureId': 'FEAT-003',
        'modelUsageRecordId': 'mur_123',
        'correlation_id': 'corr-model-1',
        'latency_ms': 12.5,
      };

      final TelemetryDispatchResult result = await dispatcher.dispatch(
        eventName: 'model_step_completed',
        properties: properties,
        context: _context,
        correlationId: 'corr-model-1',
      );
      expect(result.delivered, isTrue);
      expect(sink.records, hasLength(1));
      expect(sink.records.single.correlationId, 'corr-model-1');

      final TelemetryValidationException? error = await _captureDispatchError(
        dispatcher.dispatch(
          eventName: 'model_step_completed',
          properties: properties,
          context: _context,
          correlationId: 'corr-other',
        ),
      );
      expect(error, isNotNull);
      expect(
        error!.issues.any(
          (TelemetryValidationIssue issue) =>
              issue.path == 'properties.correlation_id',
        ),
        isTrue,
      );
      expect(sink.records, hasLength(1));
    });

    test(
      'reports sink failure without throwing when no buffer is configured',
      () async {
        final _CapturingSink sink = _CapturingSink()..available = false;
        final TelemetryDispatcher dispatcher = _dispatcher(sink);

        final TelemetryDispatchResult result = await dispatcher.dispatch(
          eventName: 'account_created',
          properties: <String, Object?>{'accountId': 'acc_123'},
          context: _context,
          correlationId: 'corr-offline',
        );

        expect(result.delivered, isFalse);
        expect(result.buffered, isFalse);
        expect(result.correlationId, 'corr-offline');
      },
    );

    test(
      'buffers offline records with correlation id and flushes in order',
      () async {
        final _CapturingSink sink = _CapturingSink()..available = false;
        final InMemoryTelemetryOfflineBuffer buffer =
            InMemoryTelemetryOfflineBuffer();
        final TelemetryDispatcher dispatcher = _dispatcher(
          sink,
          offlineBuffer: buffer,
        );

        final TelemetryDispatchResult first = await dispatcher.dispatch(
          eventName: 'approval_decided',
          properties: <String, Object?>{
            'approvalRequestId': 'ar_1',
            'decision': 'approved',
          },
          context: _context,
          correlationId: 'corr-offline-1',
        );
        final TelemetryDispatchResult second = await dispatcher.dispatch(
          eventName: 'approval_decided',
          properties: <String, Object?>{
            'approvalRequestId': 'ar_2',
            'decision': 'denied',
          },
          context: _context,
          correlationId: 'corr-offline-2',
        );

        expect(first.delivered, isFalse);
        expect(first.buffered, isTrue);
        expect(second.buffered, isTrue);
        expect(sink.records, isEmpty);
        expect(buffer.length, 2);
        expect(
          buffer.snapshot.map(
            (TelemetryDispatchRecord record) => record.correlationId,
          ),
          <String>['corr-offline-1', 'corr-offline-2'],
        );

        expect(await dispatcher.flushOfflineBuffer(), 0);
        expect(buffer.length, 2);
        expect(sink.records, isEmpty);

        sink.available = true;
        expect(await dispatcher.flushOfflineBuffer(), 2);
        expect(buffer.length, 0);
        expect(
          sink.records.map(
            (TelemetryDispatchRecord record) => record.correlationId,
          ),
          <String>['corr-offline-1', 'corr-offline-2'],
        );
        expect(
          sink.records.map(
            (TelemetryDispatchRecord record) =>
                record.event.properties['approvalRequestId'],
          ),
          <String>['ar_1', 'ar_2'],
        );
      },
    );

    test(
      'returns remaining buffered records when a flush fails partway',
      () async {
        final _CapturingSink sink = _CapturingSink()..acceptLimit = 0;
        final InMemoryTelemetryOfflineBuffer buffer =
            InMemoryTelemetryOfflineBuffer();
        final TelemetryDispatcher dispatcher = _dispatcher(
          sink,
          offlineBuffer: buffer,
        );

        for (final String id in <String>['corr-1', 'corr-2', 'corr-3']) {
          await dispatcher.dispatch(
            eventName: 'account_created',
            properties: <String, Object?>{'accountId': 'acc_123'},
            context: _context,
            correlationId: id,
          );
        }
        expect(buffer.length, 3);

        sink.acceptLimit = 1;
        expect(await dispatcher.flushOfflineBuffer(), 1);
        expect(buffer.length, 2);
        expect(
          buffer.snapshot.map(
            (TelemetryDispatchRecord record) => record.correlationId,
          ),
          <String>['corr-2', 'corr-3'],
        );

        sink.acceptLimit = null;
        expect(await dispatcher.flushOfflineBuffer(), 2);
        expect(buffer.length, 0);
        expect(
          sink.records.map(
            (TelemetryDispatchRecord record) => record.correlationId,
          ),
          <String>['corr-1', 'corr-2', 'corr-3'],
        );
      },
    );

    test('swallows buffer and flush failures without throwing', () async {
      final _CapturingSink sink = _CapturingSink()..available = false;
      final _FailingBuffer buffer = _FailingBuffer();
      final TelemetryDispatcher dispatcher = _dispatcher(
        sink,
        offlineBuffer: buffer,
      );

      final TelemetryDispatchResult result = await dispatcher.dispatch(
        eventName: 'account_created',
        properties: <String, Object?>{'accountId': 'acc_123'},
        context: _context,
        correlationId: 'corr-fail',
      );
      expect(result.delivered, isFalse);
      expect(result.buffered, isFalse);
      expect(await dispatcher.flushOfflineBuffer(), 0);
    });

    test('flushing without an offline buffer is a no-op', () async {
      final _CapturingSink sink = _CapturingSink();
      final TelemetryDispatcher dispatcher = _dispatcher(sink);
      expect(await dispatcher.flushOfflineBuffer(), 0);
    });
  });
}
