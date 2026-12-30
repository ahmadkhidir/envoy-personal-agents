import 'dart:async';

import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/auth/auth.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/auth/recover_access/recover_access.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'recover_access_test_harness.dart';

const Size _defaultSurface = Size(430, 932);

Future<void> _pumpScreen(
  WidgetTester tester,
  RecoverAccessTestHarness harness, {
  ValueChanged<String>? onNavigate,
  Size size = _defaultSurface,
  bool settle = true,
}) async {
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await pumpRecoverAccessSurface(
    tester,
    wrapRecoverAccessWidget(
      harness,
      RecoverAccessScreen(
        controller: harness.controller,
        onNavigate: onNavigate,
      ),
    ),
    size: size,
  );
  if (settle) {
    await tester.pumpAndSettle();
  }
}

Future<void> _enterEmailAndSend(
  WidgetTester tester, {
  String email = 'maya@example.com',
}) async {
  await tester.enterText(find.byType(TextField), email);
  await tester.tap(find.text('Send recovery email'));
  await tester.pump();
}

void main() {
  group('Screen 17 Recover Access /recover-access (FEAT-014, C-005)', () {
    testWidgets(
      'renders the declared Recover Access components with no recovery-code '
      'or new-credential field and navigates back to Sign In',
      (WidgetTester tester) async {
        final RecoverAccessTestHarness harness = RecoverAccessTestHarness();
        addTearDown(harness.dispose);
        final List<String> navigated = <String>[];
        final SemanticsHandle semantics = tester.ensureSemantics();
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        expect(find.text('Recover access'), findsOneWidget);
        expect(find.text('Reset your password'), findsOneWidget);
        expect(find.text('Send recovery email'), findsOneWidget);
        expect(find.text('Back to Sign In'), findsOneWidget);
        expect(find.byType(TextField), findsOneWidget);
        expect(find.byType(EnvoyPasswordField), findsNothing);
        expect(find.byType(EnvoyVerificationCodeField), findsNothing);
        expect(
          find.bySemanticsLabel(
            'A recovered route reconnecting a personal agent to its friends, '
            'pointing toward sending a recovery email.',
          ),
          findsOneWidget,
        );

        await tester.ensureVisible(find.text('Back to Sign In'));
        await tester.tap(find.text('Back to Sign In'));
        await tester.pump();
        expect(navigated, <String>[AppRoutes.signIn]);
        expect(harness.auth.resetAttempts, 0);
        expect(harness.transport.requests, isEmpty);
        semantics.dispose();
      },
    );

    testWidgets(
      'validates empty and malformed emails before calling the Authentication '
      'Service and clears the field error on edit',
      (WidgetTester tester) async {
        final RecoverAccessTestHarness harness = RecoverAccessTestHarness();
        addTearDown(harness.dispose);
        await _pumpScreen(tester, harness);

        await tester.tap(find.text('Send recovery email'));
        await tester.pump();
        expect(find.text('Enter your email address.'), findsOneWidget);
        expect(harness.auth.resetAttempts, 0);

        await tester.enterText(find.byType(TextField), 'not-an-email');
        await tester.pump();
        expect(find.text('Enter your email address.'), findsNothing);
        await tester.tap(find.text('Send recovery email'));
        await tester.pump();
        expect(find.text('Enter a valid email address.'), findsOneWidget);
        expect(harness.auth.resetAttempts, 0);

        await tester.enterText(find.byType(TextField), 'maya@example.com');
        await tester.pump();
        expect(find.text('Enter a valid email address.'), findsNothing);
        await tester.tap(find.text('Send recovery email'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(harness.auth.resetAttempts, 1);
        expect(find.text('Check your email'), findsOneWidget);
      },
    );

    testWidgets(
      'submitting disables the form and send action with progress and prevents '
      'a duplicate reset request',
      (WidgetTester tester) async {
        final RecoverAccessTestHarness harness = RecoverAccessTestHarness();
        addTearDown(harness.dispose);
        final Completer<void> gate = Completer<void>();
        harness.auth.resetGate = gate;
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        await _enterEmailAndSend(tester);
        expect(find.text('Sending recovery email…'), findsOneWidget);
        final TextField field = tester.widget<TextField>(
          find.byType(TextField),
        );
        expect(field.enabled, isFalse);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Send recovery email'),
              )
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widget<TextButton>(
                find.widgetWithText(TextButton, 'Back to Sign In'),
              )
              .onPressed,
          isNull,
        );
        expect(harness.auth.resetAttempts, 1);

        await tester.tap(find.text('Send recovery email'), warnIfMissed: false);
        await tester.pump();
        expect(harness.auth.resetAttempts, 1);

        gate.complete();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.text('Check your email'), findsOneWidget);
        expect(
          find.text(
            'If an account exists for maya@example.com, a password reset '
            'message is on its way. Open it to choose a new password.',
          ),
          findsOneWidget,
        );
        expect(find.byType(TextField), findsNothing);
        expect(find.byType(EnvoyPasswordField), findsNothing);
        expect(find.byType(EnvoyVerificationCodeField), findsNothing);
        expect(harness.transport.requests, isEmpty);
        expect(navigated, isEmpty);
      },
    );

    testWidgets(
      'sendError shows inline network failure with retry and no reset message '
      'is claimed until the retry succeeds',
      (WidgetTester tester) async {
        final RecoverAccessTestHarness harness = RecoverAccessTestHarness();
        addTearDown(harness.dispose);
        await _pumpScreen(tester, harness);
        harness.auth.passwordResetError = AuthGatewayException(
          AuthGatewayErrorCode.network,
        );

        await _enterEmailAndSend(tester);
        await tester.pumpAndSettle();

        expect(
          find.text("We couldn't send the recovery email"),
          findsOneWidget,
        );
        expect(
          find.text('Check your internet connection and try again.'),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);
        expect(find.text('Check your email'), findsNothing);
        expect(harness.auth.resetAttempts, 1);
        expect(harness.transport.requests, isEmpty);

        harness.auth.passwordResetError = null;
        await tester.tap(find.text('Retry'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.text('Check your email'), findsOneWidget);
        expect(harness.auth.resetAttempts, 2);
      },
    );

    testWidgets(
      'throttled shows the retry-after cooldown, disables Send until it '
      'expires, then allows a new recovery request',
      (WidgetTester tester) async {
        final RecoverAccessTestHarness harness = RecoverAccessTestHarness(
          resendCooldownSeconds: 5,
        );
        addTearDown(harness.dispose);
        await _pumpScreen(tester, harness);
        harness.auth.passwordResetError = AuthGatewayException(
          AuthGatewayErrorCode.tooManyRequests,
          retryAfterSeconds: 3,
        );

        await _enterEmailAndSend(tester);
        await tester.pump();

        expect(find.text('Too many requests'), findsOneWidget);
        expect(find.text('Try again in 3 seconds.'), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Send recovery email'),
              )
              .onPressed,
          isNull,
        );
        expect(harness.auth.resetAttempts, 1);

        await tester.pump(const Duration(seconds: 3));
        await tester.pump();
        expect(find.text('Too many requests'), findsNothing);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Send recovery email'),
              )
              .onPressed,
          isNotNull,
        );
      },
    );

    testWidgets(
      'sent state shows generic confirmation, cooldown, resend error with '
      'previous link invalid, resend throttle, and resend action',
      (WidgetTester tester) async {
        final RecoverAccessTestHarness harness = RecoverAccessTestHarness(
          resendCooldownSeconds: 0,
        );
        addTearDown(harness.dispose);
        await _pumpScreen(tester, harness);

        await _enterEmailAndSend(tester);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.text('Check your email'), findsOneWidget);
        expect(find.text('Complete recovery'), findsOneWidget);
        expect(find.text('Resend recovery email'), findsOneWidget);
        expect(
          find.text(
            'After you set a new password, complete recovery to sign out your '
            'other sessions, then return to Sign In.',
          ),
          findsOneWidget,
        );

        harness.auth.passwordResetError = AuthGatewayException(
          AuthGatewayErrorCode.network,
        );
        await tester.tap(find.text('Resend recovery email'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(
          find.text("We couldn't resend the recovery email"),
          findsOneWidget,
        );
        expect(
          find.text(
            'Check your internet connection, then resend. The earlier reset '
            'link is no longer valid.',
          ),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);
        expect(harness.auth.resetAttempts, 2);

        harness.auth.passwordResetError = null;
        await tester.tap(find.text('Retry'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(
          find.text("We couldn't resend the recovery email"),
          findsNothing,
        );
        expect(harness.auth.resetAttempts, 3);

        harness.auth.passwordResetError = AuthGatewayException(
          AuthGatewayErrorCode.tooManyRequests,
          retryAfterSeconds: 3,
        );
        await tester.tap(find.text('Resend recovery email'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.text('You can resend in 3 seconds.'), findsOneWidget);
        expect(
          tester
              .widget<OutlinedButton>(
                find.widgetWithText(OutlinedButton, 'Resend recovery email'),
              )
              .onPressed,
          isNull,
        );

        await tester.pump(const Duration(seconds: 3));
        await tester.pump();
        expect(find.text('You can resend in 3 seconds.'), findsNothing);
        expect(
          tester
              .widget<OutlinedButton>(
                find.widgetWithText(OutlinedButton, 'Resend recovery email'),
              )
              .onPressed,
          isNotNull,
        );
      },
    );

    testWidgets(
      'successful send starts resend cooldown and disables resend until it '
      'expires',
      (WidgetTester tester) async {
        final RecoverAccessTestHarness harness = RecoverAccessTestHarness(
          resendCooldownSeconds: 2,
        );
        addTearDown(harness.dispose);
        await _pumpScreen(tester, harness);

        await _enterEmailAndSend(tester);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.text('You can resend in 2 seconds.'), findsOneWidget);
        expect(
          tester
              .widget<OutlinedButton>(
                find.widgetWithText(OutlinedButton, 'Resend recovery email'),
              )
              .onPressed,
          isNull,
        );

        await tester.pump(const Duration(seconds: 2));
        await tester.pump();
        expect(find.text('You can resend in 2 seconds.'), findsNothing);
        expect(
          tester
              .widget<OutlinedButton>(
                find.widgetWithText(OutlinedButton, 'Resend recovery email'),
              )
              .onPressed,
          isNotNull,
        );
      },
    );

    testWidgets(
      'complete recovery calls C-005 with a fresh assertion, revokes existing '
      'Core sessions, returns to Sign In, and shows feedback (FEAT-014)',
      (WidgetTester tester) async {
        final RecoverAccessTestHarness harness = RecoverAccessTestHarness(
          initialSession: recoveryTestSession(),
        );
        addTearDown(harness.dispose);
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        await _enterEmailAndSend(tester);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(harness.sessionManager.isAuthenticated, isTrue);
        expect(find.text('Complete recovery'), findsOneWidget);

        harness.transport.enqueue(noContentResponse(204));
        await tester.tap(find.text('Complete recovery'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 50));

        expect(harness.auth.assertionStages, <AuthContinuationStage>[
          AuthContinuationStage.recovery,
        ]);
        expect(harness.auth.assertionForceRefresh, <bool>[true]);
        expect(harness.sessionManager.isAuthenticated, isFalse);
        expect(harness.transport.requests, hasLength(1));
        expect(
          harness.transport.requests.single.uri.path,
          '/v1/auth/recovery/complete',
        );
        expect(navigated, <String>[AppRoutes.signIn]);
        expect(
          find.text(
            'Recovery complete. Your other sessions were signed out. Sign in '
            'with your new password.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'completion error stays inline with retry and retries C-005 before '
      'returning to Sign In',
      (WidgetTester tester) async {
        final RecoverAccessTestHarness harness = RecoverAccessTestHarness(
          initialSession: recoveryTestSession(),
        );
        addTearDown(harness.dispose);
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        await _enterEmailAndSend(tester);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        harness.transport.enqueueJson(500, body: coreErrorBody(500));
        await tester.tap(find.text('Complete recovery'));
        await tester.pumpAndSettle();

        expect(find.text("We couldn't complete recovery"), findsOneWidget);
        expect(
          find.text(
            "The service couldn't revoke your other sessions. Try again.",
          ),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);
        expect(navigated, isEmpty);
        expect(harness.sessionManager.isAuthenticated, isTrue);

        harness.transport.enqueue(noContentResponse(204));
        await tester.tap(find.text('Retry'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 50));
        expect(navigated, <String>[AppRoutes.signIn]);
        expect(harness.sessionManager.isAuthenticated, isFalse);
        expect(find.text("We couldn't complete recovery"), findsNothing);
      },
    );

    testWidgets(
      'offline keeps the form readable, disables recovery actions with a '
      'stated reason, and leaves Back to Sign In available from cached '
      'navigation',
      (WidgetTester tester) async {
        final RecoverAccessTestHarness harness = RecoverAccessTestHarness(
          connection: ConnectionStatus.offline,
        );
        addTearDown(harness.dispose);
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        expect(find.text("You're offline"), findsOneWidget);
        expect(
          find.text(
            'Recovery needs a connection. Your email stays on this screen.',
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            'Sending recovery emails and completing recovery are unavailable '
            'until you reconnect.',
          ),
          findsOneWidget,
        );
        final TextField field = tester.widget<TextField>(
          find.byType(TextField),
        );
        expect(field.enabled, isTrue);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Send recovery email'),
              )
              .onPressed,
          isNull,
        );
        final TextButton backButton = tester.widget<TextButton>(
          find.widgetWithText(TextButton, 'Back to Sign In'),
        );
        expect(backButton.onPressed, isNotNull);

        await tester.enterText(find.byType(TextField), 'maya@example.com');
        expect(find.text('maya@example.com'), findsOneWidget);
        await tester.tap(find.text('Back to Sign In'));
        await tester.pump();
        expect(navigated, <String>[AppRoutes.signIn]);

        harness.connectivity.setStatus(ConnectionStatus.online);
        await tester.pumpAndSettle();
        expect(find.text("You're offline"), findsNothing);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Send recovery email'),
              )
              .onPressed,
          isNotNull,
        );
      },
    );

    testWidgets(
      'offline sent state disables resend and completion while keeping Back to '
      'Sign In available and the confirmation visible',
      (WidgetTester tester) async {
        final RecoverAccessTestHarness harness = RecoverAccessTestHarness();
        addTearDown(harness.dispose);
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        await _enterEmailAndSend(tester);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        harness.connectivity.setStatus(ConnectionStatus.offline);
        await tester.pumpAndSettle();

        expect(find.text("You're offline"), findsOneWidget);
        expect(find.text('Check your email'), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Complete recovery'),
              )
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widget<OutlinedButton>(
                find.widgetWithText(OutlinedButton, 'Resend recovery email'),
              )
              .onPressed,
          isNull,
        );
        final TextButton backButton = tester.widget<TextButton>(
          find.widgetWithText(TextButton, 'Back to Sign In'),
        );
        expect(backButton.onPressed, isNotNull);
        await tester.ensureVisible(find.text('Back to Sign In'));
        await tester.tap(find.text('Back to Sign In'));
        await tester.pump();
        expect(navigated, <String>[AppRoutes.signIn]);
      },
    );

    testWidgets(
      'feature localization delegate falls back to English copy for an '
      'unsupported locale',
      (WidgetTester tester) async {
        final RecoverAccessTestHarness harness = RecoverAccessTestHarness();
        addTearDown(harness.dispose);
        expect(
          recoverAccessLocalizationsDelegates,
          contains(RecoverAccessLocalizations.delegate),
        );
        expect(
          RecoverAccessLocalizations.supportedLocales,
          contains(const Locale('en')),
        );
        await pumpRecoverAccessSurface(
          tester,
          wrapRecoverAccessWidget(
            harness,
            RecoverAccessScreen(
              controller: harness.controller,
              onNavigate: (_) {},
            ),
            locale: const Locale('fr'),
          ),
          size: _defaultSurface,
        );
        await tester.pumpAndSettle();
        expect(find.text('Reset your password'), findsOneWidget);
        expect(find.text('Send recovery email'), findsOneWidget);
        expect(find.text('Back to Sign In'), findsOneWidget);
      },
    );
  });
}
