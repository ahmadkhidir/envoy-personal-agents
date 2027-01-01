import 'dart:async';

import 'package:envoy/app/app.dart';
import 'package:envoy/app/app_deep_links.dart';
import 'package:envoy/app/app_launch_surface.dart';
import 'package:envoy/app/app_localizations.dart';
import 'package:envoy/app/app_navigation.dart';
import 'package:envoy/app/app_route_error_view.dart';
import 'package:envoy/app/app_router.dart';
import 'package:envoy/app/app_routes.dart';
import 'package:envoy/app/l10n/app_shell_l10n.dart';
import 'package:envoy/core/auth/auth.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/features/agent_controls/agent_controls.dart';
import 'package:envoy/features/approvals/approvals.dart';
import 'package:envoy/features/auth/recover_access/recover_access.dart';
import 'package:envoy/features/auth/sign_in/sign_in.dart';
import 'package:envoy/features/auth/sign_up/sign_up.dart';
import 'package:envoy/features/friends/friends.dart';
import 'package:envoy/features/memory/memory.dart';
import 'package:envoy/features/notifications/notifications.dart';
import 'package:envoy/features/onboarding/onboarding.dart';
import 'package:envoy/features/profile/profile.dart';
import 'package:envoy/features/safety/safety.dart';
import 'package:envoy/features/sessions/owner_session/owner_session.dart';
import 'package:envoy/features/sessions/owner_sessions/owner_sessions.dart';
import 'package:envoy/features/settings/settings.dart';
import 'package:envoy/l10n/l10n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/auth/fake_auth_gateway.dart';
import '../core/network/fake_core_transport.dart';
import 'shell_test_harness.dart';

const List<String> _implementedRoutes = <String>[
  AppRoutes.signIn,
  AppRoutes.ownerSessions,
  AppRoutes.ownerSessionPattern,
  AppRoutes.friendConnections,
  AppRoutes.agentControls,
  AppRoutes.memory,
  AppRoutes.approvals,
  AppRoutes.signUp,
  AppRoutes.onboarding,
  AppRoutes.notifications,
  AppRoutes.settings,
  AppRoutes.ownerProfile,
  AppRoutes.safetyHelp,
  AppRoutes.recoverAccess,
];

const List<String> _laterPhaseRoutes = <String>[
  '/threads/thr_1',
  AppRoutes.actionLog,
  AppRoutes.paymentMethods,
];

const Map<String, Type> _screenTypes = <String, Type>{
  AppRoutes.signIn: SignInScreen,
  AppRoutes.signUp: SignUpScreen,
  AppRoutes.recoverAccess: RecoverAccessScreen,
  AppRoutes.onboarding: OnboardingScreen,
  AppRoutes.friendConnections: FriendConnectionsScreen,
  AppRoutes.notifications: NotificationsScreen,
  AppRoutes.settings: SettingsScreen,
  AppRoutes.safetyHelp: SafetyScreen,
  AppRoutes.ownerSessions: OwnerSessionsScreen,
  '/sessions/ses_1': OwnerSessionScreen,
  AppRoutes.agentControls: AgentControlsScreen,
  AppRoutes.memory: MemoryScreen,
  AppRoutes.approvals: ApprovalsScreen,
  AppRoutes.ownerProfile: OwnerProfileScreen,
};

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

  AppRouteWidgetBuilder shellText(String label) {
    return (BuildContext context, Map<String, String> parameters) =>
        Text(label);
  }

  return <String, AppRouteWidgetBuilder>{
    AppRoutes.signIn: text('Sign In destination'),
    AppRoutes.ownerSessions: shellText('Owner Sessions destination'),
    AppRoutes.signUp: text('Sign Up destination'),
    AppRoutes.recoverAccess: text('Recover Access destination'),
    AppRoutes.onboarding: text('Onboarding destination'),
    AppRoutes.friendConnections: shellText('Friends destination'),
    AppRoutes.notifications: shellText('Notifications destination'),
    AppRoutes.settings: shellText('Settings destination'),
    AppRoutes.safetyHelp: shellText('Safety destination'),
  };
}


Future<CoreHttpResponse?> _settingsJsonHandler(
  CoreHttpRequest request,
  int index,
) async {
  if (request.method == CoreHttpMethod.get &&
      request.uri.path.endsWith('/account')) {
    return jsonResponse(200, accountJson());
  }
  if (request.method == CoreHttpMethod.get &&
      request.uri.path.endsWith('/account/sessions')) {
    return jsonResponse(200, <String, Object?>{'items': <Object?>[]});
  }
  return null;
}

void main() {
  test('Phase 1 and Phase 2 screen routes are registered by default and '
      'later-phase routes stay unregistered', () {
    expect(appRouteBuilders.keys.toSet(), _implementedRoutes.toSet());
    expect(appRouteBuilders, hasLength(14));
    for (final String later in _laterPhaseRoutes) {
      expect(appRouteBuilders.containsKey(later), isFalse);
    }
    expect(appRouteBuilders.containsKey(AppRoutes.launch), isFalse);
  });

  test('shared, app-shell, Phase 1, and Phase 2 feature localization '
      'delegates are registered', () {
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
      contains(OwnerSessionsLocalizations.delegate),
    );
    expect(
      appLocalizationsDelegates,
      contains(OwnerSessionLocalizations.delegate),
    );
    expect(
      appLocalizationsDelegates,
      contains(AgentControlsLocalizations.delegate),
    );
    expect(appLocalizationsDelegates, contains(MemoryLocalizations.delegate));
    expect(
      appLocalizationsDelegates,
      contains(ApprovalsLocalizations.delegate),
    );
    expect(appLocalizationsDelegates, contains(ProfileLocalizations.delegate));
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
      expect(find.byType(_screenTypes[route]!), findsOneWidget, reason: route);
      expect(tester.takeException(), isNull, reason: route);
    }
  });

  testWidgets('authenticated Phase 1 and Phase 2 routes render their '
      'registered screens', (WidgetTester tester) async {
    for (final String route in <String>[
      AppRoutes.onboarding,
      AppRoutes.friendConnections,
      AppRoutes.notifications,
      AppRoutes.settings,
      AppRoutes.safetyHelp,
      AppRoutes.ownerSessions,
      '/sessions/ses_1',
      AppRoutes.agentControls,
      AppRoutes.memory,
      AppRoutes.approvals,
      AppRoutes.ownerProfile,
    ]) {
      final ShellHarness harness = ShellHarness();
      addTearDown(harness.dispose);
      await harness.initialize();
      await harness.authenticate();
      await _pumpApp(tester, harness, initialLocation: route);
      expect(find.byType(_screenTypes[route]!), findsOneWidget, reason: route);
      expect(tester.takeException(), isNull, reason: route);
    }
  });

  testWidgets('later-phase destinations render the designed route-error view '
      'and return to Owner Sessions', (WidgetTester tester) async {
    final ShellHarness harness = ShellHarness();
    addTearDown(harness.dispose);
    await harness.initialize();
    await harness.authenticate();

    final GoRouter router = await _pumpApp(
      tester,
      harness,
      initialLocation: '/threads/thr_1',
    );
    for (final String route in _laterPhaseRoutes) {
      router.go(route);
      await _pumpFrames(tester);
      expect(find.byType(AppRouteErrorView), findsOneWidget, reason: route);
      expect(find.byType(OwnerSessionsScreen), findsNothing, reason: route);
      expect(find.byType(FriendConnectionsScreen), findsNothing, reason: route);
    }

    await tester.tap(
      find.byKey(const ValueKey<String>('app-route-error-return')),
    );
    await _pumpFrames(tester);
    expect(find.byType(OwnerSessionsScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.ownerSessions);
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

  testWidgets('launch routes an authenticated owner to Owner Sessions', (
    WidgetTester tester,
  ) async {
    final ShellHarness harness = ShellHarness();
    addTearDown(harness.dispose);
    await harness.initialize();
    await harness.authenticate();
    final GoRouter router = await _pumpApp(tester, harness);
    expect(find.byType(OwnerSessionsScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.ownerSessions);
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

  testWidgets('app fallback follows the active gate state and lands on Owner '
      'Sessions', (WidgetTester tester) async {
    final ShellHarness harness = ShellHarness()
      ..onboardingCompletedAt = null
      ..legalStatuses = <Map<String, Object?>>[
        legalStatusJson(documentType: 'terms', requiresAcceptance: true),
      ];
    addTearDown(harness.dispose);
    expect(appFallbackRoute(harness.controller), AppRoutes.launch);

    await harness.initialize();
    expect(appFallbackRoute(harness.controller), AppRoutes.signIn);

    await harness.authenticate();
    expect(appFallbackRoute(harness.controller), AppRoutes.settings);

    harness.legalStatuses = null;
    await harness.controller.refreshStatus();
    expect(appFallbackRoute(harness.controller), AppRoutes.onboarding);

    harness.onboardingCompletedAt = '2026-12-29T09:00:00.000Z';
    await harness.controller.refreshStatus();
    expect(appFallbackRoute(harness.controller), AppRoutes.ownerSessions);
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

  testWidgets('expired session returns to the same Phase 2 screen after '
      're-authentication', (WidgetTester tester) async {
    final ShellHarness harness = ShellHarness();
    addTearDown(harness.dispose);
    await harness.initialize();
    await harness.authenticate();
    final String sessionRoute = AppRoutes.ownerSession('ses_1');
    final GoRouter router = await _pumpApp(
      tester,
      harness,
      initialLocation: sessionRoute,
    );
    expect(find.byType(OwnerSessionScreen), findsOneWidget);

    harness.sessionManager.revoke(reason: CoreSessionEndReason.expired);
    await _pumpFrames(tester);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(router.state.uri.queryParameters['from'], sessionRoute);
    expect(harness.controller.returnToRoute, sessionRoute);

    await harness.authenticate();
    await _pumpFrames(tester);
    expect(find.byType(OwnerSessionScreen), findsOneWidget);
    expect(router.state.uri.path, sessionRoute);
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

  testWidgets('notification deep link to a Phase 2 destination opens '
      'Approvals after authentication', (WidgetTester tester) async {
    final Map<String, Object?> item = <String, Object?>{
      'id': 'n_approval',
      'accountId': 'acc_1',
      'kind': 'approvalRequest',
      'summary': 'Your personal agent needs approval.',
      'actingPersonalAgentId': 'pa_1',
      'approvalRequestId': 'ar_1',
      'createdAt': '2026-12-30T10:00:00.000Z',
    };
    final ShellHarness harness = ShellHarness()
      ..notificationItemsOverride = <Map<String, Object?>>[item]
      ..unreadCount = 1
      ..pendingApprovalsCount = 1
      ..approvalItems = <Map<String, Object?>>[approvalRequestViewJson()];
    var readCalls = 0;
    harness.extraHandler = (CoreHttpRequest request, int index) async {
      if (request.method == CoreHttpMethod.put &&
          request.uri.path.endsWith('/notifications/n_approval/read')) {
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

    final String deepLink = AppDeepLinks.notification('n_approval');
    final GoRouter router = await _pumpApp(
      tester,
      harness,
      initialLocation: deepLink,
    );
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(router.state.uri.queryParameters['from'], deepLink);

    await harness.authenticate();
    await _pumpFrames(tester, frames: 24);
    expect(readCalls, 1);
    expect(find.byType(ApprovalsScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.approvals);
    expect(harness.controller.pendingApprovalsCount, 1);
  });

  testWidgets('legal re-acceptance gate redirects Phase 2 routes to Settings '
      'and clears after acceptance refreshes the shell', (
    WidgetTester tester,
  ) async {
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
      initialLocation: AppRoutes.approvals,
    );
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.settings);

    harness.legalStatuses = null;
    await harness.controller.refreshStatus();
    router.go(AppRoutes.approvals);
    await _pumpFrames(tester);
    expect(find.byType(ApprovalsScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.approvals);
  });

  testWidgets('onboarding gate redirects Phase 2 protected destinations and '
      'opens after completion records', (WidgetTester tester) async {
    final ShellHarness harness = ShellHarness()..onboardingCompletedAt = null;
    addTearDown(harness.dispose);
    await harness.initialize();
    await harness.authenticate();
    final GoRouter router = await _pumpApp(
      tester,
      harness,
      initialLocation: AppRoutes.memory,
    );
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.onboarding);

    router.go(AppRoutes.ownerProfile);
    await _pumpFrames(tester);
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.onboarding);

    harness.controller.markOnboardingCompleted();
    await _pumpFrames(tester);
    router.go(AppRoutes.ownerProfile);
    await _pumpFrames(tester);
    expect(find.byType(OwnerProfileScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.ownerProfile);
  });

  testWidgets('paused and suspended agent status notices remain visible on '
      'Phase 2 screens', (WidgetTester tester) async {
    for (final String status in <String>['paused', 'suspended']) {
      final ShellHarness harness = ShellHarness()..agentStatus = status;
      addTearDown(harness.dispose);
      await harness.initialize();
      await harness.authenticate();
      final GoRouter router = await _pumpApp(
        tester,
        harness,
        initialLocation: AppRoutes.ownerSessions,
      );
      expect(find.byType(OwnerSessionsScreen), findsOneWidget);
      expect(
        find.text(
          status == 'paused'
              ? 'Your personal agent is paused'
              : 'Your personal agent is suspended',
        ),
        findsOneWidget,
        reason: status,
      );
      expect(router.state.uri.path, AppRoutes.ownerSessions);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }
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

  testWidgets('pending Approvals badge shows only when count is positive with '
      'an accessible label', (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final ShellHarness zeroHarness = ShellHarness();
    addTearDown(zeroHarness.dispose);
    await zeroHarness.initialize();
    await zeroHarness.authenticate();
    await _pumpApp(
      tester,
      zeroHarness,
      initialLocation: AppRoutes.ownerSessions,
    );
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('pending approval')), findsNothing);
    expect(find.text('Approvals'), findsOneWidget);

    final ShellHarness pendingHarness = ShellHarness()
      ..pendingApprovalsCount = 2
      ..approvalItems = <Map<String, Object?>>[approvalRequestViewJson()];
    addTearDown(pendingHarness.dispose);
    await pendingHarness.initialize();
    await pendingHarness.authenticate();
    await _pumpApp(
      tester,
      pendingHarness,
      initialLocation: AppRoutes.approvals,
    );
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel(RegExp('2 pending approvals')),
      findsOneWidget,
    );
    expect(find.byType(ApprovalsScreen), findsOneWidget);
    handle.dispose();
  });

  testWidgets('app resume refreshes the C-045 pending approvals count', (
    WidgetTester tester,
  ) async {
    final ShellHarness harness = ShellHarness()..pendingApprovalsCount = 1;
    addTearDown(harness.dispose);
    await harness.initialize();
    await harness.authenticate();
    final GoRouter router = await _pumpApp(
      tester,
      harness,
      initialLocation: AppRoutes.ownerSessions,
    );
    expect(find.byType(OwnerSessionsScreen), findsOneWidget);
    expect(harness.controller.pendingApprovalsCount, 1);
    expect(harness.approvalsRequests, 1);

    harness.pendingApprovalsCount = 4;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _pumpFrames(tester, frames: 10);

    expect(harness.controller.pendingApprovalsCount, 4);
    expect(harness.approvalsRequests, 2);
    expect(router.state.uri.path, AppRoutes.ownerSessions);
    for (final request in harness.transport.requests) {
      expect(request.headers['X-Correlation-Id'], 'corr-shell-test');
    }
  });

  testWidgets('sign-out, deactivation, and deletion reset the next sign-in '
      'destination to Owner Sessions', (WidgetTester tester) async {
    for (final CoreSessionEndReason reason in <CoreSessionEndReason>[
      CoreSessionEndReason.signedOut,
      CoreSessionEndReason.accountDeactivated,
      CoreSessionEndReason.accountDeleted,
    ]) {
      final ShellHarness harness = ShellHarness()..pendingApprovalsCount = 3;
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
      expect(harness.controller.pendingApprovalsCount, 0, reason: '$reason');

      await harness.authenticate();
      await _pumpFrames(tester);
      expect(
        find.text('Owner Sessions destination'),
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
    expect(find.text('Owner Sessions destination'), findsOneWidget);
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
  test('shell and nested route classification and fallback parents match screens.md', () {
    expect(shellDestinationRoutes, <String>{
      AppRoutes.ownerSessions,
      AppRoutes.friendConnections,
      AppRoutes.approvals,
      AppRoutes.actionLog,
      AppRoutes.notifications,
      AppRoutes.settings,
      AppRoutes.safetyHelp,
    });
    for (final String route in <String>[
      AppRoutes.ownerSessions,
      AppRoutes.friendConnections,
      AppRoutes.approvals,
      AppRoutes.actionLog,
      AppRoutes.notifications,
      AppRoutes.settings,
      AppRoutes.safetyHelp,
      AppRoutes.signIn,
      AppRoutes.onboarding,
    ]) {
      expect(isNestedAppRoute(route), isFalse, reason: route);
    }
    for (final String route in <String>[
      '/sessions/ses_1',
      '/threads/thr_1',
      AppRoutes.agentControls,
      AppRoutes.memory,
      AppRoutes.ownerProfile,
      AppRoutes.paymentMethods,
    ]) {
      expect(isNestedAppRoute(route), isTrue, reason: route);
    }
    expect(nestedFallbackRoute('/sessions/ses_1'), AppRoutes.ownerSessions);
    expect(nestedFallbackRoute('/threads/thr_1'), AppRoutes.friendConnections);
    expect(nestedFallbackRoute(AppRoutes.agentControls), AppRoutes.settings);
    expect(nestedFallbackRoute(AppRoutes.memory), AppRoutes.settings);
    expect(nestedFallbackRoute(AppRoutes.ownerProfile), AppRoutes.settings);
    expect(nestedFallbackRoute(AppRoutes.paymentMethods), AppRoutes.settings);
  });

  testWidgets(
    'shell destinations render inside the shell with drawer and no back arrow',
    (WidgetTester tester) async {
      final ShellHarness harness = ShellHarness();
      addTearDown(harness.dispose);
      await harness.initialize();
      await harness.authenticate();
      await _pumpApp(tester, harness, initialLocation: AppRoutes.safetyHelp);

      expect(find.byType(SafetyScreen), findsOneWidget);
      expect(find.byTooltip('Open navigation menu'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('nested-screen-back')),
        findsNothing,
      );
      expect(find.byTooltip('Go back'), findsNothing);
    },
  );

  testWidgets(
    'nested screens render outside the shell with back and logical fallback parents',
    (WidgetTester tester) async {
      final List<(String, Type, String, Type)> scenarios =
          <(String, Type, String, Type)>[
            (
              '/sessions/ses_1',
              OwnerSessionScreen,
              AppRoutes.ownerSessions,
              OwnerSessionsScreen,
            ),
            (
              AppRoutes.agentControls,
              AgentControlsScreen,
              AppRoutes.settings,
              SettingsScreen,
            ),
            (
              AppRoutes.memory,
              MemoryScreen,
              AppRoutes.settings,
              SettingsScreen,
            ),
            (
              AppRoutes.ownerProfile,
              OwnerProfileScreen,
              AppRoutes.settings,
              SettingsScreen,
            ),
          ];
      for (final (
            String route,
            Type screen,
            String fallback,
            Type fallbackScreen,
          )
          in scenarios) {
        final ShellHarness harness = ShellHarness();
        addTearDown(harness.dispose);
        await harness.initialize();
        await harness.authenticate();
        final GoRouter router = await _pumpApp(
          tester,
          harness,
          initialLocation: route,
        );
        expect(find.byType(screen), findsOneWidget, reason: route);
        expect(
          find.byKey(const ValueKey<String>('nested-screen-back')),
          findsOneWidget,
          reason: route,
        );
        expect(
          find.byTooltip('Open navigation menu'),
          findsNothing,
          reason: route,
        );
        expect(find.byType(Drawer), findsNothing, reason: route);

        await tester.tap(
          find.byKey(const ValueKey<String>('nested-screen-back')),
        );
        await _pumpFrames(tester);
        expect(router.state.uri.path, fallback, reason: route);
        expect(find.byType(fallbackScreen), findsOneWidget, reason: route);
        expect(
          find.byTooltip('Open navigation menu'),
          findsOneWidget,
          reason: route,
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    },
  );

  testWidgets('pushing a nested screen from Settings pops back to Settings', (
    WidgetTester tester,
  ) async {
    final ShellHarness harness = ShellHarness();
    addTearDown(harness.dispose);
    await harness.initialize();
    await harness.authenticate();
    harness.extraHandler = _settingsJsonHandler;
    final GoRouter router = await _pumpApp(
      tester,
      harness,
      initialLocation: AppRoutes.settings,
    );
    await _pumpFrames(tester, frames: 18);
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.byTooltip('Open navigation menu'), findsOneWidget);

    final Finder ownerProfileNav = find.byKey(
      const ValueKey<String>('settings-nav-ownerProfile'),
    );
    await tester.ensureVisible(ownerProfileNav);
    await tester.pump();
    await tester.tap(ownerProfileNav);
    await _pumpFrames(tester, frames: 18);
    expect(router.state.uri.path, AppRoutes.ownerProfile);
    expect(find.byType(OwnerProfileScreen), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('nested-screen-back')),
      findsOneWidget,
    );
    expect(find.byTooltip('Open navigation menu'), findsNothing);

    await tester.tap(find.byKey(const ValueKey<String>('nested-screen-back')));
    await _pumpFrames(tester, frames: 18);
    expect(router.state.uri.path, AppRoutes.settings);
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.byTooltip('Open navigation menu'), findsOneWidget);
  });

  testWidgets(
    'onboarding has no back on first run but pushes with back from Settings',
    (WidgetTester tester) async {
      final ShellHarness firstRun = ShellHarness();
      addTearDown(firstRun.dispose);
      await firstRun.initialize();
      await firstRun.authenticate();
      await _pumpApp(tester, firstRun, initialLocation: AppRoutes.onboarding);
      await _pumpFrames(tester, frames: 18);
      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(find.byTooltip('Go back'), findsNothing);

      final ShellHarness reopened = ShellHarness();
      addTearDown(reopened.dispose);
      await reopened.initialize();
      await reopened.authenticate();
      reopened.extraHandler = _settingsJsonHandler;
      final GoRouter router = await _pumpApp(
        tester,
        reopened,
        initialLocation: AppRoutes.settings,
      );
      await _pumpFrames(tester, frames: 18);
      final Finder onboardingNav = find.byKey(
        const ValueKey<String>('settings-nav-onboarding'),
      );
      await tester.ensureVisible(onboardingNav);
      await tester.pump();
      await tester.tap(onboardingNav);
      await _pumpFrames(tester, frames: 18);
      expect(router.state.uri.path, AppRoutes.onboarding);
      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(find.byTooltip('Go back'), findsOneWidget);

      await tester.tap(find.byTooltip('Go back'));
      await _pumpFrames(tester, frames: 18);
      expect(router.state.uri.path, AppRoutes.settings);
      expect(find.byType(SettingsScreen), findsOneWidget);
    },
  );

  testWidgets(
    'paused agent notice remains on nested screens and opens Settings',
    (WidgetTester tester) async {
      final ShellHarness harness = ShellHarness()..agentStatus = 'paused';
      addTearDown(harness.dispose);
      await harness.initialize();
      await harness.authenticate();
      final GoRouter router = await _pumpApp(
        tester,
        harness,
        initialLocation: AppRoutes.agentControls,
      );
      await _pumpFrames(tester, frames: 18);
      expect(find.byType(AgentControlsScreen), findsOneWidget);
      expect(find.text('Your personal agent is paused'), findsOneWidget);
      await tester.tap(find.text('Open Settings'));
      await _pumpFrames(tester, frames: 18);
      expect(router.state.uri.path, AppRoutes.settings);
      expect(find.byType(SettingsScreen), findsOneWidget);
    },
  );
}
