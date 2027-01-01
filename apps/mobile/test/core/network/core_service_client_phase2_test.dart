import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_core_transport.dart';

typedef _Invoke = Future<Object?> Function(CoreServiceClient client);

typedef _EndpointCase = ({
  String label,
  CoreHttpMethod method,
  String path,
  Map<String, String> query,
  Map<String, Object?>? body,
  bool authenticated,
  int status,
  Object? response,
  _Invoke invoke,
});

CoreServiceClient _client(
  FakeCoreTransport transport,
  CoreSessionManager sessions, {
  String Function()? ids,
}) {
  return CoreServiceClient(
    baseUri: Uri.parse('https://api.test/v1'),
    transport: transport,
    sessionManager: sessions,
    correlationIdGenerator: ids ?? () => 'corr-phase2',
  );
}

CoreSession _session({
  String accessToken = 'access-1',
  String refreshToken = 'refresh-1',
}) {
  return CoreSession(
    accessToken: accessToken,
    refreshToken: refreshToken,
    expiresAt: DateTime.utc(2027, 1, 1),
  );
}

const Map<String, String> _noQuery = <String, String>{};

void main() {
  final List<_EndpointCase> cases = <_EndpointCase>[
    (
      label: 'C-025 listOwnerSessions',
      method: CoreHttpMethod.get,
      path: '/v1/owner-sessions',
      query: _noQuery,
      body: null,
      authenticated: true,
      status: 200,
      response: <String, Object?>{
        'items': <Object?>[ownerSessionJson()],
      },
      invoke: (client) => client.listOwnerSessions(),
    ),
    (
      label: 'C-025 createOwnerSession',
      method: CoreHttpMethod.post,
      path: '/v1/owner-sessions',
      query: _noQuery,
      body: <String, Object?>{'title': 'Weekend plans'},
      authenticated: true,
      status: 201,
      response: ownerSessionJson(),
      invoke: (client) => client.createOwnerSession(
        const OwnerSessionCreateRequest(title: 'Weekend plans'),
      ),
    ),
    (
      label: 'C-026 getOwnerSession',
      method: CoreHttpMethod.get,
      path: '/v1/owner-sessions/os_1',
      query: _noQuery,
      body: null,
      authenticated: true,
      status: 200,
      response: ownerSessionJson(),
      invoke: (client) => client.getOwnerSession('os_1'),
    ),
    (
      label: 'C-026 renameOwnerSession',
      method: CoreHttpMethod.patch,
      path: '/v1/owner-sessions/os_1',
      query: _noQuery,
      body: <String, Object?>{'title': 'Saturday dinner'},
      authenticated: true,
      status: 200,
      response: ownerSessionJson(title: 'Saturday dinner'),
      invoke: (client) => client.renameOwnerSession(
        'os_1',
        const OwnerSessionRenameRequest(title: 'Saturday dinner'),
      ),
    ),
    (
      label: 'C-026 deleteOwnerSession',
      method: CoreHttpMethod.delete,
      path: '/v1/owner-sessions/os_1',
      query: _noQuery,
      body: null,
      authenticated: true,
      status: 200,
      response: ownerSessionJson(
        status: 'deleted',
        deletedAt: '2026-12-29T10:00:00.000Z',
      ),
      invoke: (client) => client.deleteOwnerSession('os_1'),
    ),
    (
      label: 'C-027 listOwnerSessionMessages',
      method: CoreHttpMethod.get,
      path: '/v1/owner-sessions/os_1/messages',
      query: <String, String>{
        'q': 'dinner',
        'cursor': 'cursor-1',
        'limit': '20',
      },
      body: null,
      authenticated: true,
      status: 200,
      response: <String, Object?>{
        'items': <Object?>[sessionMessageJson()],
        'nextCursor': 'cursor-2',
      },
      invoke: (client) => client.listOwnerSessionMessages(
        'os_1',
        q: 'dinner',
        cursor: 'cursor-1',
        limit: 20,
      ),
    ),
    (
      label: 'C-027 submitOwnerSessionMessage',
      method: CoreHttpMethod.post,
      path: '/v1/owner-sessions/os_1/messages',
      query: _noQuery,
      body: <String, Object?>{'body': 'Plan a dinner for Saturday.'},
      authenticated: true,
      status: 201,
      response: sessionTurnResultJson(),
      invoke: (client) => client.submitOwnerSessionMessage(
        'os_1',
        const OwnerSessionMessageRequest(body: 'Plan a dinner for Saturday.'),
      ),
    ),
    (
      label: 'C-035 listPolicyRules',
      method: CoreHttpMethod.get,
      path: '/v1/policy-rules',
      query: _noQuery,
      body: null,
      authenticated: true,
      status: 200,
      response: <String, Object?>{
        'items': <Object?>[policyRuleJson()],
      },
      invoke: (client) => client.listPolicyRules(),
    ),
    (
      label: 'C-035 createPolicyRule',
      method: CoreHttpMethod.post,
      path: '/v1/policy-rules',
      query: _noQuery,
      body: <String, Object?>{
        'actionCategory': 'messaging',
        'scopeType': 'allFriends',
        'effect': 'allow',
      },
      authenticated: true,
      status: 201,
      response: policyRuleJson(),
      invoke: (client) => client.createPolicyRule(
        const PolicyRuleCreateRequest(
          actionCategory: PolicyActionCategory.messaging,
          scopeType: PolicyScopeType.allFriends,
          effect: PolicyEffect.allow,
        ),
      ),
    ),
    (
      label: 'C-036 validatePolicyRule',
      method: CoreHttpMethod.post,
      path: '/v1/policy-rules/validation',
      query: _noQuery,
      body: <String, Object?>{
        'actionCategory': 'scheduling',
        'scopeType': 'friend',
        'scopeAccountId': 'acc_2',
        'effect': 'deny',
      },
      authenticated: true,
      status: 200,
      response: policyRuleValidationJson(),
      invoke: (client) => client.validatePolicyRule(
        const PolicyRuleValidationRequest(
          actionCategory: PolicyActionCategory.scheduling,
          scopeType: PolicyScopeType.friend,
          scopeAccountId: 'acc_2',
          effect: PolicyEffect.deny,
        ),
      ),
    ),
    (
      label: 'C-037 updatePolicyRule',
      method: CoreHttpMethod.patch,
      path: '/v1/policy-rules/pr_1',
      query: _noQuery,
      body: <String, Object?>{'effect': 'deny'},
      authenticated: true,
      status: 200,
      response: policyRuleJson(effect: 'deny'),
      invoke: (client) => client.updatePolicyRule(
        'pr_1',
        const PolicyRuleUpdateRequest(effect: PolicyEffect.deny),
      ),
    ),
    (
      label: 'C-037 deletePolicyRule',
      method: CoreHttpMethod.delete,
      path: '/v1/policy-rules/pr_1',
      query: _noQuery,
      body: null,
      authenticated: true,
      status: 204,
      response: null,
      invoke: (client) => client.deletePolicyRule('pr_1'),
    ),
    (
      label: 'C-038 getResponseDesign',
      method: CoreHttpMethod.get,
      path: '/v1/response-design',
      query: _noQuery,
      body: null,
      authenticated: true,
      status: 200,
      response: responseDesignJson(),
      invoke: (client) => client.getResponseDesign(),
    ),
    (
      label: 'C-038 updateResponseDesign',
      method: CoreHttpMethod.put,
      path: '/v1/response-design',
      query: _noQuery,
      body: <String, Object?>{
        'instructionText': 'Keep replies short and concrete.',
      },
      authenticated: true,
      status: 200,
      response: responseDesignJson(),
      invoke: (client) => client.updateResponseDesign(
        const ResponseDesignUpdateRequest(
          instructionText: 'Keep replies short and concrete.',
        ),
      ),
    ),
    (
      label: 'C-043 listMemories',
      method: CoreHttpMethod.get,
      path: '/v1/memories',
      query: <String, String>{'status': 'active'},
      body: null,
      authenticated: true,
      status: 200,
      response: <String, Object?>{
        'items': <Object?>[confirmedMemoryJson()],
      },
      invoke: (client) =>
          client.listMemories(status: ConfirmedMemoryStatus.active),
    ),
    (
      label: 'C-043 createMemory',
      method: CoreHttpMethod.post,
      path: '/v1/memories',
      query: _noQuery,
      body: <String, Object?>{
        'label': 'Dinner preference',
        'detailText': 'Prefers vegetarian restaurants.',
        'sourceOwnerSessionId': 'os_1',
      },
      authenticated: true,
      status: 201,
      response: confirmedMemoryJson(),
      invoke: (client) => client.createMemory(
        const ConfirmedMemoryCreateRequest(
          label: 'Dinner preference',
          detailText: 'Prefers vegetarian restaurants.',
          sourceOwnerSessionId: 'os_1',
        ),
      ),
    ),
    (
      label: 'C-044 updateMemory',
      method: CoreHttpMethod.patch,
      path: '/v1/memories/cm_1',
      query: _noQuery,
      body: <String, Object?>{'label': 'Preferred dinner'},
      authenticated: true,
      status: 200,
      response: confirmedMemoryJson(label: 'Preferred dinner'),
      invoke: (client) => client.updateMemory(
        'cm_1',
        const ConfirmedMemoryUpdateRequest(label: 'Preferred dinner'),
      ),
    ),
    (
      label: 'C-044 deleteMemory',
      method: CoreHttpMethod.delete,
      path: '/v1/memories/cm_1',
      query: _noQuery,
      body: null,
      authenticated: true,
      status: 200,
      response: confirmedMemoryJson(
        status: 'deleted',
        deletedAt: '2026-12-29T10:00:00.000Z',
      ),
      invoke: (client) => client.deleteMemory('cm_1'),
    ),
    (
      label: 'C-045 listApprovals',
      method: CoreHttpMethod.get,
      path: '/v1/approvals',
      query: <String, String>{'status': 'pending'},
      body: null,
      authenticated: true,
      status: 200,
      response: approvalPageJson(),
      invoke: (client) =>
          client.listApprovals(status: ApprovalRequestStatus.pending),
    ),
    (
      label: 'C-046 getApproval',
      method: CoreHttpMethod.get,
      path: '/v1/approvals/ar_1',
      query: _noQuery,
      body: null,
      authenticated: true,
      status: 200,
      response: approvalRequestViewJson(),
      invoke: (client) => client.getApproval('ar_1'),
    ),
    (
      label: 'C-046 decideApproval',
      method: CoreHttpMethod.patch,
      path: '/v1/approvals/ar_1',
      query: _noQuery,
      body: <String, Object?>{'decision': 'approve'},
      authenticated: true,
      status: 200,
      response: approvalDecisionResultJson(),
      invoke: (client) => client.decideApproval(
        'ar_1',
        const ApprovalDecisionRequest(decision: ApprovalDecision.approve),
      ),
    ),
  ];

  group('Phase 2 Core Service endpoints', () {
    for (final _EndpointCase item in cases) {
      test('${item.label}: ${item.method.wire} ${item.path}', () async {
        final FakeCoreTransport transport = FakeCoreTransport();
        final CoreSessionManager sessions = CoreSessionManager(
          initialSession: _session(),
        );
        addTearDown(sessions.dispose);
        final CoreServiceClient client = _client(transport, sessions);
        transport.enqueueJson(item.status, body: item.response);

        await item.invoke(client);

        final CoreHttpRequest request = transport.requests.single;
        expect(request.method, item.method);
        expect(request.uri.path, item.path);
        expect(request.uri.queryParameters, item.query);
        expect(request.headers['X-Correlation-Id'], 'corr-phase2');
        if (item.authenticated) {
          expect(request.headers['Authorization'], 'Bearer access-1');
        } else {
          expect(request.headers.containsKey('Authorization'), isFalse);
        }
        if (item.body == null) {
          expect(request.body, isNull);
        } else {
          expect(jsonBodyOf(request), item.body);
        }
        await client.close();
      });
    }

    test(
      'createOwnerSession omits the body when title is not supplied',
      () async {
        final FakeCoreTransport transport = FakeCoreTransport();
        final CoreSessionManager sessions = CoreSessionManager(
          initialSession: _session(),
        );
        addTearDown(sessions.dispose);
        final CoreServiceClient client = _client(transport, sessions);
        transport.enqueueJson(201, body: ownerSessionJson());

        await client.createOwnerSession(const OwnerSessionCreateRequest());

        expect(transport.requests.single.body, isNull);
        await client.close();
      },
    );

    test('decodes typed Phase 2 response models', () async {
      final FakeCoreTransport transport = FakeCoreTransport();
      final CoreSessionManager sessions = CoreSessionManager(
        initialSession: _session(),
      );
      addTearDown(sessions.dispose);
      final CoreServiceClient client = _client(transport, sessions);

      transport.enqueueJson(
        201,
        body: sessionTurnResultJson(
          memoryProposal: memoryProposalJson(),
          friendThreadProposal: friendThreadProposalJson(),
        ),
      );
      final SessionTurnResult turn = await client.submitOwnerSessionMessage(
        'os_1',
        const OwnerSessionMessageRequest(body: 'Remember this.'),
      );
      expect(turn.status, SessionTurnStatus.completed);
      expect(turn.memoryProposal?.label, 'Dinner preference');
      expect(turn.friendThreadProposal?.proposalId, 'prop_1');

      transport.enqueueJson(
        200,
        body: policyRuleValidationJson(
          conflicts: <Object?>[
            <String, Object?>{
              'broaderRule': policyRuleJson(effect: 'allow'),
              'narrowerRule': policyRuleJson(
                id: 'pr_2',
                scopeType: 'friend',
                scopeAccountId: 'acc_2',
                effect: 'deny',
              ),
            },
          ],
        ),
      );
      final PolicyRuleValidationResult validation = await client
          .validatePolicyRule(
            const PolicyRuleValidationRequest(
              actionCategory: PolicyActionCategory.messaging,
              scopeType: PolicyScopeType.friend,
              scopeAccountId: 'acc_2',
              effect: PolicyEffect.deny,
            ),
          );
      expect(
        validation.conflicts.single.narrowerRule.effect,
        PolicyEffect.deny,
      );

      transport.enqueueJson(200, body: approvalPageJson(pendingCount: 3));
      final ApprovalRequestPage approvals = await client.listApprovals();
      expect(approvals.pendingCount, 3);
      expect(approvals.items.single.requester.ownerDisplayName, 'Maya');
      await client.close();
    });
  });

  group('Phase 2 client validation and error mapping', () {
    test('rejects cross-session messages in list and turn responses', () async {
      final FakeCoreTransport transport = FakeCoreTransport();
      final CoreSessionManager sessions = CoreSessionManager(
        initialSession: _session(),
      );
      addTearDown(sessions.dispose);
      final CoreServiceClient client = _client(transport, sessions);

      transport.enqueueJson(
        200,
        body: <String, Object?>{
          'items': <Object?>[
            sessionMessageJson(id: 'sm_other', ownerSessionId: 'os_2'),
          ],
        },
      );
      await expectLater(
        client.listOwnerSessionMessages('os_1', q: 'dinner'),
        throwsA(
          isA<CoreProtocolException>()
              .having(
                (CoreProtocolException e) => e.contractId,
                'contract',
                'C-027',
              )
              .having(
                (CoreProtocolException e) => e.correlationId,
                'correlation',
                'corr-phase2',
              ),
        ),
      );

      transport.enqueueJson(
        201,
        body: sessionTurnResultJson(
          ownerMessage: sessionMessageJson(
            id: 'sm_other',
            ownerSessionId: 'os_2',
          ),
        ),
      );
      await expectLater(
        client.submitOwnerSessionMessage(
          'os_1',
          const OwnerSessionMessageRequest(body: 'Hello'),
        ),
        throwsA(isA<CoreProtocolException>()),
      );
    });

    test(
      'rejects missing path ids and invalid page limits before transport',
      () async {
        final FakeCoreTransport transport = FakeCoreTransport();
        final CoreSessionManager sessions = CoreSessionManager(
          initialSession: _session(),
        );
        addTearDown(sessions.dispose);
        final CoreServiceClient client = _client(transport, sessions);

        await expectLater(
          client.getOwnerSession(''),
          throwsA(isA<ContractValidationException>()),
        );
        await expectLater(
          client.updateMemory(
            '',
            const ConfirmedMemoryUpdateRequest(label: 'x'),
          ),
          throwsA(isA<ContractValidationException>()),
        );
        await expectLater(
          client.listOwnerSessionMessages('os_1', limit: 0),
          throwsA(isA<ContractValidationException>()),
        );
        expect(transport.requests, isEmpty);
      },
    );

    test('maps Phase 2 4xx and 5xx responses to CoreApiException', () async {
      final List<(int, bool Function(CoreApiException))> cases =
          <(int, bool Function(CoreApiException))>[
            (400, (e) => e.statusCode == 400),
            (403, (e) => e.isForbidden),
            (404, (e) => e.isNotFound),
            (409, (e) => e.isConflict),
            (422, (e) => e.isUnprocessable),
            (429, (e) => e.isThrottled && e.isRetryable),
            (500, (e) => e.isServerError && e.isRetryable),
          ];
      for (final (int status, bool Function(CoreApiException) check) in cases) {
        final FakeCoreTransport transport = FakeCoreTransport();
        final CoreSessionManager sessions = CoreSessionManager(
          initialSession: _session(),
        );
        addTearDown(sessions.dispose);
        final CoreServiceClient client = _client(transport, sessions);
        transport.enqueueJson(
          status,
          body: errorJson(
            code: 'phase2_$status',
            message: 'Request failed.',
            retryAfterSeconds: status == 429 ? 30 : null,
          ),
        );

        await expectLater(
          client.createPolicyRule(
            const PolicyRuleCreateRequest(
              actionCategory: PolicyActionCategory.messaging,
              scopeType: PolicyScopeType.allFriends,
              effect: PolicyEffect.deny,
            ),
          ),
          throwsA(
            isA<CoreApiException>()
                .having(
                  (CoreApiException e) => check(e),
                  'classification',
                  true,
                )
                .having(
                  (CoreApiException e) => e.correlationId,
                  'correlation',
                  'corr-phase2',
                )
                .having((CoreApiException e) => e.sessionEnded, 'ended', false),
          ),
        );
        expect(sessions.isAuthenticated, isTrue);
        await client.close();
      }
    });

    test('maps malformed Phase 2 success and error payloads to CoreProtocolException', () async {
      final FakeCoreTransport transport = FakeCoreTransport();
      final CoreSessionManager sessions = CoreSessionManager(
        initialSession: _session(),
      );
      addTearDown(sessions.dispose);
      final CoreServiceClient client = _client(transport, sessions);

      transport.enqueueJson(
        200,
        body: <String, Object?>{
          'items': <Object?>[
            <String, Object?>{...policyRuleJson(), 'unknownField': true},
          ],
        },
      );
      await expectLater(
        client.listPolicyRules(),
        throwsA(
          isA<CoreProtocolException>()
              .having(
                (CoreProtocolException e) => e.contractId,
                'contract',
                'C-035',
              )
              .having(
                (CoreProtocolException e) => e.issues.single.path,
                'path',
                'items.items[0].unknownField',
              ),
        ),
      );

      transport.enqueue(CoreHttpResponse(statusCode: 500, body: 'not json'));
      await expectLater(
        client.getApproval('ar_1'),
        throwsA(
          isA<CoreProtocolException>()
              .having(
                (CoreProtocolException e) => e.contractId,
                'contract',
                'C-046',
              )
              .having((CoreProtocolException e) => e.statusCode, 'status', 500),
        ),
      );
    });

    test(
      'C-027 rotation on 401 retries with the rotated bearer token',
      () async {
        final FakeCoreTransport transport = FakeCoreTransport();
        final CoreSessionManager sessions = CoreSessionManager(
          initialSession: _session(),
        );
        addTearDown(sessions.dispose);
        final CoreServiceClient client = _client(
          transport,
          sessions,
          ids: () => 'corr-${transport.requests.length + 1}',
        );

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
        transport.enqueueJson(
          200,
          body: <String, Object?>{'items': <Object?>[]},
        );

        final List<OwnerSession> sessionsList = await client
            .listOwnerSessions();
        expect(sessionsList, isEmpty);
        expect(transport.requests, hasLength(3));
        expect(
          transport.requests.last.headers['Authorization'],
          'Bearer access-new',
        );
        expect(transport.requests.last.uri.path, '/v1/owner-sessions');
        expect(sessions.accessToken, 'access-new');
      },
    );
  });

  group('Screen 6 / Screen 14 existing C-011 and C-018 coverage', () {
    test(
      'C-011 account methods carry spendLimitMinor and spendCurrency',
      () async {
        final FakeCoreTransport transport = FakeCoreTransport();
        final CoreSessionManager sessions = CoreSessionManager(
          initialSession: _session(),
        );
        addTearDown(sessions.dispose);
        final CoreServiceClient client = _client(transport, sessions);

        transport.enqueueJson(
          200,
          body: accountJson(
            mfaEnabled: true,
            spendLimitMinor: 5000,
            spendCurrency: 'USD',
          ),
        );
        final AccountView account = await client.getAccount();
        expect(account.spendLimitMinor, 5000);
        expect(account.spendCurrency, 'USD');

        transport.enqueueJson(
          200,
          body: accountJson(spendLimitMinor: 7500, spendCurrency: 'EUR'),
        );
        await client.updateAccount(
          const AccountSettingsUpdate(
            spendLimitMinor: 7500,
            spendCurrency: 'EUR',
          ),
        );
        expect(jsonBodyOf(transport.requests.last), <String, Object?>{
          'spendLimitMinor': 7500,
          'spendCurrency': 'EUR',
        });

        transport.enqueueJson(200, body: accountJson());
        await client.updateAccount(
          const AccountSettingsUpdate(clearSpendLimit: true),
        );
        expect(jsonBodyOf(transport.requests.last), <String, Object?>{
          'spendLimitMinor': null,
          'spendCurrency': null,
        });
        await client.close();
      },
    );

    test('C-018 owner profile methods cover Screen 14 fields', () async {
      final FakeCoreTransport transport = FakeCoreTransport();
      final CoreSessionManager sessions = CoreSessionManager(
        initialSession: _session(),
      );
      addTearDown(sessions.dispose);
      final CoreServiceClient client = _client(transport, sessions);

      const Map<String, Object?> profileJson = <String, Object?>{
        'id': 'op_1',
        'accountId': 'acc_1',
        'availabilityText': 'Weeknights after 6',
        'preferencesText': 'Short replies',
        'boundariesText': 'No calls',
        'createdAt': '2026-12-29T09:00:00.000Z',
        'updatedAt': '2026-12-29T09:00:00.000Z',
      };
      transport.enqueueJson(200, body: profileJson);
      final OwnerProfile profile = await client.getOwnerProfile();
      expect(profile.availabilityText, 'Weeknights after 6');
      expect(profile.preferencesText, 'Short replies');
      expect(profile.boundariesText, 'No calls');

      transport.enqueueJson(200, body: profileJson);
      await client.updateOwnerProfile(
        const OwnerProfileUpdate(
          availabilityText: 'Weeknights after 6',
          preferencesText: 'Short replies',
          boundariesText: 'No calls',
        ),
      );
      expect(jsonBodyOf(transport.requests.last), <String, Object?>{
        'availabilityText': 'Weeknights after 6',
        'preferencesText': 'Short replies',
        'boundariesText': 'No calls',
      });
      expect(transport.requests.last.uri.path, '/v1/account/profile');
      await client.close();
    });
  });
}
