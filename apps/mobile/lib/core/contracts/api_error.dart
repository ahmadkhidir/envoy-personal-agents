/// Error payload shared by every Phase 1 Core Service contract
/// (`.contracts/api/openapi.yaml` `#/components/schemas/Error`).
library;

import 'contract_validation.dart';

/// Validated transport-only error body returned by a Core Service contract.
class CoreApiError {
  const CoreApiError({
    required this.code,
    required this.message,
    this.retryAfterSeconds,
    this.correlationId,
  });

  factory CoreApiError.fromJson(
    Object? json, {
    String path = 'error',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'error',
      path: path,
      allowedKeys: const <String>{
        'code',
        'message',
        'retryAfterSeconds',
        'correlationId',
      },
    );
    return CoreApiError(
      code: reader.requiredString('code'),
      message: reader.requiredString('message'),
      retryAfterSeconds: reader.optionalInt('retryAfterSeconds', minimum: 0),
      correlationId: reader.optionalString('correlationId'),
    );
  }

  /// Stable machine-readable error code.
  final String code;

  /// Owner-readable error text.
  final String message;

  /// Cooldown or lockout time in seconds when throttled.
  final int? retryAfterSeconds;

  /// Correlation id echoed from the request.
  final String? correlationId;

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'code': code,
      'message': message,
      if (retryAfterSeconds != null) 'retryAfterSeconds': retryAfterSeconds,
      if (correlationId != null) 'correlationId': correlationId,
    };
  }
}
