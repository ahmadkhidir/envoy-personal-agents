import 'dart:async';

import 'package:envoy/app/app.dart';
import 'package:envoy/app/app_router.dart';
import 'package:envoy/app/app_routes.dart';
import 'package:envoy/app/launch_surface.dart';
import 'package:envoy/core/auth/auth.dart';
import 'package:envoy/app/system_ui.dart';
import 'package:envoy/theme/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/auth/fake_auth_gateway.dart';
import 'shell_test_harness.dart';

class _PendingAuthGateway extends FakeAuthGateway {
  final Completer<AuthIdentity?> pending = Completer<AuthIdentity?>();

  @override
  Future<AuthIdentity?> currentIdentity({bool refresh = false}) =>
      pending.future;
}

void main() {
  testWidgets('app supplies its own ProviderScope at the root', (tester) async {
    await tester.pumpWidget(const EnvoyApp(themeMode: ThemeMode.light));
    await tester.pumpAndSettle();
    expect(find.byType(AppLaunchSurface), findsOneWidget);
    expect(find.text('Envoy'), findsOneWidget);
  });

  testWidgets('app boots the launch surface in light and dark themes', (
    tester,
  ) async {
    final cases = <(ThemeMode, EnvoyColors, Brightness)>[
      (ThemeMode.light, EnvoyColors.light, Brightness.light),
      (ThemeMode.dark, EnvoyColors.dark, Brightness.dark),
    ];

    for (final (mode, colors, brightness) in cases) {
      final _PendingAuthGateway auth = _PendingAuthGateway();
      final ShellHarness harness = ShellHarness(authGateway: auth);
      addTearDown(harness.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: harness.container,
          child: EnvoyApp(themeMode: mode),
        ),
      );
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
      final _PendingAuthGateway auth = _PendingAuthGateway();
      final ShellHarness harness = ShellHarness(authGateway: auth);
      addTearDown(harness.dispose);
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: harness.container,
          child: const EnvoyApp(themeMode: ThemeMode.light),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'target $size');
      expect(find.text('Envoy'), findsOneWidget);
    }
  });

  testWidgets('a registered declared route resolves with decoded path '
      'parameters', (tester) async {
    final ShellHarness harness = ShellHarness();
    addTearDown(harness.dispose);
    await harness.initialize();
    await harness.authenticate();
    final Provider<GoRouter> routerProvider = Provider<GoRouter>((Ref ref) {
      return createEnvoyRouter(
        ref: ref,
        routes: <String, AppRouteWidgetBuilder>{
          AppRoutes.ownerSessionPattern:
              (BuildContext context, Map<String, String> parameters) {
                return Scaffold(
                  body: Center(child: Text('session ${parameters['id']}')),
                );
              },
        },
      );
    });
    final GoRouter router = harness.container.read(routerProvider);
    addTearDown(router.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: harness.container,
        child: EnvoyApp(router: router, themeMode: ThemeMode.light),
      ),
    );
    await tester.pumpAndSettle();

    router.go(AppRoutes.ownerSession('session-42'));
    await tester.pumpAndSettle();

    expect(find.text('session session-42'), findsOneWidget);
  });
}
