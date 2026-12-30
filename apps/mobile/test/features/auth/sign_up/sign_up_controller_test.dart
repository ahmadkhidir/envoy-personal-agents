import 'dart:async';

import 'package:envoy/core/auth/auth.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/auth/sign_up/sign_up.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../core/network/fake_core_transport.dart';
import 'sign_up_test_harness.dart';

Future<void> _readyForm(
  SignUpTestHarness harness, {
  String version = '1.0',
}) async {
  harness.transport.enqueueJson(
    200,
    body: signUpLegalDocumentsBody(version: version),
  );
  await harness.controller.loadLegalDocuments();
  expect(harness.controller.legalDocumentsReady, isTrue);
  harness.controller.setAgeChoice(true);
  for (final LegalDocumentType type in LegalDocumentType.values) {
    harness.controller.setLegalAccepted(type, true);
  }
}

Future<void> _startVerification(
  SignUpTestHarness harness, {
  SignUpFormValues? values,
}) async {
  await _readyForm(harness);
  await harness.controller.submit(values ?? signUpValues());
}

Future<void> _verifyEmail(SignUpTestHarness harness) async {
  harness.auth.markEmailVerified();
  expect(harness.controller.emailVerified, isTrue);
}

Future<void> _waitUntil(bool Function() condition) async {
  for (var attempt = 0; attempt < 50 && !condition(); attempt++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group(
    'Screen 10 sign-up controller (FEAT-012, FEAT-001, C-002, C-007, C-010)',
    () {
      test('validation blocks empty, malformed, missing age, and missing legal '
          'confirmations before any service call', () async {
        final SignUpTestHarness harness = SignUpTestHarness();
        addTearDown(harness.dispose);

        await harness.controller.submit(
          const SignUpFormValues(
            email: '',
            credential: '',
            displayName: '',
            locale: '',
          ),
        );
        final SignUpValidation? empty = harness.controller.validation;
        expect(empty, isNotNull);
        expect(empty!.emailIssue, SignUpTextIssue.required);
        expect(empty.credentialIssue, SignUpTextIssue.required);
        expect(empty.displayNameIssue, SignUpTextIssue.required);
        expect(empty.localeIssue, SignUpTextIssue.required);
        expect(empty.ageMissing, isTrue);
        expect(empty.legalDocumentsUnavailable, isTrue);
        expect(harness.auth.signUpCount, 0);
        expect(harness.transport.requests, isEmpty);

        harness.transport.enqueueJson(200, body: signUpLegalDocumentsBody());
        await harness.controller.loadLegalDocuments();
        await harness.controller.submit(
          const SignUpFormValues(
            email: 'not-an-email',
            credential: '',
            displayName: '',
            locale: 'en_US',
          ),
        );
        final SignUpValidation? malformed = harness.controller.validation;
        expect(malformed!.emailIssue, SignUpTextIssue.invalid);
        expect(malformed.credentialIssue, SignUpTextIssue.required);
        expect(malformed.displayNameIssue, SignUpTextIssue.required);
        expect(malformed.localeIssue, SignUpTextIssue.invalid);
        expect(malformed.ageMissing, isTrue);
        expect(malformed.legalDocumentsUnavailable, isFalse);
        expect(malformed.missingLegal, containsAll(LegalDocumentType.values));
        expect(harness.auth.signUpCount, 0);
        expect(
          harness.transport.requests.where(
            (CoreHttpRequest request) => request.uri.path.contains('sign-up'),
          ),
          isEmpty,
        );

        final SignUpValidation tooLong = SignUpValidator.validate(
          values: signUpValues(displayName: 'a' * 101, locale: 'en-US'),
          ageConfirmed: true,
          acceptedLegal: LegalDocumentType.values.toSet(),
          legalDocumentsReady: true,
        );
        expect(tooLong.displayNameIssue, SignUpTextIssue.tooLong);
        expect(tooLong.hasErrors, isTrue);

        for (final String tag in <String>['en', 'en-US', 'zh-Hant-TW']) {
          final SignUpValidation validLocale = SignUpValidator.validate(
            values: signUpValues(locale: tag),
            ageConfirmed: true,
            acceptedLegal: LegalDocumentType.values.toSet(),
            legalDocumentsReady: true,
          );
          expect(validLocale.localeIssue, isNull, reason: tag);
        }
        for (final String tag in <String>['e', 'en_US', 'en--US', 'a' * 21]) {
          final SignUpValidation invalidLocale = SignUpValidator.validate(
            values: signUpValues(locale: tag),
            ageConfirmed: true,
            acceptedLegal: LegalDocumentType.values.toSet(),
            legalDocumentsReady: true,
          );
          expect(invalidLocale.localeIssue, isNotNull, reason: tag);
        }
      });

      test(
        'confirming under 18 shows underage and keeps Create account disabled '
        'with no identity, account, or agent created',
        () async {
          final SignUpTestHarness harness = SignUpTestHarness();
          addTearDown(harness.dispose);
          await _readyForm(harness);

          harness.controller.setAgeChoice(false);
          expect(harness.controller.isUnderage, isTrue);
          expect(harness.controller.canSubmit, isFalse);

          await harness.controller.submit(signUpValues());
          expect(harness.auth.signUpCount, 0);
          expect(harness.controller.accountCreated, isFalse);
          expect(
            harness.transport.requests.where(
              (CoreHttpRequest request) =>
                  request.uri.path.contains('sign-up') ||
                  request.uri.path.contains('personal-agent'),
            ),
            isEmpty,
          );

          harness.controller.setAgeChoice(null);
          expect(harness.controller.isUnderage, isFalse);
          harness.controller.setLegalAccepted(LegalDocumentType.terms, false);
          await harness.controller.submit(signUpValues());
          expect(harness.controller.validation?.ageMissing, isTrue);
          expect(
            harness.controller.validation?.missingLegal,
            contains(LegalDocumentType.terms),
          );
          expect(harness.auth.signUpCount, 0);

          harness.controller.setAgeChoice(true);
          harness.controller.setLegalAccepted(LegalDocumentType.terms, true);
          await harness.controller.submit(signUpValues());
          expect(harness.auth.signUpCount, 1);
          expect(harness.auth.sendVerificationCount, 1);
          expect(harness.controller.identityCreated, isTrue);
          expect(harness.controller.emailVerified, isFalse);
          expect(harness.controller.accountCreated, isFalse);
        },
      );

      testWidgets(
        'verification send starts the resend cooldown, resend throttles until '
        'expiry, and verification enables account creation',
        (WidgetTester tester) async {
          final SignUpTestHarness harness = SignUpTestHarness(
            resendCooldownSeconds: 2,
          );
          addTearDown(harness.dispose);
          await _startVerification(harness);

          expect(harness.auth.signUpCount, 1);
          expect(harness.auth.sendVerificationCount, 1);
          expect(harness.controller.identityCreated, isTrue);
          expect(harness.controller.emailVerified, isFalse);
          expect(harness.controller.verificationSent, isTrue);
          expect(harness.controller.initialVerificationSent, isTrue);
          expect(harness.controller.canSubmit, isFalse);
          expect(harness.controller.resendRemainingSeconds, 2);
          expect(harness.controller.isResendThrottled, isTrue);
          expect(harness.controller.canResendVerification, isFalse);
          expect(
            harness.transport.requests.where(
              (CoreHttpRequest request) => request.uri.path.contains('sign-up'),
            ),
            isEmpty,
          );

          await harness.controller.submit(signUpValues());
          expect(harness.auth.signUpCount, 1);
          expect(harness.controller.accountCreated, isFalse);

          await harness.controller.resendVerification();
          expect(harness.auth.resendVerificationCount, 0);

          await tester.pump(const Duration(seconds: 1));
          expect(harness.controller.resendRemainingSeconds, 1);
          expect(harness.controller.canResendVerification, isFalse);
          await tester.pump(const Duration(seconds: 1));
          expect(harness.controller.resendRemainingSeconds, 0);
          expect(harness.controller.isResendThrottled, isFalse);
          expect(harness.controller.canResendVerification, isTrue);

          await harness.controller.resendVerification();
          expect(harness.auth.resendVerificationCount, 1);
          expect(harness.controller.resendRemainingSeconds, 2);
          expect(harness.controller.verificationSent, isTrue);
          expect(harness.controller.canSubmit, isFalse);

          await tester.pump(const Duration(seconds: 2));
          expect(harness.controller.canResendVerification, isTrue);
          harness.auth.resendVerificationError = AuthGatewayException(
            AuthGatewayErrorCode.tooManyRequests,
            retryAfterSeconds: 7,
          );
          await harness.controller.resendVerification();
          expect(harness.auth.resendVerificationCount, 2);
          expect(harness.controller.resendIssue, isNull);
          expect(harness.controller.resendRemainingSeconds, 7);
          expect(harness.controller.isResendThrottled, isTrue);
          expect(harness.controller.canResendVerification, isFalse);

          await tester.pump(const Duration(seconds: 7));
          expect(harness.controller.resendRemainingSeconds, 0);
          expect(harness.controller.canResendVerification, isTrue);

          harness.auth.resendVerificationError = AuthGatewayException(
            AuthGatewayErrorCode.network,
          );
          await harness.controller.resendVerification();
          expect(harness.controller.resendIssue?.kind, SignUpIssueKind.network);
          expect(harness.controller.emailVerified, isFalse);
          expect(harness.controller.accountCreated, isFalse);
          expect(harness.controller.canSubmit, isFalse);

          harness.auth.resendVerificationError = null;
          await harness.controller.resendVerification();
          expect(harness.controller.resendIssue, isNull);
          await tester.pump(const Duration(seconds: 2));

          await _verifyEmail(harness);
          expect(harness.controller.canSubmit, isTrue);
          expect(harness.controller.resendRemainingSeconds, 0);
          expect(harness.controller.canResendVerification, isFalse);
          expect(harness.transport.requests, hasLength(1));
        },
      );

      test(
        'verification send failure retries the send without creating a second '
        'identity, and checking verification detects the opened link',
        () async {
          final SignUpTestHarness harness = SignUpTestHarness();
          addTearDown(harness.dispose);
          await _readyForm(harness);
          harness.auth.sendVerificationError = AuthGatewayException(
            AuthGatewayErrorCode.network,
          );

          await harness.controller.submit(signUpValues());
          expect(harness.auth.signUpCount, 1);
          expect(harness.auth.sendVerificationCount, 1);
          expect(harness.controller.identityCreated, isTrue);
          expect(harness.controller.emailVerified, isFalse);
          expect(harness.controller.initialVerificationSent, isFalse);
          expect(
            harness.controller.verificationIssue?.kind,
            SignUpIssueKind.network,
          );
          expect(harness.controller.canSubmit, isFalse);
          expect(harness.controller.canRetrySendVerification, isTrue);
          expect(harness.controller.accountCreated, isFalse);

          harness.auth.sendVerificationError = AuthGatewayException(
            AuthGatewayErrorCode.unknown,
          );
          await harness.controller.retrySendVerification();
          expect(harness.auth.sendVerificationCount, 2);
          expect(harness.auth.signUpCount, 1);
          expect(
            harness.controller.verificationIssue?.kind,
            SignUpIssueKind.verificationFailed,
          );

          harness.auth.sendVerificationError = null;
          await harness.controller.retrySendVerification();
          expect(harness.auth.sendVerificationCount, 3);
          expect(harness.auth.signUpCount, 1);
          expect(harness.controller.initialVerificationSent, isTrue);
          expect(harness.controller.identityCreated, isTrue);
          expect(harness.controller.verificationIssue, isNull);
          expect(harness.controller.canSubmit, isFalse);

          await harness.controller.refreshVerification();
          expect(harness.controller.verificationCheckedUnverified, isTrue);
          expect(harness.controller.emailVerified, isFalse);

          harness.auth.currentIdentityError = AuthGatewayException(
            AuthGatewayErrorCode.network,
          );
          await harness.controller.refreshVerification();
          expect(
            harness.controller.verificationIssue?.kind,
            SignUpIssueKind.network,
          );

          harness.auth.currentIdentityError = null;
          harness.auth.markEmailVerified();
          expect(harness.controller.emailVerified, isTrue);
          expect(harness.controller.verificationCheckedUnverified, isFalse);
          expect(harness.controller.canSubmit, isTrue);
        },
      );

      test(
        'duplicate account is rejected at the Authentication Service and C-002 '
        'conflict without creating an account or personal agent',
        () async {
          final SignUpTestHarness authDuplicate = SignUpTestHarness();
          addTearDown(authDuplicate.dispose);
          await _readyForm(authDuplicate);
          authDuplicate.auth.signUpError = AuthGatewayException(
            AuthGatewayErrorCode.emailAlreadyInUse,
          );
          await authDuplicate.controller.submit(signUpValues());
          expect(
            authDuplicate.controller.credentialIssue?.kind,
            SignUpIssueKind.duplicateAccount,
          );
          expect(authDuplicate.controller.identityCreated, isFalse);
          expect(authDuplicate.controller.accountCreated, isFalse);
          expect(authDuplicate.controller.canSubmit, isTrue);
          expect(
            authDuplicate.transport.requests.where(
              (CoreHttpRequest request) => request.uri.path.contains('sign-up'),
            ),
            isEmpty,
          );

          final SignUpTestHarness coreConflict = SignUpTestHarness();
          addTearDown(coreConflict.dispose);
          await _startVerification(coreConflict);
          await _verifyEmail(coreConflict);
          coreConflict.transport.enqueueJson(409, body: coreErrorBody(409));
          await coreConflict.controller.submit(signUpValues());
          expect(
            coreConflict.controller.accountIssue?.kind,
            SignUpIssueKind.duplicateAccount,
          );
          expect(coreConflict.controller.stage, SignUpStage.form);
          expect(coreConflict.controller.accountCreated, isFalse);
          expect(coreConflict.controller.outcome, isNull);
          expect(coreConflict.sessionManager.isAuthenticated, isFalse);
          expect(
            coreConflict.transport.requests.where(
              (CoreHttpRequest request) =>
                  request.uri.path.endsWith('/auth/sign-up'),
            ),
            hasLength(1),
          );
          expect(
            coreConflict.transport.requests.where(
              (CoreHttpRequest request) =>
                  request.uri.path.contains('personal-agent'),
            ),
            isEmpty,
          );
        },
      );

      test(
        'verified sign-up submits the C-002 assertion, legal acceptance '
        'versions, device metadata, and completes with one personal agent',
        () async {
          final SignUpTestHarness harness = SignUpTestHarness();
          addTearDown(harness.dispose);
          await _readyForm(harness, version: '2.3');
          await harness.controller.submit(signUpValues());
          await _verifyEmail(harness);
          harness.transport.enqueueJson(201, body: signUpResultBody());

          await harness.controller.submit(
            signUpValues(displayName: ' Maya ', locale: ' en-US '),
          );

          expect(harness.auth.assertionStages, <AuthContinuationStage>[
            AuthContinuationStage.signUp,
          ]);
          expect(harness.auth.assertionForceRefresh, <bool>[true]);
          expect(harness.controller.stage, SignUpStage.completed);
          expect(harness.controller.outcome?.account.id, 'acc_1');
          expect(harness.controller.outcome?.personalAgent.id, 'pa_1');
          expect(harness.controller.personalAgent?.id, 'pa_1');
          expect(harness.controller.submitting, isFalse);
          expect(harness.sessionManager.isAuthenticated, isTrue);

          final CoreHttpRequest request = harness.transport.requests.last;
          expect(request.uri.path, endsWith('/auth/sign-up'));
          expect(request.headers['X-Correlation-Id'], 'corr-sign-up-test');
          expect(jsonBodyOf(request), <String, Object?>{
            'identityAssertion': 'assertion:signUp:1',
            'displayName': 'Maya',
            'locale': 'en-US',
            'ageConfirmed': true,
            'legalAcceptances': <Map<String, Object?>>[
              <String, Object?>{
                'documentType': 'terms',
                'documentVersion': '2.3',
              },
              <String, Object?>{
                'documentType': 'privacy',
                'documentVersion': '2.3',
              },
              <String, Object?>{
                'documentType': 'aiDisclosure',
                'documentVersion': '2.3',
              },
            ],
            'deviceLabel': 'Maya Test Phone',
            'platform': 'ios',
          });
          expect(
            harness.transport.requests.where(
              (CoreHttpRequest request) =>
                  request.uri.path.contains('personal-agent'),
            ),
            isEmpty,
          );
        },
      );

      test(
        'provisioning pending retries C-010 without creating a second account '
        'or personal agent (FEAT-001)',
        () async {
          final SignUpTestHarness harness = SignUpTestHarness();
          addTearDown(harness.dispose);
          int signUpCalls = 0;
          int getAgentCalls = 0;
          int postAgentCalls = 0;
          harness.transport.handler =
              (CoreHttpRequest request, int index) async {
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
                  if (getAgentCalls == 1) {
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
          await harness.controller.loadLegalDocuments();
          harness.controller.setAgeChoice(true);
          for (final LegalDocumentType type in LegalDocumentType.values) {
            harness.controller.setLegalAccepted(type, true);
          }
          await harness.controller.submit(signUpValues());
          await _verifyEmail(harness);
          await harness.controller.submit(signUpValues());

          expect(harness.controller.stage, SignUpStage.provisioning);
          expect(harness.controller.accountCreated, isTrue);
          expect(harness.controller.provisioningPending, isTrue);
          expect(harness.controller.personalAgent, isNull);
          expect(harness.controller.outcome, isNull);
          expect(
            harness.controller.provisioningIssue?.kind,
            SignUpIssueKind.serviceUnavailable,
          );
          expect(harness.controller.canRetryProvisioning, isTrue);
          expect(signUpCalls, 1);
          expect(getAgentCalls, 1);
          expect(postAgentCalls, 1);
          expect(harness.sessionManager.isAuthenticated, isTrue);

          await harness.controller.retryProvisioning();

          expect(harness.controller.stage, SignUpStage.completed);
          expect(harness.controller.outcome?.personalAgent.id, 'pa_1');
          expect(harness.controller.provisioningIssue, isNull);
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

      test(
        'C-002 failure keeps the entered form, retries with a fresh assertion, '
        'and prevents a duplicate in-flight submission',
        () async {
          final SignUpTestHarness harness = SignUpTestHarness();
          addTearDown(harness.dispose);
          await _startVerification(harness);
          await _verifyEmail(harness);

          harness.transport.enqueueJson(500, body: coreErrorBody(500));
          await harness.controller.submit(signUpValues());
          expect(harness.controller.stage, SignUpStage.form);
          expect(
            harness.controller.accountIssue?.kind,
            SignUpIssueKind.serviceUnavailable,
          );
          expect(harness.controller.accountCreated, isFalse);
          expect(harness.controller.canSubmit, isTrue);
          expect(harness.sessionManager.isAuthenticated, isFalse);

          final Completer<CoreHttpResponse> gate =
              Completer<CoreHttpResponse>();
          harness.transport.handler = (CoreHttpRequest request, int index) =>
              gate.future;
          final Future<void> first = harness.controller.submit(signUpValues());
          await _waitUntil(
            () =>
                harness.transport.requests
                    .where(
                      (CoreHttpRequest request) =>
                          request.uri.path.endsWith('/auth/sign-up'),
                    )
                    .length ==
                2,
          );
          await harness.controller.submit(signUpValues());
          expect(harness.controller.creatingAccount, isTrue);
          expect(
            harness.transport.requests.where(
              (CoreHttpRequest request) =>
                  request.uri.path.endsWith('/auth/sign-up'),
            ),
            hasLength(2),
          );
          expect(harness.auth.signUpCount, 1);

          gate.complete(jsonResponse(201, body: signUpResultBody()));
          await first;
          expect(harness.controller.stage, SignUpStage.completed);
          expect(harness.auth.assertionStages, <AuthContinuationStage>[
            AuthContinuationStage.signUp,
            AuthContinuationStage.signUp,
          ]);
          expect(
            harness.transport.requests.where(
              (CoreHttpRequest request) =>
                  request.uri.path.endsWith('/auth/sign-up'),
            ),
            hasLength(2),
          );
        },
      );

      test(
        'C-002 error statuses map to inline retry issues without creating an '
        'account',
        () async {
          final SignUpTestHarness harness = SignUpTestHarness();
          addTearDown(harness.dispose);
          await _startVerification(harness);
          await _verifyEmail(harness);

          final List<(int, SignUpIssueKind, int?)> cases =
              <(int, SignUpIssueKind, int?)>[
                (429, SignUpIssueKind.tooManyRequests, 30),
                (401, SignUpIssueKind.identityUnavailable, null),
                (403, SignUpIssueKind.permissionDenied, null),
                (422, SignUpIssueKind.accountCreationFailed, null),
              ];
          for (final (int status, SignUpIssueKind kind, int? retryAfter)
              in cases) {
            harness.transport.enqueueJson(
              status,
              body: coreErrorBody(status, retryAfterSeconds: retryAfter),
            );
            await harness.controller.submit(signUpValues());
            expect(
              harness.controller.accountIssue?.kind,
              kind,
              reason: '$status',
            );
            expect(
              harness.controller.accountIssue?.retryAfterSeconds,
              retryAfter,
            );
            expect(harness.controller.accountCreated, isFalse);
            expect(harness.controller.canSubmit, isTrue);
          }

          harness.transport.handler =
              (CoreHttpRequest request, int index) async {
                throw const CoreTransportException(message: 'offline');
              };
          await harness.controller.submit(signUpValues());
          expect(
            harness.controller.accountIssue?.kind,
            SignUpIssueKind.network,
          );

          harness.transport.handler = null;
          harness.transport.enqueue(
            CoreHttpResponse(
              statusCode: 201,
              headers: const <String, String>{
                'content-type': 'application/json',
              },
              body: '{"unexpected":true}',
            ),
          );
          await harness.controller.submit(signUpValues());
          expect(
            harness.controller.accountIssue?.kind,
            SignUpIssueKind.unexpectedResponse,
          );
          expect(harness.controller.stage, SignUpStage.form);
          expect(
            harness.transport.requests.where(
              (CoreHttpRequest request) =>
                  request.uri.path.endsWith('/auth/sign-up'),
            ),
            hasLength(6),
          );
          expect(harness.controller.accountCreated, isFalse);
        },
      );

      test('credential error stays inline with retry, keeps the form editable, '
          'and creates no account', () async {
        final SignUpTestHarness harness = SignUpTestHarness();
        addTearDown(harness.dispose);
        await _readyForm(harness);
        harness.auth.signUpError = AuthGatewayException(
          AuthGatewayErrorCode.weakPassword,
        );

        await harness.controller.submit(signUpValues());
        expect(
          harness.controller.credentialIssue?.kind,
          SignUpIssueKind.weakPassword,
        );
        expect(harness.controller.identityCreated, isFalse);
        expect(harness.controller.accountCreated, isFalse);
        expect(harness.controller.canSubmit, isTrue);

        harness.controller.clearCredentialIssue();
        expect(harness.controller.credentialIssue, isNull);
        harness.auth.signUpError = null;
        await harness.controller.submit(signUpValues());
        expect(harness.auth.signUpCount, 2);
        expect(harness.auth.sendVerificationCount, 1);
        expect(harness.controller.verificationSent, isTrue);
        expect(harness.controller.accountCreated, isFalse);
        expect(
          harness.transport.requests.where(
            (CoreHttpRequest request) => request.uri.path.contains('sign-up'),
          ),
          isEmpty,
        );
      });

      test(
        'legal documents load through C-007, show retry on failure, and gate '
        'acceptance until loaded',
        () async {
          final SignUpTestHarness harness = SignUpTestHarness();
          addTearDown(harness.dispose);

          harness.transport.enqueueJson(500, body: coreErrorBody(500));
          await harness.controller.loadLegalDocuments();
          expect(harness.controller.legalDocumentsReady, isFalse);
          expect(harness.controller.legalDocumentsError, isTrue);
          harness.controller.setAgeChoice(true);
          harness.controller.setLegalAccepted(LegalDocumentType.terms, true);
          expect(harness.controller.acceptedLegal, isEmpty);
          await harness.controller.submit(signUpValues());
          expect(
            harness.controller.validation?.legalDocumentsUnavailable,
            isTrue,
          );
          expect(harness.auth.signUpCount, 0);

          harness.transport.enqueueJson(
            200,
            body: signUpLegalDocumentsBody(version: '2.0'),
          );
          await harness.controller.loadLegalDocuments();
          expect(harness.controller.legalDocumentsReady, isTrue);
          expect(harness.controller.legalDocumentsError, isFalse);
          expect(
            harness.controller
                .legalDocumentFor(LegalDocumentType.terms)
                ?.version,
            '2.0',
          );
          expect(
            harness.controller.legalDocuments.keys,
            containsAll(LegalDocumentType.values),
          );

          harness.controller.setLegalAccepted(LegalDocumentType.privacy, true);
          expect(harness.controller.acceptedLegal, <LegalDocumentType>{
            LegalDocumentType.privacy,
          });
        },
      );

      test(
        'offline disables verification, legal acceptance, and Create account '
        'while keeping the draft, and reconnecting loads legal documents',
        () async {
          final SignUpTestHarness harness = SignUpTestHarness(
            connection: ConnectionStatus.offline,
            resendCooldownSeconds: 0,
          );
          addTearDown(harness.dispose);

          harness.controller.setAgeChoice(true);
          harness.controller.setLegalAccepted(LegalDocumentType.terms, true);
          await harness.controller.loadLegalDocuments();
          expect(harness.controller.isOffline, isTrue);
          expect(harness.controller.legalDocumentsOffline, isTrue);
          expect(harness.controller.legalDocumentsReady, isFalse);
          expect(harness.controller.acceptedLegal, isEmpty);
          expect(harness.controller.canSubmit, isFalse);

          await harness.controller.submit(signUpValues());
          expect(harness.auth.signUpCount, 0);
          expect(harness.transport.requests, isEmpty);

          harness.transport.enqueueJson(200, body: signUpLegalDocumentsBody());
          harness.connectivity.setStatus(ConnectionStatus.online);
          await _waitUntil(() => harness.controller.legalDocumentsReady);
          expect(harness.controller.isOffline, isFalse);
          expect(harness.controller.legalDocumentsReady, isTrue);
          expect(harness.controller.canSubmit, isTrue);

          for (final LegalDocumentType type in LegalDocumentType.values) {
            harness.controller.setLegalAccepted(type, true);
          }
          await harness.controller.submit(signUpValues());
          expect(harness.auth.signUpCount, 1);
          expect(harness.auth.sendVerificationCount, 1);
          expect(harness.controller.canResendVerification, isTrue);

          harness.connectivity.setStatus(ConnectionStatus.offline);
          expect(harness.controller.canResendVerification, isFalse);
          expect(harness.controller.canCheckVerification, isFalse);
          expect(harness.controller.canSubmit, isFalse);
          await harness.controller.resendVerification();
          await harness.controller.refreshVerification();
          expect(harness.auth.resendVerificationCount, 0);
          expect(harness.auth.currentIdentityCount, 0);

          harness.connectivity.setStatus(ConnectionStatus.online);
          expect(harness.controller.canCheckVerification, isTrue);
          expect(harness.controller.canResendVerification, isTrue);
          expect(harness.controller.identityCreated, isTrue);
          expect(harness.controller.emailVerified, isFalse);
        },
      );
    },
  );
}
