import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../theme/token_audit.dart';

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

void main() {
  test('app shell and shared widgets have no raw colour, type, spacing, '
      'radius, elevation, or motion literals', () {
    final Directory mobileRoot = _mobileRoot();
    final List<File> files =
        <File>[
            ...Directory(
              '${mobileRoot.path}${Platform.pathSeparator}lib'
              '${Platform.pathSeparator}app',
            ).listSync(recursive: true).whereType<File>(),
            ...Directory(
              '${mobileRoot.path}${Platform.pathSeparator}lib'
              '${Platform.pathSeparator}widgets',
            ).listSync(recursive: true).whereType<File>(),
          ].where((File file) => file.path.endsWith('.dart')).toList()
          ..sort((File a, File b) => a.path.compareTo(b.path));

    expect(files, isNotEmpty);
    final List<TokenViolation> violations = <TokenViolation>[
      for (final File file in files)
        ...auditDartSource(file.readAsStringSync(), file: file.path),
    ];
    expect(violations, isEmpty, reason: violations.join('\n'));
  });
}
