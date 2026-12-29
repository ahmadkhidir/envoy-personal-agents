/// Typed failures surfaced by the Core Service contract client and transport.
library;

import '../contracts/contract_validation.dart';
import '../contracts/api_error.dart';

/// A validated HTTP error payload returned by the Core Service.
///
/// Features branch on [statusCode] or the semantic getters: 5xx is an inline
/// retry, 401 ends the session and returns to Sign In, 403 is an inline
/// permission message, 409 is a conflict, 422 is validation, and 429 carries a
/// retry-after cooldown (`docs/Envoy/user-flow.md` error recovery).
class CoreApiException implements Exception {
  const CoreApiException({
    required this.statusCode,
    required this.error,
    required this.correlationId,
    this.sessionEnded = false,
  });

  final int statusCode;
  final CoreApiError error;

  /// Correlation id echoed by the response, or the request id when omitted.
  final String correlationId;

  /// True when the client cleared the local Core session because it expired,
  /// was revoked, or rotation was rejected (`NFR-017`).
  final bool sessionEnded;

  String get code => error.code;
  String get message => error.message;
  int? get retryAfterSeconds => error.retryAfterSeconds;

  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isNotFound => statusCode == 404;
  bool get isConflict => statusCode == 409;
  bool get isUnprocessable => statusCode == 422;
  bool get isThrottled => statusCode == 429;
  bool get isServerError => statusCode >= 500 && statusCode < 600;
  bool get isRetryable => isThrottled || isServerError || statusCode == 408;

  @override
  String toString() =>
      'CoreApiException($statusCode $code, correlation_id=$correlationId): '
      '$message';
}

/// Failure before a valid Core Service HTTP response was received.
class CoreTransportException implements Exception {
  const CoreTransportException({
    required this.message,
    this.correlationId,
    this.cause,
  });

  final String message;
  final String? correlationId;
  final Object? cause;

  @override
  String toString() => 'CoreTransportException: $message';
}

/// The Core Service responded with a payload that does not conform to its
/// frozen contract (`apps/mobile/AGENTS.md` contract conformance invariant).
class CoreProtocolException implements Exception {
  CoreProtocolException({
    required this.contractId,
    required this.message,
    required this.correlationId,
    this.statusCode,
    List<ContractValidationIssue> issues = const <ContractValidationIssue>[],
  }) : issues = List<ContractValidationIssue>.unmodifiable(issues);

  final String contractId;
  final String message;
  final String correlationId;
  final int? statusCode;
  final List<ContractValidationIssue> issues;

  @override
  String toString() =>
      'CoreProtocolException($contractId, correlation_id=$correlationId): '
      '$message';
}
