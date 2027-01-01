import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/features/auth/sign_in/sign_in.dart';
import 'package:envoy/features/settings/settings.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app/shell_test_harness.dart';
import 'phase1_gate_support.dart';

Future<void> _waitForFeedback(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await pumpGateFrames(tester, frames: 12);
}

void main() {
  group('Phase 1 gate acceptance: settings, privacy, export, and deletion', () {
    testWidgets(
      'settings edits profile, changes email through C-013, revokes a session, '
      'toggles MFA, and changes the sign-in credential',
      (WidgetTester tester) async {
        final GateBackend backend = GateBackend();
        final ShellHarness harness = ShellHarness();
        final (ShellHarness app, GoRouter router) = await pumpGateApp(
          tester,
          backend: backend,
          harness: harness,
          initialLocation: AppRoutes.settings,
          authenticate: true,
        );

        expect(find.byType(SettingsScreen), findsOneWidget);
        expect(find.text('Account details'), findsOneWidget);
        expect(find.text('maya@example.com'), findsOneWidget);

        await enterGateText(
          tester,
          find.byKey(const ValueKey<String>('settings-display-name-field')),
          'Maya Updated',
        );
        FocusManager.instance.primaryFocus?.unfocus();
        await pumpGateFrames(tester, frames: 4);
        await tapGate(
          tester,
          find.byKey(const ValueKey<String>('settings-locale-field')),
        );
        await pumpGateFrames(tester, frames: 12);
        await tester.tap(find.text('English (United Kingdom)').last);
        await pumpGateFrames(tester, frames: 12);
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pump();
        await tapGate(
          tester,
          find.byKey(const ValueKey<String>('settings-save-profile')),
        );
        await pumpGateFrames(tester, frames: 8);

        expect(backend.displayName, 'Maya Updated');
        expect(backend.locale, 'en-GB');
        final CoreHttpRequest profilePatch = app.transport.requests.firstWhere(
          (CoreHttpRequest request) =>
              request.method == CoreHttpMethod.patch &&
              request.uri.path == '/account',
        );
        expect(gateBody(profilePatch), <String, Object?>{
          'displayName': 'Maya Updated',
          'locale': 'en-GB',
        });
        await _waitForFeedback(tester);

        await enterGateText(
          tester,
          find.byKey(const ValueKey<String>('settings-new-email-field')),
          'new@example.com',
        );
        await tapGate(
          tester,
          find.byKey(const ValueKey<String>('settings-send-email-code')),
        );
        await pumpGateFrames(tester, frames: 8);

        expect(backend.pendingEmail, 'new@example.com');
        expect(find.text('Verify your new email'), findsOneWidget);
        expect(
          app.transport.requests.any(
            (CoreHttpRequest request) =>
                request.method == CoreHttpMethod.post &&
                request.uri.path == '/account/email-change' &&
                gateBody(request)['email'] == 'new@example.com',
          ),
          isTrue,
        );

        await enterGateText(
          tester,
          find.byKey(
            const ValueKey<String>('settings-verification-code-field'),
          ),
          '123456',
        );
        await tapGate(
          tester,
          find.byKey(const ValueKey<String>('settings-verify-email')),
        );
        await pumpGateFrames(tester, frames: 8);

        expect(backend.email, 'new@example.com');
        expect(backend.pendingEmail, isNull);
        expect(find.text('new@example.com'), findsOneWidget);
        expect(
          app.transport.requests.any(
            (CoreHttpRequest request) =>
                request.method == CoreHttpMethod.put &&
                request.uri.path == '/account/email-change' &&
                gateBody(request)['verificationCode'] == '123456',
          ),
          isTrue,
        );
        await _waitForFeedback(tester);

        await tapGate(
          tester,
          find.byKey(const ValueKey<String>('settings-revoke-ses_other')),
        );
        await pumpGateFrames(tester, frames: 8);
        expect(
          backend.sessions.firstWhere(
            (Map<String, Object?> session) => session['id'] == 'ses_other',
          )['status'],
          'revoked',
        );
        expect(
          app.transport.requests.any(
            (CoreHttpRequest request) =>
                request.method == CoreHttpMethod.delete &&
                request.uri.path == '/account/sessions/ses_other',
          ),
          isTrue,
        );
        await _waitForFeedback(tester);

        await tapGate(
          tester,
          find.byKey(const ValueKey<String>('settings-mfa-switch')),
        );
        await pumpGateFrames(tester, frames: 8);
        expect(backend.mfaEnabled, isTrue);
        expect(
          app.transport.requests.any(
            (CoreHttpRequest request) =>
                request.method == CoreHttpMethod.patch &&
                request.uri.path == '/account' &&
                gateBody(request)['mfaEnabled'] == true,
          ),
          isTrue,
        );
        await _waitForFeedback(tester);

        await enterGateText(
          tester,
          find.byKey(const ValueKey<String>('settings-new-credential-field')),
          'new-secret-credential',
        );
        await tapGate(
          tester,
          find.byKey(const ValueKey<String>('settings-update-credential')),
        );
        await pumpGateFrames(tester, frames: 8);

        expect(backend.credentialUpdatedAt, isNotNull);
        expect(
          app.transport.requests.any(
            (CoreHttpRequest request) =>
                request.method == CoreHttpMethod.patch &&
                request.uri.path == '/account' &&
                gateBody(request)['newCredential'] == 'new-secret-credential',
          ),
          isTrue,
        );
        expect(find.textContaining('Last changed'), findsOneWidget);
        expect(gateLocation(router), AppRoutes.settings);
        expectCorrelationIds(app);
      },
    );

    testWidgets(
      'settings legal re-acceptance unblocks privacy requests, completed export '
      'downloads through C-017, and account deletion signs out',
      (WidgetTester tester) async {
        final GateBackend backend = GateBackend(legalAcceptanceRequired: true);
        backend.seedPrivacyRequest(
          id: 'pr_done',
          requestType: 'export',
          status: 'completed',
          requestedAt: '2026-12-29T09:00:00.000Z',
          completedAt: '2026-12-29T10:00:00.000Z',
        );
        final List<MethodCall> shareCalls = <MethodCall>[];
        const MethodChannel shareChannel = MethodChannel(
          'dev.fluttercommunity.plus/share',
        );
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(shareChannel, (MethodCall call) async {
              shareCalls.add(call);
              return 'success';
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(shareChannel, null);
        });

        final ShellHarness harness = ShellHarness();
        final (ShellHarness app, GoRouter router) = await pumpGateApp(
          tester,
          backend: backend,
          harness: harness,
          initialLocation: AppRoutes.settings,
          authenticate: true,
        );

        expect(
          find.text('Updated legal documents need your acceptance'),
          findsOneWidget,
        );
        expect(find.text('Needs acceptance'), findsOneWidget);
        expect(app.controller.legalReacceptanceRequired, isTrue);

        await tapGate(
          tester,
          find.byKey(const ValueKey<String>('settings-legal-view-terms')),
        );
        await pumpGateFrames(tester, frames: 6);
        expect(find.text('terms full text for version 2.0.'), findsOneWidget);
        await tapGate(tester, find.byTooltip('Close'));
        await tapGate(
          tester,
          find.byKey(const ValueKey<String>('settings-legal-accept-terms')),
        );
        await pumpGateFrames(tester, frames: 10);

        expect(backend.legalAcceptedVersions['terms'], '2.0');
        expect(backend.legalAcceptanceRequired, isFalse);
        expect(app.controller.legalReacceptanceRequired, isFalse);
        expect(
          find.text('Updated legal documents need your acceptance'),
          findsNothing,
        );
        expect(
          app.transport.requests.any(
            (CoreHttpRequest request) =>
                request.method == CoreHttpMethod.post &&
                request.uri.path == '/account/legal-acceptances' &&
                gateBody(request)['documentVersion'] == '2.0',
          ),
          isTrue,
        );
        await _waitForFeedback(tester);

        final Finder downloadButton = find.byKey(
          const ValueKey<String>('settings-download-pr_done'),
        );
        await tester.ensureVisible(downloadButton);
        await tester.pump();
        await tester.runAsync(() async {
          await tester.tap(downloadButton);
          await Future<void>.delayed(const Duration(milliseconds: 500));
        });
        await pumpGateFrames(tester, frames: 10);
        expect(
          app.transport.requests.any(
            (CoreHttpRequest request) =>
                request.method == CoreHttpMethod.get &&
                request.uri.path == '/account/privacy-requests/pr_done/export',
          ),
          isTrue,
        );
        expect(shareCalls, hasLength(1));
        expect(shareCalls.single.method, 'share');
        final String shareArguments = shareCalls.single.arguments.toString();
        expect(shareArguments, contains('envoy-export-pr_done.json'));
        expect(shareArguments, isNot(contains('access-1')));
        expect(shareArguments, isNot(contains('refresh-1')));
        expect(shareArguments, isNot(contains('maya@example.com')));
        expect(shareArguments, isNot(contains('new-secret-credential')));
        await _waitForFeedback(tester);

        await tapGate(
          tester,
          find.byKey(const ValueKey<String>('settings-privacy-request-access')),
        );
        await pumpGateFrames(tester, frames: 8);
        await _waitForFeedback(tester);
        await tapGate(
          tester,
          find.byKey(
            const ValueKey<String>('settings-privacy-request-erasure'),
          ),
        );
        await pumpGateFrames(tester, frames: 8);

        final List<String?> requestedTypes = app.transport.requests
            .where(
              (CoreHttpRequest request) =>
                  request.method == CoreHttpMethod.post &&
                  request.uri.path == '/account/privacy-requests',
            )
            .map(
              (CoreHttpRequest request) =>
                  gateBody(request)['requestType'] as String?,
            )
            .toList();
        expect(requestedTypes, containsAll(<String>['access', 'erasure']));
        expect(
          backend.privacyRequests.map(
            (Map<String, Object?> request) => request['requestType'],
          ),
          containsAll(<String>['access', 'erasure', 'export']),
        );
        await _waitForFeedback(tester);

        await tapGate(
          tester,
          find.byKey(const ValueKey<String>('settings-delete')),
        );
        await pumpGateFrames(tester, frames: 6);
        expect(find.text('Delete your account?'), findsOneWidget);
        await tapGate(
          tester,
          find.widgetWithText(EnvoyDestructiveButton, 'Delete account').last,
        );
        await pumpGateFrames(tester, frames: 12);

        expect(backend.accountDeleted, isTrue);
        expect(backend.accountStatus, 'deleted');
        expect(backend.devices, isEmpty);
        expect(
          backend.sessions.every(
            (Map<String, Object?> session) => session['status'] == 'revoked',
          ),
          isTrue,
        );
        expect(
          app.transport.requests.any(
            (CoreHttpRequest request) =>
                request.method == CoreHttpMethod.delete &&
                request.uri.path == '/account',
          ),
          isTrue,
        );
        expect(app.sessionManager.isAuthenticated, isFalse);
        expect(app.auth.signOutCount, greaterThanOrEqualTo(1));
        expect(gateLocation(router), AppRoutes.signIn);
        expect(find.byType(SignInScreen), findsOneWidget);
        expectCorrelationIds(app);
      },
    );
  });
}
