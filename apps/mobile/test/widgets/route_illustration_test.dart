import 'dart:io';

import 'package:envoy/theme/theme.dart';
import 'package:envoy/widgets/route_illustration.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
  test('every Phase 1 route illustration is copied from the ledger and '
      'registered in pubspec', () {
    final Directory mobileRoot = _mobileRoot();
    final Directory repoRoot = mobileRoot.parent.parent;
    final String pubspec = File(
      '${mobileRoot.path}${Platform.pathSeparator}pubspec.yaml',
    ).readAsStringSync();

    expect(RouteIllustration.values, hasLength(8));
    final Set<String> paths = <String>{};
    for (final RouteIllustration illustration in RouteIllustration.values) {
      expect(paths.add(illustration.assetPath), isTrue);
      expect(
        pubspec,
        contains('- ${illustration.assetPath}'),
        reason: illustration.assetPath,
      );

      final File appAsset = File(
        '${mobileRoot.path}${Platform.pathSeparator}'
        '${illustration.assetPath.replaceAll('/', Platform.pathSeparator)}',
      );
      expect(appAsset.existsSync(), isTrue, reason: illustration.assetPath);
      expect(appAsset.lengthSync(), greaterThan(0));

      final String family = illustration.assetPath.split('/')[2];
      final File ledgerAsset = File(
        '${repoRoot.path}${Platform.pathSeparator}.assets'
        '${Platform.pathSeparator}$family${Platform.pathSeparator}master.png',
      );
      expect(ledgerAsset.existsSync(), isTrue, reason: family);
      expect(
        appAsset.readAsBytesSync(),
        ledgerAsset.readAsBytesSync(),
        reason: '${illustration.assetPath} must match the ledger asset',
      );
    }
  });

  testWidgets(
    'route illustration exposes its asset path and accessible label',
    (tester) async {
      for (final RouteIllustration illustration in RouteIllustration.values) {
        await tester.pumpWidget(
          MaterialApp(
            theme: EnvoyTheme.light(),
            home: Scaffold(
              body: EnvoyRouteIllustration(illustration: illustration),
            ),
          ),
        );
        await tester.pump();

        final Image image = tester.widget<Image>(find.byType(Image));
        final AssetImage provider = image.image as AssetImage;
        expect(provider.assetName, illustration.assetPath);
        expect(image.semanticLabel, illustration.semanticLabel);
        expect(image.excludeFromSemantics, isFalse);
      }
    },
  );

  testWidgets('empty semantic label hides a decorative route illustration '
      'from screen readers', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: EnvoyTheme.light(),
        home: const Scaffold(
          body: EnvoyRouteIllustration(
            illustration: RouteIllustration.noNotificationsRoute,
            semanticLabel: '',
          ),
        ),
      ),
    );
    await tester.pump();

    final Image image = tester.widget<Image>(find.byType(Image));
    expect(image.semanticLabel, isNull);
    expect(image.excludeFromSemantics, isTrue);
  });
}
