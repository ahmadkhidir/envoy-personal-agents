import 'dart:async';
import 'dart:convert';

import 'package:envoy/core/auth/auth.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/auth/sign_in/sign_in.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../core/network/fake_core_transport.dart';
import 'sign_in_test_harness.dart';

void main() {
  group('Screen 1 sign-in controller (C-003, C-004, C-007, C-008, C-010)', () {
    test(
      'signedIn C-003 establishes the Core session and reuses the returned '
      'personal agent without calling C-010',
      () async {
        final SignInTestHarness harness = SignInTestHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueueJson(200, body: signedInBody());

        await harness.controller.submitCredentials(
          email: ' maya@example.com ',
          password: 'correct horse battery staple',
        );

        expect(harness.auth.signInCount, 1);
        expect(harness.auth.assertionStages, <AuthContinuationStage>[
          AuthContinuationStage.signIn,
        ]);
        expect(harness.sessionManager.isAuthenticated, isTrue);
        expect(harness.controller.stage, SignInStage.authenticated);
        expect(harness.controller.outcome?.personalAgent.id, 'pa_1');
        expect(harness.controller.outcome?.reactivated, isFalse);
        expect(harness.controller.submitting, isFalse);
        expect(harness.controller.provisioningPending, isFalse);

        expect(harness.transport.requests, hasLength(1));
        final CoreHttpRequest request = harness.transport.requests.single;
        expect(request.uri.path, endsWith('/auth/sign-in'));
        expect(request.headers['X-Correlation-Id'], 'corr-sign-in-test');
        expect(jsonBodyOf(request), <String, Object?>{
          'identityAssertion': 'assertion:signIn:1',
          'deviceLabel': 'Maya Test Phone',
          'platform': 'ios',
        });
      },
    );

    test(
      'submitting prevents a duplicate sign-in request while C-003 is in '
      'flight (FEAT-012, FEAT-014)',
      () async {
        final SignInTestHarness harness = SignInTestHarness();
        addTearDown(harness.dispose);
        final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
        harness.transport.handler = (CoreHttpRequest request, int index) {
          return gate.future;
        };

        final Future<void> first = harness.controller.submitCredentials(
          email: 'maya@example.com',
          password: 'correct horse battery staple',
        );
        expect(harness.controller.submitting, isTrue);
        final Future<void> duplicate = harness.controller.submitCredentials(
          email: 'maya@example.com',
          password: 'correct horse battery staple',
        );
        for (var attempt = 0;
            attempt < 20 && harness.transport.requests.isEmpty;
            attempt++) {
          await Future<void>.delayed(Duration.zero);
        }
        expect(harness.auth.signInCount, 1);
        expect(harness.transport.requests, hasLength(1));

        gate.complete(jsonResponse(200, signedInBody()));
        await first;
        await duplicate;
        expect(harness.controller.stage, SignInStage.authenticated);
        expect(harness.auth.signInCount, 1);
        expect(harness.transport.requests, hasLength(1));
      },
    );

    test(
      'credential error stays inline with retry and creates no account or '
      'personal agent',
      () async {
        final SignInTestHarness harness = SignInTestHarness();
        addTearDown(harness.dispose);
        harness.auth.signInError = AuthGatewayException(
          AuthGatewayErrorCode.invalidCredentials,
        );

        await harness.controller.submitCredentials(
          email: 'maya@example.com',
          password: 'wrong',
        );

        expect(harness.controller.stage, SignInStage.credentials);
        expect(
          harness.controller.credentialsIssue?.kind,
          SignInIssueKind.invalidCredentials,
        );
        expect(harness.controller.submitting, isFalse);
        expect(harness.transport.requests, isEmpty);
        expect(harness.sessionManager.isAuthenticated, isFalse);

        harness.auth.signInError = null;
        harness.controller.clearCredentialIssue();
        expect(harness.controller.credentialsIssue, isNull);
        harness.transport.enqueueJson(200, body: signedInBody());
        await harness.controller.submitCredentials(
          email: 'maya@example.com',
          password: 'correct horse battery staple',
        );

        expect(harness.controller.stage, SignInStage.authenticated);
        expect(harness.auth.signInCount, 2);
        expect(
          harness.transport.requests
              .map((CoreHttpRequest request) => request.uri.path)
              .where((String path) => path.contains('sign-up')),
          isEmpty,
        );
      },
    );

    test(
      'C-003 failure shows an inline retry issue and retry completes sign-in '
      'once without provisioning a duplicate personal agent',
      () async {
        final SignInTestHarness harness = SignInTestHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueueJson(500, body: coreErrorBody(500));

        await harness.controller.submitCredentials(
          email: 'maya@example.com',
          password: 'correct horse battery staple',
        );

        expect(harness.controller.stage, SignInStage.credentials);
        expect(
          harness.controller.credentialsIssue?.kind,
          SignInIssueKind.serviceUnavailable,
        );
        expect(harness.controller.submitting, isFalse);
        expect(harness.sessionManager.isAuthenticated, isFalse);

        harness.transport.enqueueJson(200, body: signedInBody());
        await harness.controller.submitCredentials(
          email: 'maya@example.com',
          password: 'correct horse battery staple',
        );

        expect(harness.controller.stage, SignInStage.authenticated);
        expect(harness.sessionManager.isAuthenticated, isTrue);
        expect(
          harness.transport.requests
              .every(
                (CoreHttpRequest request) =>
                    request.uri.path.endsWith('/auth/sign-in'),
              ),
          isTrue,
        );
        expect(harness.transport.requests, hasLength(2));
      },
    );

    test(
      'MFA email-code challenge verifies through C-004, keeps mfaError inline '
      'with retry, and completes on the correct code',
      () async {
        final SignInTestHarness harness = SignInTestHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueueJson(200, body: mfaRequiredBody());

        await harness.controller.submitCredentials(
          email: 'maya@example.com',
          password: 'correct horse battery staple',
        );

        expect(harness.controller.stage, SignInStage.mfaChallenge);
        expect(harness.controller.mfaChallengeId, 'mfa_1');
        expect(harness.controller.mfaEmail, 'maya@example.com');
        expect(harness.sessionManager.isAuthenticated, isFalse);

        await harness.controller.verifyMfaCode('123');
        expect(
          harness.controller.mfaIssue?.kind,
          SignInIssueKind.incompleteVerificationCode,
        );
        expect(harness.transport.requests, hasLength(1));

        harness.controller.clearMfaIssue();
        harness.transport.enqueueJson(401, body: coreErrorBody(401));
        await harness.controller.verifyMfaCode('000000');

        expect(harness.controller.stage, SignInStage.mfaChallenge);
        expect(
          harness.controller.mfaIssue?.kind,
          SignInIssueKind.invalidVerificationCode,
        );
        expect(harness.controller.submitting, isFalse);
        expect(harness.sessionManager.isAuthenticated, isFalse);

        harness.transport.enqueueJson(200, body: signedInBody());
        await harness.controller.verifyMfaCode('123456');

        expect(harness.controller.stage, SignInStage.authenticated);
        expect(harness.sessionManager.isAuthenticated, isTrue);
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
      },
    );

    test(
      'legal re-acceptance pauses sign-in, saves acceptance through C-004, '
      'shows an inline retry on failure, and completes when all documents are '
      'accepted',
      () async {
        final SignInTestHarness harness = SignInTestHarness();
        addTearDown(harness.dispose);
        final Map<String, Object?> terms = legalDocumentBody(
          documentType: 'terms',
          version: '2.0',
        );
        final Map<String, Object?> privacy = legalDocumentBody(
          documentType: 'privacy',
          version: '2.0',
        );
        harness.transport.enqueueJson(
          200,
          body: legalReacceptanceBody(
            token: 're_1',
            documents: <Map<String, Object?>>[terms, privacy],
          ),
        );

        await harness.controller.submitCredentials(
          email: 'maya@example.com',
          password: 'correct horse battery staple',
        );

        expect(harness.controller.stage, SignInStage.legalReacceptance);
        expect(harness.controller.reacceptanceToken, 're_1');
        expect(harness.controller.pendingLegalDocuments, hasLength(2));
        expect(harness.sessionManager.isAuthenticated, isFalse);

        final LegalDocument termsDoc = harness
            .controller
            .pendingLegalDocuments
            .first;
        harness.transport.enqueueJson(500, body: coreErrorBody(500));
        await harness.controller.acceptLegalDocument(termsDoc);

        expect(harness.controller.stage, SignInStage.legalReacceptance);
        expect(
          harness.controller.legalIssue?.kind,
          SignInIssueKind.serviceUnavailable,
        );
        expect(harness.controller.legalRetryDocument?.id, termsDoc.id);
        expect(harness.controller.submitting, isFalse);
        expect(harness.sessionManager.isAuthenticated, isFalse);

        harness.transport.enqueueJson(
          200,
          body: legalReacceptanceBody(
            token: 're_2',
            documents: <Map<String, Object?>>[privacy],
          ),
        );
        await harness.controller.retryLegalAcceptance();

        expect(harness.controller.stage, SignInStage.legalReacceptance);
        expect(harness.controller.reacceptanceToken, 're_2');
        expect(harness.controller.pendingLegalDocuments, hasLength(1));
        expect(harness.controller.legalIssue, isNull);
        expect(jsonBodyOf(harness.transport.requests.last), <String, Object?>{
          'step': 'legalReacceptance',
          'reacceptanceToken': 're_1',
          'documentType': 'terms',
          'documentVersion': '2.0',
        });

        final LegalDocument privacyDoc = harness
            .controller
            .pendingLegalDocuments
            .single;
        harness.transport.enqueueJson(200, body: signedInBody());
        await harness.controller.acceptLegalDocument(privacyDoc);

        expect(harness.controller.stage, SignInStage.authenticated);
        expect(harness.sessionManager.isAuthenticated, isTrue);
        expect(jsonBodyOf(harness.transport.requests.last), <String, Object?>{
          'step': 'legalReacceptance',
          'reacceptanceToken': 're_2',
          'documentType': 'privacy',
          'documentVersion': '2.0',
        });
        expect(harness.auth.assertionStages, <AuthContinuationStage>[
          AuthContinuationStage.signIn,
          AuthContinuationStage.legalReacceptance,
          AuthContinuationStage.legalReacceptance,
          AuthContinuationStage.legalReacceptance,
        ]);
      },
    );

    test(
      'legal re-acceptance conflict refreshes the current C-007 document '
      'version before retrying acceptance',
      () async {
        final SignInTestHarness harness = SignInTestHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueueJson(
          200,
          body: legalReacceptanceBody(
            token: 're_old',
            documents: <Map<String, Object?>>[
              legalDocumentBody(documentType: 'terms', version: '2.0'),
            ],
          ),
        );
        await harness.controller.submitCredentials(
          email: 'maya@example.com',
          password: 'correct horse battery staple',
        );
        final LegalDocument stale = harness
            .controller
            .pendingLegalDocuments
            .single;

        harness.transport.enqueueJson(409, body: coreErrorBody(409));
        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{
            'items': <Map<String, Object?>>[
              legalDocumentBody(documentType: 'terms', version: '2.1'),
            ],
          },
        );
        await harness.controller.acceptLegalDocument(stale);

        expect(
          harness.controller.legalIssue?.kind,
          SignInIssueKind.legalAcceptanceConflict,
        );
        expect(
          harness.controller.pendingLegalDocuments.single.version,
          '2.1',
        );
        expect(harness.controller.legalRetryDocument?.version, '2.1');

        harness.transport.enqueueJson(200, body: signedInBody());
        await harness.controller.retryLegalAcceptance();

        expect(harness.controller.stage, SignInStage.authenticated);
        expect(jsonBodyOf(harness.transport.requests.last), <String, Object?>{
          'step': 'legalReacceptance',
          'reacceptanceToken': 're_old',
          'documentType': 'terms',
          'documentVersion': '2.1',
        });
      },
    );

    test(
      'deactivated account reactivation notice re-tries C-004 and completes '
      'with the reactivated outcome (FEAT-014)',
      () async {
        final SignInTestHarness harness = SignInTestHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueueJson(
          200,
          body: reactivationRequiredBody(token: 'reactivate_1'),
        );

        await harness.controller.submitCredentials(
          email: 'maya@example.com',
          password: 'correct horse battery staple',
        );

        expect(harness.controller.stage, SignInStage.reactivationNotice);
        expect(harness.controller.reactivationToken, 'reactivate_1');
        expect(harness.sessionManager.isAuthenticated, isFalse);

        harness.transport.enqueueJson(500, body: coreErrorBody(500));
        await harness.controller.reactivateAccount();

        expect(harness.controller.stage, SignInStage.reactivationNotice);
        expect(
          harness.controller.reactivationIssue?.kind,
          SignInIssueKind.serviceUnavailable,
        );
        expect(harness.controller.submitting, isFalse);
        expect(harness.sessionManager.isAuthenticated, isFalse);

        harness.transport.enqueueJson(200, body: signedInBody());
        await harness.controller.reactivateAccount();

        expect(harness.controller.stage, SignInStage.authenticated);
        expect(harness.controller.outcome?.reactivated, isTrue);
        expect(harness.sessionManager.isAuthenticated, isTrue);
        expect(jsonBodyOf(harness.transport.requests.last), <String, Object?>{
          'step': 'reactivation',
          'reactivationToken': 'reactivate_1',
        });
      },
    );

    test(
      'provisioning pending shows C-010 status with retry and never creates a '
      'duplicate personal agent (FEAT-001)',
      () async {
        final SignInTestHarness harness = SignInTestHarness();
        addTearDown(harness.dispose);
        int provisionCalls = 0;
        harness.transport.handler = (CoreHttpRequest request, int index) async {
          if (request.uri.path.endsWith('/auth/sign-in')) {
            return jsonResponse(200, signedInBody(includeAgent: false));
          }
          if (request.uri.path.endsWith('/account/personal-agent') &&
              request.method == CoreHttpMethod.get) {
            return coreError(404, code: 'personalAgentNotFound');
          }
          if (request.uri.path.endsWith('/account/personal-agent') &&
              request.method == CoreHttpMethod.post) {
            provisionCalls++;
            if (provisionCalls == 1) {
              return coreError(500);
            }
            return jsonResponse(200, personalAgentJson());
          }
          return coreError(404);
        };

        await harness.controller.submitCredentials(
          email: 'maya@example.com',
          password: 'correct horse battery staple',
        );

        expect(harness.controller.stage, SignInStage.provisioningStatus);
        expect(harness.controller.provisioningPending, isTrue);
        expect(
          harness.controller.provisioningIssue?.kind,
          SignInIssueKind.serviceUnavailable,
        );
        expect(harness.controller.outcome, isNull);
        expect(harness.controller.submitting, isFalse);
        expect(harness.sessionManager.isAuthenticated, isTrue);
        expect(provisionCalls, 1);

        await harness.controller.retryProvisioning();

        expect(harness.controller.stage, SignInStage.authenticated);
        expect(harness.controller.outcome?.personalAgent.id, 'pa_1');
        expect(harness.controller.provisioningIssue, isNull);
        expect(provisionCalls, 2);
        expect(
          harness.transport.requests
              .where(
                (CoreHttpRequest request) =>
                    request.uri.path.contains('sign-up'),
              ),
          isEmpty,
        );
      },
    );

    test(
      'retry provisioning uses C-010 GET first and returns the one existing '
      'personal agent without posting again',
      () async {
        final SignInTestHarness harness = SignInTestHarness();
        addTearDown(harness.dispose);
        int postCalls = 0;
        harness.transport.handler = (CoreHttpRequest request, int index) async {
          if (request.uri.path.endsWith('/auth/sign-in')) {
            return jsonResponse(200, signedInBody(includeAgent: false));
          }
          if (request.uri.path.endsWith('/account/personal-agent') &&
              request.method == CoreHttpMethod.get) {
            if (index == 1) {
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

        await harness.controller.submitCredentials(
          email: 'maya@example.com',
          password: 'correct horse battery staple',
        );
        expect(harness.controller.stage, SignInStage.provisioningStatus);
        expect(postCalls, 1);

        await harness.controller.retryProvisioning();

        expect(harness.controller.stage, SignInStage.authenticated);
        expect(harness.controller.outcome?.personalAgent.id, 'pa_1');
        expect(postCalls, 1);
      },
    );

    test(
      'offline disables sign-in and continuation submissions and recovers on '
      'reconnection without hiding the entered draft',
      () async {
        final SignInTestHarness harness = SignInTestHarness(
          connection: ConnectionStatus.offline,
        );
        addTearDown(harness.dispose);

        expect(harness.controller.isOffline, isTrue);
        expect(harness.controller.canSubmitCredentials, isFalse);
        await harness.controller.submitCredentials(
          email: 'maya@example.com',
          password: 'correct horse battery staple',
        );
        expect(harness.auth.signInCount, 0);
        expect(harness.transport.requests, isEmpty);

        harness.connectivity.setStatus(ConnectionStatus.online);
        expect(harness.controller.isOffline, isFalse);
        expect(harness.controller.canSubmitCredentials, isTrue);

        harness.transport.enqueueJson(
          200,
          body: legalReacceptanceBody(
            token: 're_offline',
            documents: <Map<String, Object?>>[
              legalDocumentBody(documentType: 'terms', version: '2.0'),
            ],
          ),
        );
        await harness.controller.submitCredentials(
          email: 'maya@example.com',
          password: 'correct horse battery staple',
        );
        final LegalDocument document = harness
            .controller
            .pendingLegalDocuments
            .single;

        harness.connectivity.setStatus(ConnectionStatus.offline);
        expect(harness.controller.canAcceptLegal, isFalse);
        final int requestCountBefore = harness.transport.requests.length;
        await harness.controller.acceptLegalDocument(document);
        expect(harness.transport.requests.length, requestCountBefore);
        expect(harness.controller.stage, SignInStage.legalReacceptance);
      },
    );

    test(
      'transport, throttled, no-account, and protocol failures map to inline '
      'retry issues (FEAT-012, FEAT-014)',
      () async {
        final SignInTestHarness harness = SignInTestHarness();
        addTearDown(harness.dispose);

        harness.transport.enqueueJson(
          429,
          body: coreErrorBody(429, retryAfterSeconds: 30),
        );
        await harness.controller.submitCredentials(
          email: 'maya@example.com',
          password: 'correct horse battery staple',
        );
        expect(harness.controller.credentialsIssue?.kind, SignInIssueKind.tooManyRequests);
        expect(harness.controller.credentialsIssue?.retryAfterSeconds, 30);

        harness.transport.enqueueJson(404, body: coreErrorBody(404));
        await harness.controller.submitCredentials(
          email: 'maya@example.com',
          password: 'correct horse battery staple',
        );
        expect(harness.controller.credentialsIssue?.kind, SignInIssueKind.emailNotFound);

        harness.transport.enqueue(CoreHttpResponse(
          statusCode: 200,
          headers: const <String, String>{'content-type': 'application/json'},
          body: jsonEncode(<String, Object?>{'status': 'notAContract'}),
        ));
        await harness.controller.submitCredentials(
          email: 'maya@example.com',
          password: 'correct horse battery staple',
        );
        expect(
          harness.controller.credentialsIssue?.kind,
          SignInIssueKind.unexpectedResponse,
        );

        harness.transport.handler = (CoreHttpRequest request, int index) async {
          throw const CoreTransportException(message: 'offline');
        };
        await harness.controller.submitCredentials(
          email: 'maya@example.com',
          password: 'correct horse battery staple',
        );
        expect(
          harness.controller.credentialsIssue?.kind,
          SignInIssueKind.network,
        );
        expect(harness.controller.isOffline, isFalse);
      },
    );
  });
}
