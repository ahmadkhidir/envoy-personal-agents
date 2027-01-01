import 'package:envoy/app/app_deep_links.dart';
import 'package:envoy/app/app_route_error_view.dart';
import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/features/auth/recover_access/recover_access.dart';
import 'package:envoy/features/auth/sign_in/sign_in.dart';
import 'package:envoy/features/auth/sign_up/sign_up.dart';
import 'package:envoy/features/onboarding/onboarding.dart';
import 'package:envoy/features/sessions/owner_sessions/owner_sessions.dart';
import 'package:envoy/features/settings/settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app/shell_test_harness.dart';
import 'phase1_gate_support.dart';

Finder _field(int index) => find.byType(TextField).at(index);

Future<void> _fillSignUp(
  WidgetTester tester, {
  String email = 'maya@example.com',
  String credential = 'correct horse battery staple',
  String displayName = 'Maya',
}) async {
  await enterGateText(tester, _field(0), email);
  await enterGateText(tester, _field(1), credential);
  await enterGateText(tester, _field(2), displayName);
  await tapGate(tester, find.text('I am 18 or older'));
  for (final String title in <String>[
    'Terms of Service',
    'Privacy Policy',
    'AI Disclosure',
  ]) {
    await tapGate(tester, find.text(title));
  }
}

Future<void> _signInWithCredentials(
  WidgetTester tester, {
  String email = 'maya@example.com',
  String password = 'correct horse battery staple',
}) async {
  await enterGateText(tester, _field(0), email);
  await enterGateText(tester, _field(1), password);
  await tapGate(tester, find.text('Continue'));
  await pumpGateFrames(tester, frames: 10);
}

void main() {
  group('Phase 1 gate acceptance: authentication and route gates', () {
    testWidgets(
      'sign-up email verification creates one account through C-002 and '
      'onboarding Continue records C-009 completion',
      (WidgetTester tester) async {
        final GateBackend backend = GateBackend(seedAccount: false);
        final ShellHarness harness = ShellHarness(identity: null);
        final (ShellHarness app, GoRouter router) = await pumpGateApp(
          tester,
          backend: backend,
          harness: harness,
          initialLocation: AppRoutes.signUp,
        );

        expect(find.byType(SignUpScreen), findsOneWidget);
        await _fillSignUp(tester);
        await tapGate(tester, find.text('Create account'));
        await pumpGateFrames(tester, frames: 8);

        expect(app.auth.signUpCount, 1);
        expect(app.auth.sendVerificationCount, 1);
        expect(find.text('Check your email'), findsOneWidget);

        app.auth.markEmailVerified();
        await pumpGateFrames(tester, frames: 6);
        await tapGate(tester, find.text('Create account'));
        await pumpGateFrames(tester, frames: 16);

        expect(router.state.uri.path, AppRoutes.onboarding);
        expect(find.byType(OnboardingScreen), findsOneWidget);
        expect(app.auth.signUpCount, 1);
        expect(
          app.transport.requests
              .where(
                (CoreHttpRequest request) =>
                    request.method == CoreHttpMethod.post &&
                    request.uri.path == '/auth/sign-up',
              )
              .length,
          1,
        );
        final Map<String, Object?> signUpBody = gateBody(
          app.transport.requests.firstWhere(
            (CoreHttpRequest request) =>
                request.uri.path == '/auth/sign-up' &&
                request.method == CoreHttpMethod.post,
          ),
        );
        expect(signUpBody['ageConfirmed'], isTrue);
        expect(signUpBody['displayName'], 'Maya');
        expect(signUpBody['legalAcceptances'], hasLength(3));
        expect(app.sessionManager.isAuthenticated, isTrue);
        expect(backend.hasPersonalAgent, isTrue);
        expect(backend.onboardingCompletedAt, isNull);

        await tapGate(tester, find.text('Continue to Owner Sessions'));
        await pumpGateFrames(tester, frames: 12);
        expect(
          app.transport.requests
              .where(
                (CoreHttpRequest request) =>
                    request.method == CoreHttpMethod.post &&
                    request.uri.path == '/account/onboarding',
              )
              .length,
          1,
        );
        expect(backend.onboardingCompletedAt, isNotNull);
        expect(app.controller.onboardingCompleted, isTrue);
        expect(gateLocation(router), AppRoutes.ownerSessions);
        expect(find.byType(OwnerSessionsScreen), findsOneWidget);
        expect(find.byType(AppRouteErrorView), findsNothing);

        router.go(AppRoutes.actionLog);
        await pumpGateFrames(tester, frames: 6);
        expect(find.byType(AppRouteErrorView), findsOneWidget);
        await tapGate(
          tester,
          find.byKey(const ValueKey<String>('app-route-error-return')),
        );
        expect(find.byType(OwnerSessionsScreen), findsOneWidget);
        expect(router.state.uri.path, AppRoutes.ownerSessions);
        expectCorrelationIds(app);
      },
    );

    testWidgets(
      'sign-in MFA challenge verifies through C-004 and opens Owner Sessions',
      (WidgetTester tester) async {
        final GateBackend backend = GateBackend(mfaEnabled: true);
        final ShellHarness harness = ShellHarness(identity: null);
        final (ShellHarness app, GoRouter router) = await pumpGateApp(
          tester,
          backend: backend,
          harness: harness,
          initialLocation: AppRoutes.signIn,
        );

        await _signInWithCredentials(tester);
        expect(find.text('Check your email'), findsOneWidget);
        expect(find.text('Verify code'), findsOneWidget);
        expect(app.sessionManager.isAuthenticated, isFalse);

        await enterGateText(tester, _field(0), '123456');
        await tapGate(tester, find.text('Verify code'));
        await pumpGateFrames(tester, frames: 14);

        expect(app.sessionManager.isAuthenticated, isTrue);
        expect(gateLocation(router), AppRoutes.ownerSessions);
        expect(find.byType(OwnerSessionsScreen), findsOneWidget);
        expect(find.byType(AppRouteErrorView), findsNothing);
        final CoreHttpRequest continuation = app.transport.requests.firstWhere(
          (CoreHttpRequest request) =>
              request.uri.path == '/auth/sign-in/continuation',
        );
        expect(gateBody(continuation), <String, Object?>{
          'step': 'mfa',
          'mfaChallengeId': 'mfa_1',
          'code': '123456',
        });
        expect(
          app.transport.requests
              .where(
                (CoreHttpRequest request) =>
                    request.method == CoreHttpMethod.post &&
                    request.uri.path == '/auth/sign-in',
              )
              .length,
          1,
        );
        expectCorrelationIds(app);
      },
    );

    testWidgets(
      'sign-in legal re-acceptance shows the pending document, opens C-007, '
      'records C-008 acceptance, and resumes sign-in',
      (WidgetTester tester) async {
        final GateBackend backend = GateBackend(legalAcceptanceRequired: true);
        final ShellHarness harness = ShellHarness(identity: null);
        final (ShellHarness app, GoRouter router) = await pumpGateApp(
          tester,
          backend: backend,
          harness: harness,
          initialLocation: AppRoutes.signIn,
        );

        await _signInWithCredentials(tester);
        expect(find.text('Updated legal document'), findsOneWidget);
        expect(find.text('Terms of Service'), findsOneWidget);
        expect(find.text('Version 2.0'), findsOneWidget);
        expect(app.sessionManager.isAuthenticated, isFalse);

        await tapGate(tester, find.text('View document'));
        await pumpGateFrames(tester, frames: 6);
        expect(find.text('Terms of Service'), findsWidgets);
        expect(find.text('terms full text for version 2.0.'), findsOneWidget);
        await tapGate(tester, find.byTooltip('Close'));

        await tapGate(tester, find.text('Accept'));
        await pumpGateFrames(tester, frames: 14);

        expect(backend.legalAcceptedVersions['terms'], '2.0');
        expect(backend.legalAcceptanceRequired, isFalse);
        expect(app.sessionManager.isAuthenticated, isTrue);
        expect(gateLocation(router), AppRoutes.ownerSessions);
        final CoreHttpRequest legalStep = app.transport.requests.firstWhere(
          (CoreHttpRequest request) =>
              request.uri.path == '/auth/sign-in/continuation' &&
              gateBody(request)['step'] == 'legalReacceptance',
        );
        expect(gateBody(legalStep), <String, Object?>{
          'step': 'legalReacceptance',
          'reacceptanceToken': 're_1',
          'documentType': 'terms',
          'documentVersion': '2.0',
        });
        expectCorrelationIds(app);
      },
    );

    testWidgets(
      'sign-in reactivation notice restores a deactivated account through '
      'C-004 and opens Owner Sessions',
      (WidgetTester tester) async {
        final GateBackend backend = GateBackend(accountStatus: 'deactivated');
        final ShellHarness harness = ShellHarness(identity: null);
        final (ShellHarness app, GoRouter router) = await pumpGateApp(
          tester,
          backend: backend,
          harness: harness,
          initialLocation: AppRoutes.signIn,
        );

        await _signInWithCredentials(tester);
        expect(find.text('Your account is deactivated'), findsOneWidget);
        expect(find.text('Reactivate account'), findsOneWidget);
        expect(app.sessionManager.isAuthenticated, isFalse);

        await tapGate(tester, find.text('Reactivate account'));
        await pumpGateFrames(tester, frames: 14);

        expect(backend.accountStatus, 'active');
        expect(app.sessionManager.isAuthenticated, isTrue);
        expect(gateLocation(router), AppRoutes.ownerSessions);
        final CoreHttpRequest step = app.transport.requests.firstWhere(
          (CoreHttpRequest request) =>
              request.uri.path == '/auth/sign-in/continuation',
        );
        expect(gateBody(step), <String, Object?>{
          'step': 'reactivation',
          'reactivationToken': 'reactivate_1',
        });
        expectCorrelationIds(app);
      },
    );

    testWidgets(
      'recovery request uses the Authentication Service and C-005 revokes '
      'server sessions, devices, and any local session before Sign In',
      (WidgetTester tester) async {
        final GateBackend backend = GateBackend();
        final ShellHarness harness = ShellHarness();
        final (ShellHarness app, GoRouter router) = await pumpGateApp(
          tester,
          backend: backend,
          harness: harness,
          initialLocation: AppRoutes.recoverAccess,
        );

        expect(find.byType(RecoverAccessScreen), findsOneWidget);
        await enterGateText(tester, _field(0), 'maya@example.com');
        await tapGate(tester, find.text('Send recovery email'));
        await pumpGateFrames(tester, frames: 6);

        expect(app.auth.passwordResetEmails, <String>['maya@example.com']);
        expect(find.text('Check your email'), findsOneWidget);
        expect(find.text('Complete recovery'), findsOneWidget);

        // Establish a local session to prove C-005 clears it as well.
        app.sessionManager.establish(app.testSession());
        await pumpGateFrames(tester, frames: 4);
        expect(app.sessionManager.isAuthenticated, isTrue);

        await tapGate(tester, find.text('Complete recovery'));
        await pumpGateFrames(tester, frames: 12);

        expect(backend.recoveryCompletedCalls, 1);
        expect(
          backend.sessions.every(
            (Map<String, Object?> session) => session['status'] == 'revoked',
          ),
          isTrue,
        );
        expect(backend.devicesRevokedOnRecovery, isTrue);
        expect(app.sessionManager.isAuthenticated, isFalse);
        expect(app.auth.signOutCount, greaterThanOrEqualTo(1));
        expect(router.state.uri.path, AppRoutes.signIn);
        expect(find.byType(SignInScreen), findsOneWidget);
        final CoreHttpRequest recovery = app.transport.requests.firstWhere(
          (CoreHttpRequest request) =>
              request.uri.path == '/auth/recovery/complete',
        );
        expect(gateBody(recovery), contains('identityAssertion'));
        expectCorrelationIds(app);
      },
    );

    testWidgets(
      'protected route requests return to the same screen after session '
      'sign-in, and legal gate redirects protected routes to Settings',
      (WidgetTester tester) async {
        final GateBackend backend = GateBackend();
        final ShellHarness harness = ShellHarness(identity: null);
        final (ShellHarness app, GoRouter router) = await pumpGateApp(
          tester,
          backend: backend,
          harness: harness,
          initialLocation: AppRoutes.settings,
        );
        expect(find.byType(SignInScreen), findsOneWidget);
        expect(router.state.uri.queryParameters['from'], AppRoutes.settings);
        expect(find.text('Sign in to open Settings.'), findsOneWidget);

        await _signInWithCredentials(tester);
        await pumpGateFrames(tester, frames: 12);
        expect(router.state.uri.path, AppRoutes.settings);
        expect(find.byType(SettingsScreen), findsOneWidget);
        expectCorrelationIds(app);

        // Legal re-acceptance gate: authenticated owner is redirected to
        // Settings even when asking for another protected Phase 1 route.
        final GateBackend legalBackend = GateBackend(
          legalAcceptanceRequired: true,
        );
        final ShellHarness legalHarness = ShellHarness();
        final (ShellHarness legalApp, GoRouter legalRouter) = await pumpGateApp(
          tester,
          backend: legalBackend,
          harness: legalHarness,
          initialLocation: AppRoutes.friendConnections,
          authenticate: true,
        );
        expect(gateLocation(legalRouter), AppRoutes.settings);
        expect(find.byType(SettingsScreen), findsOneWidget);
        expect(
          find.text('Updated legal documents need your acceptance'),
          findsOneWidget,
        );
        expectCorrelationIds(legalApp);
      },
    );

    testWidgets(
      'notification deep link survives authentication, opens the identified '
      'notification read once, and opens its source screen',
      (WidgetTester tester) async {
        final GateBackend backend = GateBackend();
        backend.seedNotification(
          id: 'n_deep',
          kind: 'system',
          summary: 'Open this system notice.',
          createdAt: '2026-12-30T11:00:00.000Z',
        );
        final ShellHarness harness = ShellHarness(identity: null);
        final (ShellHarness app, GoRouter router) = await pumpGateApp(
          tester,
          backend: backend,
          harness: harness,
          initialLocation: AppDeepLinks.notification('n_deep'),
        );

        expect(find.byType(SignInScreen), findsOneWidget);
        expect(
          router.state.uri.queryParameters['from'],
          AppDeepLinks.notification('n_deep'),
        );

        await _signInWithCredentials(tester);
        await pumpGateFrames(tester, frames: 20);

        final int readCalls = app.transport.requests
            .where(
              (CoreHttpRequest request) =>
                  request.method == CoreHttpMethod.put &&
                  request.uri.path == '/notifications/n_deep/read',
            )
            .length;
        expect(readCalls, 1);
        expect(backend.notifications.single['readAt'], isNotNull);
        expect(router.state.uri.path, AppRoutes.settings);
        expect(find.byType(SettingsScreen), findsOneWidget);
        expect(
          app.transport.requests
              .where(
                (CoreHttpRequest request) =>
                    request.uri.path == '/notifications' &&
                    request.method == CoreHttpMethod.get,
              )
              .isNotEmpty,
          isTrue,
        );
        expectCorrelationIds(app);
      },
    );
  });
}
