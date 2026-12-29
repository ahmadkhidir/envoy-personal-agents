import 'dart:async';
import 'dart:math';

import 'errors.dart';
import 'events.dart';

/// Clock used by the dispatcher to stamp events. Inject a fixed clock in tests.
typedef TelemetryClock = DateTime Function();

/// Generator for `event_id` values. Inject a deterministic generator in tests.
typedef TelemetryIdGenerator = String Function();

/// Context shared by every event from one app session.
///
/// `userId` is deliberately required: `docs/Envoy/analytics.md`
/// § Analytics Data Governance forbids emitting an event before account
/// creation ties activity to a pseudonymous `user_id`.
class TelemetryContext {
  const TelemetryContext({
    required this.userId,
    required this.anonymousId,
    required this.sessionId,
    required this.platform,
    required this.appVersion,
    required this.locale,
  });

  final String userId;
  final String anonymousId;
  final String sessionId;
  final String platform;
  final String appVersion;
  final String locale;
}

/// Validated event plus the correlation id that caused it.
class TelemetryDispatchRecord {
  TelemetryDispatchRecord({required this.event, required this.correlationId});

  final TelemetryEvent event;
  final String correlationId;
}

/// Destination for validated telemetry records.
abstract interface class TelemetrySink {
  FutureOr<void> write(TelemetryDispatchRecord record);
}

/// Durable seam for records that could not reach the sink while offline.
///
/// The in-memory implementation below is the deterministic test double;
/// production wiring can supply platform-backed storage without changing the
/// dispatcher.
abstract interface class TelemetryOfflineBuffer {
  FutureOr<void> add(TelemetryDispatchRecord record);

  FutureOr<List<TelemetryDispatchRecord>> drain();
}

/// FIFO in-memory offline buffer used for deterministic tests and fallback.
class InMemoryTelemetryOfflineBuffer implements TelemetryOfflineBuffer {
  final List<TelemetryDispatchRecord> _records = <TelemetryDispatchRecord>[];

  int get length => _records.length;

  List<TelemetryDispatchRecord> get snapshot =>
      List<TelemetryDispatchRecord>.unmodifiable(_records);

  @override
  void add(TelemetryDispatchRecord record) {
    _records.add(record);
  }

  @override
  List<TelemetryDispatchRecord> drain() {
    final List<TelemetryDispatchRecord> drained =
        List<TelemetryDispatchRecord>.unmodifiable(_records);
    _records.clear();
    return drained;
  }
}

/// Outcome of one dispatch attempt. Sink failures never throw to callers.
class TelemetryDispatchResult {
  const TelemetryDispatchResult({
    required this.event,
    required this.correlationId,
    required this.delivered,
    required this.buffered,
  });

  final TelemetryEvent event;
  final String correlationId;

  /// True when the configured sink accepted the record.
  final bool delivered;

  /// True when the sink failed and the offline buffer accepted the record.
  final bool buffered;
}

/// Generate a random UUID v4 event id accepted by the identifier schema.
String generateTelemetryEventId([Random? random]) {
  final Random rng = random ?? Random.secure();
  final List<int> bytes = List<int>.generate(
    16,
    (_) => rng.nextInt(256),
    growable: false,
  );
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final StringBuffer hex = StringBuffer();
  for (final int byte in bytes) {
    hex.write(byte.toRadixString(16).padLeft(2, '0'));
  }
  final String value = hex.toString();
  return '${value.substring(0, 8)}-${value.substring(8, 12)}-'
      '${value.substring(12, 16)}-${value.substring(16, 20)}-'
      '${value.substring(20)}';
}

String _validateCorrelationId(String correlationId) {
  if (correlationId.isEmpty ||
      correlationId.length > 128 ||
      correlationId.trim().isEmpty) {
    throw TelemetryValidationException(<TelemetryValidationIssue>[
      const TelemetryValidationIssue(
        path: 'correlationId',
        message: 'Must be between 1 and 128 non-blank characters (C-055).',
      ),
    ]);
  }
  return correlationId;
}

/// Builds schema-valid telemetry envelopes, validates content exclusions, and
/// delivers records to a pluggable sink with an offline-buffer seam.
///
/// The dispatcher never emits product events on its own; callers choose event
/// names and payloads explicitly. Sink or buffer failures are reported in the
/// result rather than thrown so analytics never blocks a domain action.
class TelemetryDispatcher {
  TelemetryDispatcher({
    required this.sink,
    this.offlineBuffer,
    TelemetryClock? clock,
    TelemetryIdGenerator? idGenerator,
  }) : _clock = clock ?? DateTime.now,
       _idGenerator = idGenerator ?? generateTelemetryEventId;

  final TelemetrySink sink;
  final TelemetryOfflineBuffer? offlineBuffer;
  final TelemetryClock _clock;
  final TelemetryIdGenerator _idGenerator;

  /// Build, validate, and attempt to deliver one event.
  ///
  /// Throws [TelemetryValidationException] before touching the sink when the
  /// correlation id, envelope, taxonomy payload, or content-exclusion rules
  /// fail. A sink failure is caught and optionally buffered.
  Future<TelemetryDispatchResult> dispatch({
    required String eventName,
    required Map<String, Object?> properties,
    required TelemetryContext context,
    required String correlationId,
    DateTime? occurredAt,
    String? eventId,
  }) async {
    final String normalizedCorrelationId = _validateCorrelationId(
      correlationId,
    );
    final DateTime timestamp = (occurredAt ?? _clock()).toUtc();
    final Map<String, Object?> raw = <String, Object?>{
      'event_name': eventName,
      'event_id': eventId ?? _idGenerator(),
      'occurred_at': timestamp.toIso8601String(),
      'user_id': context.userId,
      'anonymous_id': context.anonymousId,
      'session_id': context.sessionId,
      'platform': context.platform,
      'app_version': context.appVersion,
      'locale': context.locale,
      'properties': properties,
    };

    final TelemetryEvent event = validateTelemetryEvent(raw);
    if (event.eventName == 'model_step_completed' &&
        event.properties['correlation_id'] != normalizedCorrelationId) {
      throw TelemetryValidationException(<TelemetryValidationIssue>[
        const TelemetryValidationIssue(
          path: 'properties.correlation_id',
          message:
              'Must match the dispatch correlation id for '
              'model_step_completed (EVT-015).',
        ),
      ]);
    }

    final TelemetryDispatchRecord record = TelemetryDispatchRecord(
      event: event,
      correlationId: normalizedCorrelationId,
    );
    try {
      await sink.write(record);
      return TelemetryDispatchResult(
        event: event,
        correlationId: normalizedCorrelationId,
        delivered: true,
        buffered: false,
      );
    } on Object catch (_) {
      var buffered = false;
      final TelemetryOfflineBuffer? buffer = offlineBuffer;
      if (buffer != null) {
        try {
          await buffer.add(record);
          buffered = true;
        } on Object catch (_) {
          buffered = false;
        }
      }
      return TelemetryDispatchResult(
        event: event,
        correlationId: normalizedCorrelationId,
        delivered: false,
        buffered: buffered,
      );
    }
  }

  /// Retry buffered records in FIFO order.
  ///
  /// Returns how many records the sink accepted. Records at and after the
  /// first failed write are returned to the offline buffer in order.
  Future<int> flushOfflineBuffer() async {
    final TelemetryOfflineBuffer? buffer = offlineBuffer;
    if (buffer == null) {
      return 0;
    }

    late final List<TelemetryDispatchRecord> records;
    try {
      records = List<TelemetryDispatchRecord>.of(await buffer.drain());
    } on Object catch (_) {
      return 0;
    }

    var delivered = 0;
    for (var index = 0; index < records.length; index++) {
      try {
        await sink.write(records[index]);
        delivered++;
      } on Object catch (_) {
        for (final TelemetryDispatchRecord pending in records.skip(index)) {
          try {
            await buffer.add(pending);
          } on Object catch (_) {
            break;
          }
        }
        break;
      }
    }
    return delivered;
  }
}
