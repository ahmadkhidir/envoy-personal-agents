import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Directory _mobileRoot() {
  var directory = Directory.current;
  while (true) {
    final pubspec = File(
      '${directory.path}${Platform.pathSeparator}pubspec.yaml',
    );
    if (pubspec.existsSync() && _isMobilePubspec(pubspec)) {
      return directory;
    }
    final parent = directory.parent;
    if (parent.path == directory.path) {
      return Directory.current;
    }
    directory = parent;
  }
}

bool _isMobilePubspec(File file) {
  final contents = file.readAsStringSync();
  return contents.contains('\nname: envoy\n') ||
      contents.startsWith('name: envoy\n');
}

/// Production Dart files outside the telemetry library itself.
List<File> _productSourcesOutsideTelemetry(Directory mobileRoot) {
  final libDir = Directory('${mobileRoot.path}${Platform.pathSeparator}lib');
  return libDir
      .listSync(recursive: true)
      .whereType<File>()
      .where((file) => file.path.endsWith('.dart'))
      .where((file) {
        final normalized = file.path.replaceAll('\\', '/');
        return !normalized.contains('/lib/core/telemetry/');
      })
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
}

void main() {
  test('Phase 0 app code emits no product telemetry events '
      '(analytics.md § Analytics Data Governance)', () {
    final root = _mobileRoot();
    final violations = <String>[];

    for (final file in _productSourcesOutsideTelemetry(root)) {
      final source = file.readAsStringSync();
      final lines = source.split('\n');
      final patterns = <String, RegExp>{
        'telemetry import': RegExp(
          r'''import\s+['"]package:envoy/core/telemetry/''',
        ),
        'telemetry dispatcher': RegExp(r'\bTelemetryDispatcher\s*\('),
        'telemetry dispatch call': RegExp(r'\.dispatch\s*\('),
      };
      for (final entry in patterns.entries) {
        final match = entry.value.firstMatch(source);
        if (match == null) {
          continue;
        }
        final line =
            '\n'.allMatches(source.substring(0, match.start)).length + 1;
        violations.add(
          '${file.path}:$line [${entry.key}] ${lines[line - 1].trim()}',
        );
      }
    }

    expect(violations, isEmpty, reason: violations.join('\n'));
  });
}
