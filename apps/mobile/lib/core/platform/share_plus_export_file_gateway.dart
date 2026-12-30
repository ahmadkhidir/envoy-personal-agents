/// `share_plus` binding for [ExportFileGateway]
/// (`docs/Envoy/screens/13-settings.md`; `FEAT-014`, `C-017`).
library;

import 'dart:io';

import 'package:share_plus/share_plus.dart';

import 'export_file_gateway.dart';

typedef ShareInvoker = Future<ShareResult> Function(ShareParams params);

/// Writes the export to a private temporary file, hands it to the platform
/// share/save sheet, and removes the temporary file afterward.
///
/// Export bytes are never logged (`NFR-015`; `apps/mobile/AGENTS.md`
/// credential and privacy boundary).
class SharePlusExportFileGateway implements ExportFileGateway {
  SharePlusExportFileGateway({
    ShareInvoker? share,
    Directory Function()? temporaryDirectory,
  }) : _share = share ?? SharePlus.instance.share,
       _temporaryDirectory = temporaryDirectory ?? (() => Directory.systemTemp);

  final ShareInvoker _share;
  final Directory Function() _temporaryDirectory;

  static const String _mimeType = 'application/json';

  @override
  Future<ExportDeliveryResult> deliverExport({
    required String privacyRequestId,
    required List<int> jsonBytes,
  }) async {
    if (!_isSafeId(privacyRequestId)) {
      return ExportDeliveryResult.failed;
    }
    final String fileName = exportFileName(privacyRequestId);
    Directory? workingDirectory;
    File? file;
    try {
      final Directory root = _temporaryDirectory();
      workingDirectory = await root.createTemp('envoy_export_');
      file = File('${workingDirectory.path}${Platform.pathSeparator}$fileName');
      await file.writeAsBytes(jsonBytes, flush: true);
      final XFile sharedFile = XFile(
        file.path,
        mimeType: _mimeType,
        name: fileName,
      );
      final ShareResult result = await _share(
        ShareParams(
          files: <XFile>[sharedFile],
          fileNameOverrides: <String>[fileName],
          title: fileName,
          subject: fileName,
        ),
      );
      switch (result.status) {
        case ShareResultStatus.success:
          return ExportDeliveryResult.delivered;
        case ShareResultStatus.dismissed:
          return ExportDeliveryResult.cancelled;
        case ShareResultStatus.unavailable:
          return ExportDeliveryResult.failed;
      }
    } on Object {
      return ExportDeliveryResult.failed;
    } finally {
      await _cleanup(file, workingDirectory);
    }
  }

  static bool _isSafeId(String value) {
    if (value.isEmpty || value == '.' || value.contains('..')) {
      return false;
    }
    for (final int codeUnit in value.codeUnits) {
      if (codeUnit <= 0x1f || codeUnit == 0x7f) {
        return false;
      }
    }
    return !value.contains('/') && !value.contains('\\');
  }

  static Future<void> _cleanup(File? file, Directory? directory) async {
    try {
      if (file != null && file.existsSync()) {
        await file.delete();
      }
    } on Object {
      // The platform may still hold the handoff path; cleanup is best effort.
    }
    try {
      if (directory != null && directory.existsSync()) {
        await directory.delete(recursive: true);
      }
    } on Object {
      // The platform may still hold the handoff path; cleanup is best effort.
    }
  }
}
