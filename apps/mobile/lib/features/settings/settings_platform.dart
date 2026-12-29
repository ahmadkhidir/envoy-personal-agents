/// Platform seams for Screen 13 Settings (`docs/Envoy/screens/13-settings.md`;
/// `FEAT-014`).
///
/// The screen opens device notification settings and saves a completed privacy
/// export through these interfaces so production platform wiring can be
/// replaced in deterministic logic tests.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

/// Failure from a device platform seam with owner-readable copy.
class SettingsPlatformException implements Exception {
  const SettingsPlatformException(this.message);

  final String message;

  @override
  String toString() => 'SettingsPlatformException: $message';
}

/// Opens the device notification settings for Envoy.
abstract interface class NotificationSettingsLauncher {
  Future<void> open();
}

/// Method-channel launcher wired to the host platform's notification settings.
///
/// Platform handlers live in the host projects; when no handler is installed
/// the action surfaces an inline retryable error rather than failing silently.
class PlatformNotificationSettingsLauncher
    implements NotificationSettingsLauncher {
  const PlatformNotificationSettingsLauncher();

  static const MethodChannel _channel = MethodChannel('envoy/settings');

  @override
  Future<void> open() async {
    try {
      await _channel.invokeMethod<void>('openNotificationSettings');
    } on MissingPluginException {
      throw const SettingsPlatformException(
        "We couldn't open notification settings on this device. Open your "
        'device settings and choose Envoy.',
      );
    } on PlatformException catch (error) {
      throw SettingsPlatformException(
        error.message ??
            "We couldn't open notification settings on this device. Try "
                'again.',
      );
    }
  }
}

/// A privacy export file written to device storage.
class SavedExportFile {
  const SavedExportFile({required this.fileName, required this.path});

  final String fileName;
  final String path;
}

/// Writes a completed privacy export as a single UTF-8 JSON file (`C-017`,
/// `FEAT-014`).
abstract interface class ExportFileSaver {
  Future<SavedExportFile> save({
    required String fileName,
    required String jsonContent,
  });
}

/// Default export saver using `dart:io` storage without an extra dependency.
///
/// Production wiring may supply a directory or a platform share/save
/// implementation; tests inject a deterministic saver or temporary directory.
class LocalExportFileSaver implements ExportFileSaver {
  LocalExportFileSaver({this.directory});

  final Directory? directory;

  @override
  Future<SavedExportFile> save({
    required String fileName,
    required String jsonContent,
  }) async {
    if (fileName.isEmpty ||
        fileName.contains('/') ||
        fileName.contains('\\') ||
        fileName.contains('..')) {
      throw ArgumentError.value(fileName, 'fileName', 'Must be a file name.');
    }
    final Directory target = directory ?? Directory.systemTemp;
    if (!await target.exists()) {
      await target.create(recursive: true);
    }
    final File file = File('${target.path}${Platform.pathSeparator}$fileName');
    await file.writeAsBytes(utf8.encode(jsonContent), flush: true);
    return SavedExportFile(fileName: fileName, path: file.path);
  }
}
