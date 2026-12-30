import 'dart:async';

import 'package:envoy/app/app.dart';
import 'package:envoy/app/app_deep_links.dart';
import 'package:envoy/app/app_launch_surface.dart';
import 'package:envoy/app/app_localizations.dart';
import 'package:envoy/app/app_route_error_view.dart';
import 'package:envoy/app/app_router.dart';
import 'package:envoy/app/app_routes.dart';
import 'package:envoy/app/l10n/app_shell_l10n.dart';
import 'package:envoy/core/auth/auth.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/features/auth/recover_access/recover_access.dart';
import 'package:envoy/features/auth/sign_in/sign_in.dart';
import 'package:envoy/features/auth/sign_up/sign_up.dart';
import 'package:envoy/features/friends/friends.dart';
import 'package:envoy/features/notifications/notifications.dart';
import 'package:envoy/features/onboarding/onboarding.dart';
import 'package:envoy/features/safety/safety.dart';
import 'package:envoy/features/settings/settings.dart';
import 'package:envoy/l10n/l10n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/auth/fake_auth_gateway.dart';
import '../core/network/fake_core_transport.dart';
import 'shell_test_harness.dart';

const List<String> _phaseOneRoutes = <String>[
  AppRoutes.signIn,
  AppRoutes.signUp,
  AppRoutes.recoverAccess,
  AppRoutes.onboarding,
  AppRoutes.friendConnections,
  AppRoutes.notifications,
  AppRoutes.settings,
  AppRoutes.safetyHelp,
];

const Map<String, Type> _phaseOneScreenTypes = <String, Type>{
  AppRoutes.signIn: SignInScreen,
  AppRoutes.signUp: SignUpScreen,
  AppRoutes.recoverAccess: RecoverAccessScreen,
  AppRoutes.onboarding: OnboardingScreen,
  AppRoutes.friendConnections: FriendConnectionsScreen,
  AppRoutes.notifications: NotificationsScreen,
  AppRoutes.settings: SettingsScreen,
  AppRoutes.safetyHelp: SafetyScreen,
};

const List<String> _laterPhaseRoutes = <String>[
  AppRoutes.ownerSessions,
  '/sessions/ses_1',
  '/threads/thr_1',
  AppRoutes.agentControls,
  AppRoutes.memory,
  AppRoutes.approvals,
  AppRoutes.actionLog,
  AppRoutes.ownerProfile,
  AppRoutes.paymentMethods,
];

/// A fake authentication gateway whose launch identity check stays pending
/// until the test completes it, so the launch surface can be inspected.
class _DelayedAuthGateway extends FakeAuthGateway {
  final Completer<AuthIdentity?> _currentIdentity = Completer<AuthIdentity?>();

  @override
  Future<AuthIdentity?> currentIdentity({bool refresh = false}) =>
      _currentIdentity.future;

  void completeIdentity(AuthIdentity? identity) {
    if (!_currentIdentity.isCompleted) {
      _currentIdentity.complete(identity);
    }
  }
}

Future<void> _pumpFrames(WidgetTester tester, {int frames = 12}) async {
  for (var index = 0; index < frames; index++) {
    await tester.pump(const Duration(milliseconds: 80));
  }
}

Future<GoRouter> _pumpApp(
  WidgetTester tester,
  ShellHarness harness, {
  String initialLocation = AppRoutes.launch,
  Map<String, AppRouteWidgetBuilder>? routes,
}) async {
  final Provider<GoRouter> routerProvider = Provider<GoRouter>((Ref ref) {
    return createEnvoyRouter(
      ref: ref,
      initialLocation: initialLocation,
      routes: routes,
    );
  });
  final GoRouter router = harness.container.read(routerProvider);
  addTearDown(router.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: harness.container,
      child: EnvoyApp(router: router),
    ),
  );
  await _pumpFrames(tester);
  return router;
}

Map<String, AppRouteWidgetBuilder> _textRoutes() {
  AppRouteWidgetBuilder text(String label) {
    return (BuildContext context, Map<String, String> parameters) =>
        Scaffold(body: Text(label));
  }

  return <String, AppRouteWidgetBuilder>{
    AppRoutes.signIn: text('Sign In destination'),
    AppRoutes.signUp: text('Sign Up destination'),
    AppRoutes.recoverAccess: text('Recover Access destination'),
    AppRoutes.onboarding: text('Onboarding destination'),
    AppRoutes.friendConnections: text('Friends destination'),
    AppRoutes.notifications: text('Notifications destination'),
    AppRoutes.settings: text('Settings destination'),
    AppRoutes.safetyHelp: text('Safety destination'),
  };
}

void main() {
  test('only the eight Phase 1 screen routes are registered by default', () {
    expect(phaseOneRouteBuilders.keys.toSet(), _phaseOneRoutes.toSet());
    expect(phaseOneRouteBuilders, hasLength(8));
    for (final String later in _laterPhaseRoutes) {
      expect(phaseOneRouteBuilders.containsKey(later), isFalse);
    }
    expect(phaseOneRouteBuilders.containsKey(AppRoutes.launch), isFalse);
  });

  test('shared, app-shell, and every Phase 1 feature localization delegate '
      'are registered', () {
    expect(appLocalizationsDelegates, contains(EnvoyLocalizations.delegate));
    expect(appLocalizationsDelegates, contains(AppShellLocalizations.delegate));
    expect(appLocalizationsDelegates, contains(SignInLocalizations.delegate));
    expect(appLocalizationsDelegates, contains(SignUpLocalizations.delegate));
    expect(
      appLocalizationsDelegates,
      contains(RecoverAccessLocalizations.delegate),
    );
    expect(
      appLocalizationsDelegates,
      contains(OnboardingLocalizations.delegate),
    );
    expect(appLocalizationsDelegates, contains(FriendsLocalizations.delegate));
    expect(
      appLocalizationsDelegates,
      contains(NotificationsLocalizations.delegate),
    );
    expect(appLocalizationsDelegates, contains(SettingsLocalizations.delegate));
    expect(appLocalizationsDelegates, contains(SafetyLocalizations.delegate));
    expect(
      appLocalizationsDelegates,
      contains(GlobalMaterialLocalizations.delegate),
    );
  });

  testWidgets('public Phase 1 routes render their registered screens', (
    WidgetTester tester,
  ) async {
    for (final String route in <String>[
      AppRoutes.signIn,
      AppRoutes.signUp,
      AppRoutes.recoverAccess,
    ]) {
      final ShellHarness harness = ShellHarness();
      addTearDown(harness.dispose);
      await harness.initialize();
      await _pumpApp(tester, harness, initialLocation: route);
      expect(
        find.byType(_phaseOneScreenTypes[route]!),
        findsOneWidget,
        reason: route,
      );
      expect(tester.takeException(), isNull, reason: route);
    }
  });

  testWidgets('authenticated Phase 1 routes render their registered screens', (
    WidgetTester tester,
  ) async {
    for (final String route in <String>[
      AppRoutes.onboarding,
      AppRoutes.friendConnections,
      AppRoutes.notifications,
      AppRoutes.settings,
      AppRoutes.safetyHelp,
    ]) {
      final ShellHarness harness = ShellHarness();
      addTearDown(harness.dispose);
      await harness.initialize();
      await harness.authenticate();
      await _pumpApp(tester, harness, initialLocation: route);
      expect(
        find.byType(_phaseOneScreenTypes[route]!),
        findsOneWidget,
        reason: route,
      );
      expect(tester.takeException(), isNull, reason: route);
    }
  });

  testWidgets('later-phase destinations render the route-error view and '
      'return to an available Phase 1 screen', (WidgetTester tester) async {
    final ShellHarness harness = ShellHarness();
    addTearDown(harness.dispose);
    await harness.initialize();
    await harness.authenticate();

    final GoRouter router = await _pumpApp(
      tester,
      harness,
      initialLocation: AppRoutes.ownerSessions,
    );
    for (final String route in _laterPhaseRoutes) {
      router.go(route);
      await _pumpFrames(tester);
      expect(find.byType(AppRouteErrorView), findsOneWidget, reason: route);
      expect(find.text('Owner Sessions'), findsNothing, reason: route);
    }

    await tester.tap(
      find.byKey(const ValueKey<String>('app-route-error-return')),
    );
    await _pumpFrames(tester);
    expect(find.byType(FriendConnectionsScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.friendConnections);
  });

  testWidgets('unknown routes also render the designed route-error view', (
    WidgetTester tester,
  ) async {
    final ShellHarness harness = ShellHarness();
    addTearDown(harness.dispose);
    await harness.initialize();
    await harness.authenticate();
    final GoRouter router = await _pumpApp(
      tester,
      harness,
      initialLocation: '/not-a-declared-route',
    );
    expect(find.byType(AppRouteErrorView), findsOneWidget);
    expect(find.text('Sign In destination'), findsNothing);
    expect(router, isNotNull);
  });

  testWidgets('launch surface shows while session state loads and then '
      'continues to Sign In', (WidgetTester tester) async {
    final _DelayedAuthGateway auth = _DelayedAuthGateway();
    final ShellHarness harness = ShellHarness(authGateway: auth);
    addTearDown(harness.dispose);
    addTearDown(auth.dispose);

    final Provider<GoRouter> routerProvider = Provider<GoRouter>((Ref ref) {
      return createEnvoyRouter(ref: ref);
    });
    final GoRouter router = harness.container.read(routerProvider);
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: harness.container,
        child: EnvoyApp(router: router),
      ),
    );
    await tester.pump();

    expect(find.byType(AppLaunchSurface), findsOneWidget);
    expect(find.text('Envoy'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.bySemanticsLabel('Opening Envoy'), findsOneWidget);

    auth.completeIdentity(null);
    await _pumpFrames(tester);
    expect(find.byType(AppLaunchSurface), findsNothing);
    expect(find.byType(SignInScreen), findsOneWidget);
  });

  testWidgets('launch redirects an authenticated owner without completed '
      'onboarding to Onboarding', (WidgetTester tester) async {
    final ShellHarness harness = ShellHarness()..onboardingCompletedAt = null;
    addTearDown(harness.dispose);
    await harness.initialize();
    await harness.authenticate();
    final GoRouter router = await _pumpApp(tester, harness);
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.onboarding);
  });

  testWidgets('phase-one fallback follows the active gate state', (
    WidgetTester tester,
  ) async {
    final ShellHarness harness = ShellHarness()
      ..onboardingCompletedAt = null
      ..legalStatuses = <Map<String, Object?>>[
        legalStatusJson(documentType: 'terms', requiresAcceptance: true),
      ];
    addTearDown(harness.dispose);
    expect(phaseOneFallbackRoute(harness.controller), AppRoutes.launch);

    await harness.initialize();
    expect(phaseOneFallbackRoute(harness.controller), AppRoutes.signIn);

    await harness.authenticate();
    expect(phaseOneFallbackRoute(harness.controller), AppRoutes.settings);

    harness.legalStatuses = null;
    await harness.controller.refreshStatus();
    expect(phaseOneFallbackRoute(harness.controller), AppRoutes.onboarding);

    harness.onboardingCompletedAt = '2026-12-29T09:00:00.000Z';
    await harness.controller.refreshStatus();
    expect(
      phaseOneFallbackRoute(harness.controller),
      AppRoutes.friendConnections,
    );
  });

  testWidgets('auth gate returns to the requested screen after re-auth', (
    WidgetTester tester,
  ) async {
    final ShellHarness harness = ShellHarness();
    addTearDown(harness.dispose);
    await harness.initialize();
    final GoRouter router = await _pumpApp(
      tester,
      harness,
      initialLocation: AppRoutes.friendConnections,
    );
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(
      router.state.uri.queryParameters['from'],
      AppRoutes.friendConnections,
    );
    expect(harness.controller.returnToRoute, AppRoutes.friendConnections);

    await harness.authenticate();
    await _pumpFrames(tester);
    expect(find.byType(FriendConnectionsScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.friendConnections);
  });

  testWidgets('expired session returns to the same screen after '
      're-authentication', (WidgetTester tester) async {
    final ShellHarness harness = ShellHarness();
    addTearDown(harness.dispose);
    await harness.initialize();
    await harness.authenticate();
    final GoRouter router = await _pumpApp(
      tester,
      harness,
      initialLocation: AppRoutes.friendConnections,
    );
    expect(find.byType(FriendConnectionsScreen), findsOneWidget);

    harness.sessionManager.revoke(reason: CoreSessionEndReason.expired);
    await _pumpFrames(tester);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(
      router.state.uri.queryParameters['from'],
      AppRoutes.friendConnections,
    );
    expect(harness.controller.returnToRoute, AppRoutes.friendConnections);

    await harness.authenticate();
    await _pumpFrames(tester);
    expect(find.byType(FriendConnectionsScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.friendConnections);
  });

  testWidgets('notification deep link survives authentication and opens the '
      'identified notification once', (WidgetTester tester) async {
    final Map<String, Object?> item = <String, Object?>{
      ...notificationJson(id: 'n_deep'),
      'kind': 'system',
    }..remove('actingPersonalAgentId');
    final ShellHarness harness = ShellHarness()
      ..notificationItemsOverride = <Map<String, Object?>>[item]
      ..unreadCount = 1;
    var readCalls = 0;
    harness.extraHandler = (CoreHttpRequest request, int index) async {
      if (request.method == CoreHttpMethod.put &&
          request.uri.path.endsWith('/notifications/n_deep/read')) {
        readCalls++;
        return jsonResponse(200, <String, Object?>{
          ...item,
          'readAt': '2026-12-30T10:30:00.000Z',
        });
      }
      return null;
    };
    addTearDown(harness.dispose);
    await harness.initialize();

    final String deepLink = AppDeepLinks.notification('n_deep');
    final GoRouter router = await _pumpApp(
      tester,
      harness,
      initialLocation: deepLink,
    );
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(router.state.uri.queryParameters['from'], deepLink);
    expect(harness.controller.returnToRoute, deepLink);

    await harness.authenticate();
    await _pumpFrames(tester, frames: 18);
    expect(readCalls, 1);
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.settings);
  });

  testWidgets('legal re-acceptance gate redirects to Settings and clears '
      'after acceptance refreshes the shell', (WidgetTester tester) async {
    final ShellHarness harness = ShellHarness()
      ..legalStatuses = <Map<String, Object?>>[
        legalStatusJson(documentType: 'terms', requiresAcceptance: true),
        legalStatusJson(documentType: 'privacy'),
        legalStatusJson(documentType: 'aiDisclosure'),
      ];
    addTearDown(harness.dispose);
    await harness.initialize();
    await harness.authenticate();
    final GoRouter router = await _pumpApp(
      tester,
      harness,
      initialLocation: AppRoutes.friendConnections,
    );
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.settings);

    harness.legalStatuses = null;
    await harness.controller.refreshStatus();
    router.go(AppRoutes.friendConnections);
    await _pumpFrames(tester);
    expect(find.byType(FriendConnectionsScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.friendConnections);
  });

  testWidgets('onboarding gate redirects protected destinations and opens '
      'after completion records', (WidgetTester tester) async {
    final ShellHarness harness = ShellHarness()..onboardingCompletedAt = null;
    addTearDown(harness.dispose);
    await harness.initialize();
    await harness.authenticate();
    final GoRouter router = await _pumpApp(
      tester,
      harness,
      initialLocation: AppRoutes.friendConnections,
    );
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.onboarding);

    router.go(AppRoutes.settings);
    await _pumpFrames(tester);
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.onboarding);

    harness.controller.markOnboardingCompleted();
    await _pumpFrames(tester);
    router.go(AppRoutes.settings);
    await _pumpFrames(tester);
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.settings);
  });

  testWidgets('legal and onboarding gates together keep Settings reachable '
      'without a redirect loop', (WidgetTester tester) async {
    final ShellHarness harness = ShellHarness()
      ..onboardingCompletedAt = null
      ..legalStatuses = <Map<String, Object?>>[
        legalStatusJson(documentType: 'terms', requiresAcceptance: true),
      ];
    addTearDown(harness.dispose);
    await harness.initialize();
    await harness.authenticate();
    final GoRouter router = await _pumpApp(
      tester,
      harness,
      initialLocation: AppRoutes.notifications,
    );
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.settings);

    harness.legalStatuses = null;
    await harness.controller.refreshStatus();
    await _pumpFrames(tester);
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.onboarding);
  });

  testWidgets('sign-out, deactivation, and deletion reset the next sign-in '
      'destination', (WidgetTester tester) async {
    for (final CoreSessionEndReason reason in <CoreSessionEndReason>[
      CoreSessionEndReason.signedOut,
      CoreSessionEndReason.accountDeactivated,
      CoreSessionEndReason.accountDeleted,
    ]) {
      final ShellHarness harness = ShellHarness();
      addTearDown(harness.dispose);
      await harness.initialize();
      await harness.authenticate();
      final GoRouter router = await _pumpApp(
        tester,
        harness,
        initialLocation: AppRoutes.settings,
        routes: _textRoutes(),
      );
      expect(find.text('Settings destination'), findsOneWidget);

      harness.sessionManager.revoke(reason: reason);
      await _pumpFrames(tester);
      expect(
        find.text('Sign In destination'),
        findsOneWidget,
        reason: '$reason',
      );
      expect(
        router.state.uri.queryParameters['from'],
        isNull,
        reason: '$reason',
      );
      expect(harness.controller.returnToRoute, isNull, reason: '$reason');

      await harness.authenticate();
      await _pumpFrames(tester);
      expect(
        find.text('Sign In destination'),
        findsOneWidget,
        reason: '$reason',
      );
      expect(
        router.state.uri.queryParameters['from'],
        isNull,
        reason: '$reason',
      );
      expect(harness.controller.returnToRoute, isNull, reason: '$reason');
    }
  });

  testWidgets('recovery completion resets the next sign-in destination', (
    WidgetTester tester,
  ) async {
    final ShellHarness harness = ShellHarness();
    addTearDown(harness.dispose);
    await harness.initialize();
    await harness.authenticate();
    final GoRouter router = await _pumpApp(
      tester,
      harness,
      initialLocation: AppRoutes.recoverAccess,
      routes: _textRoutes(),
    );
    expect(find.text('Recover Access destination'), findsOneWidget);

    harness.sessionManager.revoke(
      reason: CoreSessionEndReason.recoveryCompleted,
    );
    await _pumpFrames(tester);
    router.go(AppRoutes.signIn);
    await _pumpFrames(tester);
    expect(find.text('Sign In destination'), findsOneWidget);
    expect(router.state.uri.queryParameters['from'], isNull);
    expect(harness.controller.returnToRoute, isNull);

    await harness.authenticate();
    await _pumpFrames(tester);
    expect(find.text('Sign In destination'), findsOneWidget);
    expect(router.state.uri.queryParameters['from'], isNull);
    expect(harness.controller.returnToRoute, isNull);
  });

  testWidgets('sign-up and recovery navigation returns to Sign In', (
    WidgetTester tester,
  ) async {
    final ShellHarness harness = ShellHarness();
    addTearDown(harness.dispose);
    await harness.initialize();
    final GoRouter router = await _pumpApp(
      tester,
      harness,
      initialLocation: AppRoutes.signUp,
    );
    await tester.ensureVisible(find.text('Sign in'));
    await tester.tap(find.text('Sign in'));
    await _pumpFrames(tester);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.signIn);

    router.go(AppRoutes.recoverAccess);
    await _pumpFrames(tester);
    expect(find.byType(RecoverAccessScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.recoverAccess);
    await tester.ensureVisible(find.text('Back to Sign In'));
    await tester.tap(find.text('Back to Sign In'));
    await _pumpFrames(tester);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.signIn);
  });
}
