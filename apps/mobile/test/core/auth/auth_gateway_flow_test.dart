import 'package:envoy/core/auth/auth.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:flutter_test/flutter_test.dart';

import '../network/fake_core_transport.dart';
import 'fake_auth_gateway.dart';

CoreServiceClient _client(
  FakeCoreTransport transport,
  CoreSessionManager sessions,
) {
  return CoreServiceClient(
    baseUri: Uri.parse('https://api.test/v1'),
    transport: transport,
    sessionManager: sessions,
    correlationIdGenerator: () => 'corr-auth',
  );
}

void main() {
  group('AuthGateway flows (FEAT-012, FEAT-014, ADR-003)', () {
    test('sign-up flow: credential sign-up, verification send/resend, verified assertion, C-002', () async {
      final FakeAuthGateway auth = FakeAuthGateway();
      addTearDown(auth.dispose);
      final FakeCoreTransport transport = FakeCoreTransport();
      final CoreSessionManager sessions = CoreSessionManager();
      addTearDown(sessions.dispose);
      final CoreServiceClient client = _client(transport, sessions);
      final List<AuthIdentity?> changes = <AuthIdentity?>[];
      auth.identityChanges.listen(changes.add);

      final AuthIdentity created = await auth.signUpWithCredential(
        email: 'maya@example.com',
        password: 'correct horse battery staple',
      );
      expect(created.emailVerified, isFalse);
      await auth.sendEmailVerificationMessage();
      expect(auth.sendVerificationCount, 1);

      await auth.resendEmailVerificationMessage();
      expect(auth.resendVerificationCount, 1);

      final AuthIdentity? pending = await auth.currentIdentity(refresh: true);
      expect(pending?.emailVerified, isFalse);
      auth.markEmailVerified();
      final AuthIdentity? verified = await auth.currentIdentity(refresh: true);
      expect(verified?.emailVerified, isTrue);
      expect(
        changes.where((AuthIdentity? value) => value?.emailVerified ?? false),
        hasLength(1),
      );

      final String assertion = await auth.retrieveIdentityAssertion(
        stage: AuthContinuationStage.signUp,
      );
      expect(assertion, startsWith('assertion:signUp:'));
      expect(auth.assertionStages.single, AuthContinuationStage.signUp);

      transport.enqueueJson(201, body: signUpResultJson());
      final SignUpResult result = await client.createAccount(
        AccountSignUpRequest(
          identityAssertion: assertion,
          displayName: 'Maya',
          locale: 'en-US',
          ageConfirmed: true,
          legalAcceptances: const <LegalAcceptanceSubmission>[
            LegalAcceptanceSubmission(
              documentType: LegalDocumentType.terms,
              documentVersion: '1.0',
            ),
            LegalAcceptanceSubmission(
              documentType: LegalDocumentType.privacy,
              documentVersion: '1.0',
            ),
            LegalAcceptanceSubmission(
              documentType: LegalDocumentType.aiDisclosure,
              documentVersion: '1.0',
            ),
          ],
          deviceLabel: 'Maya iPhone',
          platform: Platform.ios,
        ),
      );
      expect(result.account.status, AccountStatus.active);
      expect(
        jsonBodyOf(transport.requests.single)['identityAssertion'],
        assertion,
      );
      expect(sessions.isAuthenticated, isTrue);
    });

    test('sign-in with MFA hands off to C-004 and does not create a session at mfaRequired', () async {
      final FakeAuthGateway auth = FakeAuthGateway(
        identity: const AuthIdentity(
          email: 'maya@example.com',
          emailVerified: true,
        ),
      );
      addTearDown(auth.dispose);
      final FakeCoreTransport transport = FakeCoreTransport();
      final CoreSessionManager sessions = CoreSessionManager();
      addTearDown(sessions.dispose);
      final CoreServiceClient client = _client(transport, sessions);

      await auth.signInWithCredential(
        email: 'maya@example.com',
        password: 'password',
      );
      final String assertion = await auth.retrieveIdentityAssertion(
        stage: AuthContinuationStage.signIn,
      );
      transport.enqueueJson(
        200,
        body: <String, Object?>{
          'status': 'mfaRequired',
          'mfaChallengeId': 'mfa_1',
        },
      );
      final SignInResult first = await client.signIn(
        SignInRequest(
          identityAssertion: assertion,
          deviceLabel: 'Maya iPhone',
          platform: Platform.ios,
        ),
      );
      expect(first.status, SignInStatus.mfaRequired);
      expect(sessions.isAuthenticated, isFalse);
      expect(first.mfaChallengeId, 'mfa_1');

      final String mfaAssertion = await auth.retrieveIdentityAssertion(
        stage: AuthContinuationStage.mfa,
      );
      expect(mfaAssertion, contains('mfa'));
      expect(auth.assertionStages, <AuthContinuationStage>[
        AuthContinuationStage.signIn,
        AuthContinuationStage.mfa,
      ]);

      transport.enqueueJson(
        200,
        body: <String, Object?>{
          'status': 'signedIn',
          'accessToken': 'access-1',
          'refreshToken': 'refresh-1',
          'expiresAt': '2026-12-30T09:00:00.000Z',
          'session': sessionJson(),
          'account': accountJson(),
        },
      );
      final SignInResult signedIn = await client.continueSignIn(
        MfaSignInContinuation(
          mfaChallengeId: first.mfaChallengeId!,
          code: '123456',
        ),
      );
      expect(signedIn.status, SignInStatus.signedIn);
      expect(sessions.isAuthenticated, isTrue);
    });

    test(
      'legal reacceptance handoff completes through C-004 and C-008',
      () async {
        final FakeAuthGateway auth = FakeAuthGateway(
          identity: const AuthIdentity(
            email: 'maya@example.com',
            emailVerified: true,
          ),
        );
        addTearDown(auth.dispose);
        final FakeCoreTransport transport = FakeCoreTransport();
        final CoreSessionManager sessions = CoreSessionManager();
        addTearDown(sessions.dispose);
        final CoreServiceClient client = _client(transport, sessions);

        final String assertion = await auth.retrieveIdentityAssertion(
          stage: AuthContinuationStage.legalReacceptance,
        );
        expect(assertion, contains('legalReacceptance'));
        transport.enqueueJson(
          200,
          body: <String, Object?>{
            'status': 'legalReacceptanceRequired',
            'reacceptanceToken': 're_1',
            'pendingLegalDocuments': <Object?>[
              legalDocumentJson(version: '2.0'),
            ],
          },
        );
        final SignInResult gate = await client.signIn(
          SignInRequest(
            identityAssertion: assertion,
            deviceLabel: 'Maya iPhone',
            platform: Platform.ios,
          ),
        );
        expect(gate.status, SignInStatus.legalReacceptanceRequired);
        expect(gate.pendingLegalDocuments?.single.version, '2.0');
        expect(sessions.isAuthenticated, isFalse);

        transport.enqueueJson(
          200,
          body: <String, Object?>{
            'status': 'signedIn',
            'accessToken': 'access-1',
            'refreshToken': 'refresh-1',
            'expiresAt': '2026-12-30T09:00:00.000Z',
            'session': sessionJson(),
            'account': accountJson(),
          },
        );
        final SignInResult signedIn = await client.continueSignIn(
          LegalReacceptanceSignInContinuation(
            reacceptanceToken: gate.reacceptanceToken!,
            documentType: LegalDocumentType.terms,
            documentVersion: '2.0',
          ),
        );
        expect(signedIn.status, SignInStatus.signedIn);
        expect(jsonBodyOf(transport.requests.last), <String, Object?>{
          'step': 'legalReacceptance',
          'reacceptanceToken': 're_1',
          'documentType': 'terms',
          'documentVersion': '2.0',
        });
        expect(sessions.isAuthenticated, isTrue);
      },
    );

    test(
      'reactivation handoff completes through C-004 with a fresh session',
      () async {
        final FakeAuthGateway auth = FakeAuthGateway(
          identity: const AuthIdentity(
            email: 'maya@example.com',
            emailVerified: true,
          ),
        );
        addTearDown(auth.dispose);
        final FakeCoreTransport transport = FakeCoreTransport();
        final CoreSessionManager sessions = CoreSessionManager();
        addTearDown(sessions.dispose);
        final CoreServiceClient client = _client(transport, sessions);

        final String assertion = await auth.retrieveIdentityAssertion(
          stage: AuthContinuationStage.reactivation,
        );
        transport.enqueueJson(
          200,
          body: <String, Object?>{
            'status': 'reactivationRequired',
            'reactivationToken': 'react_1',
          },
        );
        final SignInResult gate = await client.signIn(
          SignInRequest(
            identityAssertion: assertion,
            deviceLabel: 'Maya iPhone',
            platform: Platform.ios,
          ),
        );
        expect(gate.status, SignInStatus.reactivationRequired);
        expect(gate.reactivationToken, 'react_1');

        transport.enqueueJson(
          200,
          body: <String, Object?>{
            'status': 'signedIn',
            'accessToken': 'access-1',
            'refreshToken': 'refresh-1',
            'expiresAt': '2026-12-30T09:00:00.000Z',
            'session': sessionJson(),
            'account': accountJson(),
          },
        );
        final SignInResult signedIn = await client.continueSignIn(
          ReactivationSignInContinuation(
            reactivationToken: gate.reactivationToken!,
          ),
        );
        expect(signedIn.status, SignInStatus.signedIn);
        expect(jsonBodyOf(transport.requests.last), <String, Object?>{
          'step': 'reactivation',
          'reactivationToken': 'react_1',
        });
        expect(sessions.isAuthenticated, isTrue);
      },
    );

    test('recovery flow sends a non-enumerating reset message then completes C-005', () async {
      final FakeAuthGateway auth = FakeAuthGateway();
      addTearDown(auth.dispose);
      final FakeCoreTransport transport = FakeCoreTransport();
      final CoreSessionManager sessions = CoreSessionManager();
      addTearDown(sessions.dispose);
      final CoreServiceClient client = _client(transport, sessions);

      await auth.sendPasswordResetMessage('unknown@example.com');
      expect(auth.passwordResetEmails, <String>['unknown@example.com']);

      auth.setIdentity(
        const AuthIdentity(email: 'maya@example.com', emailVerified: true),
      );
      final String assertion = await auth.retrieveIdentityAssertion(
        stage: AuthContinuationStage.recovery,
      );
      expect(auth.assertionStages.single, AuthContinuationStage.recovery);

      transport.enqueue(CoreHttpResponse(statusCode: 204));
      await client.completeAccountRecovery(
        AccountRecoveryRequest(identityAssertion: assertion),
      );
      expect(sessions.isAuthenticated, isFalse);
      expect(jsonBodyOf(transport.requests.single), <String, Object?>{
        'identityAssertion': assertion,
      });
    });

    test(
      'auth failures surface provider-neutral codes and identity changes',
      () async {
        final FakeAuthGateway auth = FakeAuthGateway();
        addTearDown(auth.dispose);
        final List<AuthIdentity?> changes = <AuthIdentity?>[];
        auth.identityChanges.listen(changes.add);

        auth.signUpError = AuthGatewayException(
          AuthGatewayErrorCode.emailAlreadyInUse,
        );
        await expectLater(
          auth.signUpWithCredential(email: 'maya@example.com', password: 'x'),
          throwsA(
            isA<AuthGatewayException>().having(
              (AuthGatewayException e) => e.code,
              'code',
              AuthGatewayErrorCode.emailAlreadyInUse,
            ),
          ),
        );

        auth.signUpError = null;
        await auth.signUpWithCredential(
          email: 'maya@example.com',
          password: 'x',
        );
        auth.signInError = AuthGatewayException(
          AuthGatewayErrorCode.invalidCredentials,
        );
        await expectLater(
          auth.signInWithCredential(email: 'maya@example.com', password: 'y'),
          throwsA(
            isA<AuthGatewayException>().having(
              (AuthGatewayException e) => e.code,
              'code',
              AuthGatewayErrorCode.invalidCredentials,
            ),
          ),
        );
        await auth.signOut();
        expect(auth.signOutCount, 1);
        expect(changes.last, isNull);
      },
    );
  });
}
