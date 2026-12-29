import 'dart:async';

import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/auth/auth.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/auth/recover_access/recover_access.dart';
import 'package:envoy/theme/theme.dart';
import 'package:envoy/widgets/route_illustration.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/fake_auth_gateway.dart';
import '../../../core/network/fake_core_transport.dart';
import 'recover_access_test_harness.dart';

const AuthIdentity _verifiedMaya = AuthIdentity(
  email: 'maya@example.com',
  emailVerified: true,
  displayName: 'Maya',
);

enum _RenderedState { empty, sent, loading, throttled, locked, error, offline }

class _DelayedResetGateway extends FakeAuthGateway {
  final Completer<void> sendCompleter = Completer<void>();

  @override
  Future<void> sendPasswordResetMessage(String email) {
    passwordResetEmails.add(email);
    return sendCompleter.future;
  }
}

/// Provider fake whose identity appears without an identity-change event, so
/// the test can isolate the app-resume completion trigger.
class _QuietIdentityAuthGateway extends FakeAuthGateway {
  AuthIdentity? quietIdentity;

  @override
  Future<AuthIdentity?> currentIdentity({bool refresh = false}) async {
    return quietIdentity;
  }

  @override
  Future<String> retrieveIdentityAssertion({
    bool forceRefresh = true,
    AuthContinuationStage stage = AuthContinuationStage.signIn,
  }) async {
    if (quietIdentity == null) {
      throw AuthGatewayException(AuthGatewayErrorCode.noCurrentIdentity);
    }
    assertionStages.add(stage);
    assertionForceRefresh.add(forceRefresh);
    return 'assertion:${stage.name}:${assertionStages.length}';
  }

  @override
  Future<void> signOut() async {
    signOutCount++;
    quietIdentity = null;
  }
}

Widget _host(
  RecoverAccessHarness harness, {
  Key? key,
  ThemeMode themeMode = ThemeMode.light,
  RecoveryReturnCallback? onReturnToSignIn,
}) {
  return UncontrolledProviderScope(
    container: harness.container,
    child: MaterialApp(
      key: key,
      theme: EnvoyTheme.light(),
      darkTheme: EnvoyTheme.dark(),
      themeMode: themeMode,
      home: RecoverAccessScreen(onReturnToSignIn: onReturnToSignIn),
    ),
  );
}

Future<void> _tapVisible(
  WidgetTester tester,
  Finder finder, {
  bool warnIfMissed = true,
}) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder, warnIfMissed: warnIfMissed);
}

Future<void> _pumpCompletion(WidgetTester tester) async {
  for (var index = 0; index < 5; index++) {
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'renders every Screen 17 state at narrow, standard, and widest mobile '
    'targets in light and dark modes with enlarged text',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;

      for (final _RenderedState state in _RenderedState.values) {
        final _DelayedResetGateway? delayed = state == _RenderedState.loading
            ? _DelayedResetGateway()
            : null;
        final RecoverAccessHarness harness = RecoverAccessHarness(
          auth: delayed,
          connection: state == _RenderedState.offline
              ? ConnectionStatus.offline
              : ConnectionStatus.online,
        );
        addTearDown(harness.dispose);
        harness.enterEmail('maya@example.com');

        switch (state) {
          case _RenderedState.empty:
            break;
          case _RenderedState.sent:
            await harness.controller.sendRecoveryEmail();
          case _RenderedState.loading:
            unawaited(harness.controller.sendRecoveryEmail());
          case _RenderedState.throttled:
            harness.auth.passwordResetError = AuthGatewayException(
              AuthGatewayErrorCode.tooManyRequests,
              retryAfterSeconds: 45,
            );
            await harness.controller.sendRecoveryEmail();
          case _RenderedState.locked:
            harness.auth.passwordResetError = AuthGatewayException(
              AuthGatewayErrorCode.tooManyRequests,
              retryAfterSeconds: 1200,
            );
            await harness.controller.sendRecoveryEmail();
          case _RenderedState.error:
            harness.auth.passwordResetError = AuthGatewayException(
              AuthGatewayErrorCode.network,
            );
            await harness.controller.sendRecoveryEmail();
          case _RenderedState.offline:
            break;
        }

        final String expectedText = switch (state) {
          _RenderedState.empty => 'Send recovery email',
          _RenderedState.sent => 'Check your email',
          _RenderedState.loading => 'Sending recovery email…',
          _RenderedState.throttled => 'Please wait before trying again',
          _RenderedState.locked => 'Recovery is temporarily locked',
          _RenderedState.error => "Recovery email couldn't be sent",
          _RenderedState.offline => "You're offline",
        };

        for (final Size size in <Size>[
          const Size(320, 568),
          const Size(390, 844),
          const Size(1023, 1366),
        ]) {
          tester.view.physicalSize = size;
          for (final ThemeMode mode in <ThemeMode>[
            ThemeMode.light,
            ThemeMode.dark,
          ]) {
            await tester.pumpWidget(
              _host(harness,
                key: ValueKey<String>('$state-$mode-$size'),
                themeMode: mode,
              ),
            );
            if (state == _RenderedState.loading) {
              await tester.pump();
            } else {
              await tester.pumpAndSettle();
            }
            expect(
              tester.takeException(),
              isNull,
              reason: '$state $mode at $size',
            );
            expect(find.text('Recover access'), findsOneWidget);
            expect(find.byType(TextField), findsOneWidget);
            expect(find.text(expectedText), findsOneWidget);
            expect(find.text('Back to sign in'), findsOneWidget);

            final EnvoyRouteIllustration illustration = tester
                .widget<EnvoyRouteIllustration>(
                  find.byType(EnvoyRouteIllustration),
                );
            expect(
              illustration.illustration,
              RouteIllustration.recoverAccessRoute,
            );

            final Scaffold scaffold = tester.widget<Scaffold>(
              find.byType(Scaffold),
            );
            expect(
              scaffold.backgroundColor,
              mode == ThemeMode.dark
                  ? EnvoyColors.dark.surface
                  : EnvoyColors.light.surface,
              reason: '$state $mode at $size',
            );
          }
        }
      }
    },
  );

  testWidgets('offers only the recovery email field, with no recovery-code or '
      'new-credential input', (tester) async {
    final RecoverAccessHarness harness = RecoverAccessHarness();
    addTearDown(harness.dispose);
    await tester.pumpWidget(_host(harness));

    expect(find.byType(TextField), findsOneWidget);
    final TextField field = tester.widget<TextField>(
      find.byKey(const ValueKey<String>('recover-access-email')),
    );
    expect(field.decoration?.labelText, 'Recovery email');
    expect(field.obscureText, isFalse);
    expect(field.readOnly, isFalse);
    expect(field.autofillHints, <String>[AutofillHints.email]);
    expect(find.textContaining('New password'), findsNothing);
    expect(find.textContaining('Recovery code'), findsNothing);
    expect(find.textContaining('Verification code'), findsNothing);

    harness.enterEmail('maya@example.com');
    await harness.controller.sendRecoveryEmail();
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(
      tester
          .widget<TextField>(
            find.byKey(const ValueKey<String>('recover-access-email')),
          )
          .readOnly,
      isTrue,
    );
  });

  testWidgets('Back to sign in uses the injected callback and returns to the '
      'declared Sign In route by default', (tester) async {
    final RecoverAccessHarness harness = RecoverAccessHarness();
    addTearDown(harness.dispose);
    var returns = 0;
    String? feedback = 'not-called';
    await tester.pumpWidget(
      _host(harness,
        onReturnToSignIn: (String? value) {
          returns++;
          feedback = value;
        },
      ),
    );

    await _tapVisible(tester, find.text('Back to sign in'));
    expect(returns, 1);
    expect(feedback, isNull);

    final RecoverAccessHarness defaultHarness = RecoverAccessHarness();
    addTearDown(defaultHarness.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: defaultHarness.container,
        child: MaterialApp(
          theme: EnvoyTheme.light(),
          home: const RecoverAccessScreen(),
          routes: <String, WidgetBuilder>{
            AppRoutes.signIn: (_) =>
                const Scaffold(body: Text('Sign In destination')),
          },
        ),
      ),
    );
    await _tapVisible(tester, find.text('Back to sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Sign In destination'), findsOneWidget);
  });

  testWidgets('sends generically, holds Resend behind its cooldown, and '
      'confirms a resend invalidates the earlier link', (tester) async {
    final RecoverAccessHarness harness = RecoverAccessHarness();
    addTearDown(harness.dispose);
    await tester.pumpWidget(_host(harness));

    await tester.enterText(
      find.byKey(const ValueKey<String>('recover-access-email')),
      'maya@example.com',
    );
    await tester.pump();
    await _tapVisible(tester, find.text('Send recovery email'));
    await tester.pumpAndSettle();

    expect(harness.auth.passwordResetEmails, <String>['maya@example.com']);
    expect(find.text('Check your email'), findsOneWidget);
    expect(
      find.textContaining('If an account exists for maya@example.com'),
      findsOneWidget,
    );
    expect(find.text('Send recovery email'), findsNothing);
    expect(find.text('Resend recovery email'), findsOneWidget);
    expect(find.text('You can resend in 30 sec.'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Resend recovery email'),
          )
          .onPressed,
      isNull,
    );

    harness.advance(10);
    await tester.pump();
    expect(find.text('You can resend in 20 sec.'), findsOneWidget);

    harness.advance(20);
    await tester.pump();
    expect(find.text('You can send a new recovery email now.'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Resend recovery email'),
          )
          .onPressed,
      isNotNull,
    );

    await _tapVisible(tester, find.text('Resend recovery email'));
    await tester.pumpAndSettle();
    expect(harness.auth.passwordResetEmails, <String>[
      'maya@example.com',
      'maya@example.com',
    ]);
    expect(find.text('New recovery email sent'), findsOneWidget);
    expect(
      find.textContaining('earlier reset link no longer works'),
      findsOneWidget,
    );
  });

  testWidgets('validates the email, disables the form while sending, and '
      'prevents a duplicate submit', (tester) async {
    final _DelayedResetGateway auth = _DelayedResetGateway();
    final RecoverAccessHarness harness = RecoverAccessHarness(auth: auth);
    addTearDown(harness.dispose);
    await tester.pumpWidget(_host(harness));

    await _tapVisible(tester, find.text('Send recovery email'));
    await tester.pump();
    expect(find.text('Enter your email address.'), findsOneWidget);
    expect(auth.passwordResetEmails, isEmpty);

    await tester.enterText(
      find.byKey(const ValueKey<String>('recover-access-email')),
      'not-an-email',
    );
    await _tapVisible(tester, find.text('Send recovery email'));
    await tester.pump();
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(auth.passwordResetEmails, isEmpty);

    await tester.enterText(
      find.byKey(const ValueKey<String>('recover-access-email')),
      'maya@example.com',
    );
    await _tapVisible(tester, find.text('Send recovery email'));
    await tester.pump();

    expect(harness.controller.isSending, isTrue);
    expect(find.text('Sending recovery email…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    expect(
      tester
          .widget<TextField>(
            find.byKey(const ValueKey<String>('recover-access-email')),
          )
          .enabled,
      isFalse,
    );
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await _tapVisible(tester, find.byType(FilledButton), warnIfMissed: false);
    expect(auth.passwordResetEmails, <String>['maya@example.com']);

    auth.sendCompleter.complete();
    await tester.pumpAndSettle();
    expect(find.text('Check your email'), findsOneWidget);
  });

  testWidgets('replaces animated progress with a static indicator under '
      'reduced motion', (tester) async {
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    final _DelayedResetGateway auth = _DelayedResetGateway();
    final RecoverAccessHarness harness = RecoverAccessHarness(auth: auth);
    addTearDown(harness.dispose);
    await tester.pumpWidget(_host(harness));
    await tester.enterText(
      find.byKey(const ValueKey<String>('recover-access-email')),
      'maya@example.com',
    );
    await _tapVisible(tester, find.text('Send recovery email'));
    await tester.pump();

    expect(find.text('Sending recovery email…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byIcon(LucideIcons.hourglass), findsWidgets);

    auth.sendCompleter.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('keeps the form readable offline and disables recovery actions '
      'while leaving Back to sign in available', (tester) async {
    final RecoverAccessHarness harness = RecoverAccessHarness(
      connection: ConnectionStatus.offline,
    );
    addTearDown(harness.dispose);
    var returns = 0;
    await tester.pumpWidget(
      _host(harness, onReturnToSignIn: (_) => returns++),
    );

    expect(find.text("You're offline"), findsOneWidget);
    expect(
      find.textContaining('Reconnect to request or resend a recovery email'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<TextField>(
            find.byKey(const ValueKey<String>('recover-access-email')),
          )
          .enabled,
      isTrue,
    );
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await _tapVisible(
      tester,
      find.text('Send recovery email'),
      warnIfMissed: false,
    );
    expect(harness.auth.passwordResetEmails, isEmpty);

    final TextButton back = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Back to sign in'),
    );
    expect(back.onPressed, isNotNull);
    await _tapVisible(tester, find.text('Back to sign in'));
    expect(returns, 1);

    harness.connectivity.setStatus(ConnectionStatus.online);
    await tester.pump();
    expect(find.text("You're offline"), findsNothing);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
  });

  testWidgets(
    'shows a throttled cooldown and re-enables Send when it expires',
    (tester) async {
      final RecoverAccessHarness harness = RecoverAccessHarness();
      addTearDown(harness.dispose);
      harness.auth.passwordResetError = AuthGatewayException(
        AuthGatewayErrorCode.tooManyRequests,
        retryAfterSeconds: 45,
      );
      await tester.pumpWidget(_host(harness));
      await tester.enterText(
        find.byKey(const ValueKey<String>('recover-access-email')),
        'maya@example.com',
      );
      await _tapVisible(tester, find.text('Send recovery email'));
      await tester.pumpAndSettle();

      expect(find.text('Please wait before trying again'), findsOneWidget);
      expect(find.textContaining('try again in 45 sec'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      expect(find.text('Check your email'), findsNothing);

      harness.advance(44);
      await tester.pump();
      expect(find.textContaining('1 sec'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );

      harness.advance(1);
      await tester.pump();
      expect(find.text('Please wait before trying again'), findsNothing);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNotNull,
      );
    },
  );

  testWidgets('shows a lockout with its retry-after time and disables Send', (
    tester,
  ) async {
    final RecoverAccessHarness harness = RecoverAccessHarness();
    addTearDown(harness.dispose);
    harness.auth.passwordResetError = AuthGatewayException(
      AuthGatewayErrorCode.tooManyRequests,
      retryAfterSeconds: 1200,
    );
    await tester.pumpWidget(_host(harness));
    await tester.enterText(
      find.byKey(const ValueKey<String>('recover-access-email')),
      'maya@example.com',
    );
    await _tapVisible(tester, find.text('Send recovery email'));
    await tester.pumpAndSettle();

    expect(find.text('Recovery is temporarily locked'), findsOneWidget);
    expect(find.textContaining('try again in 20 min'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );

    harness.advance(1200);
    await tester.pump();
    expect(find.text('Recovery is temporarily locked'), findsNothing);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
  });

  testWidgets('shows send and resend errors inline with retry and the '
      'invalidated-link notice', (tester) async {
    final RecoverAccessHarness harness = RecoverAccessHarness();
    addTearDown(harness.dispose);
    await tester.pumpWidget(_host(harness));
    await tester.enterText(
      find.byKey(const ValueKey<String>('recover-access-email')),
      'maya@example.com',
    );
    harness.auth.passwordResetError = AuthGatewayException(
      AuthGatewayErrorCode.network,
    );
    await _tapVisible(tester, find.text('Send recovery email'));
    await tester.pumpAndSettle();

    expect(find.text("Recovery email couldn't be sent"), findsOneWidget);
    expect(find.textContaining('Could not reach'), findsOneWidget);
    expect(find.text('Check your email'), findsNothing);
    expect(find.widgetWithText(TextButton, 'Try again'), findsOneWidget);

    harness.auth.passwordResetError = null;
    await _tapVisible(tester, find.widgetWithText(TextButton, 'Try again'));
    await tester.pumpAndSettle();
    expect(find.text("Recovery email couldn't be sent"), findsNothing);
    expect(find.text('Check your email'), findsOneWidget);

    harness.advance(30);
    await tester.pump();
    harness.auth.passwordResetError = AuthGatewayException(
      AuthGatewayErrorCode.network,
    );
    await _tapVisible(tester, find.text('Resend recovery email'));
    await tester.pumpAndSettle();

    expect(find.text("Recovery email couldn't be resent"), findsOneWidget);
    expect(
      find.text(
        "The earlier reset link won't work. Try again to get a new one.",
      ),
      findsOneWidget,
    );
    expect(find.widgetWithText(TextButton, 'Try again'), findsOneWidget);

    harness.auth.passwordResetError = null;
    await _tapVisible(tester, find.widgetWithText(TextButton, 'Try again'));
    await tester.pumpAndSettle();
    expect(find.text("Recovery email couldn't be resent"), findsNothing);
    expect(find.text('New recovery email sent'), findsOneWidget);
  });

  testWidgets('completes C-005 after reset and returns the restored-access '
      'feedback to Sign In', (tester) async {
    final RecoverAccessHarness harness = RecoverAccessHarness();
    addTearDown(harness.dispose);
    var returns = 0;
    String? feedback;
    await tester.pumpWidget(
      _host(harness,
        onReturnToSignIn: (String? value) {
          returns++;
          feedback = value;
        },
      ),
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('recover-access-email')),
      'maya@example.com',
    );
    await _tapVisible(tester, find.text('Send recovery email'));
    await tester.pumpAndSettle();

    harness.transport.enqueue(recoveryNoContentResponse());
    harness.auth.setIdentity(_verifiedMaya);
    await _pumpCompletion(tester);

    expect(harness.transport.requests, hasLength(1));
    final CoreHttpRequest request = harness.transport.requests.single;
    expect(request.uri.path, '/v1/auth/recovery/complete');
    expect(jsonBodyOf(request), <String, Object?>{
      'identityAssertion': 'assertion:recovery:1',
    });
    expect(harness.auth.signOutCount, 1);
    expect(returns, 1);
    expect(feedback, contains('Access restored'));
    expect(feedback, contains('new password'));
  });

  testWidgets('shows a completion failure inline and retries C-005 on demand', (
    tester,
  ) async {
    final RecoverAccessHarness harness = RecoverAccessHarness();
    addTearDown(harness.dispose);
    var returns = 0;
    String? feedback;
    await tester.pumpWidget(
      _host(harness,
        onReturnToSignIn: (String? value) {
          returns++;
          feedback = value;
        },
      ),
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('recover-access-email')),
      'maya@example.com',
    );
    await _tapVisible(tester, find.text('Send recovery email'));
    await tester.pumpAndSettle();

    harness.transport.enqueueJson(
      500,
      body: errorJson(code: 'server_error', message: 'Down.'),
    );
    harness.auth.setIdentity(_verifiedMaya);
    await _pumpCompletion(tester);

    expect(find.text("We couldn't finish restoring access"), findsOneWidget);
    expect(find.textContaining('having trouble'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Try again'), findsOneWidget);
    expect(returns, 0);
    expect(harness.auth.signOutCount, 0);

    harness.transport.enqueue(recoveryNoContentResponse());
    await _tapVisible(tester, find.widgetWithText(TextButton, 'Try again'));
    await _pumpCompletion(tester);
    expect(harness.auth.signOutCount, 1);
    expect(returns, 1);
    expect(feedback, contains('Access restored'));
  });

  testWidgets('checks for recovery completion when the app resumes', (
    tester,
  ) async {
    final _QuietIdentityAuthGateway auth = _QuietIdentityAuthGateway();
    final RecoverAccessHarness harness = RecoverAccessHarness(auth: auth);
    addTearDown(harness.dispose);
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    var returns = 0;
    await tester.pumpWidget(
      _host(harness, onReturnToSignIn: (_) => returns++),
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('recover-access-email')),
      'maya@example.com',
    );
    await _tapVisible(tester, find.text('Send recovery email'));
    await tester.pumpAndSettle();
    expect(harness.transport.requests, isEmpty);

    harness.transport.enqueue(recoveryNoContentResponse());
    auth.quietIdentity = _verifiedMaya;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _pumpCompletion(tester);

    expect(harness.transport.requests, hasLength(1));
    expect(
      harness.transport.requests.single.uri.path,
      '/v1/auth/recovery/complete',
    );
    expect(auth.assertionStages, <AuthContinuationStage>[
      AuthContinuationStage.recovery,
    ]);
    expect(returns, 1);
  });
}
