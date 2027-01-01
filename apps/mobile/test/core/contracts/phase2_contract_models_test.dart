import 'package:envoy/core/contracts/contracts.dart';
import 'package:flutter_test/flutter_test.dart';

import '../network/fake_core_transport.dart';

Matcher _contractError(String path) {
  return throwsA(
    isA<ContractValidationException>().having(
      (ContractValidationException error) => error.issues
          .map((ContractValidationIssue issue) => issue.path)
          .toList(),
      'paths',
      contains(path),
    ),
  );
}

void main() {
  group('C-025..C-027 owner session models', () {
    test('parses owner sessions and enforces deletedAt lifecycle rule', () {
      final OwnerSession active = OwnerSession.fromJson(ownerSessionJson());
      expect(active.status, OwnerSessionStatus.active);
      expect(active.title, 'Weekend plans');
      expect(active.previewText, 'Let us plan Saturday.');
      expect(active.deletedAt, isNull);

      final OwnerSession deleted = OwnerSession.fromJson(
        ownerSessionJson(
          status: 'deleted',
          deletedAt: '2026-12-29T10:00:00.000Z',
        ),
      );
      expect(deleted.status, OwnerSessionStatus.deleted);
      expect(deleted.deletedAt, DateTime.utc(2026, 12, 29, 10));

      expect(
        () => OwnerSession.fromJson(
          ownerSessionJson(
            status: 'deleted',
            deletedAt: '2026-12-29T10:00:00.000Z',
          )..remove('deletedAt'),
        ),
        _contractError('ownerSession.deletedAt'),
      );
      expect(
        () => OwnerSession.fromJson(
          ownerSessionJson(deletedAt: '2026-12-29T10:00:00.000Z'),
        ),
        _contractError('ownerSession.deletedAt'),
      );
      expect(
        () => OwnerSession.fromJson(<String, Object?>{
          ...ownerSessionJson(),
          'unknownField': true,
        }),
        _contractError('ownerSession.unknownField'),
      );
      expect(
        () => OwnerSession.fromJson(ownerSessionJson(title: 't' * 101)),
        _contractError('ownerSession.title'),
      );
      expect(
        () => OwnerSession.fromJson(ownerSessionJson(status: 'archived')),
        _contractError('ownerSession.status'),
      );

      expect(
        OwnerSession.fromJson(ownerSessionJson()).toJson()['title'],
        'Weekend plans',
      );
    });

    test('validates owner session request bodies', () {
      expect(const OwnerSessionCreateRequest().toJson(), <String, Object?>{});
      expect(
        const OwnerSessionCreateRequest(title: '').toJson(),
        <String, Object?>{'title': ''},
      );
      expect(
        () => OwnerSessionCreateRequest(title: 't' * 101).toJson(),
        _contractError('title'),
      );
      expect(
        () => const OwnerSessionRenameRequest(title: '').toJson(),
        _contractError('title'),
      );
      expect(
        () => OwnerSessionRenameRequest(title: 't' * 101).toJson(),
        _contractError('title'),
      );
      expect(
        const OwnerSessionMessageRequest(body: 'Hello').toJson(),
        <String, Object?>{'body': 'Hello'},
      );
      expect(
        () => OwnerSessionMessageRequest(body: 'b' * 10001).toJson(),
        _contractError('body'),
      );
    });

    test('parses session messages and enforces sender identity rule', () {
      final SessionMessage owner = SessionMessage.fromJson(
        sessionMessageJson(),
      );
      expect(owner.senderKind, SessionMessageSenderKind.owner);
      expect(owner.senderPersonalAgentId, isNull);

      final SessionMessage agent = SessionMessage.fromJson(
        sessionMessageJson(
          id: 'sm_2',
          senderKind: 'personalAgent',
          senderAccountId: 'acc_1',
        ),
      );
      expect(agent.senderKind, SessionMessageSenderKind.personalAgent);
      expect(agent.senderPersonalAgentId, 'pa_1');

      expect(
        () => SessionMessage.fromJson(<String, Object?>{
          ...sessionMessageJson(senderKind: 'personalAgent'),
          'senderPersonalAgentId': null,
        }),
        _contractError('sessionMessage.senderPersonalAgentId'),
      );
      expect(
        () => SessionMessage.fromJson(<String, Object?>{
          ...sessionMessageJson(),
          'senderPersonalAgentId': 'pa_1',
        }),
        _contractError('sessionMessage.senderPersonalAgentId'),
      );
      expect(
        () => SessionMessage.fromJson(sessionMessageJson(body: 'b' * 10001)),
        _contractError('sessionMessage.body'),
      );
      expect(
        () => SessionMessage.fromJson(<String, Object?>{
          ...sessionMessageJson(),
          'extra': 1,
        }),
        _contractError('sessionMessage.extra'),
      );
    });

    test('parses SessionTurnResult with every proposal shape', () {
      final SessionTurnResult result = SessionTurnResult.fromJson(
        sessionTurnResultJson(
          agentMessage: sessionMessageJson(
            id: 'sm_agent',
            senderKind: 'personalAgent',
            body: 'Here is a plan.',
          ),
          searchResults: <Object?>[
            sessionMessageJson(id: 'sm_search', body: 'Earlier message'),
          ],
          memoryProposal: memoryProposalJson(),
          friendThreadProposal: friendThreadProposalJson(),
          addParticipantProposal: addParticipantProposalJson(),
        ),
      );
      expect(result.status, SessionTurnStatus.completed);
      expect(result.agentMessage?.senderPersonalAgentId, 'pa_1');
      expect(result.searchResults?.single.id, 'sm_search');
      expect(result.memoryProposal?.label, 'Dinner preference');
      expect(
        result.friendThreadProposal?.participants.single.displayName,
        'Sam',
      );
      expect(result.addParticipantProposal?.friendThreadId, 'ft_1');
      expect(result.addParticipantProposal?.ownerSessionId, 'os_1');

      expect(
        () => SessionTurnResult.fromJson(
          sessionTurnResultJson(
            searchResults: <Object?>[
              sessionMessageJson(id: 'sm_other', ownerSessionId: 'os_2'),
            ],
          ),
        ),
        _contractError('sessionTurnResult.searchResults[0].ownerSessionId'),
      );
      expect(
        () => SessionTurnResult.fromJson(
          sessionTurnResultJson(
            agentMessage: sessionMessageJson(
              id: 'sm_other_agent',
              ownerSessionId: 'os_2',
              senderKind: 'personalAgent',
            ),
          ),
        ),
        _contractError('sessionTurnResult.agentMessage.ownerSessionId'),
      );
      expect(
        () => SessionTurnResult.fromJson(
          sessionTurnResultJson(
            memoryProposal: memoryProposalJson(label: 'l' * 101),
          ),
        ),
        _contractError('sessionTurnResult.memoryProposal.label'),
      );
      expect(
        () => SessionTurnResult.fromJson(
          sessionTurnResultJson(status: 'partial'),
        ),
        _contractError('sessionTurnResult.status'),
      );
      expect(
        () => SessionTurnResult.fromJson(<String, Object?>{
          ...sessionTurnResultJson(),
          'unexpected': true,
        }),
        _contractError('sessionTurnResult.unexpected'),
      );
      expect(
        () => SessionTurnResult.fromJson(
          sessionTurnResultJson(
            friendThreadProposal: friendThreadProposalJson(purpose: 'p' * 501),
          ),
        ),
        _contractError('sessionTurnResult.friendThreadProposal.purpose'),
      );
    });

    test('parses session message page and rejects cursor/items drift', () {
      final SessionMessagePage page = SessionMessagePage.fromJson(
        <String, Object?>{
          'items': <Object?>[sessionMessageJson()],
          'nextCursor': 'cursor-2',
        },
      );
      expect(page.items, hasLength(1));
      expect(page.nextCursor, 'cursor-2');

      expect(
        () => SessionMessagePage.fromJson(<String, Object?>{
          'items': <Object?>[sessionMessageJson()],
          'nextCursor': 7,
        }),
        _contractError('sessionMessagePage.nextCursor'),
      );
      expect(
        () => SessionMessagePage.fromJson(<String, Object?>{}),
        _contractError('sessionMessagePage.items'),
      );
    });
  });

  group('C-035..C-038 policy rule and response design models', () {
    test('parses PolicyRule for each scope and enforces scope conditions', () {
      final PolicyRule friendRule = PolicyRule.fromJson(
        policyRuleJson(
          scopeType: 'friend',
          scopeAccountId: 'acc_2',
          effect: 'approvalRequired',
        ),
      );
      expect(friendRule.scopeType, PolicyScopeType.friend);
      expect(friendRule.scopeAccountId, 'acc_2');
      expect(friendRule.effect, PolicyEffect.approvalRequired);

      final PolicyRule groupRule = PolicyRule.fromJson(
        policyRuleJson(
          scopeType: 'friendGroup',
          scopeFriendGroupId: 'fg_1',
          actionCategory: 'purchases',
          effect: 'deny',
        ),
      );
      expect(groupRule.scopeType, PolicyScopeType.friendGroup);
      expect(groupRule.scopeFriendGroupId, 'fg_1');
      expect(groupRule.actionCategory, PolicyActionCategory.purchases);

      final PolicyRule allFriends = PolicyRule.fromJson(policyRuleJson());
      expect(allFriends.scopeType, PolicyScopeType.allFriends);
      expect(allFriends.scopeAccountId, isNull);
      expect(allFriends.scopeFriendGroupId, isNull);

      expect(
        () => PolicyRule.fromJson(policyRuleJson(scopeType: 'friend')),
        _contractError('policyRule.scopeAccountId'),
      );
      expect(
        () => PolicyRule.fromJson(
          policyRuleJson(scopeType: 'allFriends', scopeAccountId: 'acc_2'),
        ),
        _contractError('policyRule.scopeAccountId'),
      );
      expect(
        () => PolicyRule.fromJson(
          policyRuleJson(
            scopeType: 'friend',
            scopeAccountId: 'acc_2',
            scopeFriendGroupId: 'fg_1',
          ),
        ),
        _contractError('policyRule.scopeAccountId'),
      );
      expect(
        () => PolicyRule.fromJson(policyRuleJson(scopeType: 'friendGroup')),
        _contractError('policyRule.scopeFriendGroupId'),
      );
      expect(
        () => PolicyRule.fromJson(policyRuleJson(actionCategory: 'travel')),
        _contractError('policyRule.actionCategory'),
      );
      expect(
        () => PolicyRule.fromJson(<String, Object?>{
          ...policyRuleJson(),
          'extra': 1,
        }),
        _contractError('policyRule.extra'),
      );
    });

    test('validates policy rule request bodies and conflict response', () {
      expect(
        const PolicyRuleCreateRequest(
          actionCategory: PolicyActionCategory.scheduling,
          scopeType: PolicyScopeType.friendGroup,
          scopeFriendGroupId: 'fg_1',
          effect: PolicyEffect.allow,
        ).toJson(),
        <String, Object?>{
          'actionCategory': 'scheduling',
          'scopeType': 'friendGroup',
          'scopeFriendGroupId': 'fg_1',
          'effect': 'allow',
        },
      );
      expect(
        () => const PolicyRuleCreateRequest(
          actionCategory: PolicyActionCategory.messaging,
          scopeType: PolicyScopeType.friend,
          effect: PolicyEffect.deny,
        ).toJson(),
        _contractError('scopeAccountId'),
      );
      expect(
        () => const PolicyRuleCreateRequest(
          actionCategory: PolicyActionCategory.messaging,
          scopeType: PolicyScopeType.allFriends,
          scopeFriendGroupId: 'fg_1',
          effect: PolicyEffect.allow,
        ).toJson(),
        _contractError('scopeFriendGroupId'),
      );
      expect(
        () => const PolicyRuleCreateRequest(
          actionCategory: PolicyActionCategory.messaging,
          scopeType: PolicyScopeType.friend,
          scopeAccountId: 'acc_2',
          scopeFriendGroupId: 'fg_1',
          effect: PolicyEffect.allow,
        ).toJson(),
        _contractError('scopeAccountId'),
      );

      expect(
        const PolicyRuleUpdateRequest(effect: PolicyEffect.approvalRequired)
            .toJson(),
        <String, Object?>{'effect': 'approvalRequired'},
      );
      expect(
        () => const PolicyRuleUpdateRequest().toJson(),
        _contractError('(request)'),
      );
      expect(
        () => const PolicyRuleUpdateRequest(
          scopeType: PolicyScopeType.friendGroup,
        ).toJson(),
        _contractError('scopeFriendGroupId'),
      );

      expect(
        const PolicyRuleValidationRequest(
          actionCategory: PolicyActionCategory.dataSharing,
          scopeType: PolicyScopeType.allFriends,
          effect: PolicyEffect.deny,
        ).toJson(),
        <String, Object?>{
          'actionCategory': 'dataSharing',
          'scopeType': 'allFriends',
          'effect': 'deny',
        },
      );
      expect(
        () => const PolicyRuleValidationRequest(
          policyRuleId: '',
          actionCategory: PolicyActionCategory.dataSharing,
          scopeType: PolicyScopeType.allFriends,
          effect: PolicyEffect.deny,
        ).toJson(),
        _contractError('policyRuleId'),
      );

      final PolicyRuleValidationResult result =
          PolicyRuleValidationResult.fromJson(
            policyRuleValidationJson(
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
      expect(result.conflicts.single.broaderRule.effect, PolicyEffect.allow);
      expect(result.conflicts.single.narrowerRule.scopeAccountId, 'acc_2');
      expect(
        () => PolicyRuleValidationResult.fromJson(<String, Object?>{
          'conflicts': <Object?>[
            <String, Object?>{'broaderRule': policyRuleJson()},
          ],
        }),
        _contractError('policyRuleValidation.conflicts[0].narrowerRule'),
      );
    });

    test('parses ResponseDesign and validates its request bounds', () {
      final ResponseDesign design = ResponseDesign.fromJson(
        responseDesignJson(),
      );
      expect(design.instructionText, 'Keep replies short and concrete.');
      expect(
        () => ResponseDesign.fromJson(
          responseDesignJson(instructionText: 'i' * 2001),
        ),
        _contractError('responseDesign.instructionText'),
      );
      expect(
        () => ResponseDesign.fromJson(<String, Object?>{
          ...responseDesignJson(),
          'extra': 1,
        }),
        _contractError('responseDesign.extra'),
      );
      expect(
        const ResponseDesignUpdateRequest(instructionText: '').toJson(),
        <String, Object?>{'instructionText': ''},
      );
      expect(
        () => ResponseDesignUpdateRequest(instructionText: 'i' * 2001).toJson(),
        _contractError('instructionText'),
      );
    });
  });

  group('C-043..C-044 confirmed memory models', () {
    test('parses ConfirmedMemory active and deleted states', () {
      final ConfirmedMemory active = ConfirmedMemory.fromJson(
        confirmedMemoryJson(),
      );
      expect(active.status, ConfirmedMemoryStatus.active);
      expect(active.deletedAt, isNull);
      expect(active.sourceOwnerSessionId, 'os_1');

      final ConfirmedMemory deleted = ConfirmedMemory.fromJson(
        confirmedMemoryJson(
          status: 'deleted',
          deletedAt: '2026-12-29T10:00:00.000Z',
        ),
      );
      expect(deleted.status, ConfirmedMemoryStatus.deleted);
      expect(deleted.deletedAt, DateTime.utc(2026, 12, 29, 10));

      expect(
        () => ConfirmedMemory.fromJson(confirmedMemoryJson(status: 'deleted')),
        _contractError('confirmedMemory.deletedAt'),
      );
      expect(
        () => ConfirmedMemory.fromJson(
          confirmedMemoryJson(deletedAt: '2026-12-29T10:00:00.000Z'),
        ),
        _contractError('confirmedMemory.deletedAt'),
      );
      expect(
        () => ConfirmedMemory.fromJson(confirmedMemoryJson(label: 'l' * 101)),
        _contractError('confirmedMemory.label'),
      );
      expect(
        () => ConfirmedMemory.fromJson(
          confirmedMemoryJson(detailText: 'd' * 5001),
        ),
        _contractError('confirmedMemory.detailText'),
      );
      expect(
        () => ConfirmedMemory.fromJson(<String, Object?>{
          ...confirmedMemoryJson(),
          'extra': 1,
        }),
        _contractError('confirmedMemory.extra'),
      );
    });

    test('refuses empty memory create and correction payloads', () {
      expect(
        const ConfirmedMemoryCreateRequest(
          label: 'Dinner preference',
          detailText: 'Prefers vegetarian restaurants.',
          sourceOwnerSessionId: 'os_1',
        ).toJson(),
        <String, Object?>{
          'label': 'Dinner preference',
          'detailText': 'Prefers vegetarian restaurants.',
          'sourceOwnerSessionId': 'os_1',
        },
      );
      expect(
        () => const ConfirmedMemoryCreateRequest(
          label: '',
          detailText: 'Detail',
        ).toJson(),
        _contractError('label'),
      );
      expect(
        () => const ConfirmedMemoryCreateRequest(
          label: 'Label',
          detailText: '',
        ).toJson(),
        _contractError('detailText'),
      );
      expect(
        () => const ConfirmedMemoryCreateRequest(
          label: 'Label',
          detailText: 'Detail',
          sourceOwnerSessionId: '',
        ).toJson(),
        _contractError('sourceOwnerSessionId'),
      );
      expect(
        () => ConfirmedMemoryCreateRequest(
          label: 'l' * 101,
          detailText: 'Detail',
        ).toJson(),
        _contractError('label'),
      );

      expect(
        const ConfirmedMemoryUpdateRequest(label: 'Preferred dinner').toJson(),
        <String, Object?>{'label': 'Preferred dinner'},
      );
      expect(
        () => const ConfirmedMemoryUpdateRequest().toJson(),
        _contractError('(request)'),
      );
      expect(
        () => const ConfirmedMemoryUpdateRequest(detailText: '').toJson(),
        _contractError('detailText'),
      );
      expect(
        () => const ConfirmedMemoryUpdateRequest(label: '').toJson(),
        _contractError('label'),
      );
    });
  });

  group('C-045..C-046 approval models', () {
    test('parses approval request and enforces decision/amount conditions', () {
      final ApprovalRequest pending = ApprovalRequest.fromJson(
        approvalRequestJson(),
      );
      expect(pending.status, ApprovalRequestStatus.pending);
      expect(pending.decidedAt, isNull);
      expect(pending.amountMinor, 12000);
      expect(pending.amountCurrency, 'USD');
      expect(pending.actionCategory, PolicyActionCategory.purchases);
      expect(pending.actionType, ApprovalActionType.purchase);
      expect(pending.approvalReason, ApprovalReason.overSpendLimit);

      final ApprovalRequest decided = ApprovalRequest.fromJson(
        approvalRequestJson(
          status: 'approved',
          decidedAt: '2026-12-29T09:10:00.000Z',
        ),
      );
      expect(decided.status, ApprovalRequestStatus.approved);
      expect(decided.decidedAt, DateTime.utc(2026, 12, 29, 9, 10));

      expect(
        () => ApprovalRequest.fromJson(
          approvalRequestJson(
            status: 'approved',
            decidedAt: '2026-12-29T09:10:00.000Z',
          )..remove('decidedAt'),
        ),
        _contractError('approvalRequest.decidedAt'),
      );
      expect(
        () => ApprovalRequest.fromJson(
          approvalRequestJson(decidedAt: '2026-12-29T09:10:00.000Z'),
        ),
        _contractError('approvalRequest.decidedAt'),
      );
      expect(
        () =>
            ApprovalRequest.fromJson(approvalRequestJson(amountCurrency: null)),
        _contractError('approvalRequest.amountCurrency'),
      );
      expect(
        () => ApprovalRequest.fromJson(
          approvalRequestJson(amountCurrency: 'usd'),
        ),
        _contractError('approvalRequest.amountCurrency'),
      );
      expect(
        () => ApprovalRequest.fromJson(approvalRequestJson(amountMinor: -1)),
        _contractError('approvalRequest.amountMinor'),
      );
      expect(
        () => ApprovalRequest.fromJson(
          approvalRequestJson(actionSummary: 's' * 1001),
        ),
        _contractError('approvalRequest.actionSummary'),
      );
      expect(
        () => ApprovalRequest.fromJson(
          approvalRequestJson(counterpartyLabel: 'c' * 201),
        ),
        _contractError('approvalRequest.counterpartyLabel'),
      );
      expect(
        () => ApprovalRequest.fromJson(approvalRequestJson(status: 'expired')),
        _contractError('approvalRequest.status'),
      );
    });

    test('parses ConnectedAction outcomes and enforces schema conditions', () {
      final ConnectedAction executed = ConnectedAction.fromJson(
        connectedActionJson(),
      );
      expect(executed.status, ConnectedActionStatus.executed);
      expect(executed.actionType, ConnectedActionType.emailSend);
      expect(executed.completedAt, DateTime.utc(2026, 12, 29, 9, 4));

      final ConnectedAction purchase = ConnectedAction.fromJson(
        connectedActionJson(
          actionType: 'purchase',
          amountMinor: 2500,
          amountCurrency: 'USD',
          status: 'unknown',
          completedAt: null,
        ),
      );
      expect(purchase.status, ConnectedActionStatus.unknown);
      expect(purchase.amountMinor, 2500);
      expect(purchase.completedAt, isNull);

      expect(
        () => ConnectedAction.fromJson(
          connectedActionJson(actionType: 'purchase'),
        ),
        _contractError('connectedAction.amountMinor'),
      );
      expect(
        () => ConnectedAction.fromJson(
          connectedActionJson(amountMinor: 100, amountCurrency: 'USD'),
        ),
        _contractError('connectedAction.amountMinor'),
      );
      expect(
        () => ConnectedAction.fromJson(
          connectedActionJson(actionType: 'purchase', amountMinor: 2500),
        ),
        _contractError('connectedAction.amountCurrency'),
      );
      final Map<String, Object?> failedWithoutCompleted = connectedActionJson(
        status: 'failed',
        completedAt: null,
      )..remove('completedAt');
      expect(
        () => ConnectedAction.fromJson(failedWithoutCompleted),
        _contractError('connectedAction.completedAt'),
      );
      expect(
        ConnectedAction.fromJson(
          connectedActionJson(status: 'proposed', completedAt: null),
        ),
        isA<ConnectedAction>(),
      );
      expect(
        () => ConnectedAction.fromJson(
          connectedActionJson(idempotencyKey: 'k' * 129),
        ),
        _contractError('connectedAction.idempotencyKey'),
      );
      expect(
        () => ConnectedAction.fromJson(<String, Object?>{
          ...connectedActionJson(),
          'extra': true,
        }),
        _contractError('connectedAction.extra'),
      );
    });

    test('parses approval view, decision result, page, and decision body', () {
      final ApprovalRequestView view = ApprovalRequestView.fromJson(
        approvalRequestViewJson(
          sourceAvailable: false,
          connectedAction: connectedActionJson(),
        ),
      );
      expect(view.sourceAvailable, isFalse);
      expect(view.requester.ownerDisplayName, 'Maya');
      expect(view.connectedAction?.status, ConnectedActionStatus.executed);

      final ApprovalDecisionResult result = ApprovalDecisionResult.fromJson(
        approvalDecisionResultJson(connectedAction: connectedActionJson()),
      );
      expect(result.approvalRequest.status, ApprovalRequestStatus.approved);
      expect(result.connectedAction?.id, 'ca_1');

      final ApprovalRequestPage page = ApprovalRequestPage.fromJson(
        approvalPageJson(pendingCount: 2),
      );
      expect(page.items.single.approvalRequest.id, 'ar_1');
      expect(page.pendingCount, 2);

      expect(
        () => ApprovalRequestPage.fromJson(approvalPageJson(pendingCount: -1)),
        _contractError('approvalRequestPage.pendingCount'),
      );
      expect(
        () => ApprovalRequestPage.fromJson(<String, Object?>{
          ...approvalPageJson(),
          'extra': 1,
        }),
        _contractError('approvalRequestPage.extra'),
      );
      expect(
        const ApprovalDecisionRequest(decision: ApprovalDecision.deny).toJson(),
        <String, Object?>{'decision': 'deny'},
      );
      expect(
        () => ApprovalRequestView.fromJson(<String, Object?>{
          ...approvalRequestViewJson(),
          'extra': 1,
        }),
        _contractError('approvalRequestView.extra'),
      );
    });
  });

  group('Error envelopes for Phase 2 contracts', () {
    test(
      'rejects malformed and unknown error fields without echoing values',
      () {
        expect(
          () => CoreApiError.fromJson(<String, Object?>{
            'code': 'not_found',
            'message': 'No rule with that id.',
            'correlationId': 'corr-1',
          }, contractId: 'C-037'),
          returnsNormally,
        );
        expect(
          () => CoreApiError.fromJson(<String, Object?>{
            'code': 'not_found',
            'message': 'x',
            'extra': 1,
          }, contractId: 'C-046'),
          _contractError('error.extra'),
        );
      },
    );
  });
}
