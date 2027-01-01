import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/agent_controls/agent_controls.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/fake_core_transport.dart';
import 'agent_controls_test_harness.dart';

const Size _defaultSurface = Size(430, 932);

Future<void> _pumpScreen(
  WidgetTester tester,
  AgentControlsTestHarness harness, {
  Key? key,
  ValueChanged<String>? onNavigate,
  Size size = _defaultSurface,
  bool settle = true,
  ThemeMode themeMode = ThemeMode.light,
  double textScale = 1.0,
  bool disableAnimations = true,
}) async {
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await pumpAgentControlsSurface(
    tester,
    wrapAgentControlsWidget(
      harness,
      AgentControlsScreen(
        key: key,
        controller: harness.controller,
        onNavigate: onNavigate,
      ),
      themeMode: themeMode,
      textScale: textScale,
      disableAnimations: disableAnimations,
    ),
    size: size,
  );
  if (settle) {
    await tester.pumpAndSettle();
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pump();
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump();
}

Finder _primaryButton(String label) =>
    find.widgetWithText(EnvoyPrimaryButton, label);

Finder _secondaryButton(String label) =>
    find.widgetWithText(EnvoySecondaryButton, label);

Future<void> _selectDropdown(
  WidgetTester tester,
  String key,
  String optionLabel,
) async {
  await _tap(tester, find.byKey(ValueKey<String>(key)));
  await tester.pumpAndSettle();
  await _tap(tester, find.text(optionLabel).last);
  await tester.pumpAndSettle();
}

void main() {
  group(
    'Screen 6 Agent Controls /agent-controls (FEAT-006, C-035–C-038, C-011, '
    'C-018, C-019, C-023)',
    () {
      testWidgets(
        'renders the controls form, policy rules by category with deny '
        'statements, related destinations, and no deferred connected accounts',
        (WidgetTester tester) async {
          final AgentControlsTestHarness harness = AgentControlsTestHarness();
          addTearDown(harness.dispose);
          await harness.loadInitial(
            rules: <Map<String, Object?>>[
              policyRuleJson(
                id: 'pr_messaging',
                actionCategory: 'messaging',
                scopeType: 'allFriends',
                effect: 'allow',
              ),
              policyRuleJson(
                id: 'pr_scheduling',
                actionCategory: 'scheduling',
                scopeType: 'friend',
                scopeAccountId: 'acc_2',
                effect: 'deny',
              ),
              policyRuleJson(
                id: 'pr_purchases',
                actionCategory: 'purchases',
                scopeType: 'friendGroup',
                scopeFriendGroupId: 'fg_1',
                effect: 'approvalRequired',
              ),
            ],
            responseDesign: responseDesignJson(
              instructionText: 'Keep replies short.',
            ),
            account: accountJson(spendLimitMinor: 5000, spendCurrency: 'USD'),
            friendships: <Map<String, Object?>>[
              agentControlsFriendViewFixture(
                id: 'fr_active',
                displayName: 'Zoe',
              ),
            ],
            groups: <Map<String, Object?>>[agentControlsFriendGroupFixture()],
          );
          final List<String> navigated = <String>[];
          final SemanticsHandle semantics = tester.ensureSemantics();
          await _pumpScreen(tester, harness, onNavigate: navigated.add);

          expect(find.text('Agent Controls'), findsOneWidget);
          expect(find.text('Spend limit and response design'), findsOneWidget);
          expect(
            find.text(
              'Envoy disclosure rules still apply. Your personal agent always '
              'identifies itself as an agent and marks its messages as AI.',
            ),
            findsOneWidget,
          );
          final EnvoyTextField limitField = tester.widget<EnvoyTextField>(
            find.byKey(
              const ValueKey<String>('agent-controls-spend-limit-field'),
            ),
          );
          final EnvoyTextField currencyField = tester.widget<EnvoyTextField>(
            find.byKey(
              const ValueKey<String>('agent-controls-spend-currency-field'),
            ),
          );
          final EnvoyTextField designField = tester.widget<EnvoyTextField>(
            find.byKey(
              const ValueKey<String>('agent-controls-response-design-field'),
            ),
          );
          expect(limitField.controller?.text, '50.00');
          expect(currencyField.controller?.text, 'USD');
          expect(designField.controller?.text, 'Keep replies short.');

          expect(find.text('Policy rules'), findsOneWidget);
          expect(
            find.text(
              'Set what your personal agent may do for each action category '
              'and scope. When no rule permits an action, your personal agent '
              'does not take it.',
            ),
            findsOneWidget,
          );
          Finder ruleRow(String id) =>
              find.byKey(ValueKey<String>('agent-controls-rule-$id'));
          expect(
            find.descendant(
              of: ruleRow('pr_messaging'),
              matching: find.text('All friends'),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: ruleRow('pr_messaging'),
              matching: find.text('Allow'),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: ruleRow('pr_scheduling'),
              matching: find.text('Friend: Zoe'),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: ruleRow('pr_scheduling'),
              matching: find.text('Deny'),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: ruleRow('pr_purchases'),
              matching: find.text('Group: Weekend crew'),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: ruleRow('pr_purchases'),
              matching: find.text('Approval required'),
            ),
            findsOneWidget,
          );
          expect(
            find.text(
              'No rule for Data sharing. Missing permission denies this '
              'action.',
            ),
            findsOneWidget,
          );
          expect(find.text('No policy rules yet'), findsNothing);
          expect(
            find.byTooltip('Edit rule: Messaging for All friends: Allow'),
            findsOneWidget,
          );
          expect(
            find.byTooltip('Delete rule: Messaging for All friends: Allow'),
            findsOneWidget,
          );

          expect(find.text('Connected accounts'), findsNothing);
          expect(find.textContaining('Disconnect account'), findsNothing);
          expect(find.textContaining('Google'), findsNothing);
          expect(find.textContaining('Microsoft'), findsNothing);

          expect(find.text('Related destinations'), findsOneWidget);
          await _tap(
            tester,
            find.byKey(
              const ValueKey<String>('agent-controls-related-profile'),
            ),
          );
          expect(navigated.last, AppRoutes.ownerProfile);
          await _tap(
            tester,
            find.byKey(
              const ValueKey<String>('agent-controls-related-payments'),
            ),
          );
          expect(navigated.last, AppRoutes.paymentMethods);
          semantics.dispose();
        },
      );

      testWidgets(
        'empty state shows the blank controls form and deny statement',
        (WidgetTester tester) async {
          final AgentControlsTestHarness harness = AgentControlsTestHarness();
          addTearDown(harness.dispose);
          await harness.loadInitial();
          await _pumpScreen(tester, harness);

          final EnvoyTextField limitField = tester.widget<EnvoyTextField>(
            find.byKey(
              const ValueKey<String>('agent-controls-spend-limit-field'),
            ),
          );
          final EnvoyTextField currencyField = tester.widget<EnvoyTextField>(
            find.byKey(
              const ValueKey<String>('agent-controls-spend-currency-field'),
            ),
          );
          final EnvoyTextField designField = tester.widget<EnvoyTextField>(
            find.byKey(
              const ValueKey<String>('agent-controls-response-design-field'),
            ),
          );
          expect(limitField.controller?.text, isEmpty);
          expect(currencyField.controller?.text, isEmpty);
          expect(designField.controller?.text, isEmpty);
          expect(find.text('No policy rules yet'), findsOneWidget);
          expect(
            find.text(
              'No rule is saved, so missing permission denies every action. '
              'Add a rule to allow, deny, or require approval for a category.',
            ),
            findsOneWidget,
          );
          for (final String category in <String>[
            'Messaging',
            'Scheduling',
            'Data sharing',
            'Purchases',
          ]) {
            expect(
              find.text(
                'No rule for $category. Missing permission denies this '
                'action.',
              ),
              findsOneWidget,
            );
          }
          expect(
            tester
                .widget<EnvoyPrimaryButton>(
                  find.byKey(
                    const ValueKey<String>('agent-controls-save-controls'),
                  ),
                )
                .onPressed,
            isNotNull,
          );
          expect(
            tester
                .widget<EnvoySecondaryButton>(
                  find.byKey(const ValueKey<String>('agent-controls-add-rule')),
                )
                .onPressed,
            isNotNull,
          );
        },
      );

      testWidgets(
        'controls validation names pairing errors and a valid save posts '
        'C-011 and C-038 in order',
        (WidgetTester tester) async {
          final AgentControlsTestHarness harness = AgentControlsTestHarness();
          addTearDown(harness.dispose);
          await harness.loadInitial();
          final int baseline = harness.transport.requests.length;
          await _pumpScreen(tester, harness);

          await tester.enterText(
            find.byKey(
              const ValueKey<String>('agent-controls-spend-limit-field'),
            ),
            '25.00',
          );
          await _tap(tester, _primaryButton('Save controls'));
          await _settle(tester);
          expect(
            find.text('Enter a currency to pair with this spend limit.'),
            findsOneWidget,
          );
          expect(harness.transport.requests, hasLength(baseline));

          await tester.enterText(
            find.byKey(
              const ValueKey<String>('agent-controls-spend-currency-field'),
            ),
            'USD',
          );
          await tester.enterText(
            find.byKey(
              const ValueKey<String>('agent-controls-response-design-field'),
            ),
            'Warm and brief.',
          );
          harness.transport.enqueueJson(
            200,
            body: accountJson(spendLimitMinor: 2500, spendCurrency: 'USD'),
          );
          harness.transport.enqueueJson(
            200,
            body: responseDesignJson(instructionText: 'Warm and brief.'),
          );
          await _tap(tester, _primaryButton('Save controls'));
          await _settle(tester);

          expect(harness.transport.requests, hasLength(baseline + 2));
          expect(
            jsonBodyOf(harness.transport.requests[baseline]),
            <String, Object?>{'spendLimitMinor': 2500, 'spendCurrency': 'USD'},
          );
          expect(
            jsonBodyOf(harness.transport.requests[baseline + 1]),
            <String, Object?>{'instructionText': 'Warm and brief.'},
          );
          expect(find.text('Controls saved.'), findsOneWidget);
          expect(harness.controller.spendLimitMinor, 2500);
          expect(
            harness.controller.responseDesign?.instructionText,
            'Warm and brief.',
          );
        },
      );

      testWidgets(
        'controls save error keeps unsaved edits and inline retry recovers',
        (WidgetTester tester) async {
          final AgentControlsTestHarness harness = AgentControlsTestHarness();
          addTearDown(harness.dispose);
          await harness.loadInitial(
            account: accountJson(spendLimitMinor: 1000, spendCurrency: 'USD'),
            responseDesign: responseDesignJson(
              instructionText: 'Previous design.',
            ),
          );
          await _pumpScreen(tester, harness);
          await tester.enterText(
            find.byKey(
              const ValueKey<String>('agent-controls-spend-limit-field'),
            ),
            '40.00',
          );
          await tester.enterText(
            find.byKey(
              const ValueKey<String>('agent-controls-spend-currency-field'),
            ),
            'EUR',
          );
          await tester.enterText(
            find.byKey(
              const ValueKey<String>('agent-controls-response-design-field'),
            ),
            'New design.',
          );
          harness.transport.enqueueJson(500, body: errorJson());
          await _tap(tester, _primaryButton('Save controls'));
          await _settle(tester);

          expect(find.text("We couldn't save your controls"), findsOneWidget);
          expect(
            find.text(
              'Envoy is having trouble right now. Try again in a moment.',
            ),
            findsOneWidget,
          );
          expect(
            tester
                .widget<EnvoyTextField>(
                  find.byKey(
                    const ValueKey<String>(
                      'agent-controls-response-design-field',
                    ),
                  ),
                )
                .controller
                ?.text,
            'New design.',
          );
          expect(find.text('Retry'), findsOneWidget);

          harness.transport.enqueueJson(
            200,
            body: accountJson(spendLimitMinor: 4000, spendCurrency: 'EUR'),
          );
          harness.transport.enqueueJson(
            200,
            body: responseDesignJson(instructionText: 'New design.'),
          );
          await _tap(tester, find.text('Retry'));
          await _settle(tester);

          expect(find.text("We couldn't save your controls"), findsNothing);
          expect(harness.controller.spendLimitMinor, 4000);
          expect(
            harness.controller.responseDesign?.instructionText,
            'New design.',
          );
          expect(find.text('Controls saved.'), findsOneWidget);
        },
      );

      testWidgets(
        'rule editor validates scope, creates through C-036 then C-035, and '
        'shows the new rule by category',
        (WidgetTester tester) async {
          final AgentControlsTestHarness harness = AgentControlsTestHarness();
          addTearDown(harness.dispose);
          await harness.loadInitial(
            friendships: <Map<String, Object?>>[
              agentControlsFriendViewFixture(
                id: 'fr_active',
                displayName: 'Zoe',
              ),
            ],
            groups: <Map<String, Object?>>[agentControlsFriendGroupFixture()],
          );
          final int baseline = harness.transport.requests.length;
          await _pumpScreen(tester, harness);

          await _tap(tester, _secondaryButton('Add rule'));
          await tester.pumpAndSettle();
          expect(find.text('Add policy rule'), findsOneWidget);
          await _selectDropdown(
            tester,
            'agent-controls-rule-scope-field',
            'One friend',
          );
          await _tap(tester, _primaryButton('Save rule'));
          await _settle(tester);
          expect(find.text('Choose a friend for this rule.'), findsOneWidget);
          expect(harness.transport.requests, hasLength(baseline));

          await _selectDropdown(
            tester,
            'agent-controls-rule-friend-field',
            'Zoe',
          );
          harness.transport.enqueueJson(200, body: policyRuleValidationJson());
          harness.transport.enqueueJson(
            201,
            body: policyRuleJson(
              id: 'pr_new',
              actionCategory: 'messaging',
              scopeType: 'friend',
              scopeAccountId: 'acc_2',
              effect: 'allow',
            ),
          );
          await _tap(tester, _primaryButton('Save rule'));
          await _settle(tester);

          expect(find.text('Add policy rule'), findsNothing);
          final Finder createdRow = find.byKey(
            const ValueKey<String>('agent-controls-rule-pr_new'),
          );
          expect(createdRow, findsOneWidget);
          expect(
            find.descendant(of: createdRow, matching: find.text('Friend: Zoe')),
            findsOneWidget,
          );
          expect(
            find.descendant(of: createdRow, matching: find.text('Allow')),
            findsOneWidget,
          );
          expect(find.text('Policy rule added.'), findsOneWidget);
          expect(harness.transport.requests, hasLength(baseline + 2));
          expect(
            harness.transport.requests[baseline].uri.path,
            '/v1/policy-rules/validation',
          );
          expect(
            harness.transport.requests[baseline + 1].uri.path,
            '/v1/policy-rules',
          );
        },
      );

      testWidgets(
        'policy conflict warning names broader and narrower rules, states '
        'the narrower rule governs, and Save anyway persists',
        (WidgetTester tester) async {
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
              policyRuleJson(
                id: 'pr_narrower',
                actionCategory: 'messaging',
                scopeType: 'friendGroup',
                scopeFriendGroupId: 'fg_1',
                effect: 'allow',
              ),
            ],
            groups: <Map<String, Object?>>[agentControlsFriendGroupFixture()],
          );
          final int baseline = harness.transport.requests.length;
          await _pumpScreen(tester, harness);

          await _tap(
            tester,
            find.byTooltip(
              'Edit rule: Messaging for Group: Weekend crew: Allow',
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Edit policy rule'), findsOneWidget);
          await _selectDropdown(
            tester,
            'agent-controls-rule-effect-field',
            'Deny',
          );
          harness.transport.enqueueJson(
            200,
            body: policyRuleValidationJson(
              conflicts: <Object?>[
                agentControlsConflictFixture(
                  broaderId: 'pr_broader',
                  narrowerId: 'pr_narrower',
                  narrowerScopeFriendGroupId: 'fg_1',
                  broaderEffect: 'allow',
                  narrowerEffect: 'deny',
                ),
              ],
            ),
          );
          await _tap(tester, _primaryButton('Save rule'));
          await _settle(tester);

          expect(
            find.text(
              'Broader rule: Messaging for All friends: Allow\n'
              'Narrower rule: Messaging for Group: Weekend crew: Deny\n'
              'The narrower rule governs until you resolve the conflict.',
            ),
            findsOneWidget,
          );
          expect(_primaryButton('Save anyway'), findsOneWidget);
          expect(harness.transport.requests, hasLength(baseline + 1));
          expect(
            harness.controller.policyRules
                .firstWhere((PolicyRule rule) => rule.id == 'pr_narrower')
                .effect,
            PolicyEffect.allow,
          );

          harness.transport.enqueueJson(
            200,
            body: policyRuleJson(
              id: 'pr_narrower',
              actionCategory: 'messaging',
              scopeType: 'friendGroup',
              scopeFriendGroupId: 'fg_1',
              effect: 'deny',
            ),
          );
          await _tap(tester, _primaryButton('Save anyway'));
          await _settle(tester);

          expect(find.text('Edit policy rule'), findsNothing);
          final Finder updatedRow = find.byKey(
            const ValueKey<String>('agent-controls-rule-pr_narrower'),
          );
          expect(
            find.descendant(
              of: updatedRow,
              matching: find.text('Group: Weekend crew'),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(of: updatedRow, matching: find.text('Deny')),
            findsOneWidget,
          );
          expect(
            find.text(
              'Broader rule: Messaging for All friends: Allow\n'
              'Narrower rule: Messaging for Group: Weekend crew: Deny\n'
              'The narrower rule governs until you resolve the conflict.',
            ),
            findsOneWidget,
          );
          expect(harness.transport.requests, hasLength(baseline + 2));
          expect(harness.controller.policyConflicts, hasLength(1));
        },
      );

      testWidgets(
        'rule save error keeps the previous rule and sheet retry recovers',
        (WidgetTester tester) async {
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
          );
          await _pumpScreen(tester, harness);
          await _tap(
            tester,
            find.byTooltip('Edit rule: Messaging for All friends: Allow'),
          );
          await tester.pumpAndSettle();
          await _selectDropdown(
            tester,
            'agent-controls-rule-effect-field',
            'Deny',
          );
          harness.transport.enqueueJson(500, body: errorJson());
          await _tap(tester, _primaryButton('Save rule'));
          await _settle(tester);

          expect(find.text("We couldn't save this rule"), findsOneWidget);
          expect(
            find.text(
              'Envoy is having trouble right now. Try again in a moment.',
            ),
            findsOneWidget,
          );
          expect(find.text('Retry'), findsOneWidget);
          expect(find.text('Edit policy rule'), findsOneWidget);
          expect(
            harness.controller.policyRules.single.effect,
            PolicyEffect.allow,
          );

          harness.transport.enqueueJson(200, body: policyRuleValidationJson());
          harness.transport.enqueueJson(
            200,
            body: policyRuleJson(id: 'pr_1', effect: 'deny'),
          );
          await _tap(tester, find.text('Retry'));
          await _settle(tester);

          expect(find.text('Edit policy rule'), findsNothing);
          expect(
            find.descendant(
              of: find.byKey(
                const ValueKey<String>('agent-controls-rule-pr_1'),
              ),
              matching: find.text('Deny'),
            ),
            findsOneWidget,
          );
          expect(
            harness.controller.policyRules.single.effect,
            PolicyEffect.deny,
          );
          expect(find.text('Policy rule updated.'), findsOneWidget);
        },
      );

      testWidgets(
        'delete rule confirmation fails with inline retry, keeps the rule '
        'until confirmation succeeds',
        (WidgetTester tester) async {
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
          );
          await _pumpScreen(tester, harness);
          await _tap(
            tester,
            find.byTooltip('Delete rule: Messaging for All friends: Allow'),
          );
          await tester.pumpAndSettle();
          expect(find.text('Delete this rule?'), findsOneWidget);
          expect(
            find.text(
              'This removes Messaging for All friends: Allow. Actions it '
              'covered fall back to the next matching rule or are denied.',
            ),
            findsOneWidget,
          );

          harness.transport.enqueueJson(500, body: errorJson());
          await _tap(
            tester,
            find.widgetWithText(EnvoyDestructiveButton, 'Delete rule'),
          );
          await _settle(tester);
          expect(find.text('Delete this rule?'), findsOneWidget);
          expect(
            find.text("We couldn't delete that rule. Try again."),
            findsOneWidget,
          );
          expect(harness.controller.policyRules, hasLength(1));
          final Finder dialogRetry = find.descendant(
            of: find.byType(AlertDialog),
            matching: find.widgetWithText(TextButton, 'Retry'),
          );
          expect(dialogRetry, findsOneWidget);

          harness.transport.enqueue(agentControlsNoContent());
          await _tap(tester, dialogRetry);
          await _settle(tester);
          expect(find.text('Delete this rule?'), findsNothing);
          expect(harness.controller.policyRules, isEmpty);
          expect(
            find.byKey(const ValueKey<String>('agent-controls-rule-pr_1')),
            findsNothing,
          );
          expect(find.text('Policy rule deleted.'), findsOneWidget);
        },
      );

      testWidgets(
        'initial load error retries; refresh error keeps unsaved edits and '
        'retry reconciles without discarding them',
        (WidgetTester tester) async {
          final AgentControlsTestHarness harness = AgentControlsTestHarness();
          addTearDown(harness.dispose);
          harness.transport.enqueueJson(500, body: errorJson());
          await harness.controller.initialize();
          await _pumpScreen(tester, harness);

          expect(
            find.text("We couldn't load your agent controls"),
            findsOneWidget,
          );
          expect(find.text('Retry'), findsOneWidget);
          harness.enqueueInitial(
            rules: <Map<String, Object?>>[
              policyRuleJson(id: 'pr_1', effect: 'allow'),
            ],
          );
          await _tap(tester, _secondaryButton('Retry'));
          await _settle(tester);
          expect(
            find.text("We couldn't load your agent controls"),
            findsNothing,
          );
          expect(
            find.descendant(
              of: find.byKey(
                const ValueKey<String>('agent-controls-rule-pr_1'),
              ),
              matching: find.text('Allow'),
            ),
            findsOneWidget,
          );

          await tester.enterText(
            find.byKey(
              const ValueKey<String>('agent-controls-response-design-field'),
            ),
            'Unsaved draft.',
          );
          harness.transport.enqueueJson(500, body: errorJson());
          await harness.controller.refresh();
          await _pumpScreen(tester, harness);
          expect(
            find.text("We couldn't refresh your agent controls"),
            findsOneWidget,
          );
          expect(
            tester
                .widget<EnvoyTextField>(
                  find.byKey(
                    const ValueKey<String>(
                      'agent-controls-response-design-field',
                    ),
                  ),
                )
                .controller
                ?.text,
            'Unsaved draft.',
          );

          harness.enqueueInitial(
            rules: <Map<String, Object?>>[
              policyRuleJson(id: 'pr_1', effect: 'deny'),
            ],
          );
          await _tap(tester, find.text('Retry'));
          await _settle(tester);
          expect(
            find.text("We couldn't refresh your agent controls"),
            findsNothing,
          );
          expect(
            find.descendant(
              of: find.byKey(
                const ValueKey<String>('agent-controls-rule-pr_1'),
              ),
              matching: find.text('Deny'),
            ),
            findsOneWidget,
          );
          expect(
            tester
                .widget<EnvoyTextField>(
                  find.byKey(
                    const ValueKey<String>(
                      'agent-controls-response-design-field',
                    ),
                  ),
                )
                .controller
                ?.text,
            'Unsaved draft.',
          );
        },
      );

      testWidgets(
        'offline cached controls stay readable and read-only with saves '
        'disabled and reason stated, while related destinations still open',
        (WidgetTester tester) async {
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
            responseDesign: responseDesignJson(
              instructionText: 'Cached design.',
            ),
            friendships: <Map<String, Object?>>[
              agentControlsFriendViewFixture(
                id: 'fr_active',
                displayName: 'Zoe',
              ),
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
          final List<String> navigated = <String>[];
          await _pumpScreen(tester, offline, onNavigate: navigated.add);

          expect(find.text("You're offline"), findsWidgets);
          expect(
            find.text(
              'Showing saved policy rules, spend limit, and response design. '
              'Reconnect to make changes.',
            ),
            findsOneWidget,
          );
          expect(
            find.text(
              'Saving rules and controls is unavailable until you reconnect.',
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: find.byKey(
                const ValueKey<String>('agent-controls-rule-pr_1'),
              ),
              matching: find.text('Allow'),
            ),
            findsOneWidget,
          );
          final EnvoyTextField designField = tester.widget<EnvoyTextField>(
            find.byKey(
              const ValueKey<String>('agent-controls-response-design-field'),
            ),
          );
          expect(designField.enabled, isFalse);
          expect(designField.controller?.text, 'Cached design.');
          expect(
            tester
                .widget<EnvoyPrimaryButton>(
                  find.byKey(
                    const ValueKey<String>('agent-controls-save-controls'),
                  ),
                )
                .onPressed,
            isNull,
          );
          expect(
            tester
                .widget<EnvoySecondaryButton>(
                  find.byKey(const ValueKey<String>('agent-controls-add-rule')),
                )
                .onPressed,
            isNull,
          );
          expect(
            tester
                .widget<EnvoyIconButton>(
                  find.byKey(
                    const ValueKey<String>('agent-controls-edit-pr_1'),
                  ),
                )
                .onPressed,
            isNull,
          );
          expect(
            tester
                .widget<EnvoyIconButton>(
                  find.byKey(
                    const ValueKey<String>('agent-controls-delete-pr_1'),
                  ),
                )
                .onPressed,
            isNull,
          );
          expect(offline.transport.requests, isEmpty);

          await _tap(
            tester,
            find.byKey(
              const ValueKey<String>('agent-controls-related-profile'),
            ),
          );
          expect(navigated.last, AppRoutes.ownerProfile);
        },
      );

      testWidgets(
        'offline without a cache states controls cannot load until reconnect',
        (WidgetTester tester) async {
          final AgentControlsTestHarness harness = AgentControlsTestHarness(
            connection: ConnectionStatus.offline,
          );
          addTearDown(harness.dispose);
          await harness.controller.initialize();
          await _pumpScreen(tester, harness);

          expect(
            find.text('Reconnect to load your agent controls.'),
            findsWidgets,
          );
          expect(
            find.byKey(
              const ValueKey<String>('agent-controls-offline-unavailable'),
            ),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey<String>('agent-controls-form')),
            findsNothing,
          );
          expect(harness.transport.requests, isEmpty);
        },
      );
    },
  );
}
