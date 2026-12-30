import 'dart:async';

import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/providers.dart';
import 'package:envoy/features/auth/sign_in/sign_in.dart';
import 'package:envoy/l10n/l10n.dart';
import 'package:envoy/theme/theme.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/fake_core_transport.dart';
import 'sign_in_test_harness.dart';

const Size _defaultSurface = Size(430, 932);

Future<void> _pumpScreen(
  WidgetTester tester,
  SignInTestHarness harness, {
  ValueChanged<String>? onNavigate,
  String? destinationRoute,
  LegalDocumentLoader? legalDocumentLoader,
  Size size = _defaultSurface,
}) async {
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await pumpSignInSurface(
    tester,
    wrapSignInWidget(
      harness,
      SignInScreen(
        controller: harness.controller,
        onNavigate: onNavigate,
        destinationRoute: destinationRoute,
        legalDocumentLoader: legalDocumentLoader,
      ),
    ),
    size: size,
  );
  await tester.pumpAndSettle();
}

void main() {
  group('Screen 1 Sign In /sign-in (FEAT-012, FEAT-014, FEAT-001)', () {
    testWidgets(
      'renders Screen 1 components and account access navigation targets the '
      'declared Sign Up and Recover Access routes',
      (WidgetTester tester) async {
        final SignInTestHarness harness = SignInTestHarness();
        addTearDown(harness.dispose);
        final List<String> navigated = <String>[];
        final SemanticsHandle semantics = tester.ensureSemantics();
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        expect(find.text('Sign in'), findsOneWidget);
        expect(find.text('Welcome back'), findsOneWidget);
        expect(find.text('Continue'), findsOneWidget);
        expect(find.text('Create account'), findsOneWidget);
        expect(find.text('Recover Access'), findsOneWidget);
        expect(
          find.bySemanticsLabel(
            'A personal agent acting only inside owner-set rules, pointing '
            'toward the continue action.',
          ),
          findsOneWidget,
        );

        await tester.ensureVisible(find.text('Create account'));
        await tester.tap(find.text('Create account'));
        await tester.pump();
        expect(navigated, <String>[AppRoutes.signUp]);

        await tester.ensureVisible(find.text('Recover Access'));
        await tester.tap(find.text('Recover Access'));
        await tester.pump();
        expect(navigated, <String>[AppRoutes.signUp, AppRoutes.recoverAccess]);
        expect(harness.auth.signInCount, 0);
        semantics.dispose();
      },
    );

    testWidgets(
      'validates empty and malformed email fields before calling the '
      'Authentication Service',
      (WidgetTester tester) async {
        final SignInTestHarness harness = SignInTestHarness();
        addTearDown(harness.dispose);
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
        expect(find.text('Enter your email address.'), findsOneWidget);
        expect(find.text('Enter your sign-in credential.'), findsOneWidget);
        expect(harness.auth.signInCount, 0);

        await tester.enterText(
          find.byType(TextField).at(0),
          'not-an-email',
        );
        await tester.enterText(
          find.byType(TextField).at(1),
          'correct horse battery staple',
        );
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
        expect(find.text('Enter a valid email address.'), findsOneWidget);
        expect(harness.auth.signInCount, 0);

        await tester.enterText(
          find.byType(TextField).at(0),
          'maya@example.com',
        );
        harness.transport.enqueueJson(200, body: signedInBody());
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
        expect(harness.auth.signInCount, 1);
        expect(navigated, <String>[AppRoutes.ownerSessions]);
      },
    );

    testWidgets(
      'submitting disables the form with a progress indicator and prevents a '
      'duplicate sign-in request',
      (WidgetTester tester) async {
        final SignInTestHarness harness = SignInTestHarness();
        addTearDown(harness.dispose);
        final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
        harness.transport.handler = (CoreHttpRequest request, int index) =>
            gate.future;
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        await enterCredentialsAndContinue(tester);
        expect(find.text('Signing you in…'), findsOneWidget);
        final List<TextField> fields = tester
            .widgetList<TextField>(find.byType(TextField))
            .toList();
        expect(fields, hasLength(2));
        expect(fields.every((TextField field) => field.enabled == false), isTrue);
        final FilledButton continueButton = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Continue'),
        );
        expect(continueButton.onPressed, isNull);
        final OutlinedButton createAccount = tester.widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, 'Create account'),
        );
        expect(createAccount.onPressed, isNull);
        expect(harness.auth.signInCount, 1);

        await tester.tap(find.text('Continue'), warnIfMissed: false);
        await tester.pump();
        expect(harness.auth.signInCount, 1);
        expect(harness.transport.requests, hasLength(1));

        gate.complete(jsonResponse(200, signedInBody()));
        await tester.pumpAndSettle();
        expect(navigated, <String>[AppRoutes.ownerSessions]);
        expect(find.text('Signing you in…'), findsNothing);
      },
    );

    testWidgets(
      'inline screen error offers retry and completes sign-in without '
      'creating a duplicate personal agent',
      (WidgetTester tester) async {
        final SignInTestHarness harness = SignInTestHarness();
        addTearDown(harness.dispose);
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);
        harness.transport.enqueueJson(500, body: coreErrorBody(500));

        await enterCredentialsAndContinue(tester);
        await tester.pumpAndSettle();

        expect(find.text("Sign-in couldn't finish"), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);
        expect(navigated, isEmpty);
        expect(harness.sessionManager.isAuthenticated, isFalse);

        harness.transport.enqueueJson(200, body: signedInBody());
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();

        expect(navigated, <String>[AppRoutes.ownerSessions]);
        expect(harness.sessionManager.isAuthenticated, isTrue);
        expect(
          harness.transport.requests
              .where(
                (CoreHttpRequest request) =>
                    request.uri.path.contains('personal-agent'),
              ),
          isEmpty,
        );
      },
    );

    testWidgets(
      'MFA email-code challenge shows inline mfaError with retry and verifies '
      'through C-004',
      (WidgetTester tester) async {
        final SignInTestHarness harness = SignInTestHarness();
        addTearDown(harness.dispose);
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);
        harness.transport.enqueueJson(200, body: mfaRequiredBody());

        await enterCredentialsAndContinue(tester);
        await tester.pumpAndSettle();

        expect(find.text('Check your email'), findsOneWidget);
        expect(
          find.text(
            'We sent a 6-digit code to maya@example.com. Enter it to finish '
            'signing in.',
          ),
          findsOneWidget,
        );
        expect(find.text('Verify code'), findsOneWidget);
        expect(harness.sessionManager.isAuthenticated, isFalse);

        await tester.enterText(find.byType(TextField), '123');
        await tester.tap(find.text('Verify code'));
        await tester.pumpAndSettle();
        expect(find.text('Enter all 6 digits.'), findsOneWidget);
        expect(harness.transport.requests, hasLength(1));

        await tester.enterText(find.byType(TextField), '000000');
        harness.transport.enqueueJson(401, body: coreErrorBody(401));
        await tester.tap(find.text('Verify code'));
        await tester.pumpAndSettle();

        expect(find.text("That code didn't work"), findsOneWidget);
        expect(
          find.text("That code didn't work. Check it and try again."),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);
        expect(harness.sessionManager.isAuthenticated, isFalse);

        await tester.enterText(find.byType(TextField), '123456');
        harness.transport.enqueueJson(200, body: signedInBody());
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();

        expect(navigated, <String>[AppRoutes.ownerSessions]);
        expect(harness.sessionManager.isAuthenticated, isTrue);
        expect(jsonBodyOf(harness.transport.requests.last), <String, Object?>{
          'step': 'mfa',
          'mfaChallengeId': 'mfa_1',
          'code': '123456',
        });
      },
    );

    testWidgets(
      'legal re-acceptance notice names pending documents, opens the C-007 '
      'legal overlay, saves acceptance, and keeps retry inline',
      (WidgetTester tester) async {
        final SignInTestHarness harness = SignInTestHarness();
        addTearDown(harness.dispose);
        final List<String> navigated = <String>[];
        LegalDocumentType? requestedType;
        await _pumpScreen(
          tester,
          harness,
          onNavigate: navigated.add,
          legalDocumentLoader: ({LegalDocumentType? documentType}) async {
            requestedType = documentType;
            return <LegalDocument>[
              LegalDocument.fromJson(
                legalDocumentBody(
                  documentType: documentType!.wire,
                  version: '2.0',
                ),
              ),
            ];
          },
        );
        harness.transport.enqueueJson(
          200,
          body: legalReacceptanceBody(
            token: 're_1',
            documents: <Map<String, Object?>>[
              legalDocumentBody(documentType: 'terms', version: '2.0'),
              legalDocumentBody(documentType: 'privacy', version: '2.0'),
            ],
          ),
        );

        await enterCredentialsAndContinue(tester);
        await tester.pumpAndSettle();

        expect(find.text('Updated legal documents'), findsOneWidget);
        expect(
          find.text(
            '2 updated documents need your acceptance before you can finish '
            'signing in.',
          ),
          findsOneWidget,
        );
        expect(find.text('Terms of Service'), findsOneWidget);
        expect(find.text('Privacy Policy'), findsOneWidget);
        expect(find.text('Version 2.0'), findsNWidgets(2));
        expect(find.text('View document'), findsNWidgets(2));
        expect(find.text('Accept'), findsNWidgets(2));
        expect(navigated, isEmpty);
        expect(harness.sessionManager.isAuthenticated, isFalse);

        await tester.tap(find.text('View document').first);
        await tester.pumpAndSettle();
        expect(requestedType, LegalDocumentType.terms);
        expect(find.text('Updated terms body for version 2.0.'), findsOneWidget);
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(find.text('Updated legal documents'), findsOneWidget);
        expect(navigated, isEmpty);

        harness.transport.enqueueJson(500, body: coreErrorBody(500));
        await tester.tap(find.text('Accept').first);
        await tester.pumpAndSettle();

        expect(find.text("Your acceptance wasn't saved"), findsOneWidget);
        expect(
          find.text("The service couldn't finish signing you in. Try again."),
          findsOneWidget,
        );
        expect(
          find.text(
            '2 updated documents need your acceptance before you can finish '
            'signing in.',
          ),
          findsOneWidget,
        );
        expect(harness.sessionManager.isAuthenticated, isFalse);

        harness.transport.enqueueJson(
          200,
          body: legalReacceptanceBody(
            token: 're_2',
            documents: <Map<String, Object?>>[
              legalDocumentBody(documentType: 'privacy', version: '2.0'),
            ],
          ),
        );
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.text('Updated legal document'), findsOneWidget);
        expect(find.text('Privacy Policy'), findsOneWidget);
        expect(find.text('Terms of Service'), findsNothing);
        expect(harness.sessionManager.isAuthenticated, isFalse);

        harness.transport.enqueueJson(200, body: signedInBody());
        await tester.tap(find.text('Accept'));
        await tester.pumpAndSettle();
        expect(navigated, <String>[AppRoutes.ownerSessions]);
        expect(harness.sessionManager.isAuthenticated, isTrue);
      },
    );

    testWidgets(
      'legal re-acceptance empty state shows no notice and sign-in continues '
      'normally',
      (WidgetTester tester) async {
        final SignInTestHarness harness = SignInTestHarness();
        addTearDown(harness.dispose);
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);
        harness.transport.enqueueJson(200, body: signedInBody());

        await enterCredentialsAndContinue(tester);
        await tester.pumpAndSettle();

        expect(find.textContaining('Updated legal document'), findsNothing);
        expect(navigated, <String>[AppRoutes.ownerSessions]);
        expect(harness.sessionManager.isAuthenticated, isTrue);
      },
    );

    testWidgets(
      'legal document overlay shows loading, error with retry, and offline '
      'cached title states while acceptance stays paused',
      (WidgetTester tester) async {
        final SignInTestHarness harness = SignInTestHarness();
        addTearDown(harness.dispose);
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
                legalDocumentBody(
                  documentType: documentType!.wire,
                  version: '2.0',
                ),
              ),
            ]);
          },
        );
        harness.transport.enqueueJson(
          200,
          body: legalReacceptanceBody(
            token: 're_overlay',
            documents: <Map<String, Object?>>[
              legalDocumentBody(documentType: 'terms', version: '2.0'),
            ],
          ),
        );
        await enterCredentialsAndContinue(tester);
        await tester.pumpAndSettle();

        await tester.tap(find.text('View document'));
        await tester.pump();
        expect(find.text('Loading legal document…'), findsOneWidget);
        expect(find.text('Acceptance waits until the document loads.'), findsOneWidget);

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
        expect(find.text("Couldn't load this legal document"), findsOneWidget);
        expect(calls, 2);

        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(calls, 3);
        expect(find.text('Updated terms body for version 2.0.'), findsOneWidget);

        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        harness.connectivity.setStatus(ConnectionStatus.offline);
        await tester.pumpAndSettle();

        await tester.tap(find.text('View document'));
        await tester.pumpAndSettle();
        expect(
          find.text('Showing the saved title. The full text needs a connection.'),
          findsOneWidget,
        );
        expect(
          find.text('The full document needs a connection to load. Retry once '
              'you are back online.'),
          findsOneWidget,
        );
        final TextButton disabledRetry = tester.widget<TextButton>(
          find.widgetWithText(TextButton, 'Retry'),
        );
        expect(disabledRetry.onPressed, isNull);
        expect(harness.sessionManager.isAuthenticated, isFalse);

        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(find.text('Updated legal document'), findsOneWidget);
        expect(harness.sessionManager.isAuthenticated, isFalse);
      },
    );

    testWidgets(
      'reactivation notice shows deactivated copy, retries inline error, and '
      'opens Owner Sessions when reactivation succeeds (FEAT-014)',
      (WidgetTester tester) async {
        final SignInTestHarness harness = SignInTestHarness();
        addTearDown(harness.dispose);
        final List<String> navigated = <String>[];
        await _pumpScreen(
          tester,
          harness,
          onNavigate: navigated.add,
          destinationRoute: AppRoutes.settings,
        );
        harness.transport.enqueueJson(
          200,
          body: reactivationRequiredBody(token: 'reactivate_1'),
        );

        await enterCredentialsAndContinue(tester);
        await tester.pumpAndSettle();

        expect(find.text('Your account is deactivated'), findsOneWidget);
        expect(
          find.text(
            'Reactivate your account to restore your personal agent and open '
            'Owner Sessions.',
          ),
          findsOneWidget,
        );
        expect(find.text('Reactivate account'), findsOneWidget);
        expect(harness.sessionManager.isAuthenticated, isFalse);

        harness.transport.enqueueJson(500, body: coreErrorBody(500));
        await tester.tap(find.text('Reactivate account'));
        await tester.pumpAndSettle();
        expect(find.text("Your account couldn't be reactivated"), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);
        expect(harness.sessionManager.isAuthenticated, isFalse);

        harness.transport.enqueueJson(200, body: signedInBody());
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();

        expect(harness.controller.outcome?.reactivated, isTrue);
        expect(navigated, <String>[AppRoutes.ownerSessions]);
        expect(harness.sessionManager.isAuthenticated, isTrue);
      },
    );

    testWidgets(
      'provisioning status shows pending, error with retry, and completes '
      'without creating a duplicate personal agent (C-010, FEAT-001)',
      (WidgetTester tester) async {
        final SignInTestHarness harness = SignInTestHarness();
        addTearDown(harness.dispose);
        final List<String> navigated = <String>[];
        int getCalls = 0;
        int postCalls = 0;
        harness.transport.handler = (CoreHttpRequest request, int index) async {
          if (request.uri.path.endsWith('/auth/sign-in')) {
            return jsonResponse(200, signedInBody(includeAgent: false));
          }
          if (request.uri.path.endsWith('/account/personal-agent') &&
              request.method == CoreHttpMethod.get) {
            getCalls++;
            if (getCalls == 1) {
              return coreError(404, code: 'personalAgentNotFound');
            }
            return jsonResponse(200, personalAgentJson());
          }
          if (request.uri.path.endsWith('/account/personal-agent') &&
              request.method == CoreHttpMethod.post) {
            postCalls++;
            return coreError(500);
          }
          return coreError(404);
        };
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        await enterCredentialsAndContinue(tester);
        await tester.pumpAndSettle();

        expect(find.text('Personal agent setup'), findsOneWidget);
        expect(find.text('In progress'), findsOneWidget);
        expect(
          find.text('Personal agent setup needs a retry'),
          findsOneWidget,
        );
        expect(
          find.text(
            'Your account is signed in, but your personal agent could not be '
            'set up yet.',
          ),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);
        expect(navigated, isEmpty);
        expect(postCalls, 1);

        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();

        expect(getCalls, 2);
        expect(postCalls, 1);
        expect(navigated, <String>[AppRoutes.ownerSessions]);
        expect(harness.controller.outcome?.personalAgent.id, 'pa_1');
      },
    );

    testWidgets(
      'offline state disables sign-in and Recover Access, states why, and '
      'recovers on reconnection',
      (WidgetTester tester) async {
        final SignInTestHarness harness = SignInTestHarness(
          connection: ConnectionStatus.offline,
        );
        addTearDown(harness.dispose);
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        expect(find.text("You're offline"), findsOneWidget);
        expect(
          find.text('Signing in needs a connection. Reconnect to continue.'),
          findsOneWidget,
        );
        expect(
          find.text(
            'Signing in and recovery actions are unavailable until you '
            'reconnect.',
          ),
          findsOneWidget,
        );
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Continue'),
              )
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widget<TextButton>(
                find.widgetWithText(TextButton, 'Recover Access'),
              )
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widget<OutlinedButton>(
                find.widgetWithText(OutlinedButton, 'Create account'),
              )
              .onPressed,
          isNotNull,
        );

        harness.connectivity.setStatus(ConnectionStatus.online);
        await tester.pumpAndSettle();
        expect(find.text("You're offline"), findsNothing);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Continue'),
              )
              .onPressed,
          isNotNull,
        );

        harness.transport.enqueueJson(200, body: signedInBody());
        await enterCredentialsAndContinue(tester);
        await tester.pumpAndSettle();
        expect(navigated, <String>[AppRoutes.ownerSessions]);
      },
    );

    testWidgets(
      'reauth notice names the declared destination and unknown destinations '
      'show no notice',
      (WidgetTester tester) async {
        final SignInTestHarness harness = SignInTestHarness();
        addTearDown(harness.dispose);
        final List<String> navigated = <String>[];
        await _pumpScreen(
          tester,
          harness,
          onNavigate: navigated.add,
          destinationRoute: AppRoutes.settings,
        );

        expect(find.text('Sign in to continue'), findsOneWidget);
        expect(find.text('Sign in to open Settings.'), findsOneWidget);

        await tester.pumpWidget(
          wrapSignInWidget(
            harness,
            SignInScreen(
              controller: harness.controller,
              onNavigate: navigated.add,
              destinationRoute: '/sessions/ses_42',
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Sign in to open Owner Session.'), findsOneWidget);

        await tester.pumpWidget(
          wrapSignInWidget(
            harness,
            SignInScreen(
              controller: harness.controller,
              onNavigate: navigated.add,
              destinationRoute: '/not-a-declared-route',
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Sign in to continue'), findsNothing);
      },
    );

    testWidgets(
      'sign-in with a from query parameter returns to the requested route '
      'after authentication',
      (WidgetTester tester) async {
        final SignInTestHarness harness = SignInTestHarness();
        addTearDown(harness.dispose);
        final List<String> navigated = <String>[];
        final GoRouter router = GoRouter(
          initialLocation:
              '${AppRoutes.signIn}?from=%2Fnotifications%3FnotificationId%3Dn_1',
          routes: <RouteBase>[
            GoRoute(
              path: AppRoutes.signIn,
              builder: (BuildContext context, GoRouterState state) =>
                  SignInScreen(
                    controller: harness.controller,
                    onNavigate: navigated.add,
                  ),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authGatewayProvider.overrideWithValue(harness.auth),
              coreServiceClientProvider.overrideWithValue(harness.client),
              connectivityMonitorProvider.overrideWithValue(harness.connectivity),
              offlineCacheProvider.overrideWithValue(null),
            ],
            child: MaterialApp.router(
              theme: EnvoyTheme.light(),
              darkTheme: EnvoyTheme.dark(),
              themeMode: ThemeMode.light,
              supportedLocales: envoySupportedLocales,
              localizationsDelegates: <LocalizationsDelegate<dynamic>>[
                ...envoyLocalizationsDelegates,
                ...signInLocalizationsDelegates,
              ],
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Sign in to continue'), findsOneWidget);
        expect(find.text('Sign in to open Notifications.'), findsOneWidget);

        harness.transport.enqueueJson(200, body: signedInBody());
        await enterCredentialsAndContinue(tester);
        await tester.pumpAndSettle();
        expect(navigated, <String>['/notifications?notificationId=n_1']);
      },
    );

    testWidgets(
      'feature localization delegate falls back to English copy for an '
      'unsupported locale',
      (WidgetTester tester) async {
        final SignInTestHarness harness = SignInTestHarness();
        addTearDown(harness.dispose);
        expect(
          signInLocalizationsDelegates,
          contains(SignInLocalizations.delegate),
        );
        expect(SignInLocalizations.supportedLocales, contains(const Locale('en')));
        await tester.pumpWidget(
          wrapSignInWidget(
            harness,
            SignInScreen(controller: harness.controller, onNavigate: (_) {}),
            locale: const Locale('fr'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Welcome back'), findsOneWidget);
        expect(find.text('Continue'), findsOneWidget);
        expect(find.text('Create account'), findsOneWidget);
      },
    );
  });
}
