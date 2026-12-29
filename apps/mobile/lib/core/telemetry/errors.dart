/// One validation or content-exclusion failure for a mobile telemetry event.
class TelemetryValidationIssue {
  const TelemetryValidationIssue({required this.path, required this.message});

  /// Dot-separated location in the event envelope, such as `properties.accountId`.
  final String path;

  /// Human-readable reason the value was rejected.
  final String message;

  @override
  String toString() => path.isEmpty ? message : '$path: $message';
}

/// Thrown when a telemetry event fails envelope, taxonomy, or content-exclusion
/// validation (`docs/Envoy/analytics.md` § Event Taxonomy and § Analytics Data Governance).
class TelemetryValidationException implements Exception {
  TelemetryValidationException(
    List<TelemetryValidationIssue> issues, {
    String prefix = 'Invalid telemetry event',
  }) : issues = List<TelemetryValidationIssue>.unmodifiable(issues),
       message =
           '$prefix: ${issues.map((TelemetryValidationIssue issue) => issue.toString()).join('; ')}';

  /// Every validation failure found for the rejected event.
  final List<TelemetryValidationIssue> issues;

  /// Combined diagnostic message. Never includes raw property values.
  final String message;

  @override
  String toString() => 'TelemetryValidationException: $message';
}
