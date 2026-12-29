import 'dart:async';

import 'package:envoy/core/auth/auth.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/auth/sign_up/sign_up.dart';
import 'package:envoy/theme/theme.dart';
import 'package:envoy/widgets/route_illustration.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/fake_core_transport.dart';
import 'sign_up_test_harness.dart';

Widget _host(
  SignUpHarness harness, {
  ThemeMode themeMode = ThemeMode.light,
  VoidCallback? onBackToSignIn,
  VoidCallback? onAccountCreated,
  Map<String, WidgetBuilder>? routes,
}) {
  return UncontrolledProviderScope(
    container: harness.container,
    child: MaterialApp(
      theme: EnvoyTheme.light(),
      darkTheme: EnvoyTheme.dark(),
      themeMode: themeMode,
      home: SignUpScreen(
        onBackToSignIn: onBackToSignIn,
        onAccountCreated: onAccountCreated,
      ),
      routes: routes ?? const <String, WidgetBuilder>{},
    ),
  );
}

Future<void> _tapVisible(
  WidgetTester tester,
  Finder finder, {
  bool warnIfMissed = true,
}) async {
  await tester.pump();
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.pump();
  await tester.tap(finder, warnIfMissed: warnIfMissed);
}

Future<SignUpHarness> _pumpScreen(
  WidgetTester tester, {
  ThemeMode themeMode = ThemeMode.light,
  VoidCallback? onBackToSignIn,
  VoidCallback? onAccountCreated,
  Map<String, WidgetBuilder>? routes,
  List<Map<String, Object?>>? legalDocuments,
}) async {
  final SignUpHarness harness = SignUpHarness();
  addTearDown(harness.dispose);
  harness.transport.enqueueJson(
    200,
    body: signUpLegalItems(legalDocuments ?? signUpDefaultLegalDocuments()),
  );
  await tester.pumpWidget(
    _host(harness,
      themeMode: themeMode,
      onBackToSignIn: onBackToSignIn,
      onAccountCreated: onAccountCreated,
      routes: routes,
    ),
  );
  await tester.pumpAndSettle();
  return harness;
}

Future<void> _prepareController(SignUpHarness harness) async {
  await harness.prepareForAccountCreation();
}

void main() {
  testWidgets(
    'renders Screen 10 components at narrow, standard, and widest mobile '
    'targets in light and dark modes with enlarged text',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;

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
          final SignUpHarness harness = await _pumpScreen(
            tester,
            themeMode: mode,
          );
          expect(tester.takeException(), isNull, reason: '$mode at $size');
          expect(find.text('Create your account'), findsOneWidget);
          expect(find.byType(TextField), findsNWidgets(4));
          expect(find.text('Send verification email'), findsOneWidget);
          expect(find.text('I am 18 or older'), findsOneWidget);
          expect(find.text('I am under 18'), findsOneWidget);
          expect(find.text('Legal agreements'), findsOneWidget);
          expect(find.text('I accept the Terms of Service'), findsOneWidget);
          expect(find.text('I accept the Privacy Policy'), findsOneWidget);
          expect(find.text('I accept the AI Disclosure'), findsOneWidget);
          expect(find.text('View Terms of Service'), findsOneWidget);
          expect(find.text('Create account'), findsOneWidget);
          expect(find.text('Back to sign in'), findsOneWidget);
          expect(harness.controller.hasLegalDocuments, isTrue);

          final EnvoyRouteIllustration illustration = tester
              .widget<EnvoyRouteIllustration>(
                find.byType(EnvoyRouteIllustration),
              );
          expect(
            illustration.illustration,
            RouteIllustration.firstOwnerSignUpRoute,
          );

          final Scaffold scaffold = tester.widget<Scaffold>(
            find.byType(Scaffold),
          );
          expect(
            scaffold.backgroundColor,
            mode == ThemeMode.dark
                ? EnvoyColors.dark.surface
                : EnvoyColors.light.surface,
          );
        }
      }
    },
  );

  testWidgets(
    'sends verification email, unlocks Create account after verification, '
    'shows validation messages, and submits C-002 to Onboarding',
    (tester) async {
      var created = 0;
      final SignUpHarness harness = await _pumpScreen(
        tester,
        onAccountCreated: () => created++,
      );

      expect(find.byKey(const ValueKey<String>('sign-up-locale')), findsOne);
      await tester.enterText(
        find.byKey(const ValueKey<String>('sign-up-email')),
        'maya@example.com',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('sign-up-password')),
        'correct horse battery staple',
      );
      await tester.pump();
      await _tapVisible(tester, find.text('Send verification email'));
      await tester.pumpAndSettle();

      expect(find.text('Check your email'), findsOneWidget);
      expect(
        find.textContaining('We sent a verification link to maya@example.com'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Create account'),
            )
            .onPressed,
        isNull,
      );
      expect(harness.auth.signUpCount, 1);
      expect(harness.auth.sendVerificationCount, 1);

      harness.auth.markEmailVerified();
      await tester.pumpAndSettle();
      expect(find.text('Email verified'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Create account'),
            )
            .onPressed,
        isNotNull,
      );

      await _tapVisible(
        tester,
        find.widgetWithText(FilledButton, 'Create account'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Enter a display name.'), findsOneWidget);
      expect(find.text('Confirm that you are 18 or older.'), findsOneWidget);
      expect(
        find.text(
          'Accept the Terms, Privacy Policy, and AI disclosure to create your '
          'account.',
        ),
        findsOneWidget,
      );
      expect(
        harness.transport.requests.where(
          (CoreHttpRequest request) => request.uri.path == '/v1/auth/sign-up',
        ),
        isEmpty,
      );

      await tester.enterText(
        find.byKey(const ValueKey<String>('sign-up-display-name')),
        'Maya',
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('sign-up-age-confirmed')),
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('sign-up-legal-terms')),
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('sign-up-legal-privacy')),
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('sign-up-legal-aiDisclosure')),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      harness.transport.enqueueJson(201, body: signUpSuccessJson());
      await _tapVisible(
        tester,
        find.widgetWithText(FilledButton, 'Create account'),
      );
      await tester.pumpAndSettle();

      expect(created, 1);
      expect(harness.controller.stage, SignUpStage.completed);
      expect(harness.controller.completion!.nextRoute, '/onboarding');
      expect(harness.controller.completion!.personalAgent.id, 'pa_1');
      final CoreHttpRequest request = harness.transport.requests.last;
      expect(request.uri.path, '/v1/auth/sign-up');
      expect(jsonBodyOf(request), <String, Object?>{
        'identityAssertion': 'assertion:signUp:1',
        'displayName': 'Maya',
        'locale': 'en-US',
        'ageConfirmed': true,
        'legalAcceptances': <Map<String, Object?>>[
          <String, Object?>{'documentType': 'terms', 'documentVersion': '1.0'},
          <String, Object?>{
            'documentType': 'privacy',
            'documentVersion': '1.0',
          },
          <String, Object?>{
            'documentType': 'aiDisclosure',
            'documentVersion': '1.0',
          },
        ],
        'deviceLabel': 'Maya iPhone',
        'platform': 'ios',
      });
    },
  );

  testWidgets('default Back to sign in link opens the declared Sign In route', (
    tester,
  ) async {
    await _pumpScreen(
      tester,
      routes: <String, WidgetBuilder>{
        '/sign-in': (_) => const Scaffold(body: Text('Sign In route')),
      },
    );
    await _tapVisible(tester, find.text('Back to sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Sign In route'), findsOneWidget);
  });

  testWidgets(
    'completed account creation opens the declared Onboarding route by default',
    (tester) async {
      final SignUpHarness harness = await _pumpScreen(
        tester,
        routes: <String, WidgetBuilder>{
          '/sign-in': (_) => const Scaffold(body: Text('Sign In route')),
          '/onboarding': (_) => const Scaffold(body: Text('Onboarding route')),
        },
      );
      await _prepareController(harness);
      await tester.pumpAndSettle();
      harness.transport.enqueueJson(201, body: signUpSuccessJson());
      await harness.controller.createAccount();
      await tester.pumpAndSettle();
      expect(find.text('Onboarding route'), findsOneWidget);
    },
  );

  testWidgets(
    'underage confirmation shows the adult-only message and keeps Create '
    'account disabled',
    (tester) async {
      final SignUpHarness harness = await _pumpScreen(tester);
      await _prepareController(harness);
      await tester.pumpAndSettle();

      await _tapVisible(tester, find.text('I am under 18'));
      await tester.pumpAndSettle();
      expect(find.text('Envoy is only for adults'), findsOneWidget);
      expect(find.textContaining('You must be 18 or older'), findsOneWidget);
      expect(harness.controller.underage, isTrue);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Create account'),
            )
            .onPressed,
        isNull,
      );

      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('sign-up-age-confirmed')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Envoy is only for adults'), findsNothing);
      expect(harness.controller.underage, isFalse);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Create account'),
            )
            .onPressed,
        isNotNull,
      );
    },
  );

  testWidgets(
    'duplicate account from AuthGateway directs the visitor to Sign In',
    (tester) async {
      var backToSignIn = 0;
      final SignUpHarness harness = await _pumpScreen(
        tester,
        onBackToSignIn: () => backToSignIn++,
      );
      harness.auth.signUpError = AuthGatewayException(
        AuthGatewayErrorCode.emailAlreadyInUse,
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('sign-up-email')),
        'maya@example.com',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('sign-up-password')),
        'correct horse battery staple',
      );
      await _tapVisible(tester, find.text('Send verification email'));
      await tester.pumpAndSettle();

      expect(find.text('An account already uses this email'), findsOneWidget);
      expect(find.text('Go to sign in'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Create account'),
            )
            .onPressed,
        isNull,
      );
      await _tapVisible(tester, find.text('Go to sign in'));
      expect(backToSignIn, 1);
      expect(harness.controller.stage, SignUpStage.form);
    },
  );

  testWidgets(
    'shows verification send errors with retry and resend throttling with a '
    'countdown that re-enables Resend when it expires',
    (tester) async {
      DateTime now = DateTime.utc(2026, 12, 29, 10);
      final SignUpHarness harness = SignUpHarness(now: () => now);
      addTearDown(harness.dispose);
      harness.transport.enqueueJson(
        200,
        body: signUpLegalItems(signUpDefaultLegalDocuments()),
      );
      await tester.pumpWidget(_host(harness));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey<String>('sign-up-email')),
        'maya@example.com',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('sign-up-password')),
        'correct horse battery staple',
      );
      harness.auth.sendVerificationError = AuthGatewayException(
        AuthGatewayErrorCode.unknown,
        message: "The verification email couldn't be sent.",
      );
      await _tapVisible(tester, find.text('Send verification email'));
      await tester.pumpAndSettle();
      expect(
        find.text("The verification email couldn't be sent."),
        findsOneWidget,
      );
      expect(harness.auth.signUpCount, 1);
      expect(find.widgetWithText(TextButton, 'Try again'), findsOneWidget);

      harness.auth.sendVerificationError = null;
      await _tapVisible(tester, find.widgetWithText(TextButton, 'Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Check your email'), findsOneWidget);
      expect(harness.auth.signUpCount, 1);
      expect(harness.auth.sendVerificationCount, 2);

      harness.auth.resendVerificationError = AuthGatewayException(
        AuthGatewayErrorCode.unknown,
        message: "Couldn't resend the verification email.",
      );
      await _tapVisible(
        tester,
        find.widgetWithText(TextButton, 'Resend verification email'),
      );
      await tester.pumpAndSettle();
      expect(
        find.text("Couldn't resend the verification email."),
        findsOneWidget,
      );
      expect(harness.auth.resendVerificationCount, 1);

      harness.auth.resendVerificationError = AuthGatewayException(
        AuthGatewayErrorCode.tooManyRequests,
        retryAfterSeconds: 30,
      );
      await _tapVisible(tester, find.widgetWithText(TextButton, 'Try again'));
      await tester.pumpAndSettle();
      expect(
        find.text('Too many resend attempts. Try again in 30 seconds.'),
        findsOneWidget,
      );
      expect(find.widgetWithText(TextButton, 'Resend in 30s'), findsOneWidget);
      final TextButton throttledResend = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Resend in 30s'),
      );
      expect(throttledResend.onPressed, isNull);
      expect(harness.auth.resendVerificationCount, 2);

      now = now.add(const Duration(seconds: 30));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(TextButton, 'Resend verification email'),
        findsOneWidget,
      );
      expect(find.textContaining('Too many resend attempts'), findsNothing);

      harness.auth.resendVerificationError = null;
      await _tapVisible(
        tester,
        find.widgetWithText(TextButton, 'Resend verification email'),
      );
      await tester.pumpAndSettle();
      expect(harness.auth.resendVerificationCount, 3);
      expect(harness.controller.resendError, isNull);
    },
  );

  testWidgets(
    'opens the legal document modal with loading, inline error retry, full '
    'text, and closes back to the form',
    (tester) async {
      final SignUpHarness harness = await _pumpScreen(tester);

      harness.transport.enqueueJson(
        500,
        body: errorJson(code: 'server_error', message: 'Down.'),
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('sign-up-view-legal-terms')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('Terms of Service'), findsWidgets);
      expect(
        find.text(
          'The service is having trouble right now. Try again in a moment.',
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.widgetWithText(TextButton, 'Try again'),
        ),
        findsOneWidget,
      );

      harness.transport.enqueueJson(
        200,
        body: signUpLegalItems(<Map<String, Object?>>[
          signUpLegalDocument(
            documentType: 'terms',
            version: '2.0',
            bodyText: 'Full updated terms.',
          ),
        ]),
      );
      await _tapVisible(
        tester,
        find.descendant(
          of: find.byType(Dialog),
          matching: find.widgetWithText(TextButton, 'Try again'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Version 2.0'), findsOneWidget);
      expect(find.text('Full updated terms.'), findsOneWidget);
      await _tapVisible(
        tester,
        find.descendant(
          of: find.byType(Dialog),
          matching: find.widgetWithText(OutlinedButton, 'Close'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(harness.controller.loadedLegalDocument, isNull);

      final Completer<CoreHttpResponse> modalCompleter =
          Completer<CoreHttpResponse>();
      harness.transport.handler = (CoreHttpRequest request, int index) async {
        return modalCompleter.future;
      };
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('sign-up-view-legal-privacy')),
      );
      await tester.pump();
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('Loading legal document…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsWidgets);
      modalCompleter.complete(
        signUpJsonResponse(
          200,
          signUpLegalItems(<Map<String, Object?>>[
            signUpLegalDocument(
              documentType: 'privacy',
              version: '1.5',
              bodyText: 'Full privacy text.',
            ),
          ]),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Version 1.5'), findsOneWidget);
      expect(find.text('Full privacy text.'), findsOneWidget);
      await _tapVisible(
        tester,
        find.descendant(
          of: find.byType(Dialog),
          matching: find.widgetWithText(OutlinedButton, 'Close'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
    },
  );

  testWidgets(
    'keeps the form readable offline with verification, legal, and create '
    'actions disabled, preserves the draft, and re-enables after reconnect',
    (tester) async {
      final SignUpHarness harness = SignUpHarness(
        connection: ConnectionStatus.offline,
      );
      addTearDown(harness.dispose);
      await tester.pumpWidget(_host(harness));
      await tester.pumpAndSettle();

      expect(find.text("You're offline"), findsOneWidget);
      expect(harness.transport.requests, isEmpty);
      final TextField emailField = tester.widget<TextField>(
        find.byKey(const ValueKey<String>('sign-up-email')),
      );
      expect(emailField.enabled, isTrue);
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Send verification email'),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Create account'),
            )
            .onPressed,
        isNull,
      );
      final CheckboxListTile termsTile = tester.widget<CheckboxListTile>(
        find.byKey(const ValueKey<String>('sign-up-legal-terms')),
      );
      expect(termsTile.onChanged, isNull);
      expect(
        tester
            .widget<TextButton>(
              find.byKey(const ValueKey<String>('sign-up-view-legal-terms')),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<TextButton>(
              find.widgetWithText(TextButton, 'Back to sign in'),
            )
            .onPressed,
        isNotNull,
      );

      await tester.enterText(
        find.byKey(const ValueKey<String>('sign-up-email')),
        'maya@example.com',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('sign-up-password')),
        'correct horse battery staple',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('sign-up-display-name')),
        'Maya',
      );
      await tester.pump();
      expect(harness.controller.email, 'maya@example.com');

      harness.transport.enqueueJson(
        200,
        body: signUpLegalItems(signUpDefaultLegalDocuments()),
      );
      harness.connectivity.setStatus(ConnectionStatus.online);
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.text("You're offline"), findsNothing);
      expect(harness.controller.hasLegalDocuments, isTrue);
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Send verification email'),
            )
            .onPressed,
        isNotNull,
      );
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(const ValueKey<String>('sign-up-legal-terms')),
            )
            .onChanged,
        isNotNull,
      );
      expect(
        tester
            .widget<TextButton>(
              find.byKey(const ValueKey<String>('sign-up-view-legal-terms')),
            )
            .onPressed,
        isNotNull,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Create account'),
            )
            .onPressed,
        isNull,
      );
      expect(harness.controller.email, 'maya@example.com');
      expect(harness.controller.displayName, 'Maya');
      expect(harness.auth.signUpCount, 0);
    },
  );

  testWidgets(
    'disables the form while creating the account, prevents a duplicate '
    'submit, and replaces the progress spinner under reduced motion',
    (tester) async {
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      var created = 0;
      final SignUpHarness harness = SignUpHarness();
      addTearDown(harness.dispose);
      await _prepareController(harness);
      final Completer<CoreHttpResponse> createCompleter =
          Completer<CoreHttpResponse>();
      var createRequests = 0;
      harness.transport.handler = (CoreHttpRequest request, int index) async {
        createRequests++;
        return createCompleter.future;
      };

      await tester.pumpWidget(
        _host(harness, onAccountCreated: () => created++),
      );
      await tester.pumpAndSettle();
      await _tapVisible(
        tester,
        find.widgetWithText(FilledButton, 'Create account'),
      );
      await tester.pump();

      expect(harness.controller.isCreatingAccount, isTrue);
      expect(find.text('Creating your account…'), findsWidgets);
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey<String>('sign-up-email')),
            )
            .enabled,
        isFalse,
      );
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byIcon(LucideIcons.hourglass), findsWidgets);
      await tester.tap(find.byType(FilledButton), warnIfMissed: false);
      await tester.pump();
      expect(createRequests, 1);

      createCompleter.complete(signUpJsonResponse(201, signUpSuccessJson()));
      await tester.pumpAndSettle();
      expect(created, 1);
      expect(harness.controller.stage, SignUpStage.completed);
    },
  );

  testWidgets(
    'shows provisioning pending status with retry, offline disablement, and '
    'completes after C-010 returns the single personal agent',
    (tester) async {
      var created = 0;
      final SignUpHarness harness = SignUpHarness();
      addTearDown(harness.dispose);
      await _prepareController(harness);
      harness.transport.enqueueJson(
        201,
        body: signUpSuccessJson(includeAgent: false),
      );

      await tester.pumpWidget(
        _host(harness, onAccountCreated: () => created++),
      );
      await tester.pumpAndSettle();
      await _tapVisible(
        tester,
        find.widgetWithText(FilledButton, 'Create account'),
      );
      await tester.pumpAndSettle();

      expect(created, 0);
      expect(harness.controller.stage, SignUpStage.provisioningPending);
      expect(find.text('Setting up your agent'), findsOneWidget);
      expect(find.text('Account created'), findsOneWidget);
      expect(find.text('Personal agent provisioning pending'), findsOneWidget);
      expect(find.text('Retry provisioning'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('sign-up-email')), findsNothing);

      harness.transport.enqueueJson(
        500,
        body: errorJson(code: 'server_error', message: 'Down.'),
      );
      await _tapVisible(tester, find.text('Retry provisioning'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'The service is having trouble right now. Try again in a moment.',
        ),
        findsOneWidget,
      );
      expect(find.text('Personal agent setup needs a retry'), findsOneWidget);
      expect(created, 0);

      harness.connectivity.setStatus(ConnectionStatus.offline);
      await tester.pump();
      expect(find.text("You're offline"), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Retry provisioning'),
            )
            .onPressed,
        isNull,
      );
      harness.connectivity.setStatus(ConnectionStatus.online);
      await tester.pump();
      await tester.pumpAndSettle();

      harness.transport.enqueueJson(
        201,
        body: personalAgentJson(id: 'pa_single'),
      );
      await _tapVisible(tester, find.text('Retry provisioning'));
      await tester.pumpAndSettle();
      expect(created, 1);
      expect(harness.controller.stage, SignUpStage.completed);
      expect(harness.controller.personalAgent!.id, 'pa_single');
      expect(find.text('Your account is ready'), findsOneWidget);
      expect(find.text('Personal agent ready'), findsOneWidget);
    },
  );

  testWidgets('exposes the illustration and form to screen readers', (
    tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await _pumpScreen(tester);

    expect(
      find.bySemanticsLabel(
        RouteIllustration.firstOwnerSignUpRoute.semanticLabel,
      ),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Email'), findsOneWidget);
    expect(find.bySemanticsLabel('Password'), findsOneWidget);
    expect(find.bySemanticsLabel('Display name'), findsOneWidget);
    expect(find.bySemanticsLabel('Locale'), findsOneWidget);
    expect(find.bySemanticsLabel('Send verification email'), findsOneWidget);
    expect(find.bySemanticsLabel('Create account'), findsOneWidget);
    expect(find.bySemanticsLabel('Back to sign in'), findsOneWidget);
    semantics.dispose();
  });
}
