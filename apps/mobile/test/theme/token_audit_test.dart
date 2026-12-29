import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'token_audit.dart';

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
  return file.readAsStringSync().contains('\nname: envoy\n') ||
      file.readAsStringSync().startsWith('name: envoy\n');
}

void main() {
  test('lib outside lib/theme has no raw colour, type, spacing, radius, '
      'elevation, or motion literals', () {
    final violations = auditMobileSources(_mobileRoot());
    expect(violations, isEmpty, reason: violations.join('\n'));
  });

  test('audit rejects every raw literal category in Dart source', () {
    const source = '''
class Example {
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.red,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [BoxShadow(color: Color(0xFF112233))],
      ),
      child: const SizedBox(
        height: 24,
        child: Text('label', style: TextStyle(fontSize: 16)),
      ),
    );
  }

  Widget motion() {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeIn,
      child: const Material(elevation: 4),
    );
  }
}
''';
    final violations = auditDartSource(source);
    final categories = violations.map((v) => v.category).toSet();
    expect(
      categories,
      containsAll(<String>[
        'color',
        'type',
        'spacing',
        'radius',
        'elevation',
        'motion',
      ]),
    );
  });

  test('audit allows token expressions and ignores comments and strings', () {
    const source = '''
// Colors.red, TextStyle(fontSize: 12), Duration(milliseconds: 2)
/* BorderRadius.circular(8) and EdgeInsets.all(16) are documentation. */
const note = 'Colors.red is not code';
Widget build(BuildContext context) {
  return Padding(
    padding: EdgeInsets.all(context.spacing.space4),
    child: Text(
      'Envoy',
      style: context.typography.title.copyWith(
        color: context.colors.textPrimary,
      ),
    ),
  );
}
''';
    expect(auditDartSource(source), isEmpty);
  });
}
