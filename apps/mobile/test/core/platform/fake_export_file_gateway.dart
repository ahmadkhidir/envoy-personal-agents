import 'package:envoy/core/platform/platform.dart';

/// One recorded [ExportFileGateway] delivery attempt.
class FakeExportDelivery {
  FakeExportDelivery({
    required this.privacyRequestId,
    required List<int> jsonBytes,
  }) : jsonBytes = List<int>.unmodifiable(jsonBytes);

  final String privacyRequestId;
  final List<int> jsonBytes;
}

/// Deterministic [ExportFileGateway] fake with no share-sheet calls.
class FakeExportFileGateway implements ExportFileGateway {
  FakeExportFileGateway({
    this.result = ExportDeliveryResult.delivered,
    this.error,
  });

  ExportDeliveryResult result;
  Object? error;
  final List<FakeExportDelivery> deliveries = <FakeExportDelivery>[];

  @override
  Future<ExportDeliveryResult> deliverExport({
    required String privacyRequestId,
    required List<int> jsonBytes,
  }) async {
    deliveries.add(
      FakeExportDelivery(
        privacyRequestId: privacyRequestId,
        jsonBytes: jsonBytes,
      ),
    );
    final Object? failure = error;
    if (failure != null) {
      throw failure;
    }
    return result;
  }
}
