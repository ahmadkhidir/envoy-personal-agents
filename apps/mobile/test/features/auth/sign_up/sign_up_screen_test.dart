import 'dart:async';

import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/auth/auth.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/auth/sign_up/sign_up.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/fake_core_transport.dart';
import 'sign_up_test_harness.dart';

const Size _defaultSurface = Size(430, 932);

Future<void> _pumpScreen(
  WidgetTester tester,
  SignUpTestHarness harness, {
  ValueChanged<String>? onNavigate,
  LegalDocumentLoader? legalDocumentLoader,
  String? initialLocale = 'en-US',
  Size size = _defaultSurface,
}) async {
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await pumpSignUpSurface(
    tester,
    wrapSignUpWidget(
      harness,
      SignUpScreen(
        controller: harness.controller,
        onNavigate: onNavigate,
        legalDocumentLoader: legalDocumentLoader,
        initialLocale: initialLocale,
      ),
    ),
    size: size,
  );
  await tester.pumpAndSettle();
}

Future<void> _tapCreateAccount(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Create account'));
  await tester.tap(find.text('Create account'));
  await tester.pump();
}

Future<void> _pumpVerifiedReady(
  WidgetTester tester,
  SignUpTestHarness harness, {
  required List<String> navigated,
}) async {
  harness.transport.enqueueJson(200, body: signUpLegalDocumentsBody());
  await _pumpScreen(tester, harness, onNavigate: navigated.add);
  await fillValidSignUpForm(tester);
  await _tapCreateAccount(tester);
  await tester.pumpAndSettle();
  harness.auth.markEmailVerified();
  await tester.pumpAndSettle();
}

void main() {
  group('Screen 10 Sign Up /sign-up (FEAT-012, FEAT-001, C-002, C-007, C-010)', () {
    testWidgets(
      'renders Screen 10 components, opens Sign In navigation, and has no '
      'verification-code entry',
      (WidgetTester tester) async {
        final SignUpTestHarness harness = SignUpTestHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueueJson(200, body: signUpLegalDocumentsBody());
        final List<String> navigated = <String>[];
        final SemanticsHandle semantics = tester.ensureSemantics();
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        expect(find.text('Sign up'), findsOneWidget);
        expect(find.text('Create your account'), findsOneWidget);
        expect(
          find.bySemanticsLabel(
            'An owner verifying email and accepting the terms beside a '
            'personal agent, pointing toward creating an account.',
          ),
          findsOneWidget,
        );
        expect(find.text('Email'), findsOneWidget);
        expect(find.text('Password'), findsOneWidget);
        expect(find.text('Display name'), findsOneWidget);
        expect(find.text('Locale'), findsOneWidget);
        expect(find.byType(EnvoySelectField), findsOneWidget);
        expect(find.text('Age confirmation'), findsOneWidget);
        expect(find.text('I am 18 or older'), findsOneWidget);
        expect(find.text('I am under 18'), findsOneWidget);
        expect(find.text('Terms and disclosures'), findsOneWidget);
        expect(find.text('Terms of Service'), findsOneWidget);
        expect(find.text('Privacy Policy'), findsOneWidget);
        expect(find.text('AI Disclosure'), findsOneWidget);
        expect(find.text('Version 1.0'), findsNWidgets(3));
        expect(find.text('View Terms of Service'), findsOneWidget);
        expect(find.text('View Privacy Policy'), findsOneWidget);
        expect(find.text('View AI Disclosure'), findsOneWidget);
        expect(find.text('Create account'), findsOneWidget);
        expect(find.text('Already have an account?'), findsOneWidget);
        expect(find.text('Sign in'), findsOneWidget);
        expect(find.byType(EnvoyVerificationCodeField), findsNothing);
        expect(find.text('Verification code'), findsNothing);
        expect(find.text('Personal agent setup'), findsNothing);

        await tester.ensureVisible(find.text('Sign in'));
        await tester.tap(find.text('Sign in'));
        await tester.pump();
        expect(navigated, <String>[AppRoutes.signIn]);
        expect(harness.auth.signUpCount, 0);
        expect(harness.auth.signInCount, 0);
        semantics.dispose();
      },
    );

    testWidgets(
      'locale field selects the launch locales and exposes the selected tag',
      (WidgetTester tester) async {
        final SignUpTestHarness harness = SignUpTestHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueueJson(200, body: signUpLegalDocumentsBody());
        await _pumpScreen(tester, harness, onNavigate: (_) {});

        expect(find.text('English (United States)'), findsOneWidget);
        await tester.tap(
          find.byKey(const ValueKey<String>('sign-up-locale-field')),
        );
        await tester.pumpAndSettle();
        expect(find.text('English (United Kingdom)'), findsOneWidget);
        expect(find.text('English (Ireland)'), findsOneWidget);
        await tester.tap(find.text('English (United Kingdom)').last);
        await tester.pumpAndSettle();
        expect(find.text('English (United Kingdom)'), findsOneWidget);
      },
    );

    testWidgets('validation names the missing confirmations and fields '
        'without calling the Authentication Service or Core Service', (
      WidgetTester tester,
    ) async {
      final SignUpTestHarness harness = SignUpTestHarness();
      addTearDown(harness.dispose);
      harness.transport.enqueueJson(200, body: signUpLegalDocumentsBody());
      await _pumpScreen(tester, harness, onNavigate: (_) {});

      await _tapCreateAccount(tester);
      await tester.pumpAndSettle();

      expect(find.text('Enter your email address.'), findsOneWidget);
      expect(find.text('Enter a password.'), findsOneWidget);
      expect(find.text('Enter a display name.'), findsOneWidget);
      expect(find.text('Confirm that you are 18 or older.'), findsOneWidget);
      expect(find.text('Accept Terms of Service to continue.'), findsOneWidget);
      expect(find.text('Accept Privacy Policy to continue.'), findsOneWidget);
      expect(find.text('Accept AI Disclosure to continue.'), findsOneWidget);
      expect(harness.auth.signUpCount, 0);
      expect(
        harness.transport.requests.where(
          (CoreHttpRequest request) => request.uri.path.contains('sign-up'),
        ),
        isEmpty,
      );

      await tester.enterText(find.byType(TextField).at(0), 'maya@example.com');
      await tester.pump();
      expect(find.text('Enter your email address.'), findsNothing);
      expect(find.text('Accept AI Disclosure to continue.'), findsOneWidget);
    });

    testWidgets(
      'confirming under 18 shows the adult-only message and keeps Create '
      'account disabled',
      (WidgetTester tester) async {
        final SignUpTestHarness harness = SignUpTestHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueueJson(200, body: signUpLegalDocumentsBody());
        await _pumpScreen(tester, harness, onNavigate: (_) {});

        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Create account'),
              )
              .onPressed,
          isNotNull,
        );
        await tester.ensureVisible(find.text('I am under 18'));
        await tester.tap(find.text('I am under 18'));
        await tester.pumpAndSettle();

        expect(find.text('Envoy is only for adults'), findsOneWidget);
        expect(
          find.text('You must be 18 or older to create an account.'),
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

        await tester.tap(find.text('I am 18 or older'));
        await tester.pumpAndSettle();
        expect(find.text('Envoy is only for adults'), findsNothing);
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
      'verification email sends, resend throttles with cooldown, resend error '
      'stays inline, and verification enables C-002 account creation',
      (WidgetTester tester) async {
        final SignUpTestHarness harness = SignUpTestHarness(
          resendCooldownSeconds: 2,
        );
        addTearDown(harness.dispose);
        harness.transport.enqueueJson(200, body: signUpLegalDocumentsBody());
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);
        await fillValidSignUpForm(tester);
        await _tapCreateAccount(tester);
        await tester.pumpAndSettle();

        expect(harness.auth.signUpCount, 1);
        expect(harness.auth.sendVerificationCount, 1);
        expect(find.text('Check your email'), findsOneWidget);
        expect(
          find.text(
            'We sent a verification link to maya@example.com. Open the link to '
            'verify your email, then check your verification.',
          ),
          findsOneWidget,
        );
        expect(find.text("I've verified my email"), findsOneWidget);
        expect(find.text('Resend verification email'), findsOneWidget);
        expect(find.text('You can resend in 2 seconds.'), findsOneWidget);
        expect(find.byType(EnvoyVerificationCodeField), findsNothing);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Create account'),
              )
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widget<TextButton>(
                find.widgetWithText(TextButton, 'Resend verification email'),
              )
              .onPressed,
          isNull,
        );

        await tester.pump(const Duration(seconds: 2));
        expect(find.text('You can resend in 2 seconds.'), findsNothing);
        expect(
          tester
              .widget<TextButton>(
                find.widgetWithText(TextButton, 'Resend verification email'),
              )
              .onPressed,
          isNotNull,
        );

        harness.auth.resendVerificationError = AuthGatewayException(
          AuthGatewayErrorCode.tooManyRequests,
          retryAfterSeconds: 5,
        );
        await tester.ensureVisible(find.text('Resend verification email'));
        await tester.tap(find.text('Resend verification email'));
        await tester.pumpAndSettle();
        expect(harness.auth.resendVerificationCount, 1);
        expect(find.text('You can resend in 5 seconds.'), findsOneWidget);
        expect(
          tester
              .widget<TextButton>(
                find.widgetWithText(TextButton, 'Resend verification email'),
              )
              .onPressed,
          isNull,
        );

        await tester.pump(const Duration(seconds: 5));
        expect(find.text('You can resend in 5 seconds.'), findsNothing);
        harness.auth.resendVerificationError = AuthGatewayException(
          AuthGatewayErrorCode.network,
        );
        await tester.ensureVisible(find.text('Resend verification email'));
        await tester.tap(find.text('Resend verification email'));
        await tester.pumpAndSettle();
        expect(harness.auth.resendVerificationCount, 2);
        expect(
          find.text("We couldn't resend the verification email"),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);
        expect(harness.controller.accountCreated, isFalse);

        harness.auth.resendVerificationError = null;
        await tester.ensureVisible(find.text('Retry'));
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(harness.auth.resendVerificationCount, 3);
        expect(
          find.text("We couldn't resend the verification email"),
          findsNothing,
        );

        harness.auth.resendVerificationError = null;
        await tester.pump(const Duration(seconds: 2));
        await tester.ensureVisible(find.text("I've verified my email"));
        await tester.tap(find.text("I've verified my email"));
        await tester.pumpAndSettle();
        expect(
          find.text(
            "We haven't confirmed your email yet. Open the link, then check "
            'again.',
          ),
          findsOneWidget,
        );
        expect(harness.controller.emailVerified, isFalse);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Create account'),
              )
              .onPressed,
          isNull,
        );

        harness.auth.markEmailVerified();
        await tester.pumpAndSettle();
        expect(find.text('Email verified'), findsOneWidget);
        expect(
          find.text(
            'Your email is verified. Create your account to finish setting up '
            'your personal agent.',
          ),
          findsOneWidget,
        );
        expect(find.text("I've verified my email"), findsNothing);

        harness.transport.enqueueJson(201, body: signUpResultBody());
        await _tapCreateAccount(tester);
        await tester.pumpAndSettle();
        expect(navigated, <String>[AppRoutes.onboarding]);
        expect(harness.auth.signUpCount, 1);
        expect(
          harness.transport.requests.where(
            (CoreHttpRequest request) =>
                request.uri.path.endsWith('/auth/sign-up'),
          ),
          hasLength(1),
        );
        expect(find.text('Ready'), findsOneWidget);
      },
    );

    testWidgets(
      'verification send failure shows inline retry and retrying sends '
      'without creating a second identity',
      (WidgetTester tester) async {
        final SignUpTestHarness harness = SignUpTestHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueueJson(200, body: signUpLegalDocumentsBody());
        await _pumpScreen(tester, harness, onNavigate: (_) {});
        await fillValidSignUpForm(tester);
        harness.auth.sendVerificationError = AuthGatewayException(
          AuthGatewayErrorCode.network,
        );
        await _tapCreateAccount(tester);
        await tester.pumpAndSettle();

        expect(harness.auth.signUpCount, 1);
        expect(harness.auth.sendVerificationCount, 1);
        expect(
          find.text("We couldn't send the verification email"),
          findsOneWidget,
        );
        expect(
          find.text(
            "We couldn't connect. Check your internet connection and try "
            'again.',
          ),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);
        expect(harness.controller.accountCreated, isFalse);

        harness.auth.sendVerificationError = null;
        await tester.ensureVisible(find.text('Retry'));
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(harness.auth.signUpCount, 1);
        expect(harness.auth.sendVerificationCount, 2);
        expect(find.text('Check your email'), findsOneWidget);
        expect(
          find.text("We couldn't send the verification email"),
          findsNothing,
        );
      },
    );

    testWidgets(
      'account creation loading disables the form, prevents duplicate submit, '
      'shows provisioning progress, and navigates to Onboarding when ready',
      (WidgetTester tester) async {
        final SignUpTestHarness harness = SignUpTestHarness();
        addTearDown(harness.dispose);
        final List<String> navigated = <String>[];
        await _pumpVerifiedReady(tester, harness, navigated: navigated);

        final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
        harness.transport.handler = (CoreHttpRequest request, int index) =>
            gate.future;
        await _tapCreateAccount(tester);
        await tester.pump();

        expect(find.text('Personal agent setup'), findsOneWidget);
        expect(find.text('In progress'), findsOneWidget);
        expect(
          find.text('Creating your account and personal agent…'),
          findsOneWidget,
        );
        final List<TextField> fields = tester
            .widgetList<TextField>(find.byType(TextField))
            .toList();
        expect(fields, isNotEmpty);
        expect(
          fields.every((TextField field) => field.enabled == false),
          isTrue,
        );
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Create account'),
              )
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widget<TextButton>(find.widgetWithText(TextButton, 'Sign in'))
              .onPressed,
          isNull,
        );
        expect(harness.controller.creatingAccount, isTrue);

        await tester.tap(find.text('Create account'), warnIfMissed: false);
        await tester.pump();
        expect(
          harness.transport.requests.where(
            (CoreHttpRequest request) =>
                request.uri.path.endsWith('/auth/sign-up'),
          ),
          hasLength(1),
        );
        expect(harness.auth.assertionStages, hasLength(1));

        gate.complete(jsonResponse(201, body: signUpResultBody()));
        await tester.pumpAndSettle();
        expect(navigated, <String>[AppRoutes.onboarding]);
        expect(harness.controller.stage, SignUpStage.completed);
        expect(find.text('Ready'), findsOneWidget);
        expect(find.text('Your personal agent is ready.'), findsOneWidget);
        expect(
          find.text('Creating your account and personal agent…'),
          findsNothing,
        );
      },
    );

    testWidgets(
      'account creation error shows inline retry and keeps the form, then '
      'retry completes without duplicating the account',
      (WidgetTester tester) async {
        final SignUpTestHarness harness = SignUpTestHarness();
        addTearDown(harness.dispose);
        final List<String> navigated = <String>[];
        await _pumpVerifiedReady(tester, harness, navigated: navigated);
        harness.transport.enqueueJson(500, body: coreErrorBody(500));
        await _tapCreateAccount(tester);
        await tester.pumpAndSettle();

        expect(find.text("We couldn't continue your sign-up"), findsOneWidget);
        expect(
          find.text(
            "The service couldn't finish setting up your account. Try again.",
          ),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);
        expect(navigated, isEmpty);
        expect(harness.controller.accountCreated, isFalse);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Create account'),
              )
              .onPressed,
          isNotNull,
        );

        harness.transport.enqueueJson(201, body: signUpResultBody());
        await tester.ensureVisible(find.text('Retry'));
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(navigated, <String>[AppRoutes.onboarding]);
        expect(harness.controller.accountCreated, isTrue);
        expect(
          harness.transport.requests.where(
            (CoreHttpRequest request) =>
                request.uri.path.endsWith('/auth/sign-up'),
          ),
          hasLength(2),
        );
        expect(harness.auth.signUpCount, 1);
      },
    );

    testWidgets(
      'provisioning pending shows C-010 status with retry and retrying reuses '
      'the existing personal agent (C-010, FEAT-001)',
      (WidgetTester tester) async {
        final SignUpTestHarness harness = SignUpTestHarness();
        addTearDown(harness.dispose);
        final List<String> navigated = <String>[];
        int signUpCalls = 0;
        int getAgentCalls = 0;
        int postAgentCalls = 0;
        bool retried = false;
        harness.transport.handler = (CoreHttpRequest request, int index) async {
          if (request.uri.path.endsWith('/legal-documents')) {
            return jsonResponse(200, body: signUpLegalDocumentsBody());
          }
          if (request.uri.path.endsWith('/auth/sign-up')) {
            signUpCalls++;
            return jsonResponse(
              201,
              body: signUpResultBody(includeAgent: false),
            );
          }
          if (request.uri.path.endsWith('/account/personal-agent') &&
              request.method == CoreHttpMethod.get) {
            getAgentCalls++;
            if (!retried) {
              return coreError(404, code: 'personalAgentNotFound');
            }
            return jsonResponse(200, body: personalAgentJson());
          }
          if (request.uri.path.endsWith('/account/personal-agent') &&
              request.method == CoreHttpMethod.post) {
            postAgentCalls++;
            return coreError(500);
          }
          return coreError(404);
        };
        await _pumpScreen(tester, harness, onNavigate: navigated.add);
        await fillValidSignUpForm(tester);
        await _tapCreateAccount(tester);
        await tester.pumpAndSettle();
        harness.auth.markEmailVerified();
        await tester.pumpAndSettle();
        await _tapCreateAccount(tester);
        await tester.pumpAndSettle();

        expect(find.text('Personal agent setup'), findsOneWidget);
        expect(find.text('In progress'), findsOneWidget);
        expect(
          find.text(
            'Your account is ready. Your personal agent is still being '
            'set up.',
          ),
          findsOneWidget,
        );
        expect(find.text('Personal agent setup needs a retry'), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);
        expect(navigated, isEmpty);
        expect(signUpCalls, 1);
        expect(getAgentCalls, 1);
        expect(postAgentCalls, 1);
        expect(harness.controller.accountCreated, isTrue);

        retried = true;
        await tester.ensureVisible(find.text('Retry'));
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(navigated, <String>[AppRoutes.onboarding]);
        expect(harness.controller.outcome?.personalAgent.id, 'pa_1');
        expect(signUpCalls, 1);
        expect(getAgentCalls, 2);
        expect(postAgentCalls, 1);
        expect(
          harness.transport.requests.where(
            (CoreHttpRequest request) =>
                request.uri.path.endsWith('/auth/sign-up'),
          ),
          hasLength(1),
        );
      },
    );

    testWidgets(
      'credential error stays editable with retry and duplicate account '
      'directs the visitor to Sign In',
      (WidgetTester tester) async {
        final SignUpTestHarness harness = SignUpTestHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueueJson(200, body: signUpLegalDocumentsBody());
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);
        await fillValidSignUpForm(tester);

        harness.auth.signUpError = AuthGatewayException(
          AuthGatewayErrorCode.weakPassword,
        );
        await _tapCreateAccount(tester);
        await tester.pumpAndSettle();
        expect(find.text("We couldn't continue your sign-up"), findsOneWidget);
        expect(
          find.text('Choose a stronger password and try again.'),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);
        expect(
          tester.widget<TextField>(find.byType(TextField).at(0)).enabled,
          isTrue,
        );
        expect(harness.controller.accountCreated, isFalse);

        harness.auth.signUpError = AuthGatewayException(
          AuthGatewayErrorCode.emailAlreadyInUse,
        );
        await tester.ensureVisible(find.text('Retry'));
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.text('That email already has an account'), findsOneWidget);
        expect(
          find.text(
            'Sign in to use your existing account. No new account or personal '
            'agent was created.',
          ),
          findsOneWidget,
        );
        expect(find.text('Sign in instead'), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Create account'),
              )
              .onPressed,
          isNotNull,
        );

        await tester.ensureVisible(find.text('Sign in instead'));
        await tester.tap(find.text('Sign in instead'));
        await tester.pump();
        expect(navigated, <String>[AppRoutes.signIn]);
        expect(
          harness.transport.requests.where(
            (CoreHttpRequest request) => request.uri.path.contains('sign-up'),
          ),
          isEmpty,
        );
      },
    );

    testWidgets(
      'legal document overlay opens from a legal row with loading, error with '
      'retry, loaded text, and offline cached-title states while acceptance '
      'stays unchecked',
      (WidgetTester tester) async {
        final SignUpTestHarness harness = SignUpTestHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueueJson(200, body: signUpLegalDocumentsBody());
        Completer<List<LegalDocument>>? gate;
        int calls = 0;
        await _pumpScreen(
          tester,
          harness,
          onNavigate: (_) {},
          legalDocumentLoader: ({LegalDocumentType? documentType}) {
            calls++;
            if (calls == 1) {
              gate = Completer<List<LegalDocument>>();
              return gate!.future;
            }
            if (calls == 2) {
              throw const CoreApiException(
                statusCode: 500,
                error: CoreApiError(code: 'serverError', message: 'failure'),
                correlationId: 'corr-legal-overlay',
              );
            }
            return Future<List<LegalDocument>>.value(<LegalDocument>[
              LegalDocument.fromJson(
                signUpLegalDocumentJson(documentType!.wire, version: '1.0'),
              ),
            ]);
          },
        );

        await tester.ensureVisible(find.text('View Terms of Service'));
        await tester.tap(find.text('View Terms of Service'));
        await tester.pump();
        expect(find.text('Loading legal document…'), findsOneWidget);
        expect(
          find.text('Acceptance waits until the document loads.'),
          findsOneWidget,
        );

        gate!.completeError(
          const CoreApiException(
            statusCode: 500,
            error: CoreApiError(code: 'serverError', message: 'failure'),
            correlationId: 'corr-legal-overlay',
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text("Couldn't load this legal document"), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);

        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(calls, 2);
        expect(find.text("Couldn't load this legal document"), findsOneWidget);
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(calls, 3);
        expect(
          find.text('Terms of Service full text for version 1.0.'),
          findsOneWidget,
        );

        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(find.text('Terms and disclosures'), findsOneWidget);
        expect(harness.controller.acceptedLegal, isEmpty);
        final Checkbox termsCheckbox = tester
            .widgetList<Checkbox>(find.byType(Checkbox))
            .first;
        expect(termsCheckbox.value, isFalse);

        harness.connectivity.setStatus(ConnectionStatus.offline);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('View Privacy Policy'));
        await tester.tap(find.text('View Privacy Policy'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Showing the saved title. The full text needs a connection.',
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            'The full document needs a connection to load. Retry once you are '
            'back online.',
          ),
          findsOneWidget,
        );
        expect(
          tester
              .widget<TextButton>(find.widgetWithText(TextButton, 'Retry'))
              .onPressed,
          isNull,
        );
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(harness.controller.acceptedLegal, isEmpty);
      },
    );

    testWidgets(
      'legal document load failure shows inline retry and retry enables the '
      'acceptance rows',
      (WidgetTester tester) async {
        final SignUpTestHarness harness = SignUpTestHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueueJson(500, body: coreErrorBody(500));
        await _pumpScreen(tester, harness, onNavigate: (_) {});

        expect(find.text("Couldn't load the legal documents"), findsOneWidget);
        expect(
          find.text(
            'The required documents need to load before you can accept them.',
          ),
          findsOneWidget,
        );
        await tester.ensureVisible(find.text('Retry'));
        expect(
          tester.widget<Checkbox>(find.byType(Checkbox).first).onChanged,
          isNull,
        );

        harness.transport.enqueueJson(200, body: signUpLegalDocumentsBody());
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.text("Couldn't load the legal documents"), findsNothing);
        expect(find.text('Version 1.0'), findsNWidgets(3));
        expect(
          tester.widget<Checkbox>(find.byType(Checkbox).first).onChanged,
          isNotNull,
        );
        await tester.ensureVisible(find.text('Terms of Service'));
        await tester.tap(find.text('Terms of Service'));
        await tester.pump();
        expect(
          harness.controller.acceptedLegal,
          contains(LegalDocumentType.terms),
        );
      },
    );

    testWidgets('offline keeps the form readable and editable while disabling '
        'verification, legal acceptance, and Create account, then reconnects', (
      WidgetTester tester,
    ) async {
      final SignUpTestHarness harness = SignUpTestHarness(
        connection: ConnectionStatus.offline,
      );
      addTearDown(harness.dispose);
      await _pumpScreen(tester, harness, onNavigate: (_) {});

      expect(find.text("You're offline"), findsWidgets);
      expect(
        find.text(
          'Signing up needs a connection. Your entries stay on this screen.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'Verification, legal acceptance, and account creation are '
          'unavailable until you reconnect.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Legal documents need a connection to load.'),
        findsOneWidget,
      );
      expect(
        tester.widget<TextField>(find.byType(TextField).at(0)).enabled,
        isTrue,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Create account'),
            )
            .onPressed,
        isNull,
      );
      final List<Checkbox> checkboxes = tester
          .widgetList<Checkbox>(find.byType(Checkbox))
          .toList();
      expect(checkboxes, hasLength(3));
      expect(checkboxes.every((Checkbox box) => box.onChanged == null), isTrue);
      expect(harness.transport.requests, isEmpty);

      harness.transport.enqueueJson(200, body: signUpLegalDocumentsBody());
      harness.connectivity.setStatus(ConnectionStatus.online);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Signing up needs a connection. Your entries stay on this screen.',
        ),
        findsNothing,
      );
      expect(find.text('Version 1.0'), findsNWidgets(3));
      expect(
        tester.widget<Checkbox>(find.byType(Checkbox).first).onChanged,
        isNotNull,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Create account'),
            )
            .onPressed,
        isNotNull,
      );
      expect(
        tester.widget<TextField>(find.byType(TextField).at(0)).enabled,
        isTrue,
      );
    });

    testWidgets(
      'feature localization delegate falls back to English copy for an '
      'unsupported locale',
      (WidgetTester tester) async {
        final SignUpTestHarness harness = SignUpTestHarness();
        addTearDown(harness.dispose);
        expect(
          signUpLocalizationsDelegates,
          contains(SignUpLocalizations.delegate),
        );
        expect(
          SignUpLocalizations.supportedLocales,
          contains(const Locale('en')),
        );
        harness.transport.enqueueJson(200, body: signUpLegalDocumentsBody());
        await pumpSignUpSurface(
          tester,
          wrapSignUpWidget(
            harness,
            SignUpScreen(
              controller: harness.controller,
              onNavigate: (_) {},
              initialLocale: 'en-US',
            ),
            locale: const Locale('fr'),
          ),
          size: _defaultSurface,
        );
        await tester.pumpAndSettle();
        expect(find.text('Create your account'), findsOneWidget);
        expect(find.text('Create account'), findsOneWidget);
        expect(find.text('Terms of Service'), findsOneWidget);
      },
    );
  });
}
