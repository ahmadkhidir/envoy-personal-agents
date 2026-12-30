import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Directory _mobileRoot() {
  var directory = Directory.current;
  while (true) {
    final pubspec = File(
      '${directory.path}${Platform.pathSeparator}pubspec.yaml',
    );
    if (pubspec.existsSync()) {
      final String contents = pubspec.readAsStringSync();
      if (contents.startsWith('name: envoy\n') ||
          contents.contains('\nname: envoy\n')) {
        return directory;
      }
    }
    final parent = directory.parent;
    if (parent.path == directory.path) {
      return Directory.current;
    }
    directory = parent;
  }
}

List<File> _dartFiles(Directory directory) {
  return directory
      .listSync(recursive: true)
      .whereType<File>()
      .where((File file) => file.path.endsWith('.dart'))
      .toList();
}

void main() {
  test('shared widgets contain no inline user-facing string literals '
      '(NFR-027)', () {
    final Directory widgets = Directory(
      '${_mobileRoot().path}${Platform.pathSeparator}lib'
      '${Platform.pathSeparator}widgets',
    );
    final RegExp literalSlot = RegExp(
      r'''(?:Text|labelText|hintText|helperText|errorText|semanticLabel|tooltip|title|message)\s*:\s*['"]''',
    );
    final RegExp directText = RegExp(r'''Text\s*\(\s*['"]''');
    final List<String> violations = <String>[];
    for (final File file in _dartFiles(widgets)) {
      final List<String> lines = file.readAsLinesSync();
      for (var index = 0; index < lines.length; index++) {
        final String line = lines[index];
        final String trimmed = line.trimLeft();
        if (trimmed.startsWith('//') ||
            trimmed.startsWith('///') ||
            trimmed.startsWith('*')) {
          continue;
        }
        if (literalSlot.hasMatch(line) || directText.hasMatch(line)) {
          violations.add('${file.path}:${index + 1} ${line.trim()}');
        }
      }
    }
    expect(violations, isEmpty, reason: violations.join('\n'));
  });

  test('shared widgets and localization files contain no TODO or stub '
      'placeholders', () {
    final Directory lib = Directory(
      '${_mobileRoot().path}${Platform.pathSeparator}lib',
    );
    final RegExp marker = RegExp(r'\b(TODO|FIXME|HACK)\b');
    final List<String> violations = <String>[];
    for (final File file in _dartFiles(lib)) {
      final String normalized = file.path.replaceAll('\\', '/');
      if (!normalized.contains('/lib/widgets/') &&
          !normalized.contains('/lib/l10n/')) {
        continue;
      }
      if (normalized.contains('/generated/')) {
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
}
