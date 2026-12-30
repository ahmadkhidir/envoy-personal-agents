/// Generates one feature-owned gen-l10n catalog without touching the shared
/// `l10n.yaml` root configuration.
///
/// Usage from `apps/mobile/`:
///
/// ```text
/// dart run lib/l10n/generate_feature_l10n.dart lib/features/auth/sign_in
/// ```
///
/// The feature owns `lib/features/<feature>/l10n/<feature>_en.arb` and the
/// generated delegate under `lib/features/<feature>/l10n/generated/`. This
/// tool stages a throwaway Flutter project under `.dart_tool/`, points
/// `flutter gen-l10n` at the feature directory with relative paths, and
/// removes the staging project. Override the defaults with `--template`,
/// `--output-file`, or `--class`.
library;

import 'dart:io';

Future<void> main(List<String> args) async {
  final _FeatureL10nOptions? options = _FeatureL10nOptions.parse(args);
  if (options == null) {
    stderr.writeln(_usage);
    exitCode = 64;
    return;
  }
  final Directory? root = _findProjectRoot(Directory.current);
  if (root == null) {
    stderr.writeln('Run from the apps/mobile Flutter project.');
    exitCode = 66;
    return;
  }
  final String feature = options.featureDir.replaceAll('\\', '/');
  final Directory featureDir = Directory('${root.path}/$feature');
  final Directory arbDir = Directory('${featureDir.path}/l10n');
  final File template = File('${arbDir.path}/${options.template}');
  if (!template.existsSync()) {
    stderr.writeln('Missing feature ARB template: ${template.path}');
    exitCode = 66;
    return;
  }
  Directory('${arbDir.path}/generated').createSync(recursive: true);
  final Directory staging = Directory(
    '${root.path}/.dart_tool/envoy_feature_l10n_$pid',
  )..createSync(recursive: true);
  try {
    File('${staging.path}/pubspec.yaml').writeAsStringSync(
      'name: envoy_feature_l10n_gen\n'
      'environment:\n'
      '  sdk: ^3.14.3\n'
      'flutter:\n'
      '  generate: true\n',
    );
    File('${staging.path}/l10n.yaml').writeAsStringSync(
      'arb-dir: ../../$feature/l10n\n'
      'template-arb-file: ${options.template}\n'
      'output-localization-file: ${options.outputFile}\n'
      'output-class: ${options.outputClass}\n'
      'output-dir: ../../$feature/l10n/generated\n'
      'nullable-getter: false\n'
      'preferred-supported-locales:\n'
      '  - en\n',
    );
    final ProcessResult result = await Process.run(
      'flutter',
      <String>['gen-l10n'],
      workingDirectory: staging.path,
      runInShell: Platform.isWindows,
    );
    stdout.write(result.stdout);
    stderr.write(result.stderr);
    exitCode = result.exitCode;
  } finally {
    if (staging.existsSync()) {
      staging.deleteSync(recursive: true);
    }
  }
}

Directory? _findProjectRoot(Directory start) {
  var directory = start;
  while (true) {
    final File pubspec = File('${directory.path}/pubspec.yaml');
    if (pubspec.existsSync()) {
      final String contents = pubspec.readAsStringSync();
      if (contents.startsWith('name: envoy\n') ||
          contents.contains('\nname: envoy\n')) {
        return directory;
      }
    }
    final Directory parent = directory.parent;
    if (parent.path == directory.path) {
      return null;
    }
    directory = parent;
  }
}

const String _usage =
    'Usage: dart run lib/l10n/generate_feature_l10n.dart '
    '<feature-dir> [--template <file>] [--output-file <file>] '
    '[--class <ClassName>]\n'
    'Example: dart run lib/l10n/generate_feature_l10n.dart '
    'lib/features/auth/sign_in';

class _FeatureL10nOptions {
  const _FeatureL10nOptions({
    required this.featureDir,
    required this.template,
    required this.outputFile,
    required this.outputClass,
  });

  final String featureDir;
  final String template;
  final String outputFile;
  final String outputClass;

  static _FeatureL10nOptions? parse(List<String> args) {
    if (args.isEmpty || args.contains('--help') || args.contains('-h')) {
      return null;
    }
    String? featureDir;
    String? template;
    String? outputFile;
    String? outputClass;
    for (var index = 0; index < args.length; index++) {
      final String arg = args[index];
      String? next() => index + 1 < args.length ? args[++index] : null;
      switch (arg) {
        case '--template':
          template = next();
        case '--output-file':
          outputFile = next();
        case '--class':
          outputClass = next();
        default:
          if (arg.startsWith('--') || featureDir != null) {
            return null;
          }
          featureDir = arg;
      }
    }
    if (featureDir == null) {
      return null;
    }
    final String normalized = featureDir.replaceAll(RegExp(r'/+$'), '');
    final String segment = normalized.split('/').last;
    final String base = template ?? '${segment}_en.arb';
    final String stem = base.endsWith('_en.arb')
        ? base.substring(0, base.length - '_en.arb'.length)
        : base.replaceAll(RegExp(r'\.arb$'), '');
    final String resolvedClass =
        outputClass ?? '${_pascalCase(stem)}Localizations';
    final String resolvedOutput = outputFile ?? '${stem}_localizations.dart';
    return _FeatureL10nOptions(
      featureDir: normalized,
      template: base,
      outputFile: resolvedOutput,
      outputClass: resolvedClass,
    );
  }

  static String _pascalCase(String value) {
    return value
        .split(RegExp(r'[_\-\s]+'))
        .where((String part) => part.isNotEmpty)
        .map((String part) => part[0].toUpperCase() + part.substring(1))
        .join();
  }
}
