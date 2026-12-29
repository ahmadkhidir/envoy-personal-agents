import 'package:envoy/app/app.dart';
import 'package:envoy/app/app_router.dart';
import 'package:envoy/app/app_routes.dart';
import 'package:envoy/app/launch_surface.dart';
import 'package:envoy/app/system_ui.dart';
import 'package:envoy/theme/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('app boots the launch surface in light and dark themes', (
    tester,
  ) async {
    final cases = <(ThemeMode, EnvoyColors, Brightness)>[
      (ThemeMode.light, EnvoyColors.light, Brightness.light),
      (ThemeMode.dark, EnvoyColors.dark, Brightness.dark),
    ];

    for (final (mode, colors, brightness) in cases) {
      await tester.pumpWidget(EnvoyApp(themeMode: mode));
      await tester.pumpAndSettle();

      expect(find.byType(AppLaunchSurface), findsOneWidget);
      expect(find.text('Envoy'), findsOneWidget);
      expect(
        tester.element(find.byType(AppLaunchSurface)).colors.surface,
        colors.surface,
      );

      final scaffold = tester.widget<Scaffold>(
        find.descendant(
          of: find.byType(AppLaunchSurface),
          matching: find.byType(Scaffold),
        ),
      );
      expect(scaffold.backgroundColor, colors.surface);

      final overlay = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
        find.descendant(
          of: find.byType(EnvoySystemUi),
          matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
        ),
      );
      expect(overlay.value.statusBarColor, colors.statusBar);
      expect(overlay.value.systemNavigationBarColor, colors.systemNavBar);
      expect(overlay.value.systemNavigationBarDividerColor, colors.border);
      expect(
        overlay.value.statusBarIconBrightness,
        brightness == Brightness.dark ? Brightness.light : Brightness.dark,
      );
    }
  });

  testWidgets('launch surface lays out at narrow and widest mobile targets '
      'with enlarged text', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;

    for (final size in <Size>[const Size(320, 568), const Size(1023, 1366)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(const EnvoyApp(themeMode: ThemeMode.light));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'target $size');
      expect(find.text('Envoy'), findsOneWidget);
    }
  });

  testWidgets('registered future route resolves with decoded path parameters', (
    tester,
  ) async {
    final router = AppRouter(
      routes: <String, AppRouteWidgetBuilder>{
        AppRoutes.ownerSessionPattern: (context, parameters) {
          return Scaffold(
            body: Center(child: Text('session ${parameters['id']}')),
          );
        },
      },
    );

    await tester.pumpWidget(
      EnvoyApp(router: router, themeMode: ThemeMode.light),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AppLaunchSurface), findsOneWidget);

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pushNamed(AppRoutes.ownerSession('session-42'));
    await tester.pumpAndSettle();

    expect(find.text('session session-42'), findsOneWidget);
    expect(find.byType(AppLaunchSurface), findsNothing);
  });
}
