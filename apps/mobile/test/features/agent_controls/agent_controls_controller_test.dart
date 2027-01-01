import 'dart:async';

import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/agent_controls/agent_controls.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/network/fake_core_transport.dart';
import 'agent_controls_test_harness.dart';

Future<void> _flushMicrotasks() async {
  for (var index = 0; index < 12; index++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('Screen 6 Agent Controls controller (FEAT-006, C-035–C-038, C-011, '
      'C-019, C-023)', () {
    test(
      'loads C-035 rules, C-038 response design, C-011 account, C-019 '
      'friendships, and C-023 groups with correlation id and bearer token',
      () async {
        final AgentControlsTestHarness harness = AgentControlsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          rules: <Map<String, Object?>>[
            policyRuleJson(
              id: 'pr_1',
              actionCategory: 'messaging',
              scopeType: 'allFriends',
              effect: 'allow',
            ),
          ],
          responseDesign: responseDesignJson(
            instructionText: 'Keep replies short.',
          ),
          account: accountJson(spendLimitMinor: 5000, spendCurrency: 'USD'),
          friendships: <Map<String, Object?>>[
            agentControlsFriendViewFixture(id: 'fr_active', displayName: 'Zoe'),
            agentControlsFriendViewFixture(
              id: 'fr_pending',
              displayName: 'Sam',
              status: 'pending',
              aConsent: 'consented',
              bConsent: 'pending',
            ),
          ],
          groups: <Map<String, Object?>>[agentControlsFriendGroupFixture()],
        );

        expect(harness.controller.hasLoaded, isTrue);
        expect(harness.controller.loadIssue, isNull);
        expect(harness.controller.policyRules, hasLength(1));
        expect(
          harness.controller.policyRules.single.actionCategory,
          PolicyActionCategory.messaging,
        );
        expect(
          harness.controller.responseDesign?.instructionText,
          'Keep replies short.',
        );
        expect(harness.controller.spendLimitMinor, 5000);
        expect(harness.controller.spendCurrency, 'USD');
        expect(harness.controller.spendLimitDraft, '50.00');
        expect(harness.controller.spendCurrencyDraft, 'USD');
        expect(harness.controller.responseDesignDraft, 'Keep replies short.');
        expect(
          harness.controller.consentingFriends.map(
            (AccountSummary friend) => friend.displayName,
          ),
          <String>['Zoe'],
        );
        expect(harness.controller.friendGroups, hasLength(1));
        expect(harness.controller.friendGroupNameFor('fg_1'), 'Weekend crew');

        expect(harness.transport.requests, hasLength(5));
        final List<CoreHttpRequest> requests = harness.transport.requests;
        expect(requests[0].method, CoreHttpMethod.get);
        expect(requests[0].uri.path, '/v1/policy-rules');
        expect(requests[1].uri.path, '/v1/response-design');
        expect(requests[2].uri.path, '/v1/account');
        expect(requests[3].uri.path, '/v1/friendships');
        expect(requests[3].uri.queryParameters['view'], 'all');
        expect(requests[4].uri.path, '/v1/friend-groups');
        for (final CoreHttpRequest request in requests) {
          expect(
            request.headers['X-Correlation-Id'],
            'corr-agent-controls-test',
          );
          expect(
            request.headers['Authorization'],
            'Bearer access-agent-controls',
          );
        }
      },
    );

    test(
      'empty load marks loaded with blank form and no policy rules',
      () async {
        final AgentControlsTestHarness harness = AgentControlsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();

        expect(harness.controller.hasLoaded, isTrue);
        expect(harness.controller.isLoading, isFalse);
        expect(harness.controller.policyRules, isEmpty);
        expect(harness.controller.spendLimitDraft, isEmpty);
        expect(harness.controller.spendCurrencyDraft, isEmpty);
        expect(harness.controller.responseDesignDraft, isEmpty);
        expect(harness.controller.controlsDirty, isFalse);
      },
    );

    test('load failures map network, server, protocol, unauthorized, '
        'permission, and throttled issues and refresh recovers', () async {
      final List<
        ({
          String label,
          Future<CoreHttpResponse> Function(CoreHttpRequest request) handler,
          AgentControlsIssueKind expected,
        })
      >
      scenarios =
          <
            ({
              String label,
              Future<CoreHttpResponse> Function(CoreHttpRequest request)
              handler,
              AgentControlsIssueKind expected,
            })
          >[
            (
              label: 'transport',
              handler: (CoreHttpRequest request) async =>
                  throw const CoreTransportException(message: 'down'),
              expected: AgentControlsIssueKind.network,
            ),
            (
              label: 'server',
              handler: (CoreHttpRequest request) async =>
                  agentControlsJsonResponse(
                    503,
                    errorJson(code: 'unavailable'), // C-035 failure body
                  ),
              expected: AgentControlsIssueKind.serviceUnavailable,
            ),
            (
              label: 'protocol',
              handler: (CoreHttpRequest request) async => CoreHttpResponse(
                statusCode: 200,
                headers: <String, String>{},
                body: 'not-json',
              ),
              expected: AgentControlsIssueKind.unexpectedResponse,
            ),
            (
              label: 'unauthorized',
              handler: (CoreHttpRequest request) async =>
                  agentControlsJsonResponse(401, errorJson()),
              expected: AgentControlsIssueKind.unauthorized,
            ),
            (
              label: 'permission',
              handler: (CoreHttpRequest request) async =>
                  agentControlsJsonResponse(403, errorJson()),
              expected: AgentControlsIssueKind.permissionDenied,
            ),
            (
              label: 'throttled',
              handler: (CoreHttpRequest request) async =>
                  agentControlsJsonResponse(429, <String, Object?>{
                    'code': 'throttled',
                    'message': 'slow down',
                    'retryAfterSeconds': 7,
                  }),
              expected: AgentControlsIssueKind.throttled,
            ),
          ];
      for (final scenario in scenarios) {
        final AgentControlsTestHarness harness = AgentControlsTestHarness();
        addTearDown(harness.dispose);
        harness.transport.handler = (CoreHttpRequest request, int _) =>
            scenario.handler(request);
        await harness.controller.initialize();
        expect(
          harness.controller.loadIssue?.kind,
          scenario.expected,
          reason: scenario.label,
        );
        expect(harness.controller.hasLoaded, isFalse, reason: scenario.label);
        if (scenario.expected == AgentControlsIssueKind.unauthorized) {
          expect(harness.controller.requiresReauth, isTrue);
        }
      }

      final AgentControlsTestHarness recover = AgentControlsTestHarness();
      addTearDown(recover.dispose);
      recover.transport.enqueueJson(500, body: errorJson());
      await recover.controller.initialize();
      expect(
        recover.controller.loadIssue?.kind,
        AgentControlsIssueKind.serviceUnavailable,
      );
      expect(recover.controller.canRetryLoad, isTrue);
      recover.enqueueInitial();
      await recover.controller.refresh();
      expect(recover.controller.hasLoaded, isTrue);
      expect(recover.controller.loadIssue, isNull);
    });

    test(
      'refresh failure preserves unsaved controls and rule editor edits, '
      'and retry refreshes live reads without overwriting the drafts',
      () async {
        final AgentControlsTestHarness harness = AgentControlsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          rules: <Map<String, Object?>>[
            policyRuleJson(id: 'pr_1', effect: 'allow'),
          ],
          account: accountJson(spendLimitMinor: 2500, spendCurrency: 'USD'),
          responseDesign: responseDesignJson(instructionText: 'Saved design.'),
        );
        harness.controller.setSpendLimitDraft('75.00');
        harness.controller.setSpendCurrencyDraft('EUR');
        harness.controller.setResponseDesignDraft('Unsaved design.');
        harness.controller.openCreateRule();
        harness.controller.setRuleEffect(PolicyEffect.deny);

        harness.transport.enqueueJson(500, body: errorJson());
        await harness.controller.refresh();

        expect(
          harness.controller.loadIssue?.kind,
          AgentControlsIssueKind.serviceUnavailable,
        );
        expect(harness.controller.hasLoaded, isTrue);
        expect(harness.controller.spendLimitDraft, '75.00');
        expect(harness.controller.spendCurrencyDraft, 'EUR');
        expect(harness.controller.responseDesignDraft, 'Unsaved design.');
        expect(harness.controller.isRuleEditorOpen, isTrue);
        expect(harness.controller.ruleEffectDraft, PolicyEffect.deny);
        expect(
          harness.controller.policyRules.single.effect,
          PolicyEffect.allow,
        );

        harness.enqueueInitial(
          rules: <Map<String, Object?>>[
            policyRuleJson(id: 'pr_1', effect: 'approvalRequired'),
          ],
          account: accountJson(spendLimitMinor: 1000, spendCurrency: 'USD'),
          responseDesign: responseDesignJson(instructionText: 'Server design.'),
        );
        await harness.controller.refresh();
        expect(harness.controller.loadIssue, isNull);
        expect(
          harness.controller.policyRules.single.effect,
          PolicyEffect.approvalRequired,
        );
        expect(harness.controller.spendLimitDraft, '75.00');
        expect(harness.controller.spendCurrencyDraft, 'EUR');
        expect(harness.controller.responseDesignDraft, 'Unsaved design.');
      },
    );

    test(
      'offline start reads cached controls read-only, blocks every save, and '
      'reconnect reconciles reads before enabling writes',
      () async {
        final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
        final AgentControlsTestHarness online = AgentControlsTestHarness(
          cacheStore: store,
        );
        await online.loadInitial(
          rules: <Map<String, Object?>>[
            policyRuleJson(
              id: 'pr_1',
              actionCategory: 'messaging',
              scopeType: 'allFriends',
              effect: 'allow',
            ),
          ],
          responseDesign: responseDesignJson(instructionText: 'Cached design.'),
          account: accountJson(spendLimitMinor: 5000, spendCurrency: 'USD'),
          friendships: <Map<String, Object?>>[
            agentControlsFriendViewFixture(id: 'fr_active', displayName: 'Zoe'),
          ],
          groups: <Map<String, Object?>>[agentControlsFriendGroupFixture()],
        );
        await online.dispose();

        final AgentControlsTestHarness offline = AgentControlsTestHarness(
          connection: ConnectionStatus.offline,
          cacheStore: store,
        );
        addTearDown(offline.dispose);
        await offline.controller.initialize();

        expect(offline.controller.hasLoaded, isTrue);
        expect(offline.controller.isOffline, isTrue);
        expect(offline.controller.policyRules, hasLength(1));
        expect(offline.controller.responseDesignDraft, 'Cached design.');
        expect(offline.controller.spendLimitDraft, '50.00');
        expect(offline.controller.spendCurrencyDraft, 'USD');
        expect(offline.controller.consentingFriends.single.id, 'acc_2');
        expect(offline.controller.friendGroups.single.friendGroup.id, 'fg_1');
        expect(offline.transport.requests, isEmpty);
        expect(offline.controller.canSaveControls, isFalse);
        expect(offline.controller.canMutateRules, isFalse);
        expect(
          offline.controller
              .writeDecision(OfflineActionKind.policyRuleMutation)
              .blockReason,
          OfflineBlockReason.offline,
        );

        expect(
          (await offline.controller.saveControls()).issue?.kind,
          AgentControlsIssueKind.offline,
        );
        offline.controller.openCreateRule();
        expect(
          (await offline.controller.submitRule()).issue?.kind,
          AgentControlsIssueKind.offline,
        );
        expect(
          (await offline.controller.deletePolicyRule('pr_1')).issue?.kind,
          AgentControlsIssueKind.offline,
        );
        expect(offline.transport.requests, isEmpty);
        expect(offline.controller.policyRules, hasLength(1));

        offline.enqueueInitial(
          rules: <Map<String, Object?>>[
            policyRuleJson(
              id: 'pr_1',
              actionCategory: 'messaging',
              scopeType: 'allFriends',
              effect: 'deny',
            ),
          ],
          account: accountJson(spendLimitMinor: 9000, spendCurrency: 'EUR'),
          responseDesign: responseDesignJson(instructionText: 'Fresh design.'),
        );
        offline.connectivity.setStatus(ConnectionStatus.online);
        await _flushMicrotasks();

        expect(offline.transport.requests, hasLength(5));
        expect(offline.controller.isOffline, isFalse);
        expect(offline.controller.canSaveControls, isTrue);
        expect(offline.controller.canMutateRules, isTrue);
        expect(offline.controller.spendLimitDraft, '90.00');
        expect(offline.controller.responseDesignDraft, 'Fresh design.');
        expect(offline.controller.policyRules.single.effect, PolicyEffect.deny);
      },
    );

    test(
      'offline start without cache reports unavailable and sends no reads',
      () async {
        final AgentControlsTestHarness harness = AgentControlsTestHarness(
          connection: ConnectionStatus.offline,
        );
        addTearDown(harness.dispose);
        await harness.controller.initialize();
        expect(harness.controller.hasLoaded, isFalse);
        expect(harness.controller.isOffline, isTrue);
        expect(harness.controller.loadIssue, isNull);
        expect(harness.transport.requests, isEmpty);
      },
    );

    test(
      'controls validation enforces paired spend limit and currency, '
      'decimal limits, currency format, and response design length',
      () async {
        final AgentControlsTestHarness harness = AgentControlsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();
        final int baseline = harness.transport.requests.length;

        harness.controller.setSpendLimitDraft('25');
        AgentControlsActionResult result = await harness.controller
            .saveControls();
        expect(
          result.issue?.kind,
          AgentControlsIssueKind.spendCurrencyRequired,
        );
        expect(
          harness.controller.spendCurrencyFieldIssue?.kind,
          AgentControlsIssueKind.spendCurrencyRequired,
        );

        harness.controller.setSpendLimitDraft('');
        harness.controller.setSpendCurrencyDraft('USD');
        result = await harness.controller.saveControls();
        expect(result.issue?.kind, AgentControlsIssueKind.spendLimitRequired);
        expect(
          harness.controller.spendLimitFieldIssue?.kind,
          AgentControlsIssueKind.spendLimitRequired,
        );

        harness.controller.setSpendLimitDraft('-5');
        result = await harness.controller.saveControls();
        expect(result.issue?.kind, AgentControlsIssueKind.spendLimitInvalid);

        harness.controller.setSpendLimitDraft('1.234');
        result = await harness.controller.saveControls();
        expect(result.issue?.kind, AgentControlsIssueKind.spendLimitInvalid);

        harness.controller.setSpendLimitDraft('12.50');
        harness.controller.setSpendCurrencyDraft('US');
        result = await harness.controller.saveControls();
        expect(result.issue?.kind, AgentControlsIssueKind.spendCurrencyInvalid);

        harness.controller.setSpendCurrencyDraft('USD');
        harness.controller.setResponseDesignDraft('a' * 2001);
        result = await harness.controller.saveControls();
        expect(
          result.issue?.kind,
          AgentControlsIssueKind.responseDesignTooLong,
        );
        expect(
          harness.controller.responseDesignFieldIssue?.kind,
          AgentControlsIssueKind.responseDesignTooLong,
        );

        expect(harness.transport.requests, hasLength(baseline));
        expect(harness.controller.controlsDirty, isTrue);
      },
    );

    test('saveControls pairs spendLimitMinor with normalized spendCurrency via '
        'C-011, saves response design via C-038, refreshes displayed state, '
        'and prevents duplicate submits', () async {
      final AgentControlsTestHarness harness = AgentControlsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial();
      final int baseline = harness.transport.requests.length;

      harness.controller.setSpendLimitDraft('25.50');
      harness.controller.setSpendCurrencyDraft('usd');
      harness.controller.setResponseDesignDraft('Warm and brief.');

      final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
      int calls = 0;
      harness.transport.handler = (CoreHttpRequest request, int _) {
        calls++;
        if (calls == 1) {
          return gate.future;
        }
        return Future<CoreHttpResponse>.value(
          agentControlsJsonResponse(
            200,
            responseDesignJson(instructionText: 'Warm and brief.'),
          ),
        );
      };
      final Future<AgentControlsActionResult> first = harness.controller
          .saveControls();
      await Future<void>.delayed(Duration.zero);
      expect(harness.controller.isSavingControls, isTrue);
      expect(harness.controller.canSaveControls, isFalse);
      final AgentControlsActionResult duplicate = await harness.controller
          .saveControls();
      expect(duplicate.issue?.kind, AgentControlsIssueKind.busy);
      expect(harness.transport.requests, hasLength(baseline + 1));

      gate.complete(
        agentControlsJsonResponse(
          200,
          accountJson(spendLimitMinor: 2550, spendCurrency: 'USD'),
        ),
      );
      final AgentControlsActionResult result = await first;
      harness.transport.handler = null;

      expect(result.isSuccess, isTrue);
      expect(harness.controller.isSavingControls, isFalse);
      expect(harness.controller.controlsDirty, isFalse);
      expect(harness.controller.spendLimitDraft, '25.50');
      expect(harness.controller.spendCurrencyDraft, 'USD');
      expect(harness.controller.responseDesignDraft, 'Warm and brief.');
      expect(harness.controller.account?.spendLimitMinor, 2550);
      expect(harness.controller.account?.spendCurrency, 'USD');
      expect(
        harness.controller.responseDesign?.instructionText,
        'Warm and brief.',
      );
      expect(
        harness.controller.takeFeedback()?.kind,
        AgentControlsFeedbackKind.controlsSaved,
      );

      final List<CoreHttpRequest> requests = harness.transport.requests;
      expect(requests, hasLength(baseline + 2));
      expect(requests[baseline].method, CoreHttpMethod.patch);
      expect(requests[baseline].uri.path, '/v1/account');
      expect(jsonBodyOf(requests[baseline]), <String, Object?>{
        'spendLimitMinor': 2550,
        'spendCurrency': 'USD',
      });
      expect(requests[baseline + 1].method, CoreHttpMethod.put);
      expect(requests[baseline + 1].uri.path, '/v1/response-design');
      expect(jsonBodyOf(requests[baseline + 1]), <String, Object?>{
        'instructionText': 'Warm and brief.',
      });
      expect(
        requests[baseline].headers['X-Correlation-Id'],
        'corr-agent-controls-test',
      );
      expect(
        requests[baseline + 1].headers['Authorization'],
        'Bearer access-agent-controls',
      );
    });

    test(
      'clearing both spend limit fields sends the C-011 null pair',
      () async {
        final AgentControlsTestHarness harness = AgentControlsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          account: accountJson(spendLimitMinor: 5000, spendCurrency: 'USD'),
        );
        final int baseline = harness.transport.requests.length;
        harness.controller.setSpendLimitDraft('');
        harness.controller.setSpendCurrencyDraft('');
        harness.controller.setResponseDesignDraft('Still concise.');
        harness.transport.enqueueJson(200, body: accountJson());
        harness.transport.enqueueJson(
          200,
          body: responseDesignJson(instructionText: 'Still concise.'),
        );
        final AgentControlsActionResult result = await harness.controller
            .saveControls();
        expect(result.isSuccess, isTrue);
        expect(harness.controller.spendLimitDraft, isEmpty);
        expect(harness.controller.spendCurrencyDraft, isEmpty);
        expect(
          jsonBodyOf(harness.transport.requests[baseline]),
          <String, Object?>{'spendLimitMinor': null, 'spendCurrency': null},
        );
      },
    );

    test('controls save failure preserves unsaved edits, exposes retry, and '
        'retry recovers after a server failure on either call', () async {
      final AgentControlsTestHarness harness = AgentControlsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        account: accountJson(spendLimitMinor: 1000, spendCurrency: 'USD'),
        responseDesign: responseDesignJson(instructionText: 'Previous design.'),
      );
      final int baseline = harness.transport.requests.length;
      harness.controller.setSpendLimitDraft('40.00');
      harness.controller.setSpendCurrencyDraft('EUR');
      harness.controller.setResponseDesignDraft('New design.');

      harness.transport.enqueueJson(500, body: errorJson());
      final AgentControlsActionResult failed = await harness.controller
          .saveControls();
      expect(failed.issue?.kind, AgentControlsIssueKind.serviceUnavailable);
      expect(
        harness.controller.controlsIssue?.kind,
        AgentControlsIssueKind.serviceUnavailable,
      );
      expect(harness.controller.canRetryControls, isTrue);
      expect(harness.controller.spendLimitDraft, '40.00');
      expect(harness.controller.spendCurrencyDraft, 'EUR');
      expect(harness.controller.responseDesignDraft, 'New design.');
      expect(
        harness.controller.responseDesign?.instructionText,
        'Previous design.',
      );
      expect(harness.transport.requests, hasLength(baseline + 1));

      harness.transport.enqueueJson(
        200,
        body: accountJson(spendLimitMinor: 4000, spendCurrency: 'EUR'),
      );
      harness.transport.enqueueJson(500, body: errorJson());
      final AgentControlsActionResult partial = await harness.controller
          .retrySaveControls();
      expect(partial.isSuccess, isFalse);
      expect(partial.issue?.kind, AgentControlsIssueKind.serviceUnavailable);
      expect(harness.controller.spendLimitDraft, '40.00');
      expect(harness.controller.responseDesignDraft, 'New design.');
      expect(
        harness.controller.responseDesign?.instructionText,
        'Previous design.',
      );
      expect(harness.transport.requests, hasLength(baseline + 3));

      harness.transport.enqueueJson(
        200,
        body: accountJson(spendLimitMinor: 4000, spendCurrency: 'EUR'),
      );
      harness.transport.enqueueJson(
        200,
        body: responseDesignJson(instructionText: 'New design.'),
      );
      final AgentControlsActionResult recovered = await harness.controller
          .retrySaveControls();
      expect(recovered.isSuccess, isTrue);
      expect(harness.controller.controlsIssue, isNull);
      expect(harness.controller.spendLimitMinor, 4000);
      expect(harness.controller.spendCurrency, 'EUR');
      expect(harness.controller.responseDesign?.instructionText, 'New design.');
      expect(harness.controller.spendLimitDraft, '40.00');
      expect(harness.controller.spendCurrencyDraft, 'EUR');
      expect(harness.controller.responseDesignDraft, 'New design.');
    });

    test('rule create validates scope, checks C-036 conflicts, posts C-035, '
        'and upserts the server-projected rule', () async {
      final AgentControlsTestHarness harness = AgentControlsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        friendships: <Map<String, Object?>>[
          agentControlsFriendViewFixture(id: 'fr_active', displayName: 'Zoe'),
        ],
        groups: <Map<String, Object?>>[agentControlsFriendGroupFixture()],
      );
      final int baseline = harness.transport.requests.length;
      harness.controller.openCreateRule();
      harness.controller.setRuleScopeType(PolicyScopeType.friend);
      expect(harness.controller.isRuleEditorOpen, isTrue);
      final AgentControlsActionResult invalid = await harness.controller
          .submitRule();
      expect(invalid.issue?.kind, AgentControlsIssueKind.ruleFriendRequired);
      expect(harness.transport.requests, hasLength(baseline));

      harness.controller.setRuleScopeAccountId('acc_2');
      harness.controller.setRuleActionCategory(PolicyActionCategory.scheduling);
      harness.controller.setRuleEffect(PolicyEffect.approvalRequired);
      harness.transport.enqueueJson(200, body: policyRuleValidationJson());
      harness.transport.enqueueJson(
        201,
        body: policyRuleJson(
          id: 'pr_new',
          actionCategory: 'scheduling',
          scopeType: 'friend',
          scopeAccountId: 'acc_2',
          effect: 'approvalRequired',
        ),
      );
      final AgentControlsActionResult created = await harness.controller
          .submitRule();

      expect(created.isSuccess, isTrue);
      expect(harness.controller.isRuleEditorOpen, isFalse);
      expect(harness.controller.editingRuleId, isNull);
      expect(harness.controller.policyRules, hasLength(1));
      expect(harness.controller.policyRules.single.id, 'pr_new');
      expect(
        harness.controller.takeFeedback()?.kind,
        AgentControlsFeedbackKind.ruleCreated,
      );
      final List<CoreHttpRequest> requests = harness.transport.requests;
      expect(requests, hasLength(baseline + 2));
      expect(requests[baseline].method, CoreHttpMethod.post);
      expect(requests[baseline].uri.path, '/v1/policy-rules/validation');
      expect(jsonBodyOf(requests[baseline]), <String, Object?>{
        'actionCategory': 'scheduling',
        'scopeType': 'friend',
        'scopeAccountId': 'acc_2',
        'effect': 'approvalRequired',
      });
      expect(requests[baseline + 1].method, CoreHttpMethod.post);
      expect(requests[baseline + 1].uri.path, '/v1/policy-rules');
      expect(jsonBodyOf(requests[baseline + 1]), <String, Object?>{
        'actionCategory': 'scheduling',
        'scopeType': 'friend',
        'scopeAccountId': 'acc_2',
        'effect': 'approvalRequired',
      });
    });

    test('rule edit checks C-036 with policyRuleId, patches C-037, and keeps '
        'the previous rule on a failed save with a defined retry', () async {
      final AgentControlsTestHarness harness = AgentControlsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        rules: <Map<String, Object?>>[
          policyRuleJson(
            id: 'pr_1',
            actionCategory: 'messaging',
            scopeType: 'allFriends',
            effect: 'allow',
          ),
        ],
        groups: <Map<String, Object?>>[agentControlsFriendGroupFixture()],
      );
      final int baseline = harness.transport.requests.length;
      final PolicyRule existing = harness.controller.policyRules.single;
      harness.controller.openEditRule(existing);
      harness.controller.setRuleScopeType(PolicyScopeType.friendGroup);
      harness.controller.setRuleScopeFriendGroupId('fg_1');
      harness.controller.setRuleEffect(PolicyEffect.deny);

      harness.transport.enqueueJson(200, body: policyRuleValidationJson());
      harness.transport.enqueueJson(500, body: errorJson());
      final AgentControlsActionResult failed = await harness.controller
          .submitRule();
      expect(failed.issue?.kind, AgentControlsIssueKind.serviceUnavailable);
      expect(
        harness.controller.ruleIssue?.kind,
        AgentControlsIssueKind.serviceUnavailable,
      );
      expect(harness.controller.canRetryRule, isTrue);
      expect(harness.controller.isRuleEditorOpen, isTrue);
      expect(harness.controller.policyRules.single.effect, PolicyEffect.allow);
      expect(harness.controller.policyRules, hasLength(1));
      expect(harness.controller.ruleScopeFriendGroupIdDraft, 'fg_1');

      final CoreHttpRequest validationRequest =
          harness.transport.requests[baseline];
      expect(validationRequest.uri.path, '/v1/policy-rules/validation');
      expect(jsonBodyOf(validationRequest), <String, Object?>{
        'policyRuleId': 'pr_1',
        'actionCategory': 'messaging',
        'scopeType': 'friendGroup',
        'scopeFriendGroupId': 'fg_1',
        'effect': 'deny',
      });
      expect(
        harness.transport.requests[baseline + 1].uri.path,
        '/v1/policy-rules/pr_1',
      );

      harness.transport.enqueueJson(
        200,
        body: policyRuleJson(
          id: 'pr_1',
          actionCategory: 'messaging',
          scopeType: 'friendGroup',
          scopeFriendGroupId: 'fg_1',
          effect: 'deny',
        ),
      );
      final AgentControlsActionResult recovered = await harness.controller
          .retryRuleSave();
      expect(recovered.isSuccess, isTrue);
      expect(harness.controller.isRuleEditorOpen, isFalse);
      expect(harness.controller.ruleIssue, isNull);
      expect(harness.controller.policyRules.single.effect, PolicyEffect.deny);
      expect(harness.controller.policyRules.single.scopeFriendGroupId, 'fg_1');
      expect(
        harness.controller.takeFeedback()?.kind,
        AgentControlsFeedbackKind.ruleUpdated,
      );
      final CoreHttpRequest patchRequest =
          harness.transport.requests[baseline + 2];
      expect(patchRequest.method, CoreHttpMethod.patch);
      expect(patchRequest.uri.path, '/v1/policy-rules/pr_1');
      expect(jsonBodyOf(patchRequest), <String, Object?>{
        'actionCategory': 'messaging',
        'scopeType': 'friendGroup',
        'scopeFriendGroupId': 'fg_1',
        'effect': 'deny',
      });
    });

    test('conflict warning returns before storage, names both rules through '
        'C-036, and Save anyway persists while narrowing governs', () async {
      final AgentControlsTestHarness harness = AgentControlsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        rules: <Map<String, Object?>>[
          policyRuleJson(
            id: 'pr_broader',
            actionCategory: 'messaging',
            scopeType: 'allFriends',
            effect: 'allow',
          ),
        ],
        groups: <Map<String, Object?>>[agentControlsFriendGroupFixture()],
      );
      final int baseline = harness.transport.requests.length;
      harness.controller.openCreateRule();
      harness.controller.setRuleScopeType(PolicyScopeType.friendGroup);
      harness.controller.setRuleScopeFriendGroupId('fg_1');
      harness.controller.setRuleEffect(PolicyEffect.deny);

      harness.transport.enqueueJson(
        200,
        body: policyRuleValidationJson(
          conflicts: <Object?>[
            agentControlsConflictFixture(
              broaderId: 'pr_broader',
              narrowerId: 'pr_new',
              narrowerScopeFriendGroupId: 'fg_1',
              broaderEffect: 'allow',
              narrowerEffect: 'deny',
            ),
          ],
        ),
      );
      final AgentControlsActionResult conflict = await harness.controller
          .submitRule();
      expect(conflict.isSuccess, isFalse);
      expect(conflict.requiresConflictConfirmation, isTrue);
      expect(harness.controller.awaitingConflictConfirmation, isTrue);
      expect(harness.controller.ruleConflicts, hasLength(1));
      expect(
        harness.controller.ruleConflicts.single.broaderRule.id,
        'pr_broader',
      );
      expect(harness.controller.ruleConflicts.single.narrowerRule.id, 'pr_new');
      expect(harness.controller.policyRules, hasLength(1));
      expect(harness.transport.requests, hasLength(baseline + 1));
      expect(harness.controller.isRuleEditorOpen, isTrue);

      harness.transport.enqueueJson(
        201,
        body: policyRuleJson(
          id: 'pr_new',
          actionCategory: 'messaging',
          scopeType: 'friendGroup',
          scopeFriendGroupId: 'fg_1',
          effect: 'deny',
        ),
      );
      final AgentControlsActionResult saved = await harness.controller
          .confirmConflictedRule();
      expect(saved.isSuccess, isTrue);
      expect(harness.controller.isRuleEditorOpen, isFalse);
      expect(harness.controller.policyRules, hasLength(2));
      expect(harness.controller.policyConflicts, hasLength(1));
      expect(harness.controller.ruleConflicts, isEmpty);
      expect(
        harness.controller.policyConflicts.single.narrowerRule.effect,
        PolicyEffect.deny,
      );
      expect(harness.transport.requests, hasLength(baseline + 2));
      expect(harness.transport.requests.last.uri.path, '/v1/policy-rules');

      harness.controller.openEditRule(harness.controller.policyRules.last);
      harness.controller.setRuleEffect(PolicyEffect.allow);
      harness.transport.enqueueJson(200, body: policyRuleValidationJson());
      harness.transport.enqueueJson(
        200,
        body: policyRuleJson(
          id: 'pr_new',
          actionCategory: 'messaging',
          scopeType: 'friendGroup',
          scopeFriendGroupId: 'fg_1',
          effect: 'allow',
        ),
      );
      final AgentControlsActionResult resolved = await harness.controller
          .submitRule();
      expect(resolved.isSuccess, isTrue);
      expect(harness.controller.policyConflicts, isEmpty);
    });

    test('validation failure on rule save keeps previous rule and retries '
        'through C-036 before persisting', () async {
      final AgentControlsTestHarness harness = AgentControlsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        rules: <Map<String, Object?>>[
          policyRuleJson(id: 'pr_1', effect: 'allow'),
        ],
      );
      final int baseline = harness.transport.requests.length;
      harness.controller.openEditRule(harness.controller.policyRules.single);
      harness.controller.setRuleEffect(PolicyEffect.deny);
      harness.transport.enqueueJson(500, body: errorJson());
      final AgentControlsActionResult failed = await harness.controller
          .submitRule();
      expect(failed.issue?.kind, AgentControlsIssueKind.serviceUnavailable);
      expect(harness.controller.canRetryRule, isTrue);
      expect(harness.controller.policyRules.single.effect, PolicyEffect.allow);

      harness.transport.enqueueJson(200, body: policyRuleValidationJson());
      harness.transport.enqueueJson(
        200,
        body: policyRuleJson(id: 'pr_1', effect: 'deny'),
      );
      final AgentControlsActionResult recovered = await harness.controller
          .retryRuleSave();
      expect(recovered.isSuccess, isTrue);
      expect(harness.transport.requests, hasLength(baseline + 3));
      expect(
        harness.transport.requests[baseline + 1].uri.path,
        '/v1/policy-rules/validation',
      );
      expect(
        harness.transport.requests[baseline + 2].uri.path,
        '/v1/policy-rules/pr_1',
      );
      expect(harness.controller.policyRules.single.effect, PolicyEffect.deny);
    });

    test('rule delete sends C-037, keeps the previous rule on failure, and '
        'retry removes it after server confirmation', () async {
      final AgentControlsTestHarness harness = AgentControlsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        rules: <Map<String, Object?>>[
          policyRuleJson(id: 'pr_1', effect: 'allow'),
        ],
      );
      final int baseline = harness.transport.requests.length;
      harness.transport.enqueueJson(500, body: errorJson());
      final AgentControlsActionResult failed = await harness.controller
          .deletePolicyRule('pr_1');
      expect(failed.issue?.kind, AgentControlsIssueKind.serviceUnavailable);
      expect(
        harness.controller.deleteIssue?.kind,
        AgentControlsIssueKind.serviceUnavailable,
      );
      expect(harness.controller.deleteErrorRuleId, 'pr_1');
      expect(harness.controller.policyRules, hasLength(1));
      expect(harness.controller.canMutateRules, isTrue);

      harness.transport.enqueue(agentControlsNoContent());
      final AgentControlsActionResult deleted = await harness.controller
          .retryDeleteRule();
      expect(deleted.isSuccess, isTrue);
      expect(harness.controller.deleteIssue, isNull);
      expect(harness.controller.policyRules, isEmpty);
      expect(
        harness.controller.takeFeedback()?.kind,
        AgentControlsFeedbackKind.ruleDeleted,
      );
      expect(harness.transport.requests, hasLength(baseline + 2));
      expect(
        harness.transport.requests[baseline].method,
        CoreHttpMethod.delete,
      );
      expect(
        harness.transport.requests[baseline].uri.path,
        '/v1/policy-rules/pr_1',
      );
    });
  });
}
