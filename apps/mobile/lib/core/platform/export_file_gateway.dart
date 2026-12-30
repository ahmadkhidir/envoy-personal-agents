/// Provider-neutral export-delivery boundary
/// (`docs/Envoy/screens/13-settings.md`; `FEAT-014`, `C-017`).
///
/// Feature and screen code imports this interface only. The platform binding
/// lives in `share_plus_export_file_gateway.dart`.
library;

/// Result of delivering a privacy export to the platform share/save flow.
enum ExportDeliveryResult {
  /// The platform completed the share/save action.
  delivered,

  /// The owner dismissed the platform share/save flow.
  cancelled,

  /// Delivery could not be completed or confirmed.
  failed,
}

/// Builds the attachment filename for a completed privacy export (`FEAT-014`).
String exportFileName(String privacyRequestId) =>
    'envoy-export-$privacyRequestId.json';

/// Provider-neutral boundary for delivering a completed privacy export as one
/// UTF-8 JSON file named `envoy-export-<privacyRequestId>.json` (`FEAT-014`).
abstract interface class ExportFileGateway {
  /// Delivers [jsonBytes] through the platform share/save flow as the single
  /// file named by [exportFileName] for [privacyRequestId].
  ///
  /// Implementations must never log the exported payload.
  Future<ExportDeliveryResult> deliverExport({
    required String privacyRequestId,
    required List<int> jsonBytes,
  });
}
