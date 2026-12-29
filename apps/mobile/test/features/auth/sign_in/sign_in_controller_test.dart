import 'package:envoy/core/auth/auth.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/auth/sign_in/sign_in.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../core/network/fake_core_transport.dart';
import 'sign_in_test_harness.dart';

void main() {
  group('SignInController credentials (C-003, FEAT-014)', () {
    test(
      'validates the email and password before calling AuthGateway',
      () async {
        final SignInHarness harness = SignInHarness();
        addTearDown(harness.dispose);

        await harness.controller.continueWithCredentials();
        expect(harness.auth.signInCount, 0);
        expect(harness.controller.emailError, 'Enter your email address.');
        expect(harness.controller.passwordError, 'Enter your password.');

        harness.controller.updateEmail('not-an-email');
        harness.controller.updatePassword('secret');
        await harness.controller.continueWithCredentials();
        expect(harness.auth.signInCount, 0);
        expect(harness.controller.emailError, 'Enter a valid email address.');

        harness.auth.signInError = AuthGatewayException(
          AuthGatewayErrorCode.invalidEmail,
        );
        harness.controller.updateEmail('maya@example.com');
        await harness.controller.continueWithCredentials();
        expect(harness.controller.emailError, isNotNull);
        expect(harness.controller.authError, isNull);
      },
    );

    test(
      'signs in through AuthGateway and C-003, then opens Owner Sessions',
      () async {
        final SignInHarness harness = SignInHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueueJson(200, body: signedInResultJson());

        harness.enterCredentials();
        await harness.controller.continueWithCredentials();

        expect(harness.controller.stage, SignInStage.completed);
        expect(harness.controller.completion, isNotNull);
        expect(
          harness.controller.completion!.account.email,
          'maya@example.com',
        );
        expect(harness.controller.completion!.personalAgent.id, 'pa_1');
        expect(harness.controller.postSignInDestination, '/sessions');
        expect(harness.sessions.isAuthenticated, isTrue);
        expect(harness.auth.signInCount, 1);
        expect(harness.auth.assertionStages, <AuthContinuationStage>[
          AuthContinuationStage.signIn,
        ]);
        expect(harness.transport.requests, hasLength(1));
        final CoreHttpRequest request = harness.transport.requests.single;
        expect(request.method, CoreHttpMethod.post);
        expect(request.uri.path, '/v1/auth/sign-in');
        expect(request.headers['X-Correlation-Id'], 'corr-sign-in-test');
        expect(jsonBodyOf(request), <String, Object?>{
          'identityAssertion': 'assertion:signIn:1',
          'deviceLabel': 'Maya iPhone',
          'platform': 'ios',
        });
      },
    );

    test('keeps the unverified identity on Sign In without creating a Core session', () async {
      final SignInHarness harness = SignInHarness(
        identity: const AuthIdentity(
          email: 'maya@example.com',
          emailVerified: false,
        ),
      );
      addTearDown(harness.dispose);

      harness.enterCredentials();
      await harness.controller.continueWithCredentials();

      expect(harness.controller.authError, contains('Verify your email'));
      expect(harness.transport.requests, isEmpty);
      expect(harness.sessions.isAuthenticated, isFalse);
      expect(harness.controller.completion, isNull);
    });

    test(
      'shows AuthGateway errors inline and retries the same action',
      () async {
        final SignInHarness harness = SignInHarness();
        addTearDown(harness.dispose);
        harness.auth.signInError = AuthGatewayException(
          AuthGatewayErrorCode.invalidCredentials,
        );
        harness.enterCredentials();

        await harness.controller.continueWithCredentials();
        expect(
          harness.controller.authError,
          "That email and password don't match. Check them and try again.",
        );
        expect(harness.transport.requests, isEmpty);

        harness.auth.signInError = AuthGatewayException(
          AuthGatewayErrorCode.tooManyRequests,
          retryAfterSeconds: 30,
        );
        await harness.controller.continueWithCredentials();
        expect(
          harness.controller.authError,
          'Too many attempts. Try again in 30 seconds.',
        );

        harness.auth.signInError = null;
        harness.transport.enqueueJson(200, body: signedInResultJson());
        await harness.controller.continueWithCredentials();
        expect(harness.controller.stage, SignInStage.completed);
        expect(harness.auth.signInCount, 3);
      },
    );

    test('maps Core sign-in failures to inline retry, sign-up guidance, '
        'permission, throttling, and server errors', () async {
      final SignInHarness harness = SignInHarness();
      addTearDown(harness.dispose);
      harness.enterCredentials();

      harness.transport.enqueueJson(
        404,
        body: errorJson(code: 'notFound', message: 'No account.'),
      );
      await harness.controller.continueWithCredentials();
      expect(
        harness.controller.authError,
        contains('Create an account to get started'),
      );
      expect(harness.sessions.isAuthenticated, isFalse);

      harness.transport.enqueueJson(
        403,
        body: errorJson(code: 'forbidden', message: 'Denied.'),
      );
      await harness.controller.continueWithCredentials();
      expect(
        harness.controller.authError,
        "You don't have permission to sign in with this account.",
      );

      harness.transport.enqueueJson(
        429,
        body: errorJson(
          code: 'throttled',
          message: 'Slow down.',
          retryAfterSeconds: 12,
        ),
      );
      await harness.controller.continueWithCredentials();
      expect(
        harness.controller.authError,
        'Too many attempts. Try again in 12 seconds.',
      );

      harness.transport.enqueueJson(
        401,
        body: errorJson(code: 'unauthorized', message: 'Bad assertion.'),
      );
      await harness.controller.continueWithCredentials();
      expect(
        harness.controller.authError,
        "We couldn't verify that sign-in. Try again.",
      );

      harness.transport.enqueueJson(
        500,
        body: errorJson(code: 'server_error', message: 'Down.'),
      );
      await harness.controller.continueWithCredentials();
      expect(
        harness.controller.authError,
        'The service is having trouble right now. Try again in a moment.',
      );
      expect(harness.transport.requests, hasLength(5));
      expect(harness.sessions.isAuthenticated, isFalse);
    });

    test(
      'maps transport and unexpected contract failures to inline errors',
      () async {
        final SignInHarness harness = SignInHarness();
        addTearDown(harness.dispose);
        harness.enterCredentials();

        harness.transport.handler = (CoreHttpRequest request, int index) async {
          throw const CoreTransportException(message: 'offline');
        };
        await harness.controller.continueWithCredentials();
        expect(
          harness.controller.authError,
          "Couldn't connect to Envoy. Check your connection and try again.",
        );

        harness.transport.handler = (CoreHttpRequest request, int index) async {
          return signInJsonResponse(200, <String, Object?>{
            'status': 'signedIn',
          });
        };
        await harness.controller.continueWithCredentials();
        expect(harness.controller.authError, contains('unexpected response'));
        expect(harness.sessions.isAuthenticated, isFalse);
      },
    );

    test(
      'routes back to the destination remembered by the auth gate',
      () async {
        final SignInHarness harness = SignInHarness(
          returnToRoute: '/notifications',
        );
        addTearDown(harness.dispose);
        expect(harness.controller.reauthDestinationLabel, 'Notifications');
        expect(harness.controller.postSignInDestination, '/notifications');
        expect(
          SignInController.destinationLabelFor('/sessions/ses_1'),
          'Owner Session',
        );
        expect(
          SignInController.destinationLabelFor('/threads/th_1'),
          'Friend Thread',
        );
        expect(SignInController.destinationLabelFor('/sign-in'), isNull);

        harness.transport.enqueueJson(200, body: signedInResultJson());
        harness.enterCredentials();
        await harness.controller.continueWithCredentials();
        expect(harness.controller.completion!.returnToRoute, '/notifications');
      },
    );
  });

  group('SignInController MFA gate (C-003, C-004)', () {
    test('moves to the MFA challenge, rejects an empty or bad code inline, and '
        'resumes sign-in', () async {
      final SignInHarness harness = SignInHarness();
      addTearDown(harness.dispose);
      harness.transport.enqueueJson(200, body: mfaRequiredResultJson());
      harness.enterCredentials();
      await harness.controller.continueWithCredentials();

      expect(harness.controller.stage, SignInStage.mfa);
      expect(harness.controller.mfaChallengeId, 'mfa_1');
      expect(harness.sessions.isAuthenticated, isFalse);
      expect(harness.controller.completion, isNull);

      await harness.controller.submitMfaCode();
      expect(
        harness.controller.mfaError,
        'Enter the verification code from your email.',
      );
      expect(harness.transport.requests, hasLength(1));

      harness.controller.updateMfaCode('000000');
      harness.transport.enqueueJson(
        401,
        body: errorJson(code: 'invalidCode', message: 'Invalid code.'),
      );
      await harness.controller.submitMfaCode();
      expect(
        harness.controller.mfaError,
        contains("didn't match or has expired"),
      );
      expect(harness.controller.stage, SignInStage.mfa);
      expect(harness.transport.requests, hasLength(2));
      expect(jsonBodyOf(harness.transport.requests.last), <String, Object?>{
        'step': 'mfa',
        'mfaChallengeId': 'mfa_1',
        'code': '000000',
      });

      harness.controller.updateMfaCode('123456');
      harness.transport.enqueueJson(200, body: signedInResultJson());
      await harness.controller.submitMfaCode();

      expect(harness.controller.stage, SignInStage.completed);
      expect(harness.controller.completion, isNotNull);
      expect(harness.sessions.isAuthenticated, isTrue);
      expect(harness.auth.assertionStages, <AuthContinuationStage>[
        AuthContinuationStage.signIn,
        AuthContinuationStage.mfa,
        AuthContinuationStage.mfa,
      ]);
      expect(jsonBodyOf(harness.transport.requests.last), <String, Object?>{
        'step': 'mfa',
        'mfaChallengeId': 'mfa_1',
        'code': '123456',
      });
    });
  });

  group('SignInController legal re-acceptance gate (C-004, C-007, C-008)', () {
    test(
      'requires viewing the updated document before acceptance, retries modal '
      'and acceptance failures, and completes pending documents',
      () async {
        final SignInHarness harness = SignInHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueueJson(
          200,
          body: legalRequiredResultJson(
            documents: <Map<String, Object?>>[
              legalDocumentJson(
                id: 'doc_terms_2',
                documentType: 'terms',
                version: '2.0',
              ),
              legalDocumentJson(
                id: 'doc_privacy_2',
                documentType: 'privacy',
                version: '2.0',
              ),
            ],
          ),
        );
        harness.enterCredentials();
        await harness.controller.continueWithCredentials();

        expect(harness.controller.stage, SignInStage.legalReacceptance);
        expect(harness.controller.pendingLegalDocuments, hasLength(2));
        expect(
          harness.controller.currentLegalDocument!.documentType,
          LegalDocumentType.terms,
        );
        expect(harness.controller.hasMultiplePendingLegalDocuments, isTrue);
        expect(harness.controller.hasViewedCurrentLegalDocument, isFalse);
        expect(harness.controller.canAcceptCurrentLegalDocument, isFalse);
        expect(harness.sessions.isAuthenticated, isFalse);

        await harness.controller.acceptCurrentLegalDocument();
        expect(
          harness.controller.legalAcceptError,
          'Open the updated legal document before accepting it.',
        );
        expect(harness.transport.requests, hasLength(1));

        harness.transport.enqueueJson(
          500,
          body: errorJson(code: 'server_error', message: 'Down.'),
        );
        await harness.controller.loadCurrentLegalDocument();
        expect(harness.controller.legalDocumentError, isNotNull);
        expect(harness.controller.loadedLegalDocument, isNull);
        expect(harness.controller.hasViewedCurrentLegalDocument, isFalse);
        expect(harness.controller.canAcceptCurrentLegalDocument, isFalse);
        expect(harness.transport.requests.last.uri.path, '/v1/legal-documents');
        expect(
          harness.transport.requests.last.uri.queryParameters,
          <String, String>{'documentType': 'terms'},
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
        await harness.controller.loadCurrentLegalDocument();
        expect(harness.controller.legalDocumentError, isNull);
        expect(
          harness.controller.loadedLegalDocument!.title,
          'Terms of Service',
        );
        expect(harness.controller.hasViewedCurrentLegalDocument, isTrue);
        expect(harness.controller.canAcceptCurrentLegalDocument, isTrue);

        harness.transport.enqueueJson(
          500,
          body: errorJson(code: 'server_error', message: 'Down.'),
        );
        await harness.controller.acceptCurrentLegalDocument();
        expect(harness.controller.legalAcceptError, isNotNull);
        expect(harness.controller.stage, SignInStage.legalReacceptance);
        expect(jsonBodyOf(harness.transport.requests.last), <String, Object?>{
          'step': 'legalReacceptance',
          'reacceptanceToken': 're_1',
          'documentType': 'terms',
          'documentVersion': '2.0',
        });

        harness.transport.enqueueJson(
          200,
          body: legalRequiredResultJson(
            token: 're_2',
            documents: <Map<String, Object?>>[
              legalDocumentJson(
                id: 'doc_privacy_2',
                documentType: 'privacy',
                version: '2.0',
              ),
            ],
          ),
        );
        await harness.controller.acceptCurrentLegalDocument();
        expect(harness.controller.stage, SignInStage.legalReacceptance);
        expect(
          harness.controller.currentLegalDocument!.documentType,
          LegalDocumentType.privacy,
        );
        expect(harness.controller.hasViewedCurrentLegalDocument, isFalse);
        expect(harness.controller.canAcceptCurrentLegalDocument, isFalse);

        harness.transport.enqueueJson(
          200,
          body: legalItemsJson(<Map<String, Object?>>[
            legalDocumentJson(
              id: 'doc_privacy_2',
              documentType: 'privacy',
              version: '2.0',
            ),
          ]),
        );
        await harness.controller.loadCurrentLegalDocument();
        expect(harness.controller.hasViewedCurrentLegalDocument, isTrue);

        harness.transport.enqueueJson(200, body: signedInResultJson());
        await harness.controller.acceptCurrentLegalDocument();
        expect(harness.controller.stage, SignInStage.completed);
        expect(harness.controller.completion, isNotNull);
        expect(harness.sessions.isAuthenticated, isTrue);
        expect(harness.auth.assertionStages, <AuthContinuationStage>[
          AuthContinuationStage.signIn,
          AuthContinuationStage.legalReacceptance,
          AuthContinuationStage.legalReacceptance,
          AuthContinuationStage.legalReacceptance,
        ]);
      },
    );

    test(
      'pauses acceptance again when the server reports the document changed',
      () async {
        final SignInHarness harness = SignInHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueueJson(200, body: legalRequiredResultJson());
        harness.enterCredentials();
        await harness.controller.continueWithCredentials();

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
        await harness.controller.loadCurrentLegalDocument();

        harness.transport.enqueueJson(
          409,
          body: errorJson(code: 'conflict', message: 'Stale version.'),
        );
        await harness.controller.acceptCurrentLegalDocument();
        expect(harness.controller.legalAcceptError, contains('changed again'));
        expect(harness.controller.hasViewedCurrentLegalDocument, isFalse);
        expect(harness.controller.canAcceptCurrentLegalDocument, isFalse);
        expect(harness.controller.stage, SignInStage.legalReacceptance);
      },
    );
  });

  group('SignInController reactivation gate (C-003, C-004, FEAT-014)', () {
    test(
      'keeps the account deactivated on failure and retries successfully',
      () async {
        final SignInHarness harness = SignInHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueueJson(
          200,
          body: reactivationRequiredResultJson(),
        );
        harness.enterCredentials();
        await harness.controller.continueWithCredentials();

        expect(harness.controller.stage, SignInStage.reactivation);
        expect(harness.sessions.isAuthenticated, isFalse);

        harness.transport.enqueueJson(
          500,
          body: errorJson(code: 'server_error', message: 'Down.'),
        );
        await harness.controller.reactivateAccount();
        expect(harness.controller.reactivationError, isNotNull);
        expect(harness.controller.completion, isNull);
        expect(harness.controller.stage, SignInStage.reactivation);
        expect(jsonBodyOf(harness.transport.requests.last), <String, Object?>{
          'step': 'reactivation',
          'reactivationToken': 'react_1',
        });

        harness.transport.enqueueJson(200, body: signedInResultJson());
        await harness.controller.reactivateAccount();
        expect(harness.controller.stage, SignInStage.completed);
        expect(harness.controller.completion, isNotNull);
        expect(harness.sessions.isAuthenticated, isTrue);
        expect(harness.auth.assertionStages, <AuthContinuationStage>[
          AuthContinuationStage.signIn,
          AuthContinuationStage.reactivation,
          AuthContinuationStage.reactivation,
        ]);
      },
    );
  });

  group('SignInController provisioning (C-010, FEAT-001)', () {
    test('provisions the missing personal agent, retries after failure without '
        'creating a duplicate request, and completes once', () async {
      final SignInHarness harness = SignInHarness();
      addTearDown(harness.dispose);
      harness.transport.enqueueJson(
        200,
        body: signedInResultJson(includeAgent: false),
      );
      harness.transport.enqueueJson(
        500,
        body: errorJson(code: 'server_error', message: 'Down.'),
      );
      harness.enterCredentials();
      await harness.controller.continueWithCredentials();

      expect(harness.controller.stage, SignInStage.provisioning);
      expect(harness.controller.provisioningError, isNotNull);
      expect(harness.controller.completion, isNull);
      expect(harness.controller.personalAgent, isNull);
      expect(harness.sessions.isAuthenticated, isTrue);
      expect(harness.transport.requests, hasLength(2));
      expect(
        harness.transport.requests.last.uri.path,
        '/v1/account/personal-agent',
      );
      expect(harness.transport.requests.last.method, CoreHttpMethod.post);

      harness.transport.enqueueJson(
        201,
        body: personalAgentJson(id: 'pa_single'),
      );
      await harness.controller.provisionPersonalAgent();
      expect(harness.controller.stage, SignInStage.completed);
      expect(harness.controller.completion, isNotNull);
      expect(harness.controller.personalAgent!.id, 'pa_single');
      expect(harness.transport.requests, hasLength(3));

      await harness.controller.provisionPersonalAgent();
      expect(harness.transport.requests, hasLength(3));
    });
  });

  group('SignInController offline and recovery feedback', () {
    test(
      'disables server-owned actions offline and never retries automatically '
      'on reconnect',
      () async {
        final SignInHarness harness = SignInHarness(
          connection: ConnectionStatus.offline,
        );
        addTearDown(harness.dispose);
        harness.enterCredentials();

        expect(harness.controller.isOffline, isTrue);
        await harness.controller.continueWithCredentials();
        await harness.controller.reactivateAccount();
        await harness.controller.provisionPersonalAgent();
        await harness.controller.loadCurrentLegalDocument();
        await harness.controller.acceptCurrentLegalDocument();
        await harness.controller.submitMfaCode();
        expect(harness.auth.signInCount, 0);
        expect(harness.transport.requests, isEmpty);

        var notifications = 0;
        harness.container.listen(signInControllerProvider, (_, _) {
          notifications++;
        });
        harness.connectivity.setStatus(ConnectionStatus.online);
        expect(harness.controller.isOffline, isFalse);
        expect(notifications, greaterThan(0));
        expect(harness.transport.requests, isEmpty);

        harness.transport.enqueueJson(200, body: signedInResultJson());
        await harness.controller.continueWithCredentials();
        expect(harness.controller.stage, SignInStage.completed);
      },
    );

    test(
      'surfaces recovery feedback with a retry that recovers or fails again',
      () async {
        final SignInHarness harness = SignInHarness();
        addTearDown(harness.dispose);
        var attempts = 0;

        harness.controller.reportRecoveryFailure(
          message: "The recovery email couldn't be sent.",
          onRetry: () async {
            attempts++;
            if (attempts == 1) {
              throw AuthGatewayException(
                AuthGatewayErrorCode.tooManyRequests,
                retryAfterSeconds: 15,
              );
            }
          },
        );
        expect(harness.controller.recoveryFeedback, isNotNull);
        expect(
          harness.controller.recoveryFeedback!.title,
          "Recovery email couldn't be sent",
        );
        expect(harness.controller.canRetryRecovery, isTrue);

        await harness.controller.retryRecovery();
        expect(attempts, 1);
        expect(
          harness.controller.recoveryFeedback!.message,
          'Too many attempts. Try again in 15 seconds.',
        );
        expect(harness.controller.isRetryingRecovery, isFalse);

        await harness.controller.retryRecovery();
        expect(attempts, 2);
        expect(harness.controller.recoveryFeedback, isNull);
        expect(harness.controller.canRetryRecovery, isFalse);

        harness.controller.reportRecoveryFailure(
          message: 'Still failing.',
          title: 'Recovery email failed',
        );
        expect(
          harness.controller.recoveryFeedback!.title,
          'Recovery email failed',
        );
        expect(harness.controller.canRetryRecovery, isFalse);
        harness.controller.clearRecoveryFeedback();
        expect(harness.controller.recoveryFeedback, isNull);
      },
    );
  });
}
