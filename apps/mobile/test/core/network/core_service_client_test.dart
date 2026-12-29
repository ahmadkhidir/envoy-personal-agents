import 'dart:convert';

import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_core_transport.dart';

CoreServiceClient _client(
  FakeCoreTransport transport, {
  CoreSessionManager? sessions,
  String Function()? ids,
}) {
  return CoreServiceClient(
    baseUri: Uri.parse('https://api.test/v1'),
    transport: transport,
    sessionManager: sessions,
    correlationIdGenerator: ids ?? () => 'corr-fixed',
  );
}

CoreSession _session({
  String accessToken = 'access-old',
  String refreshToken = 'refresh-old',
}) {
  return CoreSession(
    accessToken: accessToken,
    refreshToken: refreshToken,
    expiresAt: DateTime.utc(2027, 1, 1),
  );
}

Map<String, Object?> _exportJson() {
  return <String, Object?>{
    'exportedAt': '2026-12-29T09:00:00.000Z',
    'account': <String, Object?>{},
    'personalAgent': <String, Object?>{},
    'ownerProfile': <String, Object?>{},
    'responseDesign': <String, Object?>{},
    'legalAcceptances': <Object?>[],
    'friendships': <Object?>[],
    'friendGroups': <Object?>[],
    'friendGroupMembers': <Object?>[],
    'ownerSessions': <Object?>[],
    'sessionMessages': <Object?>[],
    'friendThreads': <Object?>[],
    'threadParticipants': <Object?>[],
    'threadMessages': <Object?>[],
    'confirmedMemories': <Object?>[],
    'policyRules': <Object?>[],
    'approvals': <Object?>[],
    'connectedAccounts': <Object?>[],
    'connectedActions': <Object?>[],
    'actionLogEntries': <Object?>[],
    'notifications': <Object?>[],
    'safetyReports': <Object?>[],
    'privacyRequests': <Object?>[],
    'paymentMethods': <Object?>[],
    'modelUsageRecords': <Object?>[],
  };
}

Map<String, Object?> _signedInResult({String access = 'access-1'}) {
  return <String, Object?>{
    'status': 'signedIn',
    'accessToken': access,
    'refreshToken': 'refresh-1',
    'expiresAt': '2026-12-30T09:00:00.000Z',
    'session': sessionJson(),
    'account': accountJson(),
    'personalAgent': personalAgentJson(),
  };
}

AccountSignUpRequest _signUpRequest() {
  return const AccountSignUpRequest(
    identityAssertion: 'verified-assertion',
    displayName: 'Maya',
    locale: 'en-US',
    ageConfirmed: true,
    legalAcceptances: <LegalAcceptanceSubmission>[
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
  );
}

void main() {
  group('Core Service request construction', () {
    test('propagates correlation_id, resolves base path/query and attaches bearer token', () async {
      final FakeCoreTransport transport = FakeCoreTransport();
      final CoreSessionManager sessions = CoreSessionManager(
        initialSession: _session(accessToken: 'access-1'),
      );
      addTearDown(sessions.dispose);
      final CoreServiceClient client = _client(
        transport,
        sessions: sessions,
        ids: () => 'corr-${transport.requests.length + 1}',
      );

      transport.enqueueJson(
        200,
        body: <String, Object?>{
          'items': <Object?>[legalDocumentJson()],
        },
      );
      final List<LegalDocument> documents = await client.listLegalDocuments(
        documentType: LegalDocumentType.terms,
      );
      expect(documents.single.documentType, LegalDocumentType.terms);

      final CoreHttpRequest publicRequest = transport.requests.single;
      expect(publicRequest.method, CoreHttpMethod.get);
      expect(
        publicRequest.uri.toString(),
        'https://api.test/v1/legal-documents?documentType=terms',
      );
      expect(publicRequest.headers['X-Correlation-Id'], 'corr-1');
      expect(publicRequest.headers.containsKey('Authorization'), isFalse);

      transport.enqueueJson(
        200,
        body: <String, Object?>{
          'items': <Object?>[
            <String, Object?>{
              'currentDocument': legalDocumentJson(),
              'requiresAcceptance': false,
            },
          ],
        },
      );
      await client.listLegalAcceptances();
      final CoreHttpRequest protectedRequest = transport.requests.last;
      expect(protectedRequest.uri.path, '/v1/account/legal-acceptances');
      expect(protectedRequest.headers['X-Correlation-Id'], 'corr-2');
      expect(protectedRequest.headers['Authorization'], 'Bearer access-1');
    });

    test(
      'creates an account with the C-002 body and establishes the session',
      () async {
        final FakeCoreTransport transport = FakeCoreTransport();
        final CoreSessionManager sessions = CoreSessionManager();
        addTearDown(sessions.dispose);
        final List<CoreSessionChange> changes = <CoreSessionChange>[];
        sessions.changes.listen(changes.add);
        final CoreServiceClient client = _client(transport, sessions: sessions);

        transport.enqueueJson(201, body: signUpResultJson(includeAgent: false));
        final SignUpResult result = await client.createAccount(
          _signUpRequest(),
        );

        expect(result.personalAgent, isNull);
        expect(result.account.email, 'maya@example.com');
        final CoreHttpRequest request = transport.requests.single;
        expect(request.method, CoreHttpMethod.post);
        expect(request.uri.path, '/v1/auth/sign-up');
        expect(request.headers.containsKey('Authorization'), isFalse);
        final Map<String, Object?> body = jsonBodyOf(request);
        expect(body['identityAssertion'], 'verified-assertion');
        expect(body['ageConfirmed'], isTrue);
        expect(body['platform'], 'ios');
        expect(body['legalAcceptances'], hasLength(3));
        expect(sessions.isAuthenticated, isTrue);
        expect(sessions.accessToken, 'access-1');
        expect(sessions.refreshToken, 'refresh-1');
        expect(changes.single.kind, CoreSessionChangeKind.established);
      },
    );

    test('sign-in gate states do not establish a session until continuation is signedIn', () async {
      final FakeCoreTransport transport = FakeCoreTransport();
      final CoreSessionManager sessions = CoreSessionManager();
      addTearDown(sessions.dispose);
      final CoreServiceClient client = _client(transport, sessions: sessions);

      transport.enqueueJson(
        200,
        body: <String, Object?>{
          'status': 'mfaRequired',
          'mfaChallengeId': 'mfa_1',
        },
      );
      final SignInResult mfa = await client.signIn(
        const SignInRequest(
          identityAssertion: 'assertion',
          deviceLabel: 'Maya iPhone',
          platform: Platform.ios,
        ),
      );
      expect(mfa.status, SignInStatus.mfaRequired);
      expect(sessions.isAuthenticated, isFalse);

      transport.enqueueJson(200, body: _signedInResult());
      final SignInResult signedIn = await client.continueSignIn(
        const MfaSignInContinuation(mfaChallengeId: 'mfa_1', code: '123456'),
      );
      expect(signedIn.status, SignInStatus.signedIn);
      expect(sessions.isAuthenticated, isTrue);
      expect(sessions.accessToken, 'access-1');
      final CoreHttpRequest continuation = transport.requests.last;
      expect(continuation.uri.path, '/v1/auth/sign-in/continuation');
      expect(continuation.headers.containsKey('Authorization'), isFalse);
      expect(jsonBodyOf(continuation), <String, Object?>{
        'step': 'mfa',
        'mfaChallengeId': 'mfa_1',
        'code': '123456',
      });
    });

    test('builds C-004 legal reacceptance and reactivation bodies', () {
      expect(
        const LegalReacceptanceSignInContinuation(
          reacceptanceToken: 're_1',
          documentType: LegalDocumentType.privacy,
          documentVersion: '2.0',
        ).toJson(),
        <String, Object?>{
          'step': 'legalReacceptance',
          'reacceptanceToken': 're_1',
          'documentType': 'privacy',
          'documentVersion': '2.0',
        },
      );
      expect(
        const ReactivationSignInContinuation(reactivationToken: 'react_1')
            .toJson(),
        <String, Object?>{
          'step': 'reactivation',
          'reactivationToken': 'react_1',
        },
      );
    });
  });

  group('C-006 session rotation and revocation', () {
    test(
      'rotates once on 401 and retries with the rotated bearer token',
      () async {
        final FakeCoreTransport transport = FakeCoreTransport();
        final CoreSessionManager sessions = CoreSessionManager(
          initialSession: _session(),
        );
        addTearDown(sessions.dispose);
        final List<CoreSessionChange> changes = <CoreSessionChange>[];
        sessions.changes.listen(changes.add);
        final CoreServiceClient client = _client(
          transport,
          sessions: sessions,
          ids: () => 'corr-${transport.requests.length + 1}',
        );

        transport.enqueueJson(
          401,
          body: errorJson(code: 'session_expired', correlationId: 'corr-1'),
        );
        transport.enqueueJson(
          200,
          body: <String, Object?>{
            'accessToken': 'access-new',
            'refreshToken': 'refresh-new',
            'expiresAt': '2026-12-30T09:00:00.000Z',
            'session': sessionJson(),
          },
        );
        transport.enqueueJson(200, body: accountJson());

        final AccountView account = await client.getAccount();
        expect(account.id, 'acc_1');
        expect(sessions.accessToken, 'access-new');
        expect(sessions.refreshToken, 'refresh-new');
        expect(
          changes.map((CoreSessionChange change) => change.kind),
          <CoreSessionChangeKind>[CoreSessionChangeKind.rotated],
        );
        expect(transport.requests, hasLength(3));
        final CoreHttpRequest original = transport.requests[0];
        final CoreHttpRequest rotation = transport.requests[1];
        final CoreHttpRequest retry = transport.requests[2];
        expect(rotation.method, CoreHttpMethod.post);
        expect(rotation.uri.path, '/v1/auth/session');
        expect(rotation.headers.containsKey('Authorization'), isFalse);
        expect(jsonBodyOf(rotation), <String, Object?>{
          'refreshToken': 'refresh-old',
        });
        expect(rotation.headers['X-Correlation-Id'], 'corr-2');
        expect(
          retry.headers['X-Correlation-Id'],
          original.headers['X-Correlation-Id'],
        );
        expect(retry.headers['Authorization'], 'Bearer access-new');
      },
    );

    test('shares one rotation across concurrent 401 responses', () async {
      final FakeCoreTransport transport = FakeCoreTransport();
      final CoreSessionManager sessions = CoreSessionManager(
        initialSession: _session(),
      );
      addTearDown(sessions.dispose);
      final CoreServiceClient client = _client(transport, sessions: sessions);
      var rotations = 0;

      transport.handler = (CoreHttpRequest request, int index) async {
        if (request.uri.path == '/v1/auth/session') {
          rotations++;
          return CoreHttpResponse(
            statusCode: 200,
            body: jsonEncode(<String, Object?>{
              'accessToken': 'access-new',
              'refreshToken': 'refresh-new',
              'expiresAt': '2026-12-30T09:00:00.000Z',
              'session': sessionJson(),
            }),
          );
        }
        if (request.headers['Authorization'] == 'Bearer access-old') {
          return CoreHttpResponse(
            statusCode: 401,
            body: jsonEncode(errorJson(code: 'session_expired')),
          );
        }
        expect(request.headers['Authorization'], 'Bearer access-new');
        final String body = request.uri.path == '/v1/account'
            ? jsonEncode(accountJson())
            : jsonEncode(ownerProfileJson());
        return CoreHttpResponse(statusCode: 200, body: body);
      };

      final List<Object?> results = await Future.wait<Object?>(
        <Future<Object?>>[client.getAccount(), client.getOwnerProfile()],
      );
      expect(results, hasLength(2));
      expect(rotations, 1);
      expect(
        transport.requests.where(
          (CoreHttpRequest request) => request.uri.path == '/v1/auth/session',
        ),
        hasLength(1),
      );
      expect(sessions.accessToken, 'access-new');
    });

    test(
      'rejected rotation ends the session and reports sessionEnded',
      () async {
        final FakeCoreTransport transport = FakeCoreTransport();
        final CoreSessionManager sessions = CoreSessionManager(
          initialSession: _session(),
        );
        addTearDown(sessions.dispose);
        final List<CoreSessionChange> changes = <CoreSessionChange>[];
        sessions.changes.listen(changes.add);
        final CoreServiceClient client = _client(transport, sessions: sessions);
        transport.enqueueJson(401, body: errorJson(code: 'session_expired'));
        transport.enqueueJson(
          401,
          body: errorJson(code: 'refresh_revoked', correlationId: 'rot-corr'),
        );

        await expectLater(
          client.getAccount(),
          throwsA(
            isA<CoreApiException>()
                .having((CoreApiException e) => e.statusCode, 'status', 401)
                .having(
                  (CoreApiException e) => e.code,
                  'code',
                  'refresh_revoked',
                )
                .having((CoreApiException e) => e.sessionEnded, 'ended', isTrue)
                .having(
                  (CoreApiException e) => e.correlationId,
                  'correlation',
                  'rot-corr',
                ),
          ),
        );
        expect(sessions.isAuthenticated, isFalse);
        expect(changes.single.kind, CoreSessionChangeKind.revoked);
        expect(changes.single.reason, CoreSessionEndReason.rotationRejected);
      },
    );

    test('second 401 after rotation revokes the session', () async {
      final FakeCoreTransport transport = FakeCoreTransport();
      final CoreSessionManager sessions = CoreSessionManager(
        initialSession: _session(),
      );
      addTearDown(sessions.dispose);
      final List<CoreSessionChange> changes = <CoreSessionChange>[];
      sessions.changes.listen(changes.add);
      final CoreServiceClient client = _client(transport, sessions: sessions);
      transport.enqueueJson(401, body: errorJson(code: 'session_expired'));
      transport.enqueueJson(
        200,
        body: <String, Object?>{
          'accessToken': 'access-new',
          'refreshToken': 'refresh-new',
          'expiresAt': '2026-12-30T09:00:00.000Z',
          'session': sessionJson(),
        },
      );
      transport.enqueueJson(401, body: errorJson(code: 'session_revoked'));

      await expectLater(
        client.getAccount(),
        throwsA(
          isA<CoreApiException>()
              .having((CoreApiException e) => e.code, 'code', 'session_revoked')
              .having((CoreApiException e) => e.sessionEnded, 'ended', isTrue),
        ),
      );
      expect(sessions.isAuthenticated, isFalse);
      expect(
        changes.map((CoreSessionChange change) => change.kind),
        <CoreSessionChangeKind>[
          CoreSessionChangeKind.rotated,
          CoreSessionChangeKind.revoked,
        ],
      );
      expect(changes.last.reason, CoreSessionEndReason.expired);
    });

    test(
      'protected call without a local session fails before transport',
      () async {
        final FakeCoreTransport transport = FakeCoreTransport();
        final CoreSessionManager sessions = CoreSessionManager();
        addTearDown(sessions.dispose);
        final CoreServiceClient client = _client(transport, sessions: sessions);

        await expectLater(
          client.getAccount(),
          throwsA(
            isA<CoreApiException>()
                .having((CoreApiException e) => e.isUnauthorized, '401', isTrue)
                .having(
                  (CoreApiException e) => e.code,
                  'code',
                  'sessionRequired',
                )
                .having(
                  (CoreApiException e) => e.sessionEnded,
                  'ended',
                  isTrue,
                ),
          ),
        );
        expect(transport.requests, isEmpty);
      },
    );

    test('public endpoint 401 leaves an existing session alone', () async {
      final FakeCoreTransport transport = FakeCoreTransport();
      final CoreSessionManager sessions = CoreSessionManager(
        initialSession: _session(),
      );
      addTearDown(sessions.dispose);
      final CoreServiceClient client = _client(transport, sessions: sessions);
      transport.enqueueJson(
        401,
        body: errorJson(code: 'invalid_assertion', correlationId: 'corr-fixed'),
      );

      await expectLater(
        client.signIn(
          const SignInRequest(
            identityAssertion: 'bad',
            deviceLabel: 'Maya iPhone',
            platform: Platform.ios,
          ),
        ),
        throwsA(
          isA<CoreApiException>()
              .having((CoreApiException e) => e.statusCode, 'status', 401)
              .having((CoreApiException e) => e.sessionEnded, 'ended', isFalse)
              .having(
                (CoreApiException e) => e.correlationId,
                'correlation',
                'corr-fixed',
              ),
        ),
      );
      expect(sessions.isAuthenticated, isTrue);
      expect(sessions.accessToken, 'access-old');
      expect(transport.requests, hasLength(1));
    });

    test(
      'signOut sends DELETE with optional device id and clears session',
      () async {
        final FakeCoreTransport transport = FakeCoreTransport();
        final CoreSessionManager sessions = CoreSessionManager(
          initialSession: _session(),
        );
        addTearDown(sessions.dispose);
        final List<CoreSessionChange> changes = <CoreSessionChange>[];
        sessions.changes.listen(changes.add);
        final CoreServiceClient client = _client(transport, sessions: sessions);
        transport.enqueue(CoreHttpResponse(statusCode: 204));

        await client.signOut(deviceRegistrationId: 'dev_1');
        final CoreHttpRequest request = transport.requests.single;
        expect(request.method, CoreHttpMethod.delete);
        expect(request.uri.path, '/v1/auth/session');
        expect(request.headers['Authorization'], 'Bearer access-old');
        expect(jsonBodyOf(request), <String, Object?>{
          'deviceRegistrationId': 'dev_1',
        });
        expect(sessions.isAuthenticated, isFalse);
        expect(changes.single.reason, CoreSessionEndReason.signedOut);
      },
    );

    test(
      'recovery, deactivation, and deletion clear the local session',
      () async {
        final FakeCoreTransport transport = FakeCoreTransport();
        final CoreSessionManager sessions = CoreSessionManager(
          initialSession: _session(),
        );
        addTearDown(sessions.dispose);
        final List<CoreSessionChange> changes = <CoreSessionChange>[];
        sessions.changes.listen(changes.add);
        final CoreServiceClient client = _client(transport, sessions: sessions);

        transport.enqueue(CoreHttpResponse(statusCode: 204));
        await client.completeAccountRecovery(
          const AccountRecoveryRequest(identityAssertion: 'fresh-assertion'),
        );
        expect(jsonBodyOf(transport.requests.last), <String, Object?>{
          'identityAssertion': 'fresh-assertion',
        });
        expect(
          transport.requests.last.headers.containsKey('Authorization'),
          isFalse,
        );
        expect(sessions.isAuthenticated, isFalse);
        expect(changes.last.reason, CoreSessionEndReason.recoveryCompleted);

        sessions.establish(_session());
        transport.enqueueJson(200, body: accountJson(status: 'deactivated'));
        final AccountView deactivated = await client.deactivateAccount();
        expect(deactivated.status, AccountStatus.deactivated);
        expect(sessions.isAuthenticated, isFalse);
        expect(changes.last.reason, CoreSessionEndReason.accountDeactivated);

        sessions.establish(_session());
        transport.enqueue(CoreHttpResponse(statusCode: 204));
        await client.deleteAccount();
        expect(sessions.isAuthenticated, isFalse);
        expect(changes.last.reason, CoreSessionEndReason.accountDeleted);
      },
    );

    test('explicit rotateSession updates the session or revokes a rejected refresh', () async {
      final FakeCoreTransport transport = FakeCoreTransport();
      final CoreSessionManager sessions = CoreSessionManager();
      addTearDown(sessions.dispose);
      final CoreServiceClient client = _client(transport, sessions: sessions);
      transport.enqueueJson(
        200,
        body: <String, Object?>{
          'accessToken': 'access-1',
          'refreshToken': 'refresh-1',
          'expiresAt': '2026-12-30T09:00:00.000Z',
          'session': sessionJson(),
        },
      );
      final SessionCredentials credentials = await client.rotateSession(
        refreshToken: 'refresh-0',
      );
      expect(credentials.accessToken, 'access-1');
      expect(sessions.isAuthenticated, isTrue);
      expect(jsonBodyOf(transport.requests.last), <String, Object?>{
        'refreshToken': 'refresh-0',
      });

      transport.enqueueJson(401, body: errorJson(code: 'refresh_revoked'));
      await expectLater(
        client.rotateSession(),
        throwsA(
          isA<CoreApiException>()
              .having((CoreApiException e) => e.code, 'code', 'refresh_revoked')
              .having((CoreApiException e) => e.sessionEnded, 'ended', isTrue),
        ),
      );
      expect(sessions.isAuthenticated, isFalse);
    });
  });

  group('Error and protocol handling', () {
    test(
      'maps 403, 409, 422, 429, and 5xx to typed CoreApiException',
      () async {
        final List<
          ({int status, bool Function(CoreApiException) check, int? retryAfter})
        >
        cases =
            <
              ({
                int status,
                bool Function(CoreApiException) check,
                int? retryAfter,
              })
            >[
              (status: 403, check: (e) => e.isForbidden, retryAfter: null),
              (status: 409, check: (e) => e.isConflict, retryAfter: null),
              (status: 422, check: (e) => e.isUnprocessable, retryAfter: null),
              (
                status: 429,
                check: (e) => e.isThrottled && e.isRetryable,
                retryAfter: 45,
              ),
              (
                status: 500,
                check: (e) => e.isServerError && e.isRetryable,
                retryAfter: null,
              ),
              (
                status: 503,
                check: (e) => e.isServerError && e.isRetryable,
                retryAfter: null,
              ),
            ];
        for (final item in cases) {
          final FakeCoreTransport transport = FakeCoreTransport();
          final CoreSessionManager sessions = CoreSessionManager(
            initialSession: _session(accessToken: 'access-keep'),
          );
          addTearDown(sessions.dispose);
          final CoreServiceClient client = _client(
            transport,
            sessions: sessions,
            ids: () => 'corr-error',
          );
          transport.enqueueJson(
            item.status,
            body: errorJson(
              code: 'status_${item.status}',
              retryAfterSeconds: item.retryAfter,
            ),
          );
          await expectLater(
            client.getAccount(),
            throwsA(
              isA<CoreApiException>()
                  .having(
                    (CoreApiException e) => e.statusCode,
                    'status',
                    item.status,
                  )
                  .having(item.check, 'classification', isTrue)
                  .having(
                    (CoreApiException e) => e.retryAfterSeconds,
                    'retryAfter',
                    item.retryAfter,
                  )
                  .having(
                    (CoreApiException e) => e.correlationId,
                    'correlation fallback',
                    'corr-error',
                  )
                  .having(
                    (CoreApiException e) => e.sessionEnded,
                    'ended',
                    isFalse,
                  ),
            ),
          );
          expect(sessions.isAuthenticated, isTrue);
        }
      },
    );

    test(
      'rejects malformed error payloads and malformed success payloads',
      () async {
        final FakeCoreTransport transport = FakeCoreTransport();
        final CoreSessionManager sessions = CoreSessionManager(
          initialSession: _session(),
        );
        addTearDown(sessions.dispose);
        final CoreServiceClient client = _client(
          transport,
          sessions: sessions,
          ids: () => 'corr-bad',
        );

        transport.enqueue(CoreHttpResponse(statusCode: 500, body: 'not json'));
        await expectLater(
          client.getAccount(),
          throwsA(
            isA<CoreProtocolException>()
                .having(
                  (CoreProtocolException e) => e.statusCode,
                  'status',
                  500,
                )
                .having(
                  (CoreProtocolException e) => e.correlationId,
                  'corr',
                  'corr-bad',
                ),
          ),
        );

        transport.enqueueJson(500, body: <String, Object?>{'code': 'only'});
        await expectLater(
          client.getAccount(),
          throwsA(
            isA<CoreProtocolException>().having(
              (CoreProtocolException e) => e.issues.single.path,
              'path',
              'error.message',
            ),
          ),
        );

        transport.enqueueJson(
          200,
          body: <String, Object?>{
            ...accountJson(),
            'externalSubjectId': 'never-render',
          },
        );
        await expectLater(
          client.getAccount(),
          throwsA(
            isA<CoreProtocolException>()
                .having(
                  (CoreProtocolException e) => e.contractId,
                  'cid',
                  'C-011',
                )
                .having(
                  (CoreProtocolException e) => e.issues.single.path,
                  'path',
                  'account.externalSubjectId',
                ),
          ),
        );
      },
    );

    test('requires HTTPS base URI and releases transport on close', () async {
      final FakeCoreTransport transport = FakeCoreTransport();
      expect(
        () => CoreServiceClient(
          baseUri: Uri.parse('http://api.test/v1'),
          transport: transport,
        ),
        throwsArgumentError,
      );
      final CoreSessionManager sessions = CoreSessionManager();
      addTearDown(sessions.dispose);
      final CoreServiceClient client = _client(transport, sessions: sessions);
      await client.close();
      expect(transport.closed, isTrue);
    });
  });

  group('C-017 privacy export download', () {
    test(
      'requires the FEAT-014 attachment filename and returns the typed export',
      () async {
        final FakeCoreTransport transport = FakeCoreTransport();
        final CoreSessionManager sessions = CoreSessionManager(
          initialSession: _session(),
        );
        addTearDown(sessions.dispose);
        final CoreServiceClient client = _client(transport, sessions: sessions);

        transport.enqueueJson(200, body: _exportJson());
        await expectLater(
          client.downloadPrivacyExport('pr_1'),
          throwsA(
            isA<CoreProtocolException>().having(
              (CoreProtocolException e) => e.contractId,
              'contract',
              'C-017',
            ),
          ),
        );

        transport.enqueueJson(
          200,
          body: _exportJson(),
          headers: <String, String>{
            'Content-Disposition': 'attachment; filename="wrong.json"',
          },
        );
        await expectLater(
          client.downloadPrivacyExport('pr_1'),
          throwsA(isA<CoreProtocolException>()),
        );

        transport.enqueueJson(
          200,
          body: _exportJson(),
          headers: <String, String>{
            'Content-Disposition':
                'attachment; filename="envoy-export-pr_1.json"',
          },
        );
        final PrivacyExportDownload download = await client
            .downloadPrivacyExport('pr_1');
        expect(download.fileName, 'envoy-export-pr_1.json');
        expect(download.export.exportedAt.isUtc, isTrue);
        expect(
          transport.requests.last.uri.path,
          '/v1/account/privacy-requests/pr_1/export',
        );
      },
    );
  });
}

/// OwnerProfile fixture referenced by the concurrency test.
Map<String, Object?> ownerProfileJson() {
  return <String, Object?>{
    'id': 'op_1',
    'accountId': 'acc_1',
    'availabilityText': 'Weeknights',
    'preferencesText': '',
    'boundariesText': '',
    'createdAt': '2026-12-29T09:00:00.000Z',
    'updatedAt': '2026-12-29T09:00:00.000Z',
  };
}
