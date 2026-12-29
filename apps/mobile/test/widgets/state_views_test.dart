import 'package:envoy/theme/theme.dart';
import 'package:envoy/widgets/route_illustration.dart';
import 'package:envoy/widgets/state_views.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

Widget _stateApp(
  Widget child, {
  ThemeMode themeMode = ThemeMode.light,
  bool disableAnimations = false,
}) {
  return MaterialApp(
    theme: EnvoyTheme.light(),
    darkTheme: EnvoyTheme.dark(),
    themeMode: themeMode,
    home: Builder(
      builder: (BuildContext context) {
        return MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: disableAnimations),
          child: Scaffold(body: child),
        );
      },
    ),
  );
}

void main() {
  testWidgets('loading treatment shows progress and collapses to a static '
      'indicator with reduced motion', (tester) async {
    await tester.pumpWidget(
      _stateApp(const EnvoyStateView.loading(message: 'Fetching sessions.')),
    );
    await tester.pump();

    expect(find.text('Loading'), findsOneWidget);
    expect(find.text('Fetching sessions.'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pumpWidget(
      _stateApp(
        const EnvoyStateView.loading(message: 'Fetching sessions.'),
        disableAnimations: true,
      ),
    );
    await tester.pump();

    expect(find.text('Loading'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byIcon(LucideIcons.hourglass), findsOneWidget);
  });

  testWidgets(
    'empty treatment shows the route illustration and runs its action',
    (tester) async {
      var actions = 0;
      await tester.pumpWidget(
        _stateApp(
          EnvoyStateView.empty(
            illustration: RouteIllustration.noNotificationsRoute,
            title: 'No notifications yet',
            message: 'Invitations and approvals will appear here.',
            actionLabel: 'Open sessions',
            onAction: () => actions++,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(EnvoyRouteIllustration), findsOneWidget);
      expect(find.text('No notifications yet'), findsOneWidget);
      expect(
        find.text('Invitations and approvals will appear here.'),
        findsOneWidget,
      );
      final Size actionSize = tester.getSize(
        find.widgetWithText(FilledButton, 'Open sessions'),
      );
      expect(actionSize.height, greaterThanOrEqualTo(44));
      expect(actionSize.width, greaterThanOrEqualTo(44));
      await tester.tap(find.widgetWithText(FilledButton, 'Open sessions'));
      expect(actions, 1);
    },
  );

  testWidgets(
    'error treatment shows inline retry and disables while retrying',
    (tester) async {
      var retries = 0;
      await tester.pumpWidget(
        _stateApp(
          EnvoyStateView.error(
            message: 'Sessions failed to load.',
            onRetry: () => retries++,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Something went wrong'), findsOneWidget);
      expect(find.text('Sessions failed to load.'), findsOneWidget);
      expect(find.byIcon(LucideIcons.circleAlert), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Try again'));
      expect(retries, 1);

      await tester.pumpWidget(
        _stateApp(
          EnvoyStateView.error(
            message: 'Sessions failed to load.',
            onRetry: () => retries++,
            isRetrying: true,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Trying again…'), findsOneWidget);
      final FilledButton retrying = tester.widget<FilledButton>(
        find.byType(FilledButton),
      );
      expect(retrying.onPressed, isNull);
      await tester.tap(find.byType(FilledButton));
      expect(retries, 1);
    },
  );

  testWidgets('offline treatment names the offline state with a visual', (
    tester,
  ) async {
    await tester.pumpWidget(
      _stateApp(
        const EnvoyStateView.offline(
          message: 'Showing saved sessions. Reconnect to make changes.',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text("You're offline"), findsOneWidget);
    expect(
      find.text('Showing saved sessions. Reconnect to make changes.'),
      findsOneWidget,
    );
    expect(find.byIcon(LucideIcons.cloudOff), findsOneWidget);
  });

  testWidgets('all state treatments lay out at narrow and widest targets with '
      'enlarged text, light and dark themes', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;

    final List<Widget> treatments = <Widget>[
      const EnvoyStateView.loading(
        title: 'Loading owner sessions',
        message: 'Fetching your latest sessions.',
      ),
      const EnvoyStateView.empty(
        illustration: RouteIllustration.firstOwnerSignUpRoute,
        title: 'No owner sessions yet',
        message: 'Start a session with a stated goal for your personal agent.',
        actionLabel: 'Start a session',
      ),
      const EnvoyStateView.error(
        message: 'Your sessions failed to load. Try again.',
        onRetry: _noop,
      ),
      const EnvoyStateView.offline(
        message: 'Showing saved sessions. Reconnect to make changes.',
      ),
    ];

    for (final Size size in <Size>[
      const Size(320, 568),
      const Size(1023, 1366),
    ]) {
      tester.view.physicalSize = size;
      for (final ThemeMode mode in <ThemeMode>[
        ThemeMode.light,
        ThemeMode.dark,
      ]) {
        for (final Widget treatment in treatments) {
          await tester.pumpWidget(_stateApp(treatment, themeMode: mode));
          await tester.pump();
          expect(tester.takeException(), isNull, reason: '$size $mode');
        }
      }
    }
  });
}

void _noop() {}
