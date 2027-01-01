import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/approvals/approvals.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/fake_core_transport.dart';
import 'approvals_test_harness.dart';

const List<Size> _targets = <Size>[Size(320, 640), Size(430, 932)];
const List<ThemeMode> _modes = <ThemeMode>[ThemeMode.light, ThemeMode.dark];
const List<double> _scales = <double>[1.0, 2.0];

Future<ApprovalsTestHarness> _buildState(String state) async {
  switch (state) {
    case 'loading':
      final ApprovalsTestHarness harness = ApprovalsTestHarness();
      harness.transport.handler = hangResponse;
      return harness;
    case 'empty':
      final ApprovalsTestHarness harness = ApprovalsTestHarness();
      await harness.loadInitial(pendingCount: 0);
      return harness;
    case 'error':
      final ApprovalsTestHarness harness = ApprovalsTestHarness();
      harness.transport.enqueueJson(500, body: errorJson());
      await harness.controller.initialize();
      return harness;
    case 'offlineCached':
      final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
      final ApprovalsTestHarness online = ApprovalsTestHarness(
        cacheStore: store,
      );
      await online.loadInitial(
        items: <Map<String, Object?>>[
          pendingApprovalView(summary: 'Cached request while offline.'),
        ],
      );
      await online.dispose();
      final ApprovalsTestHarness harness = ApprovalsTestHarness(
        connection: ConnectionStatus.offline,
        cacheStore: store,
      );
      await harness.controller.initialize();
      return harness;
    case 'offlineNoCache':
      final ApprovalsTestHarness harness = ApprovalsTestHarness(
        connection: ConnectionStatus.offline,
      );
      await harness.controller.initialize();
      return harness;
    case 'pendingList':
      final ApprovalsTestHarness harness = ApprovalsTestHarness();
      await harness.loadInitial(
        items: <Map<String, Object?>>[
          pendingApprovalView(summary: 'Buy two concert tickets.'),
          pendingApprovalView(
            id: 'ar_done',
            summary: 'Send the signed contract.',
            status: 'approved',
            decidedAt: '2026-12-29T09:20:00.000Z',
          ),
        ],
      );
      return harness;
    case 'tabEmpty':
      final ApprovalsTestHarness harness = ApprovalsTestHarness();
      await harness.loadInitial(
        items: <Map<String, Object?>>[
          pendingApprovalView(
            id: 'ar_done',
            summary: 'Decided request.',
            status: 'approved',
            decidedAt: '2026-12-29T09:20:00.000Z',
          ),
        ],
        pendingCount: 0,
      );
      return harness;
    case 'overlayLoading':
      final ApprovalsTestHarness harness = ApprovalsTestHarness();
      await harness.loadInitial(
        items: <Map<String, Object?>>[
          pendingApprovalView(summary: 'Slow request detail.'),
        ],
      );
      return harness;
    case 'overlayError':
      final ApprovalsTestHarness harness = ApprovalsTestHarness();
      await harness.loadInitial(
        items: <Map<String, Object?>>[
          pendingApprovalView(summary: 'Detail load error.'),
        ],
      );
      return harness;
    case 'overlayOffline':
      final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
      final ApprovalsTestHarness online = ApprovalsTestHarness(
        cacheStore: store,
      );
      await online.loadInitial(
        items: <Map<String, Object?>>[
          pendingApprovalView(summary: 'Cached request while offline.'),
        ],
      );
      await online.dispose();
      final ApprovalsTestHarness harness = ApprovalsTestHarness(
        connection: ConnectionStatus.offline,
        cacheStore: store,
      );
      await harness.controller.initialize();
      return harness;
    case 'overlaySourceUnavailable':
      final ApprovalsTestHarness harness = ApprovalsTestHarness();
      await harness.loadInitial(
        items: <Map<String, Object?>>[
          pendingApprovalView(
            summary: 'Source was deleted.',
            sourceAvailable: false,
          ),
        ],
      );
      return harness;
    case 'overlayDecisionError':
      final ApprovalsTestHarness harness = ApprovalsTestHarness();
      await harness.loadInitial(
        items: <Map<String, Object?>>[
          pendingApprovalView(summary: 'Decision error request.'),
        ],
      );
      return harness;
    case 'overlayOutcome':
      final ApprovalsTestHarness harness = ApprovalsTestHarness();
      await harness.loadInitial(
        items: <Map<String, Object?>>[
          pendingApprovalView(
            summary: 'Executed outcome request.',
            status: 'approved',
            decidedAt: '2026-12-29T09:20:00.000Z',
            connectedAction: connectedActionJson(
              status: 'executed',
              resultSummary: 'Tickets purchased.',
            ),
          ),
        ],
        pendingCount: 0,
      );
      return harness;
    default:
      throw ArgumentError.value(state, 'state', 'Unknown render state.');
  }
}

String _expectedTextFor(String state) {
  return switch (state) {
    'loading' => 'Loading approval requests…',
    'empty' => 'No approval requests',
    'error' => "We couldn't load your approval requests",
    'offlineCached' => 'Showing approval requests saved on this device. Reconnect to record a decision.',
    'offlineNoCache' => 'Reconnect to load your approval requests.',
    'pendingList' => 'Buy two concert tickets.',
    'tabEmpty' => 'Nothing is waiting for approval',
    'overlayLoading' => 'Preparing this approval request…',
    'overlayError' => "We couldn't load this approval request",
    'overlayOffline' => 'Reconnect to approve or deny this request.',
    'overlaySourceUnavailable' => 'Source no longer available',
    'overlayDecisionError' => "We couldn't record your decision",
    'overlayOutcome' => 'Tickets purchased.',
    _ => 'Approvals',
  };
}

Future<void> _openOverlay(
  WidgetTester tester,
  ApprovalsTestHarness harness,
  String state,
) async {
  Future<void> tap(Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  }

  switch (state) {
    case 'overlayLoading':
      harness.transport.handler = hangResponse;
      await tap(find.text('Slow request detail.'));
    case 'overlayError':
      harness.transport.enqueueJson(500, body: errorJson());
      await tap(find.text('Detail load error.'));
    case 'overlayOffline':
      await tap(find.text('Cached request while offline.'));
    case 'overlaySourceUnavailable':
      harness.transport.enqueueJson(
        200,
        body: pendingApprovalView(
          summary: 'Source was deleted.',
          sourceAvailable: false,
        ),
      );
      await tap(find.text('Source was deleted.'));
    case 'overlayDecisionError':
      harness.transport.enqueueJson(
        200,
        body: pendingApprovalView(summary: 'Decision error request.'),
      );
      await tap(find.text('Decision error request.'));
      harness.transport.enqueueJson(500, body: errorJson());
      await tap(find.byKey(const ValueKey<String>('approval-approve')));
      await tester.pump(const Duration(milliseconds: 200));
    case 'overlayOutcome':
      await tap(
        find.descendant(
          of: find.byType(SegmentedButton<ApprovalsTab>),
          matching: find.text('Decided'),
        ),
      );
      harness.transport.enqueueJson(
        200,
        body: pendingApprovalView(
          summary: 'Executed outcome request.',
          status: 'approved',
          decidedAt: '2026-12-29T09:20:00.000Z',
          connectedAction: connectedActionJson(
            status: 'executed',
            resultSummary: 'Tickets purchased.',
          ),
        ),
      );
      await tap(find.text('Executed outcome request.'));
    default:
      break;
  }
}

void main() {
  testWidgets(
    'every declared Screen 8 state renders at 320 and 430 px portrait, light '
    'and dark, with enlarged text without overflow',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const List<String> states = <String>[
        'loading',
        'empty',
        'error',
        'offlineCached',
        'offlineNoCache',
        'pendingList',
        'tabEmpty',
        'overlayLoading',
        'overlayError',
        'overlayOffline',
        'overlaySourceUnavailable',
        'overlayDecisionError',
        'overlayOutcome',
      ];
      for (final String state in states) {
        final ApprovalsTestHarness harness = await _buildState(state);
        for (final Size size in _targets) {
          for (final ThemeMode mode in _modes) {
            for (final double scale in _scales) {
              final String reason =
                  '$state @ ${size.width.toInt()}px ${mode.name} x$scale';
              tester.view.physicalSize = size;
              tester.view.devicePixelRatio = 1.0;
              await tester.pumpWidget(
                wrapApprovalsWidget(
                  harness,
                  ApprovalsScreen(
                    key: ValueKey<String>(
                      'approvals-$state-${size.width}-${mode.name}-$scale',
                    ),
                    controller: harness.controller,
                    onNavigate: (String _) {},
                  ),
                  appKey: ValueKey<String>(
                    'app-$state-${size.width}-${mode.name}-$scale',
                  ),
                  themeMode: mode,
                  textScale: scale,
                  disableAnimations: true,
                ),
              );
              await tester.pump();
              await tester.pump(const Duration(milliseconds: 450));
              await tester.pump(const Duration(milliseconds: 50));
              await _openOverlay(tester, harness, state);
              expect(tester.takeException(), isNull, reason: reason);
              expect(
                find.text(_expectedTextFor(state)),
                findsWidgets,
                reason: reason,
              );
              expect(find.text('Approvals'), findsWidgets, reason: reason);
            }
          }
        }
        await harness.dispose();
      }
    },
  );
}
