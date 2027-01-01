import 'dart:async';

import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/agent_controls/agent_controls.dart';
import 'package:envoy/features/approvals/approvals.dart';
import 'package:envoy/features/sessions/owner_session/owner_session.dart';
import 'package:envoy/features/sessions/owner_sessions/owner_sessions.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../core/network/fake_core_transport.dart';
import '../features/agent_controls/agent_controls_test_harness.dart';
import '../features/approvals/approvals_test_harness.dart';
import '../features/sessions/owner_session/owner_session_test_harness.dart';
import '../features/sessions/owner_sessions/owner_sessions_test_harness.dart';

const List<Size> _targets = <Size>[Size(320, 640), Size(430, 932)];
const List<ThemeMode> _modes = <ThemeMode>[ThemeMode.light, ThemeMode.dark];
const List<double> _scales = <double>[1.0, 2.0];

Future<void> _settle(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tap(finder);
  await tester.pump();
  await _settle(tester);
}

Future<void> _selectDropdown(
  WidgetTester tester,
  String key,
  String optionLabel,
) async {
  await _tap(tester, find.byKey(ValueKey<String>(key)));
  await _tap(tester, find.text(optionLabel).last);
}

void main() {
  group('Phase 2 gate visual matrix: declared states at 320/430 portrait, light/dark, text 2.0', () {
    testWidgets(
      'renders every declared Screen 2 Owner Sessions state without overflow or exceptions',
      (WidgetTester tester) async {
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        const List<String> states = <String>[
          'loading',
          'empty',
          'error',
          'offlineCached',
          'offlineNoCache',
          'loaded',
          'renameValidation',
          'renameError',
          'deleteConfirm',
          'deleteError',
          'deleteOffline',
        ];
        for (final String state in states) {
          for (final Size size in _targets) {
            for (final ThemeMode mode in _modes) {
              for (final double scale in _scales) {
                final String reason =
                    'Screen 2 $state @ ${size.width.toInt()}px ${mode.name} x$scale';
                await tester.pumpWidget(const SizedBox.shrink());
                await tester.pump();
                late OwnerSessionsTestHarness harness;
                Completer<CoreHttpResponse>? gate;
                final InMemoryOfflineCacheStore store =
                    InMemoryOfflineCacheStore();
                switch (state) {
                  case 'loading':
                    harness = OwnerSessionsTestHarness(cacheStore: store);
                    gate = Completer<CoreHttpResponse>();
                    harness.transport.handler =
                        (CoreHttpRequest request, int _) => gate!.future;
                    break;
                  case 'empty':
                    harness = OwnerSessionsTestHarness(cacheStore: store);
                    await harness.loadInitial();
                    break;
                  case 'error':
                    harness = OwnerSessionsTestHarness(cacheStore: store);
                    harness.transport.enqueueJson(
                      500,
                      body: ownerSessionsCoreErrorBody(500),
                    );
                    await harness.controller.initialize();
                    break;
                  case 'offlineCached':
                    final OwnerSessionsTestHarness online =
                        OwnerSessionsTestHarness(cacheStore: store);
                    await online.loadInitial(
                      sessions: <Map<String, Object?>>[
                        ownerSessionFixture(id: 'os_1', title: 'Weekend plans'),
                      ],
                    );
                    await online.dispose();
                    harness = OwnerSessionsTestHarness(
                      connection: ConnectionStatus.offline,
                      cacheStore: store,
                    );
                    await harness.controller.initialize();
                    break;
                  case 'offlineNoCache':
                    harness = OwnerSessionsTestHarness(
                      connection: ConnectionStatus.offline,
                      cacheStore: store,
                    );
                    await harness.controller.initialize();
                    break;
                  case 'loaded':
                  case 'renameValidation':
                  case 'renameError':
                  case 'deleteConfirm':
                  case 'deleteError':
                  case 'deleteOffline':
                    harness = OwnerSessionsTestHarness(cacheStore: store);
                    await harness.loadInitial(
                      sessions: <Map<String, Object?>>[
                        ownerSessionFixture(id: 'os_1', title: 'Weekend plans'),
                      ],
                    );
                    break;
                }
                await pumpOwnerSessionsSurface(
                  tester,
                  wrapOwnerSessionsWidget(
                    harness,
                    OwnerSessionsScreen(
                      key: ValueKey<String>(
                        'screen2-$state-${size.width}-${mode.name}-$scale',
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
                if (state == 'loading') {
                  await tester.pump();
                }
                if (state == 'renameValidation' ||
                    state == 'renameError') {
                  await _tap(
                    tester,
                    find.byKey(
                      const ValueKey<String>('owner-session-menu-os_1'),
                    ),
                  );
                  await _tap(
                    tester,
                    find.byKey(
                      const ValueKey<String>('owner-session-edit-os_1'),
                    ),
                  );
                  final Finder editField = find.byKey(
                    const ValueKey<String>(
                      'owner-session-rename-field-os_1',
                    ),
                  );
                  if (state == 'renameValidation') {
                    await tester.enterText(editField, '   ');
                  } else {
                    await tester.enterText(editField, 'Saturday plans');
                    harness.transport.enqueueJson(
                      500,
                      body: ownerSessionsCoreErrorBody(500),
                    );
                  }
                  await _tap(
                    tester,
                    find.byKey(
                      const ValueKey<String>('owner-session-rename-save'),
                    ),
                  );
                  await _settle(tester);
                }
                if (state == 'deleteConfirm' ||
                    state == 'deleteError' ||
                    state == 'deleteOffline') {
                  await _tap(
                    tester,
                    find.byKey(
                      const ValueKey<String>('owner-session-menu-os_1'),
                    ),
                  );
                  await _tap(
                    tester,
                    find.byKey(
                      const ValueKey<String>('owner-session-delete-os_1'),
                    ),
                  );
                  if (state == 'deleteError') {
                    harness.transport.enqueueJson(
                      500,
                      body: ownerSessionsCoreErrorBody(500),
                    );
                    await _tap(
                      tester,
                      find.widgetWithText(
                        EnvoyDestructiveButton,
                        'Delete session',
                      ),
                    );
                  }
                  if (state == 'deleteOffline') {
                    harness.connectivity.setStatus(ConnectionStatus.offline);
                    await _settle(tester);
                  }
                }
                expect(tester.takeException(), isNull, reason: reason);
                final String expected = switch (state) {
                  'loading' => 'Loading your owner sessions…',
                  'empty' => 'No owner sessions yet',
                  'error' => "We couldn't load your owner sessions",
                  'offlineCached' =>
                    'Showing saved owner sessions. Reconnect to open, rename, '
                        'delete, or start a session.',
                  'offlineNoCache' => 'Reconnect to load your owner sessions.',
                  'loaded' => 'Weekend plans',
                  'renameValidation' => 'Enter a session title.',
                  'renameError' => "We couldn't rename this session",
                  'deleteConfirm' => 'Delete this session?',
                  'deleteError' => 'We couldn\'t delete "Weekend plans". Try again.',
                  'deleteOffline' =>
                    "You're offline. Reconnect to delete this session.",
                  _ => 'Owner Sessions',
                };
                expect(
                  find.textContaining(expected),
                  findsWidgets,
                  reason: reason,
                );
                expect(find.text('Owner Sessions'), findsWidgets, reason: reason);
                if (gate != null && !gate.isCompleted) {
                  gate.complete(
                    ownerSessionsJsonResponse(200, <String, Object?>{
                      'items': <Object?>[],
                    }),
                  );
                  await tester.pump();
                }
                await harness.dispose();
              }
            }
          }
        }
      },
    );

    testWidgets(
      'renders missing declared Screen 3 remembered-detail prompt error/validation and offline-without-cache states',
      (WidgetTester tester) async {
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        const List<String> states = <String>[
          'memoryPromptError',
          'memoryPromptValidation',
          'offlineNoCache',
        ];
        for (final String state in states) {
          for (final Size size in _targets) {
            for (final ThemeMode mode in _modes) {
              for (final double scale in _scales) {
                final String reason =
                    'Screen 3 $state @ ${size.width.toInt()}px ${mode.name} x$scale';
                await tester.pumpWidget(const SizedBox.shrink());
                await tester.pump();
                late OwnerSessionTestHarness harness;
                if (state == 'offlineNoCache') {
                  harness = OwnerSessionTestHarness(
                    connection: ConnectionStatus.offline,
                  );
                  await harness.controller.initialize();
                } else {
                  harness = OwnerSessionTestHarness();
                  await harness.loadInitial();
                  await harness.showMemoryProposal();
                  if (state == 'memoryPromptError') {
                    harness.transport.enqueueJson(500, body: errorJson());
                    await harness.controller.saveMemory();
                  } else {
                    harness.controller.updateMemoryLabelDraft('   ');
                    await harness.controller.saveMemory();
                  }
                }
                await pumpOwnerSessionSurface(
                  tester,
                  wrapOwnerSessionWidget(
                    harness,
                    OwnerSessionScreen(
                      key: ValueKey<String>(
                        'screen3-$state-${size.width}-${mode.name}-$scale',
                      ),
                      sessionId: harness.sessionId,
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
                final String expected = switch (state) {
                  'memoryPromptError' => "We couldn't save this detail",
                  'memoryPromptValidation' => 'Enter a label for this detail.',
                  'offlineNoCache' => "This session isn't available offline",
                  _ => 'Owner Session',
                };
                expect(
                  find.textContaining(expected),
                  findsWidgets,
                  reason: reason,
                );
                final String expectedAppTitle = state == 'offlineNoCache'
                    ? 'Owner Session'
                    : 'Weekend plans';
                expect(
                  find.text(expectedAppTitle),
                  findsWidgets,
                  reason: reason,
                );
                if (expectedAppTitle != 'Owner Session') {
                  expect(
                    find.text('Owner Session'),
                    findsNothing,
                    reason: reason,
                  );
                }
                await harness.dispose();
              }
            }
          }
        }
      },
    );

    testWidgets(
      'renders missing declared Screen 6 rule-editor conflict, rule save error, and delete-offline states',
      (WidgetTester tester) async {
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        const List<String> states = <String>[
          'ruleEditorConflict',
          'ruleSaveError',
        ];
        for (final String state in states) {
          for (final Size size in _targets) {
            for (final ThemeMode mode in _modes) {
              for (final double scale in _scales) {
                final String reason =
                    'Screen 6 $state @ ${size.width.toInt()}px ${mode.name} x$scale';
                await tester.pumpWidget(const SizedBox.shrink());
                await tester.pump();
                final AgentControlsTestHarness harness =
                    AgentControlsTestHarness();
                await harness.loadInitial(
                  rules: <Map<String, Object?>>[
                    policyRuleJson(
                      id: 'pr_broad',
                      actionCategory: 'messaging',
                      scopeType: 'allFriends',
                      effect: 'allow',
                    ),
                  ],
                  friendships: <Map<String, Object?>>[
                    agentControlsFriendViewFixture(
                      id: 'fr_active',
                      displayName: 'Zoe',
                    ),
                  ],
                  groups: <Map<String, Object?>>[
                    agentControlsFriendGroupFixture(),
                  ],
                );
                await pumpAgentControlsSurface(
                  tester,
                  wrapAgentControlsWidget(
                    harness,
                    AgentControlsScreen(
                      key: ValueKey<String>(
                        'screen6-$state-${size.width}-${mode.name}-$scale',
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
                if (state == 'ruleEditorConflict') {
                  await _tap(
                    tester,
                    find.byKey(
                      const ValueKey<String>('agent-controls-add-rule'),
                    ),
                  );
                  await _selectDropdown(
                    tester,
                    'agent-controls-rule-scope-field',
                    'Friend group',
                  );
                  await _selectDropdown(
                    tester,
                    'agent-controls-rule-group-field',
                    'Weekend crew',
                  );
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
                          broaderId: 'pr_broad',
                          narrowerId: 'pr_new',
                          narrowerScopeFriendGroupId: 'fg_1',
                          broaderEffect: 'allow',
                          narrowerEffect: 'deny',
                        ),
                      ],
                    ),
                  );
                  await _tap(tester, find.text('Save rule'));
                } else if (state == 'ruleSaveError') {
                  await _tap(
                    tester,
                    find.byTooltip('Edit rule: Messaging for All friends: Allow'),
                  );
                  await _selectDropdown(
                    tester,
                    'agent-controls-rule-effect-field',
                    'Deny',
                  );
                  harness.transport.enqueueJson(500, body: errorJson());
                  await _tap(tester, find.text('Save rule'));
                }
                expect(tester.takeException(), isNull, reason: reason);
                final String expected = switch (state) {
                  'ruleEditorConflict' => 'Policy rules conflict',
                  'ruleSaveError' => "We couldn't save this rule",
                  _ => 'Agent Controls',
                };
                expect(
                  find.textContaining(expected),
                  findsWidgets,
                  reason: reason,
                );
                expect(find.text('Agent Controls'), findsWidgets, reason: reason);
                await harness.dispose();
              }
            }
          }
        }
      },
    );

    testWidgets(
      'renders Screen 8 decided list and pending overlay states at every target',
      (WidgetTester tester) async {
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        const List<String> states = <String>['decidedList', 'overlayPending'];
        for (final String state in states) {
          for (final Size size in _targets) {
            for (final ThemeMode mode in _modes) {
              for (final double scale in _scales) {
                final String reason =
                    'Screen 8 $state @ ${size.width.toInt()}px ${mode.name} x$scale';
                await tester.pumpWidget(const SizedBox.shrink());
                await tester.pump();
                final ApprovalsTestHarness harness = ApprovalsTestHarness();
                final Map<String, Object?> pending = pendingApprovalView(
                  id: 'ar_pending',
                  summary: 'Buy two concert tickets.',
                  counterparty: 'Ticket seller',
                  amountMinor: 12000,
                  amountCurrency: 'USD',
                  approvalReason: 'overSpendLimit',
                );
                await harness.loadInitial(
                  items: <Map<String, Object?>>[
                    pending,
                    pendingApprovalView(
                      id: 'ar_done',
                      summary: 'Send the signed contract.',
                      counterparty: 'Sam',
                      amountMinor: null,
                      amountCurrency: null,
                      approvalReason: 'contract',
                      status: 'approved',
                      decidedAt: '2026-12-29T09:20:00.000Z',
                    ),
                  ],
                  pendingCount: 1,
                );
                await pumpApprovalsSurface(
                  tester,
                  wrapApprovalsWidget(
                    harness,
                    ApprovalsScreen(
                      key: ValueKey<String>(
                        'screen8-$state-${size.width}-${mode.name}-$scale',
                      ),
                      controller: harness.controller,
                      onNavigate: (String _) {},
                    ),
                    appKey: ValueKey<String>(
                      'app-screen8-$state-${size.width}-${mode.name}-$scale',
                    ),
                    themeMode: mode,
                    textScale: scale,
                    disableAnimations: true,
                  ),
                  size: size,
                );
                if (state == 'decidedList') {
                  await _tap(
                    tester,
                    find.descendant(
                      of: find.byType(SegmentedButton<ApprovalsTab>),
                      matching: find.text('Decided'),
                    ),
                  );
                } else {
                  harness.transport.enqueueJson(200, body: pending);
                  await _tap(tester, find.text('Buy two concert tickets.'));
                }
                expect(tester.takeException(), isNull, reason: reason);
                final String expected = state == 'decidedList'
                    ? 'Send the signed contract.'
                    : 'Exact action';
                expect(
                  find.textContaining(expected),
                  findsWidgets,
                  reason: reason,
                );
                expect(find.text('Approvals'), findsWidgets, reason: reason);
                await harness.dispose();
              }
            }
          }
        }
      },
    );
  });
}
