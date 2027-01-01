import 'package:envoy/l10n/l10n.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'widget_test_harness.dart';

void main() {
  test('the declared Phase 1 and Phase 2 route assets map to unique bundled '
      'paths and non-empty screen-reader labels', () {
    final EnvoyLocalizations l10n = lookupEnvoyLocalizations(
      const Locale('en'),
    );
    final Set<String> paths = <String>{};
    for (final EnvoyRouteAsset asset in EnvoyRouteAsset.values) {
      expect(asset.assetPath, startsWith('assets/illustrations/'));
      expect(paths.add(asset.assetPath), isTrue);
      expect(asset.semanticLabel(l10n).trim(), isNotEmpty);
    }
    expect(EnvoyRouteAsset.values, hasLength(12));
    expect(
      EnvoyRouteAsset.noOwnerSessionsRoute.assetPath,
      'assets/illustrations/no-owner-sessions-route/master.png',
    );
    expect(
      EnvoyRouteAsset.noConfirmedMemoryRoute.assetPath,
      'assets/illustrations/no-confirmed-memory-route/master.png',
    );
    expect(
      EnvoyRouteAsset.noApprovalRequestsRoute.assetPath,
      'assets/illustrations/no-approval-requests-route/master.png',
    );
    expect(
      EnvoyRouteAsset.noOwnerProfileRoute.assetPath,
      'assets/illustrations/no-owner-profile-route/master.png',
    );
  });

  testWidgets('illustration exposes its screen-reader label and uses the '
      'static fallback under reduced motion', (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(
      wrapEnvoyWidget(
        const EnvoyRouteIllustration(
          asset: EnvoyRouteAsset.noFriendConnectionsRoute,
        ),
        disableAnimations: true,
      ),
    );
    await tester.pump();
    expect(
      find.bySemanticsLabel(
        'Two personal agents waiting for mutual '
        'consent, pointing toward inviting a friend.',
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate((Widget w) => w is TweenAnimationBuilder<double>),
      findsNothing,
    );
    handle.dispose();
  });

  testWidgets(
    'illustration animates its entrance unless reduced motion is on',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        wrapEnvoyWidget(
          const EnvoyRouteIllustration(
            asset: EnvoyRouteAsset.firstPersonalAgentRoute,
          ),
        ),
      );
      expect(
        find.byWidgetPredicate(
          (Widget w) => w is TweenAnimationBuilder<double>,
        ),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
    },
  );
}
