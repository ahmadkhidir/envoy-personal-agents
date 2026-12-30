import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Directory _mobileRoot() {
  var directory = Directory.current;
  while (true) {
    final File pubspec = File(
      '${directory.path}${Platform.pathSeparator}pubspec.yaml',
    );
    if (pubspec.existsSync()) {
      final String contents = pubspec.readAsStringSync();
      if (contents.contains('\nname: envoy\n') ||
          contents.startsWith('name: envoy\n')) {
        return directory;
      }
    }
    final Directory parent = directory.parent;
    if (parent.path == directory.path) {
      return Directory.current;
    }
    directory = parent;
  }
}

List<File> _sourcesUnder(Directory root, Set<String> extensions) {
  if (!root.existsSync()) {
    return const <File>[];
  }
  return root
      .listSync(recursive: true)
      .whereType<File>()
      .where(
        (File file) =>
            extensions.any((String extension) => file.path.endsWith(extension)),
      )
      .toList()
    ..sort((File a, File b) => a.path.compareTo(b.path));
}

void main() {
  test('Phase 1 mobile production sources contain no TODO, placeholder stub, '
      'UnimplementedError, or "for now" shortcut '
      '(root AGENTS.md § Definition of Done)', () {
    final Directory mobile = _mobileRoot();
    final List<File> files = <File>[
      ..._sourcesUnder(
        Directory('${mobile.path}${Platform.pathSeparator}lib'),
        <String>{'.dart'},
      ),
      ..._sourcesUnder(
        Directory(
          '${mobile.path}${Platform.pathSeparator}android'
          '${Platform.pathSeparator}app${Platform.pathSeparator}src'
          '${Platform.pathSeparator}main',
        ),
        <String>{'.kt', '.java'},
      ),
      ..._sourcesUnder(
        Directory(
          '${mobile.path}${Platform.pathSeparator}ios'
          '${Platform.pathSeparator}Runner',
        ),
        <String>{'.swift', '.m', '.h'},
      ),
    ];
    final RegExp marker = RegExp(
      r'\b(TODO|FIXME|HACK|UnimplementedError|for now)\b',
      caseSensitive: false,
    );
    final List<String> violations = <String>[];
    for (final File file in files) {
      final String normalized = file.path.replaceAll('\\', '/');
      if (normalized.contains('/generated/') ||
          normalized.endsWith('/GeneratedPluginRegistrant.java')) {
        continue;
      }
      final List<String> lines = file.readAsLinesSync();
      for (var index = 0; index < lines.length; index++) {
        if (marker.hasMatch(lines[index])) {
          violations.add('${file.path}:${index + 1} ${lines[index].trim()}');
        }
      }
    }
    expect(violations, isEmpty, reason: violations.join('\n'));
  });

  test('Phase 1 mobile production sources never write logs, credentials, or '
      'tokens through print/debugPrint/developer.log/native log calls '
      '(apps/mobile/AGENTS.md credential boundary, NFR-015)', () {
    final Directory mobile = _mobileRoot();
    final List<File> files = <File>[
      ..._sourcesUnder(
        Directory('${mobile.path}${Platform.pathSeparator}lib'),
        <String>{'.dart'},
      ),
      ..._sourcesUnder(
        Directory(
          '${mobile.path}${Platform.pathSeparator}android'
          '${Platform.pathSeparator}app${Platform.pathSeparator}src'
          '${Platform.pathSeparator}main',
        ),
        <String>{'.kt', '.java'},
      ),
      ..._sourcesUnder(
        Directory(
          '${mobile.path}${Platform.pathSeparator}ios'
          '${Platform.pathSeparator}Runner',
        ),
        <String>{'.swift', '.m', '.h'},
      ),
    ];
    final RegExp logCall = RegExp(
      r'''(^|[^A-Za-z0-9_])(print|debugPrint|developer\.log|NSLog|println|Log\.[vdwie])\s*\(''',
    );
    final List<String> violations = <String>[];
    for (final File file in files) {
      final String normalized = file.path.replaceAll('\\', '/');
      if (normalized.contains('/generated/') ||
          normalized.endsWith('/GeneratedPluginRegistrant.java')) {
        continue;
      }
      final List<String> lines = file.readAsLinesSync();
      for (var index = 0; index < lines.length; index++) {
        final String trimmed = lines[index].trimLeft();
        if (trimmed.startsWith('//') || trimmed.startsWith('*')) {
          continue;
        }
        if (logCall.hasMatch(lines[index])) {
          violations.add('${file.path}:${index + 1} ${lines[index].trim()}');
        }
      }
    }
    expect(violations, isEmpty, reason: violations.join('\n'));
  });
}
