import 'dart:async';

import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/agent_controls/agent_controls.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/fake_core_transport.dart';
import 'agent_controls_test_harness.dart';

const List<Size> _targets = <Size>[Size(320, 640), Size(430, 932)];
const List<ThemeMode> _modes = <ThemeMode>[ThemeMode.light, ThemeMode.dark];
const List<double> _scales = <double>[1.0, 2.0];

Future<AgentControlsTestHarness> _buildState(String state) async {
  switch (state) {
    case 'loading':
      final AgentControlsTestHarness harness = AgentControlsTestHarness();
      harness.transport.handler = (CoreHttpRequest request, int _) =>
          Completer<CoreHttpResponse>().future;
      return harness;
    case 'empty':
      final AgentControlsTestHarness harness = AgentControlsTestHarness();
      await harness.loadInitial();
      return harness;
    case 'loadError':
      final AgentControlsTestHarness harness = AgentControlsTestHarness();
      harness.transport.enqueueJson(500, body: errorJson());
      await harness.controller.initialize();
      return harness;
    case 'refreshErrorPreserving':
      final AgentControlsTestHarness harness = AgentControlsTestHarness();
      await harness.loadInitial(
        account: accountJson(spendLimitMinor: 2500, spendCurrency: 'USD'),
        responseDesign: responseDesignJson(instructionText: 'Saved design.'),
      );
      harness.controller.setResponseDesignDraft('Unsaved draft.');
      harness.transport.enqueueJson(500, body: errorJson());
      await harness.controller.refresh();
      return harness;
    case 'offlineCached':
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
        account: accountJson(spendLimitMinor: 5000, spendCurrency: 'USD'),
        responseDesign: responseDesignJson(instructionText: 'Cached design.'),
        friendships: <Map<String, Object?>>[
          agentControlsFriendViewFixture(id: 'fr_active', displayName: 'Zoe'),
        ],
        groups: <Map<String, Object?>>[agentControlsFriendGroupFixture()],
      );
      await online.dispose();
      final AgentControlsTestHarness harness = AgentControlsTestHarness(
        connection: ConnectionStatus.offline,
        cacheStore: store,
      );
      await harness.controller.initialize();
      return harness;
    case 'offlineNoCache':
      final AgentControlsTestHarness harness = AgentControlsTestHarness(
        connection: ConnectionStatus.offline,
      );
      await harness.controller.initialize();
      return harness;
    case 'loaded':
      final AgentControlsTestHarness harness = AgentControlsTestHarness();
      await harness.loadInitial(
        rules: <Map<String, Object?>>[
          policyRuleJson(
            id: 'pr_1',
            actionCategory: 'messaging',
            scopeType: 'allFriends',
            effect: 'allow',
          ),
        ],
        account: accountJson(spendLimitMinor: 5000, spendCurrency: 'USD'),
        responseDesign: responseDesignJson(
          instructionText: 'Keep replies short.',
        ),
        friendships: <Map<String, Object?>>[
          agentControlsFriendViewFixture(id: 'fr_active', displayName: 'Zoe'),
        ],
        groups: <Map<String, Object?>>[agentControlsFriendGroupFixture()],
      );
      return harness;
    case 'policyConflict':
      final AgentControlsTestHarness harness = AgentControlsTestHarness();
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
      await harness.controller.submitRule();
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
      await harness.controller.confirmConflictedRule();
      return harness;
    case 'policyRuleError':
      final AgentControlsTestHarness harness = AgentControlsTestHarness();
      await harness.loadInitial(
        rules: <Map<String, Object?>>[
          policyRuleJson(
            id: 'pr_1',
            actionCategory: 'messaging',
            scopeType: 'allFriends',
            effect: 'allow',
          ),
        ],
      );
      harness.transport.enqueueJson(500, body: errorJson());
      await harness.controller.deletePolicyRule('pr_1');
      return harness;
    case 'controlsSaveError':
      final AgentControlsTestHarness harness = AgentControlsTestHarness();
      await harness.loadInitial(
        account: accountJson(spendLimitMinor: 1000, spendCurrency: 'USD'),
        responseDesign: responseDesignJson(instructionText: 'Old design.'),
      );
      harness.controller.setSpendLimitDraft('40.00');
      harness.controller.setSpendCurrencyDraft('EUR');
      harness.controller.setResponseDesignDraft('New design.');
      harness.transport.enqueueJson(500, body: errorJson());
      await harness.controller.saveControls();
      return harness;
    default:
      throw ArgumentError.value(state, 'state', 'Unknown render state.');
  }
}

String _expectedTextFor(String state) {
  return switch (state) {
    'loading' => 'Loading your agent controls…',
    'empty' => 'No policy rules yet',
    'loadError' => "We couldn't load your agent controls",
    'refreshErrorPreserving' => "We couldn't refresh your agent controls",
    'offlineCached' =>
      'Showing saved policy rules, spend limit, and response design. Reconnect '
          'to make changes.',
    'offlineNoCache' => 'Reconnect to load your agent controls.',
    'loaded' => 'Spend limit and response design',
    'policyConflict' => 'Policy rules conflict',
    'policyRuleError' => "We couldn't delete that rule",
    'controlsSaveError' => "We couldn't save your controls",
    _ => 'Agent Controls',
  };
}

void main() {
  testWidgets(
    'every declared Screen 6 Phase 2 state renders at 320 and 430 px portrait, '
    'light and dark, with enlarged text without overflow',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const List<String> states = <String>[
        'loading',
        'empty',
        'loadError',
        'refreshErrorPreserving',
        'offlineCached',
        'offlineNoCache',
        'loaded',
        'policyConflict',
        'policyRuleError',
        'controlsSaveError',
      ];
      for (final String state in states) {
        final AgentControlsTestHarness harness = await _buildState(state);
        for (final Size size in _targets) {
          for (final ThemeMode mode in _modes) {
            for (final double scale in _scales) {
              final String reason =
                  '$state @ ${size.width.toInt()}px ${mode.name} x$scale';
              await pumpAgentControlsSurface(
                tester,
                wrapAgentControlsWidget(
                  harness,
                  AgentControlsScreen(
                    key: ValueKey<String>(
                      'agent-controls-$state-${size.width}-${mode.name}-$scale',
                    ),
                    controller: harness.controller,
                    onNavigate: (String _) {},
                  ),
                  themeMode: mode,
                  textScale: scale,
                  disableAnimations: true,
                ),
                size: size,
              );
              expect(tester.takeException(), isNull, reason: reason);
              expect(
                find.text(_expectedTextFor(state)),
                findsWidgets,
                reason: reason,
              );
              expect(find.text('Agent Controls'), findsWidgets, reason: reason);
            }
          }
        }
        await harness.dispose();
      }
    },
  );
}
