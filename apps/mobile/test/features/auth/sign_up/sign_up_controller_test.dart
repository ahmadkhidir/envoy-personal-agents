import 'package:envoy/core/auth/auth.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/auth/sign_up/sign_up.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../core/network/fake_core_transport.dart';
import 'sign_up_test_harness.dart';

void main() {
  group('SignUpController legal documents and validation (C-002, C-007)', () {
    test(
      'loads current legal documents and validates identity, profile, locale, '
      'age, and legal confirmations before C-002',
      () async {
        final SignUpHarness harness = SignUpHarness();
        addTearDown(harness.dispose);
        await harness.initializeWithLegalDocuments(
          documents: signUpDefaultLegalDocuments(
            termsVersion: '2.1',
            privacyVersion: '3.0',
            aiVersion: '1.2',
          ),
        );

        expect(harness.controller.hasLegalDocuments, isTrue);
        expect(
          harness.controller.legalDocumentFor(LegalDocumentType.terms)!.version,
          '2.1',
        );
        final CoreHttpRequest docsRequest = harness.transport.requests.single;
        expect(docsRequest.method, CoreHttpMethod.get);
        expect(docsRequest.uri.path, '/v1/legal-documents');
        expect(docsRequest.headers['X-Correlation-Id'], 'corr-sign-up-test');
        expect(docsRequest.headers.containsKey('Authorization'), isFalse);

        harness.controller.updateEmail('not-an-email');
        await harness.controller.sendVerificationEmail();
        expect(harness.controller.emailError, 'Enter a valid email address.');
        expect(harness.controller.passwordError, 'Enter a password.');
        expect(harness.auth.signUpCount, 0);

        harness.controller
          ..updateEmail('maya@example.com')
          ..updatePassword('correct horse battery staple');
        await harness.controller.sendVerificationEmail();
        expect(harness.controller.verificationSent, isTrue);
        expect(harness.auth.signUpCount, 1);
        expect(harness.auth.sendVerificationCount, 1);
        harness.auth.markEmailVerified();
        expect(harness.controller.emailVerified, isTrue);

        await harness.controller.createAccount();
        expect(harness.controller.displayNameError, 'Enter a display name.');
        expect(
          harness.controller.ageError,
          'Confirm that you are 18 or older.',
        );
        expect(
          harness.controller.legalError,
          'Accept the Terms, Privacy Policy, and AI disclosure to create your '
          'account.',
        );
        expect(harness.transport.requests, hasLength(1));

        harness.controller
          ..updateDisplayName('Maya')
          ..updateLocale('');
        await harness.controller.createAccount();
        expect(
          harness.controller.localeError,
          'Enter a locale, such as en-US.',
        );

        harness.controller.updateLocale('english!');
        await harness.controller.createAccount();
        expect(harness.controller.localeError, 'Enter a locale like en-US.');
        harness.controller.updateLocale('en-US');
        harness.controller.setAgeConfirmed(true);
        harness.controller
          ..setTermsAccepted(true)
          ..setPrivacyAccepted(true);
        await harness.controller.createAccount();
        expect(
          harness.controller.legalError,
          'Accept the AI disclosure to create your account.',
        );
        expect(harness.transport.requests, hasLength(1));
        expect(harness.controller.stage, SignUpStage.form);
      },
    );

    test(
      'retries legal document loads after failures and missing types',
      () async {
        final SignUpHarness harness = SignUpHarness();
        addTearDown(harness.dispose);

        harness.transport.enqueueJson(
          500,
          body: errorJson(code: 'server_error', message: 'Down.'),
        );
        await harness.controller.initialize();
        expect(harness.controller.hasLegalDocuments, isFalse);
        expect(
          harness.controller.legalDocumentsError,
          'The service is having trouble right now. Try again in a moment.',
        );

        harness.transport.enqueueJson(
          200,
          body: signUpLegalItems(<Map<String, Object?>>[
            signUpLegalDocument(documentType: 'terms'),
            signUpLegalDocument(documentType: 'privacy'),
          ]),
        );
        await harness.controller.loadCurrentLegalDocuments();
        expect(harness.controller.hasLegalDocuments, isFalse);
        expect(
          harness.controller.legalDocumentsError,
          "The required legal documents couldn't be loaded. Try again.",
        );

        harness.transport.enqueueJson(
          200,
          body: signUpLegalItems(signUpDefaultLegalDocuments()),
        );
        await harness.controller.loadCurrentLegalDocuments();
        expect(harness.controller.hasLegalDocuments, isTrue);
        expect(harness.controller.legalDocumentsError, isNull);
        expect(harness.controller.legalDocuments, hasLength(3));
      },
    );

    test(
      'creates the account through C-002 with the verified identity assertion, '
      'profile, locale, age confirmation, legal versions, and device fields',
      () async {
        final SignUpHarness harness = SignUpHarness();
        addTearDown(harness.dispose);
        await harness.initializeWithLegalDocuments(
          documents: signUpDefaultLegalDocuments(
            termsVersion: '2.1',
            privacyVersion: '3.0',
            aiVersion: '1.2',
          ),
        );
        await harness.verifyEmail();
        harness.fillProfile(displayName: ' Maya K ', locale: 'fr-FR');
        harness.controller.setAgeConfirmed(true);
        harness.acceptAllLegal();
        harness.transport.enqueueJson(
          201,
          body: signUpSuccessJson(displayName: 'Maya K', locale: 'fr-FR'),
        );

        await harness.controller.createAccount();

        expect(harness.controller.stage, SignUpStage.completed);
        expect(harness.controller.completion, isNotNull);
        expect(harness.controller.completion!.nextRoute, '/onboarding');
        expect(
          harness.controller.completion!.account.email,
          'maya@example.com',
        );
        expect(harness.controller.personalAgent!.id, 'pa_1');
        expect(harness.controller.legalAcceptances, hasLength(3));
        expect(harness.controller.completion!.personalAgent.id, 'pa_1');
        expect(harness.sessions.isAuthenticated, isTrue);
        expect(harness.auth.assertionStages, <AuthContinuationStage>[
          AuthContinuationStage.signUp,
        ]);
        expect(harness.auth.assertionForceRefresh, <bool>[true]);

        final CoreHttpRequest request = harness.transport.requests.last;
        expect(request.method, CoreHttpMethod.post);
        expect(request.uri.path, '/v1/auth/sign-up');
        expect(request.headers['X-Correlation-Id'], 'corr-sign-up-test');
        expect(request.headers.containsKey('Authorization'), isFalse);
        expect(jsonBodyOf(request), <String, Object?>{
          'identityAssertion': 'assertion:signUp:1',
          'displayName': 'Maya K',
          'locale': 'fr-FR',
          'ageConfirmed': true,
          'legalAcceptances': <Map<String, Object?>>[
            <String, Object?>{
              'documentType': 'terms',
              'documentVersion': '2.1',
            },
            <String, Object?>{
              'documentType': 'privacy',
              'documentVersion': '3.0',
            },
            <String, Object?>{
              'documentType': 'aiDisclosure',
              'documentVersion': '1.2',
            },
          ],
          'deviceLabel': 'Maya iPhone',
          'platform': 'ios',
        });

        final int requestCount = harness.transport.requests.length;
        await harness.controller.createAccount();
        expect(harness.transport.requests, hasLength(requestCount));
      },
    );

    test(
      'keeps the unverified email retry path open and never creates an account '
      'until the link is opened',
      () async {
        final SignUpHarness harness = SignUpHarness();
        addTearDown(harness.dispose);
        await harness.initializeWithLegalDocuments();
        harness.fillIdentity();
        harness.fillProfile();
        harness.controller.setAgeConfirmed(true);
        harness.acceptAllLegal();
        harness.auth.sendVerificationError = AuthGatewayException(
          AuthGatewayErrorCode.unknown,
          message: "The verification email couldn't be sent.",
        );

        await harness.controller.sendVerificationEmail();
        expect(
          harness.controller.verificationError,
          "The verification email couldn't be sent.",
        );
        expect(harness.controller.verificationSent, isFalse);
        expect(harness.auth.signUpCount, 1);
        expect(harness.auth.sendVerificationCount, 1);

        harness.auth.sendVerificationError = null;
        await harness.controller.sendVerificationEmail();
        expect(harness.controller.verificationError, isNull);
        expect(harness.controller.verificationSent, isTrue);
        expect(harness.auth.signUpCount, 1);
        expect(harness.auth.sendVerificationCount, 2);
        expect(harness.controller.canCreateAccount, isFalse);

        await harness.controller.createAccount();
        expect(
          harness.controller.formError,
          contains('Verify your email address before creating your account'),
        );
        expect(
          harness.transport.requests.where(
            (CoreHttpRequest request) => request.uri.path == '/v1/auth/sign-up',
          ),
          isEmpty,
        );
        expect(harness.controller.stage, SignUpStage.form);

        harness.auth.markEmailVerified();
        expect(harness.controller.emailVerified, isTrue);
        expect(harness.controller.verificationSent, isFalse);
        harness.transport.enqueueJson(201, body: signUpSuccessJson());
        await harness.controller.createAccount();
        expect(harness.controller.stage, SignUpStage.completed);
      },
    );

    test('directs duplicate accounts from AuthGateway and C-002 to sign in without '
        'creating a second account', () async {
      final SignUpHarness harness = SignUpHarness();
      addTearDown(harness.dispose);
      await harness.initializeWithLegalDocuments();
      harness.fillIdentity();
      harness.auth.signUpError = AuthGatewayException(
        AuthGatewayErrorCode.emailAlreadyInUse,
      );

      await harness.controller.sendVerificationEmail();
      expect(harness.controller.duplicateAccount, isTrue);
      expect(harness.controller.verificationError, isNull);
      expect(harness.auth.signUpCount, 1);
      expect(harness.controller.canCreateAccount, isFalse);

      harness.controller.updateEmail('other@example.com');
      expect(harness.controller.duplicateAccount, isFalse);
      harness.auth.signUpError = null;
      harness.fillProfile();
      harness.controller.setAgeConfirmed(true);
      harness.acceptAllLegal();
      await harness.verifyEmail(email: 'other@example.com');
      harness.transport.enqueueJson(
        409,
        body: errorJson(code: 'conflict', message: 'Account exists.'),
      );

      await harness.controller.createAccount();
      expect(harness.controller.duplicateAccount, isTrue);
      expect(harness.controller.formError, isNull);
      expect(harness.controller.stage, SignUpStage.form);
      expect(harness.controller.completion, isNull);
      expect(harness.sessions.isAuthenticated, isFalse);
      expect(harness.controller.canCreateAccount, isFalse);
    });

    test('handles resend verification errors and throttle cooldown until it '
        'expires', () async {
      DateTime now = DateTime.utc(2026, 12, 29, 10);
      final SignUpHarness harness = SignUpHarness(now: () => now);
      addTearDown(harness.dispose);
      await harness.initializeWithLegalDocuments();
      harness.fillIdentity();
      await harness.controller.sendVerificationEmail();
      expect(harness.controller.verificationSent, isTrue);

      harness.auth.resendVerificationError = AuthGatewayException(
        AuthGatewayErrorCode.unknown,
        message: "Couldn't resend the verification email.",
      );
      await harness.controller.resendVerificationEmail();
      expect(
        harness.controller.resendError,
        "Couldn't resend the verification email.",
      );
      expect(harness.controller.verificationSent, isTrue);
      expect(harness.auth.resendVerificationCount, 1);

      harness.auth.resendVerificationError = AuthGatewayException(
        AuthGatewayErrorCode.tooManyRequests,
        retryAfterSeconds: 30,
      );
      await harness.controller.resendVerificationEmail();
      expect(harness.controller.isResendThrottled, isTrue);
      expect(harness.controller.resendCooldownSeconds, 30);
      expect(
        harness.controller.resendError,
        'Too many resend attempts. Try again in 30 seconds.',
      );
      expect(harness.controller.canResendVerification, isFalse);
      await harness.controller.resendVerificationEmail();
      expect(harness.auth.resendVerificationCount, 2);

      now = now.add(const Duration(seconds: 10));
      expect(harness.controller.resendCooldownSeconds, 20);
      expect(
        harness.controller.resendError,
        'Too many resend attempts. Try again in 20 seconds.',
      );
      expect(harness.controller.canResendVerification, isFalse);

      now = now.add(const Duration(seconds: 20));
      expect(harness.controller.resendCooldownSeconds, 0);
      expect(harness.controller.resendError, isNull);
      expect(harness.controller.canResendVerification, isTrue);

      harness.auth.resendVerificationError = null;
      await harness.controller.resendVerificationEmail();
      expect(harness.auth.resendVerificationCount, 3);
      expect(harness.controller.resendError, isNull);
      expect(
        harness.transport.requests.where(
          (CoreHttpRequest request) => request.uri.path == '/v1/auth/sign-up',
        ),
        isEmpty,
      );
    });

    test(
      'blocks underage visitors, resets verification on email edits, and reads '
      'verification on app resume',
      () async {
        final SignUpHarness harness = SignUpHarness();
        addTearDown(harness.dispose);
        await harness.initializeWithLegalDocuments();
        await harness.verifyEmail();
        harness.fillProfile();
        harness.controller.setAgeConfirmed(true);
        harness.acceptAllLegal();

        harness.controller.confirmUnderage();
        expect(harness.controller.underage, isTrue);
        expect(harness.controller.ageConfirmed, isFalse);
        expect(harness.controller.canCreateAccount, isFalse);
        await harness.controller.createAccount();
        expect(harness.controller.stage, SignUpStage.form);
        expect(
          harness.transport.requests.where(
            (CoreHttpRequest request) => request.uri.path == '/v1/auth/sign-up',
          ),
          isEmpty,
        );

        harness.controller.setAgeConfirmed(true);
        expect(harness.controller.underage, isFalse);
        expect(harness.controller.canCreateAccount, isTrue);

        harness.controller.updateEmail('new@example.com');
        expect(harness.controller.emailVerified, isFalse);
        expect(harness.controller.verificationSent, isFalse);
        expect(harness.controller.canCreateAccount, isFalse);

        final SignUpHarness refreshHarness = SignUpHarness();
        addTearDown(refreshHarness.dispose);
        await refreshHarness.initializeWithLegalDocuments();
        refreshHarness.auth.setIdentity(
          const AuthIdentity(email: 'maya@example.com', emailVerified: false),
        );
        refreshHarness.fillIdentity();
        refreshHarness.fillProfile();
        refreshHarness.controller.setAgeConfirmed(true);
        refreshHarness.acceptAllLegal();
        await refreshHarness.controller.sendVerificationEmail();
        expect(refreshHarness.controller.verificationSent, isTrue);
        expect(refreshHarness.controller.emailVerified, isFalse);

        refreshHarness.auth.refreshedIdentityOverride = const AuthIdentity(
          email: 'maya@example.com',
          emailVerified: true,
        );
        await refreshHarness.controller.refreshVerificationStatus();
        expect(refreshHarness.auth.currentIdentityRefreshCount, 1);
        expect(refreshHarness.controller.emailVerified, isTrue);
        expect(refreshHarness.controller.verificationSent, isFalse);
        expect(refreshHarness.controller.canCreateAccount, isTrue);
      },
    );
  });

  group('SignUpController provisioning and failures (C-002, C-010)', () {
    test('retries provisioning pending with C-010 and returns the one personal '
        'agent without creating a duplicate account', () async {
      final SignUpHarness harness = SignUpHarness();
      addTearDown(harness.dispose);
      await harness.prepareForAccountCreation();
      harness.transport.enqueueJson(
        201,
        body: signUpSuccessJson(includeAgent: false),
      );

      await harness.controller.createAccount();
      expect(harness.controller.stage, SignUpStage.provisioningPending);
      expect(harness.controller.account, isNotNull);
      expect(harness.controller.personalAgent, isNull);
      expect(harness.controller.completion, isNull);
      expect(harness.sessions.isAuthenticated, isTrue);
      expect(harness.controller.canCreateAccount, isFalse);

      harness.transport.enqueueJson(
        500,
        body: errorJson(code: 'server_error', message: 'Down.'),
      );
      await harness.controller.provisionPersonalAgent();
      expect(
        harness.controller.provisioningError,
        'The service is having trouble right now. Try again in a moment.',
      );
      expect(harness.controller.stage, SignUpStage.provisioningPending);
      expect(harness.controller.completion, isNull);
      final CoreHttpRequest failedRequest = harness.transport.requests.last;
      expect(failedRequest.method, CoreHttpMethod.post);
      expect(failedRequest.uri.path, '/v1/account/personal-agent');
      expect(failedRequest.headers['Authorization'], 'Bearer access-1');
      expect(failedRequest.headers['X-Correlation-Id'], 'corr-sign-up-test');

      harness.transport.enqueueJson(
        201,
        body: personalAgentJson(id: 'pa_single'),
      );
      await harness.controller.provisionPersonalAgent();
      expect(harness.controller.stage, SignUpStage.completed);
      expect(harness.controller.personalAgent!.id, 'pa_single');
      expect(harness.controller.completion!.personalAgent.id, 'pa_single');
      expect(harness.controller.completion!.nextRoute, '/onboarding');
      expect(harness.controller.provisioningError, isNull);

      final int requestCount = harness.transport.requests.length;
      await harness.controller.provisionPersonalAgent();
      expect(harness.transport.requests, hasLength(requestCount));
    });

    test('keeps entered values on account creation failures and retries to '
        'completion', () async {
      final SignUpHarness harness = SignUpHarness();
      addTearDown(harness.dispose);
      await harness.prepareForAccountCreation();

      harness.transport.enqueueJson(
        422,
        body: errorJson(
          code: 'unprocessable',
          message: 'Age confirmation is required.',
        ),
      );
      await harness.controller.createAccount();
      expect(harness.controller.formError, 'Age confirmation is required.');
      expect(harness.controller.stage, SignUpStage.form);

      harness.transport.enqueueJson(
        429,
        body: errorJson(
          code: 'throttled',
          message: 'Slow down.',
          retryAfterSeconds: 7,
        ),
      );
      await harness.controller.createAccount();
      expect(
        harness.controller.formError,
        'Too many attempts. Try again in 7 seconds.',
      );

      harness.transport.enqueueJson(
        401,
        body: errorJson(code: 'unauthorized', message: 'Bad assertion.'),
      );
      await harness.controller.createAccount();
      expect(harness.controller.formError, contains('verification expired'));

      harness.transport.enqueueJson(
        500,
        body: errorJson(code: 'server_error', message: 'Down.'),
      );
      await harness.controller.createAccount();
      expect(
        harness.controller.formError,
        'The service is having trouble right now. Try again in a moment.',
      );

      harness.transport.handler = (CoreHttpRequest request, int index) async {
        throw const CoreTransportException(message: 'offline');
      };
      await harness.controller.createAccount();
      expect(
        harness.controller.formError,
        "Couldn't connect to Envoy. Check your connection and try again.",
      );

      harness.transport.handler = (CoreHttpRequest request, int index) async {
        return signUpJsonResponse(201, <String, Object?>{'unexpected': 1});
      };
      await harness.controller.createAccount();
      expect(
        harness.controller.formError,
        'Envoy returned an unexpected response. Try again.',
      );

      expect(harness.controller.email, 'maya@example.com');
      expect(harness.controller.displayName, 'Maya');
      expect(harness.controller.locale, 'en-US');
      expect(harness.controller.ageConfirmed, isTrue);
      expect(harness.controller.termsAccepted, isTrue);
      expect(harness.controller.privacyAccepted, isTrue);
      expect(harness.controller.aiDisclosureAccepted, isTrue);
      expect(harness.controller.stage, SignUpStage.form);
      expect(harness.sessions.isAuthenticated, isFalse);

      harness.transport.handler = null;
      harness.transport.enqueueJson(201, body: signUpSuccessJson());
      await harness.controller.createAccount();
      expect(harness.controller.stage, SignUpStage.completed);
      expect(harness.controller.formError, isNull);
      expect(harness.sessions.isAuthenticated, isTrue);
    });

    test(
      'disables writes offline, keeps the draft, refreshes reads on reconnect, '
      'and never auto-retries mutations',
      () async {
        final SignUpHarness harness = SignUpHarness(
          connection: ConnectionStatus.offline,
        );
        addTearDown(harness.dispose);

        await harness.controller.initialize();
        expect(harness.controller.isOffline, isTrue);
        expect(
          harness.controller.legalDocumentsError,
          'Connect to load the legal documents before accepting them.',
        );
        expect(harness.transport.requests, isEmpty);

        harness.fillIdentity();
        harness.fillProfile();
        harness.controller.setAgeConfirmed(true);
        harness.acceptAllLegal();
        await harness.controller.sendVerificationEmail();
        await harness.controller.resendVerificationEmail();
        await harness.controller.createAccount();
        await harness.controller.provisionPersonalAgent();
        await harness.controller.loadCurrentLegalDocuments();
        await harness.controller.loadLegalDocumentForModal(
          LegalDocumentType.terms,
        );
        expect(harness.controller.legalDocumentError, contains('Connect'));
        expect(harness.auth.signUpCount, 0);
        expect(harness.auth.resendVerificationCount, 0);
        expect(harness.transport.requests, isEmpty);

        harness.transport.enqueueJson(
          200,
          body: signUpLegalItems(signUpDefaultLegalDocuments()),
        );
        harness.connectivity.setStatus(ConnectionStatus.online);
        await pumpEventQueue();
        expect(harness.controller.isOffline, isFalse);
        expect(harness.controller.hasLegalDocuments, isTrue);
        expect(harness.controller.legalDocumentsError, isNull);
        expect(harness.transport.requests, hasLength(1));
        expect(
          harness.transport.requests.single.uri.path,
          '/v1/legal-documents',
        );
        expect(harness.auth.signUpCount, 0);
        expect(harness.controller.stage, SignUpStage.form);
        expect(harness.controller.email, 'maya@example.com');
        expect(harness.controller.displayName, 'Maya');
        expect(harness.controller.locale, 'en-US');
        expect(harness.controller.ageConfirmed, isTrue);
        expect(harness.controller.termsAccepted, isTrue);

        await harness.controller.sendVerificationEmail();
        expect(harness.auth.signUpCount, 1);
        expect(harness.controller.verificationSent, isTrue);
      },
    );

    test('loads the legal document modal through C-007, retries failures, and '
        'reports an offline modal read', () async {
      final SignUpHarness harness = SignUpHarness();
      addTearDown(harness.dispose);
      await harness.initializeWithLegalDocuments();

      harness.transport.enqueueJson(
        500,
        body: errorJson(code: 'server_error', message: 'Down.'),
      );
      await harness.controller.loadLegalDocumentForModal(
        LegalDocumentType.terms,
      );
      expect(
        harness.controller.legalDocumentError,
        'The service is having trouble right now. Try again in a moment.',
      );
      expect(harness.controller.loadedLegalDocument, isNull);
      expect(harness.controller.legalDocumentType, LegalDocumentType.terms);
      expect(harness.controller.legalDocumentTitle, 'Terms of Service');
      final CoreHttpRequest request = harness.transport.requests.last;
      expect(request.uri.path, '/v1/legal-documents');
      expect(request.uri.queryParameters, <String, String>{
        'documentType': 'terms',
      });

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
      await harness.controller.retryLegalDocumentModal();
      expect(harness.controller.legalDocumentError, isNull);
      expect(harness.controller.loadedLegalDocument!.version, '2.0');
      expect(
        harness.controller.loadedLegalDocument!.bodyText,
        'Full updated terms.',
      );
      harness.controller.clearLegalDocumentModal();
      expect(harness.controller.loadedLegalDocument, isNull);
      expect(harness.controller.legalDocumentType, isNull);
      expect(harness.controller.legalDocumentTitle, 'Legal document');

      harness.transport.enqueueJson(
        200,
        body: signUpLegalItems(<Map<String, Object?>>[
          signUpLegalDocument(documentType: 'privacy'),
        ]),
      );
      await harness.controller.loadLegalDocumentForModal(
        LegalDocumentType.terms,
      );
      expect(harness.controller.loadedLegalDocument, isNull);
      expect(harness.controller.legalDocumentError, isNotNull);

      harness.connectivity.setStatus(ConnectionStatus.offline);
      await pumpEventQueue();
      final int requestCount = harness.transport.requests.length;
      await harness.controller.loadLegalDocumentForModal(
        LegalDocumentType.privacy,
      );
      expect(harness.controller.legalDocumentError, contains('Connect'));
      expect(harness.transport.requests, hasLength(requestCount));
    });
  });
}
