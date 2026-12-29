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

List<File> _dartFiles(Directory root) {
  if (!root.existsSync()) {
    return <File>[];
  }
  return root
      .listSync(recursive: true)
      .whereType<File>()
      .where((File file) => file.path.endsWith('.dart'))
      .toList();
}

String _normalize(File file) => file.path.replaceAll('\\', '/');

/// Provider SDK usage must stay inside adapter files (`ADR-003`).
void main() {
  test(
    'feature and core code uses provider-neutral gateways, not Firebase',
    () {
      final Directory root = _mobileRoot();
      final List<File> scanned = <File>[
        ..._dartFiles(Directory('${root.path}/lib/features')),
        ..._dartFiles(Directory('${root.path}/lib/widgets')),
        ..._dartFiles(Directory('${root.path}/lib/app')),
        ..._dartFiles(Directory('${root.path}/lib/core')),
      ];
      final List<String> violations = <String>[];
      final RegExp firebasePackage = RegExp(
        r'''^\s*import\s+['"]package:firebase_[a-z]+/[^'"]+['"]''',
        multiLine: true,
      );
      final RegExp adapterImport = RegExp(
        r'''^\s*import\s+['"][^'"]*firebase_(?:auth|push)_gateway\.dart['"]''',
        multiLine: true,
      );
      for (final File file in scanned) {
        final String path = _normalize(file);
        if (path.endsWith('/lib/core/auth/firebase_auth_gateway.dart') ||
            path.endsWith('/lib/core/push/firebase_push_gateway.dart')) {
          continue;
        }
        final String source = file.readAsStringSync();
        for (final RegExp pattern in <RegExp>[firebasePackage, adapterImport]) {
          for (final RegExpMatch match in pattern.allMatches(source)) {
            final int line =
                '\n'.allMatches(source.substring(0, match.start)).length + 1;
            violations.add('$path:$line ${match.group(0)!.trim()}');
          }
        }
      }
      expect(violations, isEmpty, reason: violations.join('\n'));
    },
  );
}
