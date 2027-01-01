import 'package:envoy/app/app.dart';
import 'package:envoy/app/app_router.dart';
import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/features/agent_controls/agent_controls.dart';
import 'package:envoy/features/approvals/approvals.dart';
import 'package:envoy/features/memory/memory.dart';
import 'package:envoy/features/profile/profile.dart';
import 'package:envoy/features/sessions/owner_session/owner_session.dart';
import 'package:envoy/features/sessions/owner_sessions/owner_sessions.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app/shell_test_harness.dart';
import '../core/network/fake_core_transport.dart';
import '../features/agent_controls/agent_controls_test_harness.dart';
import 'phase2_gate_backend.dart';

const Size _defaultSurface = Size(430, 932);

Future<void> pumpPhase2Frames(WidgetTester tester, {int frames = 12}) async {
  for (var index = 0; index < frames; index += 1) {
    await tester.pump(const Duration(milliseconds: 80));
  }
}

Future<void> tapPhase2(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tap(finder);
  await tester.pump();
  await pumpPhase2Frames(tester, frames: 8);
}

Future<void> enterPhase2Text(
  WidgetTester tester,
  Finder finder,
  String value,
) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.enterText(finder, value);
  await tester.pump();
}

Finder innerField(String key) => find.descendant(
  of: find.byKey(ValueKey<String>(key)),
  matching: find.byType(TextField),
);

Future<(ShellHarness, GoRouter)> pumpPhase2App(
  WidgetTester tester, {
  required Phase2GateBackend backend,
  String initialLocation = AppRoutes.ownerSessions,
  bool authenticate = true,
}) async {
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  tester.view.physicalSize = _defaultSurface;
  tester.view.devicePixelRatio = 1.0;
  final ShellHarness harness = ShellHarness();
  addTearDown(harness.dispose);
  harness.extraHandler = (CoreHttpRequest request, int index) async =>
      backend.handle(request);
  await harness.initialize();
  if (authenticate) {
    await harness.authenticate();
  }
  final Provider<GoRouter> routerProvider = Provider<GoRouter>((Ref ref) {
    return createEnvoyRouter(ref: ref, initialLocation: initialLocation);
  });
  final GoRouter router = harness.container.read(routerProvider);
  addTearDown(router.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: harness.container,
      child: EnvoyApp(router: router),
    ),
  );
  await pumpPhase2Frames(tester);
  return (harness, router);
}

void expectCorrelationHeaders(ShellHarness harness) {
  expect(harness.transport.requests, isNotEmpty);
  for (final CoreHttpRequest request in harness.transport.requests) {
    final String? id = request.headers['X-Correlation-Id'];
    expect(
      id,
      isNotNull,
      reason: '${request.method.wire} ${request.uri} is missing correlation_id',
    );
    expect(id, isNotEmpty);
  }
}

Finder _segment(String label) => find.descendant(
  of: find.byType(SegmentedButton<ApprovalsTab>),
  matching: find.text(label),
);

void main() {
  group('Phase 2 gate acceptance: full-app owner flows', () {
    testWidgets(
      'starts a new session, sends a turn, confirms the remembered detail via '
      'C-043, then corrects and deletes it on Screen 7 through C-044',
      (WidgetTester tester) async {
        final Phase2GateBackend backend = Phase2GateBackend();
        final (ShellHarness harness, GoRouter router) = await pumpPhase2App(
          tester,
          backend: backend,
        );

        expect(find.byType(OwnerSessionsScreen), findsOneWidget);
        expect(find.text('No owner sessions yet'), findsOneWidget);

        await tapPhase2(
          tester,
          find.widgetWithText(EnvoyPrimaryButton, 'Start a new session'),
        );
        expect(router.routeInformationProvider.value.uri.path, '/sessions/os_1');
        expect(find.byType(OwnerSessionScreen), findsOneWidget);
        expect(find.text('State a goal for your personal agent'), findsOneWidget);

        backend.nextAgentAnswer = 'I can help you remember that.';
        backend.nextMemoryProposal = memoryProposalJson(
          label: 'Tea preference',
          detailText: 'Prefers oat milk tea.',
        );
        await enterPhase2Text(
          tester,
          innerField('owner-session-composer-field'),
          'Remember that I prefer oat milk tea',
        );
        await tapPhase2(
          tester,
          find.byKey(const ValueKey<String>('owner-session-send')),
        );

        expect(find.text('Your personal agent (AI)'), findsOneWidget);
        expect(
          find.textContaining('I can help you remember that.'),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('owner-session-memory-prompt')),
          findsOneWidget,
        );
        expect(find.text('Remember this detail?'), findsOneWidget);

        await enterPhase2Text(
          tester,
          innerField('owner-session-memory-detail'),
          'Prefers oat milk tea with honey.',
        );
        await tapPhase2(
          tester,
          find.byKey(const ValueKey<String>('owner-session-memory-confirm')),
        );
        expect(find.text('Remembered detail saved'), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('owner-session-memory-prompt')),
          findsNothing,
        );
        expect(backend.memories, hasLength(1));
        final Map<String, Object?> createdMemory =
            backend.memories.values.single;
        expect(createdMemory['label'], 'Tea preference');
        expect(createdMemory['detailText'], 'Prefers oat milk tea with honey.');
        expect(createdMemory['sourceOwnerSessionId'], 'os_1');
        final CoreHttpRequest createMemoryRequest = harness.transport.requests
            .lastWhere(
              (CoreHttpRequest request) =>
                  request.method == CoreHttpMethod.post &&
                  request.uri.path == '/memories',
            );
        expect(
          Map<String, Object?>.from(
            jsonBodyOf(createMemoryRequest),
          ),
          containsPair('sourceOwnerSessionId', 'os_1'),
        );

        router.go(AppRoutes.memory);
        await pumpPhase2Frames(tester);
        expect(find.byType(MemoryScreen), findsOneWidget);
        expect(find.text('Tea preference'), findsOneWidget);
        expect(find.text('Prefers oat milk tea with honey.'), findsOneWidget);

        final String memoryId = createdMemory['id'] as String;
        await tapPhase2(
          tester,
          find.byKey(ValueKey<String>('memory-edit-$memoryId')),
        );
        await enterPhase2Text(
          tester,
          innerField('memory-detail-field'),
          'Prefers green tea.',
        );
        await tapPhase2(
          tester,
          find.byKey(const ValueKey<String>('memory-save-button')),
        );
        expect(find.text('Prefers green tea.'), findsOneWidget);
        expect(backend.memories[memoryId]!['detailText'], 'Prefers green tea.');

        await tapPhase2(
          tester,
          find.byKey(ValueKey<String>('memory-delete-$memoryId')),
        );
        expect(find.text('Delete this detail?'), findsOneWidget);
        await tapPhase2(
          tester,
          find.widgetWithText(EnvoyDestructiveButton, 'Delete memory'),
        );
        expect(
          find.text('No confirmed memory yet'),
          findsOneWidget,
        );
        expect(backend.memories[memoryId]!['status'], 'deleted');
        expect(
          harness.transport.requests.any(
            (CoreHttpRequest request) =>
                request.method == CoreHttpMethod.patch &&
                request.uri.path == '/memories/$memoryId',
          ),
          isTrue,
        );
        expect(
          harness.transport.requests.any(
            (CoreHttpRequest request) =>
                request.method == CoreHttpMethod.delete &&
                request.uri.path == '/memories/$memoryId',
          ),
          isTrue,
        );
        expectCorrelationHeaders(harness);
      },
    );

    testWidgets(
      'shows the server-defaulted session title after the first owner message in a new session',
      (WidgetTester tester) async {
        final Phase2GateBackend backend = Phase2GateBackend();
        final (ShellHarness harness, GoRouter router) = await pumpPhase2App(
          tester,
          backend: backend,
        );
        await tapPhase2(
          tester,
          find.widgetWithText(EnvoyPrimaryButton, 'Start a new session'),
        );
        expect(router.routeInformationProvider.value.uri.path, '/sessions/os_1');

        backend.nextAgentAnswer = 'Here is a calm plan for your week.';
        await enterPhase2Text(
          tester,
          innerField('owner-session-composer-field'),
          'Plan my week',
        );
        await tapPhase2(
          tester,
          find.byKey(const ValueKey<String>('owner-session-send')),
        );

        expect(backend.sessions['os_1']!['title'], 'Plan my week');
        final Text title = tester.widget<Text>(
          find.byKey(const ValueKey<String>('owner-session-title')),
        );
        expect(
          title.data,
          'Plan my week',
          reason:
              'C-027 turn defaulted the session title server-side; Screen 3 '
              'should show that defaulted title after the first message.',
        );
        expectCorrelationHeaders(harness);
      },
    );

    testWidgets(
      'saves controls through C-011/C-038, warns about a C-036 conflict before '
      'saving a rule, and deletes a rule with confirmation on Screen 6',
      (WidgetTester tester) async {
        final Phase2GateBackend backend = Phase2GateBackend()
          ..seedRule(
            policyRuleJson(
              id: 'pr_broad',
              actionCategory: 'messaging',
              scopeType: 'allFriends',
              effect: 'allow',
            ),
          );
        backend.friendGroups.add(agentControlsFriendGroupFixture());
        backend.friendships.add(
          agentControlsFriendViewFixture(id: 'fr_active', displayName: 'Zoe'),
        );
        final (ShellHarness harness, GoRouter router) = await pumpPhase2App(
          tester,
          backend: backend,
          initialLocation: AppRoutes.agentControls,
        );

        expect(find.byType(AgentControlsScreen), findsOneWidget);
        expect(find.text('Spend limit and response design'), findsOneWidget);

        await enterPhase2Text(
          tester,
          innerField('agent-controls-spend-limit-field'),
          '75.00',
        );
        await enterPhase2Text(
          tester,
          innerField('agent-controls-spend-currency-field'),
          'EUR',
        );
        await enterPhase2Text(
          tester,
          innerField('agent-controls-response-design-field'),
          'Keep replies brief and warm.',
        );
        await tapPhase2(
          tester,
          find.byKey(const ValueKey<String>('agent-controls-save-controls')),
        );
        expect(backend.account['spendLimitMinor'], 7500);
        expect(backend.account['spendCurrency'], 'EUR');
        expect(
          backend.responseDesign['instructionText'],
          'Keep replies brief and warm.',
        );
        expect(find.text('Controls saved.'), findsOneWidget);

        await tapPhase2(
          tester,
          find.byKey(const ValueKey<String>('agent-controls-add-rule')),
        );
        await tapPhase2(
          tester,
          find.byKey(const ValueKey<String>('agent-controls-rule-scope-field')),
        );
        await tapPhase2(tester, find.text('Friend group').last);
        await tapPhase2(
          tester,
          find.byKey(const ValueKey<String>('agent-controls-rule-group-field')),
        );
        await tapPhase2(tester, find.text('Weekend crew').last);
        await tapPhase2(
          tester,
          find.byKey(const ValueKey<String>('agent-controls-rule-effect-field')),
        );
        await tapPhase2(tester, find.text('Deny').last);
        await tapPhase2(
          tester,
          find.byKey(const ValueKey<String>('agent-controls-rule-save')),
        );

        expect(find.text('Policy rules conflict'), findsOneWidget);
        expect(
          find.textContaining('Broader rule: Messaging for All friends: Allow'),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            'Narrower rule: Messaging for Group: Weekend crew: Deny',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            'The narrower rule governs until you resolve the conflict.',
          ),
          findsOneWidget,
        );
        expect(backend.policyRules, hasLength(1));

        await tapPhase2(tester, find.text('Save anyway'));
        expect(backend.policyRules, hasLength(2));
        expect(find.text('Policy rule added.'), findsOneWidget);
        expect(
          harness.transport.requests.any(
            (CoreHttpRequest request) =>
                request.method == CoreHttpMethod.post &&
                request.uri.path == '/policy-rules/validation',
          ),
          isTrue,
        );

        await tapPhase2(
          tester,
          find.byTooltip('Delete rule: Messaging for All friends: Allow'),
        );
        expect(find.text('Delete this rule?'), findsOneWidget);
        expect(
          find.textContaining(
            'This removes Messaging for All friends: Allow.',
          ),
          findsOneWidget,
        );
        await tapPhase2(
          tester,
          find.widgetWithText(EnvoyDestructiveButton, 'Delete rule'),
        );
        expect(backend.policyRules, hasLength(1));
        expect(find.byKey(const ValueKey<String>('agent-controls-rule-pr_broad')), findsNothing);

        await tapPhase2(
          tester,
          find.byKey(const ValueKey<String>('agent-controls-related-profile')),
        );
        expect(router.routeInformationProvider.value.uri.path, AppRoutes.ownerProfile);
        expect(find.byType(OwnerProfileScreen), findsOneWidget);
        expectCorrelationHeaders(harness);
      },
    );

    testWidgets(
      'edits and clears the owner profile through C-018 and opens Agent Controls',
      (WidgetTester tester) async {
        final Phase2GateBackend backend = Phase2GateBackend()
          ..profile = phase2OwnerProfile(
            availabilityText: '',
            preferencesText: '',
            boundariesText: '',
          );
        final (ShellHarness harness, GoRouter router) = await pumpPhase2App(
          tester,
          backend: backend,
          initialLocation: AppRoutes.ownerProfile,
        );
        expect(find.byType(OwnerProfileScreen), findsOneWidget);
        expect(find.text('No profile details yet'), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('profile-empty')),
          findsOneWidget,
        );

        await tapPhase2(tester, find.text('Fill in availability'));
        await enterPhase2Text(
          tester,
          innerField('profile-availability-field'),
          'Weeknights after 7pm.',
        );
        await enterPhase2Text(
          tester,
          innerField('profile-preferences-field'),
          'Prefer short messages.',
        );
        await enterPhase2Text(
          tester,
          innerField('profile-boundaries-field'),
          'Never share my address.',
        );
        await tapPhase2(
          tester,
          find.byKey(const ValueKey<String>('profile-save')),
        );
        expect(find.text('Owner profile saved.'), findsOneWidget);
        expect(backend.profile['availabilityText'], 'Weeknights after 7pm.');
        expect(backend.profile['preferencesText'], 'Prefer short messages.');
        expect(backend.profile['boundariesText'], 'Never share my address.');

        await enterPhase2Text(
          tester,
          innerField('profile-availability-field'),
          '',
        );
        await enterPhase2Text(
          tester,
          innerField('profile-preferences-field'),
          '',
        );
        await enterPhase2Text(
          tester,
          innerField('profile-boundaries-field'),
          '',
        );
        await tapPhase2(
          tester,
          find.byKey(const ValueKey<String>('profile-save')),
        );
        expect(backend.profile['availabilityText'], '');
        expect(backend.profile['preferencesText'], '');
        expect(backend.profile['boundariesText'], '');
        expect(
          find.byKey(const ValueKey<String>('profile-empty')),
          findsOneWidget,
        );

        await tester.pump(const Duration(seconds: 5));
        await pumpPhase2Frames(tester);
        await tapPhase2(
          tester,
          find.byKey(const ValueKey<String>('profile-policy-link')),
        );
        expect(router.routeInformationProvider.value.uri.path, AppRoutes.agentControls);
        expect(find.byType(AgentControlsScreen), findsOneWidget);
        expectCorrelationHeaders(harness);
      },
    );

    testWidgets(
      'shows the pending approval badge count, records an approval decision in '
      'the blocking overlay, clears the badge, and renders the decided tab',
      (WidgetTester tester) async {
        final Phase2GateBackend backend = Phase2GateBackend();
        backend.seedApproval(
          approvalRequestViewJson(
            approvalRequest: approvalRequestJson(
              id: 'ar_1',
              actionSummary: 'Buy two concert tickets.',
              counterpartyLabel: 'Ticket seller',
              amountMinor: 12000,
              amountCurrency: 'USD',
              approvalReason: 'overSpendLimit',
              ownerSessionId: 'os_1',
            ),
            requester: personalAgentActorJson(ownerDisplayName: 'Maya'),
            sourceAvailable: true,
          ),
        );
        final (ShellHarness harness, GoRouter router) = await pumpPhase2App(
          tester,
          backend: backend,
          initialLocation: AppRoutes.approvals,
        );
        expect(harness.controller.pendingApprovalsCount, 1);
        expect(find.byType(ApprovalsScreen), findsOneWidget);
        expect(find.text('Buy two concert tickets.'), findsOneWidget);
        expect(find.text('Ticket seller'), findsOneWidget);
        expect(find.textContaining('120.00'), findsOneWidget);
        expect(find.text("Maya's personal agent (AI)"), findsOneWidget);

        await tapPhase2(tester, find.text('Buy two concert tickets.'));
        expect(
          find.byKey(const ValueKey<String>('approval-approve')),
          findsOneWidget,
        );
        await tapPhase2(
          tester,
          find.byKey(const ValueKey<String>('approval-approve')),
        );
        expect(find.text('Approval recorded.'), findsOneWidget);
        expect(harness.controller.pendingApprovalsCount, 0);
        expect(
          (backend.approvals.single['approvalRequest']
              as Map<String, Object?>)['status'],
          'approved',
        );
        expect(find.text('Nothing is waiting for approval'), findsOneWidget);

        await tapPhase2(tester, _segment('Decided'));
        expect(find.text('Buy two concert tickets.'), findsOneWidget);
        expect(find.text('Approved'), findsOneWidget);
        expect(find.textContaining('Decided '), findsOneWidget);
        expect(
          harness.transport.requests.any(
            (CoreHttpRequest request) =>
                request.method == CoreHttpMethod.patch &&
                request.uri.path == '/approvals/ar_1',
          ),
          isTrue,
        );
        expectCorrelationHeaders(harness);
        expect(router.routeInformationProvider.value.uri.path, AppRoutes.approvals);
      },
    );
  });
}
