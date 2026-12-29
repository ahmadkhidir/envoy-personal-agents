import 'dart:async';

import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/auth/auth.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/auth/sign_in/sign_in.dart';
import 'package:envoy/theme/theme.dart';
import 'package:envoy/widgets/route_illustration.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/fake_auth_gateway.dart';
import '../../../core/network/fake_core_transport.dart';
import 'sign_in_test_harness.dart';

class _DelayedAuthGateway extends FakeAuthGateway {
  _DelayedAuthGateway({super.identity});

  final Completer<AuthIdentity> signInCompleter = Completer<AuthIdentity>();

  @override
  Future<AuthIdentity> signInWithCredential({
    required String email,
    required String password,
  }) {
    signInCount++;
    return signInCompleter.future;
  }
}

Widget _host(
  SignInController controller, {
  ThemeMode themeMode = ThemeMode.light,
  VoidCallback? onCreateAccount,
  VoidCallback? onForgotAccess,
  VoidCallback? onSignedIn,
  Map<String, WidgetBuilder>? routes,
}) {
  return MaterialApp(
    theme: EnvoyTheme.light(),
    darkTheme: EnvoyTheme.dark(),
    themeMode: themeMode,
    home: SignInScreen(
      controller: controller,
      onCreateAccount: onCreateAccount,
      onForgotAccess: onForgotAccess,
      onSignedIn: onSignedIn,
    ),
    routes: routes ?? const <String, WidgetBuilder>{},
  );
}

Future<void> _enterCredentials(WidgetTester tester) async {
  await tester.enterText(
    find.byKey(const ValueKey<String>('sign-in-email')),
    'maya@example.com',
  );
  await tester.enterText(
    find.byKey(const ValueKey<String>('sign-in-password')),
    'correct horse battery staple',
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

void main() {
  testWidgets(
    'renders Screen 1 components at narrow, standard, and widest mobile '
    'targets in light and dark modes with enlarged text',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      final SignInHarness harness = SignInHarness();
      addTearDown(harness.dispose);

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
          await tester.pumpWidget(_host(harness.controller, themeMode: mode));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$mode at $size');
          expect(find.text('Welcome back'), findsOneWidget);
          expect(find.text('Sign in'), findsOneWidget);
          expect(find.byType(TextField), findsNWidgets(2));
          expect(find.text('Continue'), findsOneWidget);
          expect(find.text('Create account'), findsOneWidget);
          expect(find.text('Forgot access?'), findsOneWidget);

          final EnvoyRouteIllustration illustration = tester
              .widget<EnvoyRouteIllustration>(
                find.byType(EnvoyRouteIllustration),
              );
          expect(
            illustration.illustration,
            RouteIllustration.firstPersonalAgentRoute,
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

  testWidgets('uses injected navigation callbacks for Sign Up, Recover Access, '
      'and Owner Sessions', (tester) async {
    final SignInHarness harness = SignInHarness();
    addTearDown(harness.dispose);
    var createAccount = 0;
    var forgotAccess = 0;
    var signedIn = 0;
    await tester.pumpWidget(
      _host(
        harness.controller,
        onCreateAccount: () => createAccount++,
        onForgotAccess: () => forgotAccess++,
        onSignedIn: () => signedIn++,
      ),
    );

    await _tapVisible(tester, find.text('Create account'));
    expect(createAccount, 1);
    await _tapVisible(tester, find.text('Forgot access?'));
    expect(forgotAccess, 1);
    expect(signedIn, 0);

    harness.transport.enqueueJson(200, body: signedInResultJson());
    await _enterCredentials(tester);
    await _tapVisible(tester, find.text('Continue'));
    await tester.pumpAndSettle();
    expect(signedIn, 1);
    expect(harness.controller.stage, SignInStage.completed);
  });

  testWidgets('default callbacks open declared Sign Up, Recover Access, and '
      'Owner Sessions routes', (tester) async {
    final SignInHarness harness = SignInHarness(
      returnToRoute: AppRoutes.ownerSessions,
    );
    addTearDown(harness.dispose);
    harness.transport.enqueueJson(200, body: signedInResultJson());
    await tester.pumpWidget(
      _host(
        harness.controller,
        routes: <String, WidgetBuilder>{
          AppRoutes.signUp: (_) => const Scaffold(body: Text('Sign Up route')),
          AppRoutes.recoverAccess: (_) =>
              const Scaffold(body: Text('Recover Access route')),
          AppRoutes.ownerSessions: (_) =>
              const Scaffold(body: Text('Owner Sessions route')),
        },
      ),
    );

    await _tapVisible(tester, find.text('Create account'));
    await tester.pumpAndSettle();
    expect(find.text('Sign Up route'), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();

    await _tapVisible(tester, find.text('Forgot access?'));
    await tester.pumpAndSettle();
    expect(find.text('Recover Access route'), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();

    await _enterCredentials(tester);
    await _tapVisible(tester, find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Owner Sessions route'), findsOneWidget);
  });

  testWidgets(
    'disables the form while signing in and prevents a duplicate submit',
    (tester) async {
      final _DelayedAuthGateway auth = _DelayedAuthGateway(
        identity: const AuthIdentity(
          email: 'maya@example.com',
          emailVerified: true,
        ),
      );
      final SignInHarness harness = SignInHarness();
      addTearDown(() async {
        await auth.dispose();
        await harness.dispose();
      });
      final SignInController controller = SignInController(
        authGateway: auth,
        coreClient: harness.client,
        connectivity: harness.connectivity,
        platform: Platform.ios,
        deviceLabel: 'Maya iPhone',
      );
      addTearDown(controller.dispose);
      var signedIn = 0;
      harness.transport.enqueueJson(200, body: signedInResultJson());

      await tester.pumpWidget(_host(controller, onSignedIn: () => signedIn++));
      await _enterCredentials(tester);
      await _tapVisible(tester, find.text('Continue'));
      await tester.pump();

      expect(controller.isAuthenticating, isTrue);
      expect(find.text('Signing you in…'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey<String>('sign-in-email')),
            )
            .enabled,
        isFalse,
      );
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await _tapVisible(tester, find.byType(FilledButton), warnIfMissed: false);
      expect(auth.signInCount, 1);

      auth.signInCompleter.complete(
        const AuthIdentity(email: 'maya@example.com', emailVerified: true),
      );
      await tester.pumpAndSettle();
      expect(controller.stage, SignInStage.completed);
      expect(signedIn, 1);
    },
  );

  testWidgets('replaces animated progress with a static indicator under '
      'reduced motion', (tester) async {
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    final _DelayedAuthGateway auth = _DelayedAuthGateway(
      identity: const AuthIdentity(
        email: 'maya@example.com',
        emailVerified: true,
      ),
    );
    final SignInHarness harness = SignInHarness();
    addTearDown(() async {
      await auth.dispose();
      await harness.dispose();
    });
    final SignInController controller = SignInController(
      authGateway: auth,
      coreClient: harness.client,
      connectivity: harness.connectivity,
      platform: Platform.ios,
      deviceLabel: 'Maya iPhone',
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(_host(controller, onSignedIn: () {}));
    await _enterCredentials(tester);
    await _tapVisible(tester, find.text('Continue'));
    await tester.pump();

    expect(controller.isAuthenticating, isTrue);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byIcon(Icons.hourglass_empty_rounded), findsWidgets);
    auth.signInCompleter.complete(
      const AuthIdentity(email: 'maya@example.com', emailVerified: true),
    );
    harness.transport.enqueueJson(200, body: signedInResultJson());
    await tester.pumpAndSettle();
  });

  testWidgets('shows re-auth destination, offline notice, disabled recovery, '
      'and recovery feedback with retry', (tester) async {
    final SignInHarness harness = SignInHarness(
      connection: ConnectionStatus.offline,
      returnToRoute: AppRoutes.settings,
    );
    addTearDown(harness.dispose);
    var forgotAccess = 0;
    await tester.pumpWidget(
      _host(harness.controller, onForgotAccess: () => forgotAccess++),
    );

    expect(find.text('Sign in to continue'), findsOneWidget);
    expect(find.textContaining('Settings'), findsWidgets);
    expect(find.text("You're offline"), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    final TextButton forgot = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Forgot access?'),
    );
    expect(forgot.onPressed, isNull);
    await _tapVisible(tester, find.text('Forgot access?'), warnIfMissed: false);
    expect(forgotAccess, 0);

    harness.connectivity.setStatus(ConnectionStatus.online);
    await tester.pump();
    expect(find.text("You're offline"), findsNothing);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
    await _tapVisible(tester, find.text('Forgot access?'));
    expect(forgotAccess, 1);

    var retries = 0;
    harness.controller.reportRecoveryFailure(
      message: "The recovery email couldn't be sent.",
      onRetry: () => retries++,
    );
    await tester.pump();
    expect(find.text("Recovery email couldn't be sent"), findsOneWidget);
    await _tapVisible(tester, find.widgetWithText(TextButton, 'Try again'));
    await tester.pumpAndSettle();
    expect(retries, 1);
    expect(harness.controller.recoveryFeedback, isNull);
    expect(find.text("Recovery email couldn't be sent"), findsNothing);
  });

  testWidgets('MFA challenge shows inline error with retry and completes '
      'sign-in after verification', (tester) async {
    final SignInHarness harness = SignInHarness();
    addTearDown(harness.dispose);
    var signedIn = 0;
    harness.transport.enqueueJson(200, body: mfaRequiredResultJson());
    await tester.pumpWidget(
      _host(harness.controller, onSignedIn: () => signedIn++),
    );
    await _enterCredentials(tester);
    await _tapVisible(tester, find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.text('Check your email'), findsOneWidget);
    expect(find.text('Verify MFA'), findsOneWidget);
    expect(harness.controller.stage, SignInStage.mfa);

    await _tapVisible(tester, find.text('Verify MFA'));
    await tester.pumpAndSettle();
    expect(
      find.text('Enter the verification code from your email.'),
      findsOneWidget,
    );
    expect(find.widgetWithText(TextButton, 'Try again'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey<String>('sign-in-mfa-code')),
      '000000',
    );
    harness.transport.enqueueJson(
      401,
      body: errorJson(code: 'invalidCode', message: 'Invalid code.'),
    );
    await _tapVisible(tester, find.text('Verify MFA'));
    await tester.pumpAndSettle();
    expect(find.textContaining("didn't match or has expired"), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Try again'), findsOneWidget);
    expect(signedIn, 0);

    await tester.enterText(
      find.byKey(const ValueKey<String>('sign-in-mfa-code')),
      '123456',
    );
    harness.transport.enqueueJson(200, body: signedInResultJson());
    await _tapVisible(tester, find.text('Verify MFA'));
    await tester.pumpAndSettle();
    expect(harness.controller.stage, SignInStage.completed);
    expect(signedIn, 1);
  });

  testWidgets('legal re-acceptance opens the legal modal with loading and '
      'inline error, pauses acceptance, and completes after viewing', (
    tester,
  ) async {
    final SignInHarness harness = SignInHarness();
    addTearDown(harness.dispose);
    var signedIn = 0;
    harness.transport.enqueueJson(200, body: legalRequiredResultJson());
    await tester.pumpWidget(
      _host(harness.controller, onSignedIn: () => signedIn++),
    );
    await _enterCredentials(tester);
    await _tapVisible(tester, find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.text('Updated legal documents'), findsOneWidget);
    expect(
      find.textContaining('Terms of Service changed to version 2.0'),
      findsOneWidget,
    );
    expect(find.text('View updated legal document'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(
      find.text('Open the updated document to enable acceptance.'),
      findsOneWidget,
    );

    harness.transport.enqueueJson(
      500,
      body: errorJson(code: 'server_error', message: 'Down.'),
    );
    await _tapVisible(tester, find.text('View updated legal document'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(harness.controller.legalDocumentError, isNotNull);
    expect(find.textContaining('Acceptance stays paused'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Try again'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );

    harness.transport.enqueueJson(
      200,
      body: legalItemsJson(<Map<String, Object?>>[
        legalDocumentJson(
          id: 'doc_terms_2',
          documentType: 'terms',
          version: '2.0',
        ),
      ]),
    );
    await _tapVisible(tester, find.widgetWithText(TextButton, 'Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Version 2.0'), findsOneWidget);
    expect(find.text('Terms body'), findsOneWidget);
    await _tapVisible(tester, find.widgetWithText(OutlinedButton, 'Close'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(harness.controller.canAcceptCurrentLegalDocument, isTrue);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );

    harness.transport.enqueueJson(
      500,
      body: errorJson(code: 'server_error', message: 'Down.'),
    );
    await _tapVisible(tester, find.text('Accept updated legal document'));
    await tester.pumpAndSettle();
    expect(harness.controller.legalAcceptError, isNotNull);
    expect(signedIn, 0);
    expect(find.widgetWithText(TextButton, 'Try again'), findsOneWidget);

    harness.transport.enqueueJson(200, body: signedInResultJson());
    await _tapVisible(tester, find.widgetWithText(TextButton, 'Try again'));
    await tester.pumpAndSettle();
    expect(harness.controller.stage, SignInStage.completed);
    expect(signedIn, 1);
  });

  testWidgets('legal modal shows a loading state while the document is '
      'being read', (tester) async {
    final Completer<CoreHttpResponse> legalCompleter =
        Completer<CoreHttpResponse>();
    final SignInHarness harness = SignInHarness();
    addTearDown(harness.dispose);
    harness.transport.handler = (CoreHttpRequest request, int index) async {
      if (request.uri.path.endsWith('/auth/sign-in')) {
        return signInJsonResponse(200, legalRequiredResultJson());
      }
      if (request.uri.path.endsWith('/legal-documents')) {
        return legalCompleter.future;
      }
      return signInJsonResponse(
        404,
        errorJson(code: 'notFound', message: 'Not found.'),
      );
    };

    await tester.pumpWidget(_host(harness.controller));
    await _enterCredentials(tester);
    await _tapVisible(tester, find.text('Continue'));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.text('View updated legal document'));
    await tester.pump();

    expect(find.text('Loading updated legal document…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );

    legalCompleter.complete(
      signInJsonResponse(
        200,
        legalItemsJson(<Map<String, Object?>>[
          legalDocumentJson(
            id: 'doc_terms_2',
            documentType: 'terms',
            version: '2.0',
          ),
        ]),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Version 2.0'), findsOneWidget);
  });

  testWidgets('reactivation notice shows inline error with retry and opens '
      'Owner Sessions after reactivating', (tester) async {
    final SignInHarness harness = SignInHarness();
    addTearDown(harness.dispose);
    var signedIn = 0;
    harness.transport.enqueueJson(200, body: reactivationRequiredResultJson());
    await tester.pumpWidget(
      _host(harness.controller, onSignedIn: () => signedIn++),
    );
    await _enterCredentials(tester);
    await _tapVisible(tester, find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.text('Your account is deactivated'), findsOneWidget);
    expect(find.text('Reactivate account'), findsOneWidget);

    harness.transport.enqueueJson(
      500,
      body: errorJson(code: 'server_error', message: 'Down.'),
    );
    await _tapVisible(tester, find.text('Reactivate account'));
    await tester.pumpAndSettle();
    expect(harness.controller.reactivationError, isNotNull);
    expect(find.widgetWithText(TextButton, 'Try again'), findsOneWidget);
    expect(signedIn, 0);

    harness.transport.enqueueJson(200, body: signedInResultJson());
    await _tapVisible(tester, find.widgetWithText(TextButton, 'Try again'));
    await tester.pumpAndSettle();
    expect(harness.controller.stage, SignInStage.completed);
    expect(signedIn, 1);
  });

  testWidgets('provisioning status shows progress, failure retry, and '
      'completes without a duplicate agent', (tester) async {
    final Completer<CoreHttpResponse> provisionCompleter =
        Completer<CoreHttpResponse>();
    var provisioningCalls = 0;
    final SignInHarness harness = SignInHarness();
    addTearDown(harness.dispose);
    var signedIn = 0;
    harness.transport.handler = (CoreHttpRequest request, int index) async {
      if (request.uri.path.endsWith('/auth/sign-in')) {
        return signInJsonResponse(200, signedInResultJson(includeAgent: false));
      }
      if (request.uri.path.endsWith('/account/personal-agent')) {
        provisioningCalls++;
        if (provisioningCalls == 1) {
          return provisionCompleter.future;
        }
        return signInJsonResponse(201, personalAgentJson(id: 'pa_single'));
      }
      return signInJsonResponse(
        404,
        errorJson(code: 'notFound', message: 'Not found.'),
      );
    };

    await tester.pumpWidget(
      _host(harness.controller, onSignedIn: () => signedIn++),
    );
    await _enterCredentials(tester);
    await _tapVisible(tester, find.text('Continue'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Setting up your personal agent'), findsOneWidget);
    expect(
      find.textContaining('Finishing your personal agent setup'),
      findsWidgets,
    );
    expect(harness.controller.stage, SignInStage.provisioning);
    expect(find.byType(CircularProgressIndicator), findsWidgets);

    provisionCompleter.complete(
      signInJsonResponse(
        500,
        errorJson(code: 'server_error', message: 'Down.'),
      ),
    );
    await tester.pumpAndSettle();
    expect(harness.controller.provisioningError, isNotNull);
    expect(find.text('Retry setup'), findsOneWidget);
    expect(signedIn, 0);

    await _tapVisible(tester, find.text('Retry setup'));
    await tester.pumpAndSettle();
    expect(harness.controller.stage, SignInStage.completed);
    expect(harness.controller.personalAgent!.id, 'pa_single');
    expect(provisioningCalls, 2);
    expect(signedIn, 1);
  });

  testWidgets('exposes the illustration and form to screen readers', (
    tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    final SignInHarness harness = SignInHarness();
    addTearDown(harness.dispose);
    await tester.pumpWidget(_host(harness.controller));
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel(
        RouteIllustration.firstPersonalAgentRoute.semanticLabel,
      ),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Email'), findsOneWidget);
    expect(find.bySemanticsLabel('Password'), findsOneWidget);
    expect(find.bySemanticsLabel('Continue'), findsOneWidget);
    semantics.dispose();
  });
}
