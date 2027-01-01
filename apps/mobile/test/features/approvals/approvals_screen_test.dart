import 'dart:async';

import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/approvals/approvals.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/fake_core_transport.dart';
import 'approvals_test_harness.dart';

const Size _defaultSurface = Size(430, 932);

Future<void> _pumpScreen(
  WidgetTester tester,
  ApprovalsTestHarness harness, {
  Key? key,
  Key? appKey,
  ValueChanged<String>? onNavigate,
  Size size = _defaultSurface,
  bool settle = true,
  ThemeMode themeMode = ThemeMode.light,
  double textScale = 1.0,
  bool disableAnimations = true,
}) async {
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await pumpApprovalsSurface(
    tester,
    wrapApprovalsWidget(
      harness,
      ApprovalsScreen(
        key: key,
        controller: harness.controller,
        onNavigate: onNavigate,
      ),
      appKey: appKey,
      themeMode: themeMode,
      textScale: textScale,
      disableAnimations: disableAnimations,
      onNavigate: onNavigate,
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

Finder _segment(String label) => find.descendant(
  of: find.byType(SegmentedButton<ApprovalsTab>),
  matching: find.text(label),
);

Finder _primaryButton(String label) =>
    find.widgetWithText(EnvoyPrimaryButton, label);

Finder _secondaryButton(String label) =>
    find.widgetWithText(EnvoySecondaryButton, label);

Finder _textButton(String label) => find.widgetWithText(EnvoyTextButton, label);

void main() {
  group('Screen 8 Approvals /approvals (FEAT-007, C-045, C-046)', () {
    testWidgets(
      'renders the shell, pending list focus with action, counterparty, '
      'amount, requester AI disclosure, gate reason, pending badge, and '
      'decided tab with decision time',
      (WidgetTester tester) async {
        final ApprovalsTestHarness harness = ApprovalsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          items: <Map<String, Object?>>[
            pendingApprovalView(
              id: 'ar_pending',
              summary: 'Buy two concert tickets.',
              counterparty: 'Ticket seller',
              amountMinor: 12000,
              amountCurrency: 'USD',
              approvalReason: 'overSpendLimit',
            ),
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
        final List<String> navigated = <String>[];
        final SemanticsHandle semantics = tester.ensureSemantics();
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        expect(find.text('Approvals'), findsOneWidget);
        expect(find.text('Pending'), findsOneWidget);
        expect(find.text('Decided'), findsOneWidget);
        expect(find.text('Buy two concert tickets.'), findsOneWidget);
        expect(find.text('Send the signed contract.'), findsNothing);
        expect(find.text('Ticket seller'), findsOneWidget);
        expect(find.textContaining('120.00'), findsOneWidget);
        expect(find.text('Over the spend limit you set'), findsOneWidget);
        expect(find.text("Maya's personal agent (AI)"), findsOneWidget);
        expect(
          find.bySemanticsLabel(RegExp('Acting personal agent.*Maya.*pa_1')),
          findsWidgets,
        );
        expect(harness.shell.pendingApprovalsCount, 1);

        await _tap(tester, _segment('Decided'));
        await _settle(tester);
        expect(find.text('Buy two concert tickets.'), findsNothing);
        expect(find.text('Send the signed contract.'), findsOneWidget);
        expect(find.text('Approved'), findsOneWidget);
        expect(find.text('Commits you to a contract'), findsOneWidget);
        expect(find.textContaining('Decided '), findsOneWidget);
        expect(find.textContaining('2026'), findsOneWidget);

        await _tap(tester, _segment('Pending'));
        await _settle(tester);
        expect(find.text('Buy two concert tickets.'), findsOneWidget);

        await _tap(tester, find.byTooltip('Open navigation menu'));
        await _settle(tester);
        await _tap(
          tester,
          find.descendant(
            of: find.byType(Drawer),
            matching: find.text('Action Log'),
          ),
        );
        await _settle(tester);
        expect(navigated.last, AppRoutes.actionLog);
        semantics.dispose();
      },
    );

    testWidgets(
      'empty state shows the No approval requests route illustration and '
      'opens the declared Action Log route',
      (WidgetTester tester) async {
        final ApprovalsTestHarness harness = ApprovalsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(pendingCount: 0);
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        expect(find.text('No approval requests'), findsOneWidget);
        expect(
          find.text(
            'High-risk actions from your personal agent will appear here '
            'before they proceed.',
          ),
          findsOneWidget,
        );
        expect(
          find.byWidgetPredicate(
            (Widget widget) =>
                widget is Semantics &&
                widget.properties.label ==
                    'An open route through a gate to an empty approval '
                        'ledger, pointing toward the action log.',
          ),
          findsOneWidget,
        );
        await _tap(tester, _primaryButton('Open Action Log'));
        expect(navigated.last, AppRoutes.actionLog);
      },
    );

    testWidgets('loading state shows progress over the list region', (
      WidgetTester tester,
    ) async {
      final ApprovalsTestHarness harness = ApprovalsTestHarness();
      addTearDown(harness.dispose);
      harness.transport.handler = hangResponse;
      await _pumpScreen(tester, harness, settle: false);

      expect(find.text('Approvals'), findsOneWidget);
      expect(find.text('Loading approval requests…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('load error shows inline error with retry and recovers', (
      WidgetTester tester,
    ) async {
      final ApprovalsTestHarness harness = ApprovalsTestHarness();
      addTearDown(harness.dispose);
      harness.transport.enqueueJson(500, body: errorJson());
      await harness.controller.initialize();
      await _pumpScreen(tester, harness);

      expect(
        find.text("We couldn't load your approval requests"),
        findsOneWidget,
      );
      expect(
        find.text('Envoy is having trouble right now. Try again in a moment.'),
        findsOneWidget,
      );
      harness.transport.enqueueJson(
        200,
        body: approvalPageJson(items: const <Object?>[], pendingCount: 0),
      );
      await _tap(tester, _secondaryButton('Retry'));
      await _settle(tester);
      expect(find.text('No approval requests'), findsOneWidget);
    });

    testWidgets(
      'offline without cache shows the offline notice and reconnect message',
      (WidgetTester tester) async {
        final ApprovalsTestHarness harness = ApprovalsTestHarness(
          connection: ConnectionStatus.offline,
        );
        addTearDown(harness.dispose);
        await harness.controller.initialize();
        await _pumpScreen(tester, harness);

        expect(find.text("You're offline"), findsOneWidget);
        expect(
          find.text('Reconnect to load your approval requests.'),
          findsOneWidget,
        );
        expect(
          find.text('Approving or denying is unavailable until you reconnect.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'offline cached requests stay readable and opening them disables '
      'approve and deny with a stated reason',
      (WidgetTester tester) async {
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
        addTearDown(harness.dispose);
        await harness.controller.initialize();
        await _pumpScreen(tester, harness);

        expect(find.text("You're offline"), findsOneWidget);
        expect(find.text('Cached request while offline.'), findsOneWidget);
        expect(harness.transport.requests, isEmpty);

        await _tap(tester, find.text('Cached request while offline.'));
        await _settle(tester);

        expect(find.text('Approval request'), findsOneWidget);
        expect(
          find.text('Reconnect to approve or deny this request.'),
          findsOneWidget,
        );
        final EnvoyPrimaryButton approve = tester.widget<EnvoyPrimaryButton>(
          find.byKey(const ValueKey<String>('approval-approve')),
        );
        final EnvoySecondaryButton deny = tester.widget<EnvoySecondaryButton>(
          find.byKey(const ValueKey<String>('approval-deny')),
        );
        expect(approve.onPressed, isNull);
        expect(deny.onPressed, isNull);
        expect(harness.transport.requests, isEmpty);
      },
    );

    testWidgets(
      'pending-empty tab switches to decided and decided-empty tab switches '
      'to pending',
      (WidgetTester tester) async {
        final ApprovalsTestHarness decidedOnly = ApprovalsTestHarness();
        addTearDown(decidedOnly.dispose);
        await decidedOnly.loadInitial(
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
        await _pumpScreen(tester, decidedOnly);
        expect(find.text('Nothing is waiting for approval'), findsOneWidget);
        await _tap(tester, _secondaryButton('View decided requests'));
        await _settle(tester);
        expect(find.text('Decided request.'), findsOneWidget);

        final ApprovalsTestHarness pendingOnly = ApprovalsTestHarness();
        addTearDown(pendingOnly.dispose);
        await pendingOnly.loadInitial(
          items: <Map<String, Object?>>[
            pendingApprovalView(id: 'ar_pending', summary: 'Pending request.'),
          ],
          pendingCount: 1,
        );
        await _pumpScreen(
          tester,
          pendingOnly,
          key: const ValueKey<String>('pending-only-screen'),
          appKey: const ValueKey<String>('pending-only-app'),
        );
        expect(find.text('Pending request.'), findsOneWidget);
        await _tap(tester, _segment('Decided'));
        await _settle(tester);
        expect(find.text('No decided requests'), findsOneWidget);
        await _tap(tester, _secondaryButton('View pending requests'));
        await _settle(tester);
        expect(find.text('Pending request.'), findsOneWidget);
      },
    );

    testWidgets(
      'approval overlay shows exact action, counterparty, requester, gate '
      'reason, amount, source link, and approve records C-046 while updating '
      'list, feedback, and pending badge',
      (WidgetTester tester) async {
        final ApprovalsTestHarness harness = ApprovalsTestHarness();
        addTearDown(harness.dispose);
        final Map<String, Object?> item = pendingApprovalView(
          summary: 'Buy two concert tickets.',
          counterparty: 'Ticket seller',
          amountMinor: 12000,
          amountCurrency: 'USD',
          approvalReason: 'overSpendLimit',
        );
        await harness.loadInitial(items: <Map<String, Object?>>[item]);
        final List<String> navigated = <String>[];
        final SemanticsHandle semantics = tester.ensureSemantics();
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        harness.transport.enqueueJson(200, body: item);
        await _tap(tester, find.text('Buy two concert tickets.'));
        await _settle(tester);

        expect(find.text('Approval request'), findsOneWidget);
        final Finder overlay = find.byType(ApprovalRequestOverlay);
        expect(
          find.descendant(of: overlay, matching: find.text('Exact action')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: overlay, matching: find.text('Counterparty')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: overlay, matching: find.text('Requested by')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: overlay, matching: find.text('Gate reason')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: overlay, matching: find.text('Amount')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: overlay, matching: find.text('Source')),
          findsOneWidget,
        );
        expect(find.text('Ticket seller'), findsNWidgets(2));
        expect(find.textContaining('120.00'), findsNWidgets(2));
        expect(find.text('Over the spend limit you set'), findsNWidgets(2));
        expect(find.text('Open owner session'), findsOneWidget);
        expect(
          find.bySemanticsLabel(RegExp('Acting personal agent.*Maya.*pa_1')),
          findsWidgets,
        );

        harness.transport.enqueueJson(
          200,
          body: decisionResultFor(
            decision: 'approve',
            connectedAction: connectedActionJson(
              status: 'executed',
              resultSummary: 'Tickets purchased.',
            ),
          ),
        );
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('approval-approve')),
        );
        await _settle(tester);

        final CoreHttpRequest patch = harness.transport.requests.last;
        expect(patch.method, CoreHttpMethod.patch);
        expect(patch.uri.path, '/v1/approvals/ar_1');
        expect(jsonBodyOf(patch), <String, Object?>{'decision': 'approve'});
        expect(harness.transport.requests, hasLength(3));
        expect(find.text('Approval request'), findsNothing);
        expect(find.text('Approval recorded.'), findsOneWidget);
        expect(harness.controller.pendingCount, 0);
        expect(harness.shell.pendingApprovalsCount, 0);
        semantics.dispose();
      },
    );

    testWidgets(
      'denial records C-046 deny, communicates no action was taken, and '
      'shows the decided request with decision time',
      (WidgetTester tester) async {
        final ApprovalsTestHarness harness = ApprovalsTestHarness();
        addTearDown(harness.dispose);
        final Map<String, Object?> item = pendingApprovalView(
          summary: 'Book the venue deposit.',
          counterparty: 'The venue',
        );
        await harness.loadInitial(items: <Map<String, Object?>>[item]);
        await _pumpScreen(tester, harness);

        harness.transport.enqueueJson(200, body: item);
        await _tap(tester, find.text('Book the venue deposit.'));
        await _settle(tester);
        harness.transport.enqueueJson(
          200,
          body: decisionResultFor(
            decision: 'deny',
            summary: 'Book the venue deposit.',
            counterparty: 'The venue',
          ),
        );
        await _tap(tester, find.byKey(const ValueKey<String>('approval-deny')));
        await _settle(tester);

        final CoreHttpRequest patch = harness.transport.requests.last;
        expect(patch.method, CoreHttpMethod.patch);
        expect(jsonBodyOf(patch), <String, Object?>{'decision': 'deny'});
        expect(find.text('Denied. No action was taken.'), findsOneWidget);
        expect(harness.controller.pendingCount, 0);

        await _tap(tester, _segment('Decided'));
        await _settle(tester);
        expect(find.text('Book the venue deposit.'), findsOneWidget);
        expect(find.text('Denied'), findsOneWidget);
        expect(find.textContaining('Decided '), findsOneWidget);
      },
    );

    testWidgets(
      'owner session and friend thread source links navigate to their '
      'declared routes',
      (WidgetTester tester) async {
        final ApprovalsTestHarness harness = ApprovalsTestHarness();
        addTearDown(harness.dispose);
        final Map<String, Object?> ownerItem = pendingApprovalView(
          id: 'ar_owner',
          summary: 'Request from owner session.',
          ownerSessionId: 'os_42',
        );
        final Map<String, Object?> friendItem = pendingApprovalView(
          id: 'ar_friend',
          summary: 'Request from friend thread.',
          ownerSessionId: null,
          friendThreadId: 'ft_7',
        );
        await harness.loadInitial(
          items: <Map<String, Object?>>[ownerItem, friendItem],
        );
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        harness.transport.enqueueJson(200, body: ownerItem);
        await _tap(tester, find.text('Request from owner session.'));
        await _settle(tester);
        await _tap(tester, _textButton('Open owner session'));
        await _settle(tester);
        expect(navigated.last, AppRoutes.ownerSession('os_42'));
        expect(harness.controller.isOverlayOpen, isFalse);

        harness.transport.enqueueJson(200, body: friendItem);
        await _tap(tester, find.text('Request from friend thread.'));
        await _settle(tester);
        await _tap(tester, _textButton('Open friend thread'));
        await _settle(tester);
        expect(navigated.last, AppRoutes.friendThread('ft_7'));
      },
    );

    testWidgets(
      'source-unavailable overlay states the source is gone with no link '
      'while keeping the request decidable',
      (WidgetTester tester) async {
        final ApprovalsTestHarness harness = ApprovalsTestHarness();
        addTearDown(harness.dispose);
        final Map<String, Object?> item = pendingApprovalView(
          summary: 'Request whose source was deleted.',
          sourceAvailable: false,
          ownerSessionId: 'os_deleted',
        );
        await harness.loadInitial(items: <Map<String, Object?>>[item]);
        await _pumpScreen(tester, harness);

        harness.transport.enqueueJson(200, body: item);
        await _tap(tester, find.text('Request whose source was deleted.'));
        await _settle(tester);

        expect(find.text('Source no longer available'), findsOneWidget);
        expect(
          find.text(
            'The owner session or friend thread this request came from was '
            'deleted. This request can still be decided.',
          ),
          findsOneWidget,
        );
        expect(find.text('Open owner session'), findsNothing);
        final EnvoyPrimaryButton approve = tester.widget<EnvoyPrimaryButton>(
          find.byKey(const ValueKey<String>('approval-approve')),
        );
        expect(approve.onPressed, isNotNull);
      },
    );

    testWidgets(
      'overlay loading keeps approve and deny disabled until detail loads',
      (WidgetTester tester) async {
        final ApprovalsTestHarness harness = ApprovalsTestHarness();
        addTearDown(harness.dispose);
        final Map<String, Object?> item = pendingApprovalView(
          summary: 'Detail loads slowly.',
        );
        await harness.loadInitial(items: <Map<String, Object?>>[item]);
        await _pumpScreen(tester, harness);

        final Completer<CoreHttpResponse> detail =
            Completer<CoreHttpResponse>();
        harness.transport.handler = (
          CoreHttpRequest request,
          int index,
        ) async => detail.future;

        await _tap(tester, find.text('Detail loads slowly.'));
        await tester.pump();

        expect(find.text('Approval request'), findsOneWidget);
        expect(find.text('Preparing this approval request…'), findsOneWidget);
        expect(
          tester
              .widget<EnvoyPrimaryButton>(
                find.byKey(const ValueKey<String>('approval-approve')),
              )
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widget<EnvoySecondaryButton>(
                find.byKey(const ValueKey<String>('approval-deny')),
              )
              .onPressed,
          isNull,
        );

        detail.complete(approvalsJsonResponse(200, item));
        await _settle(tester);
        expect(find.text('Preparing this approval request…'), findsNothing);
        expect(find.text('Exact action'), findsOneWidget);
        expect(
          tester
              .widget<EnvoyPrimaryButton>(
                find.byKey(const ValueKey<String>('approval-approve')),
              )
              .onPressed,
          isNotNull,
        );
      },
    );

    testWidgets(
      'overlay detail error shows inline error with retry and re-enables '
      'decision controls after retry',
      (WidgetTester tester) async {
        final ApprovalsTestHarness harness = ApprovalsTestHarness();
        addTearDown(harness.dispose);
        final Map<String, Object?> item = pendingApprovalView(
          summary: 'Detail fails then retries.',
        );
        await harness.loadInitial(items: <Map<String, Object?>>[item]);
        await _pumpScreen(tester, harness);

        harness.transport.enqueueJson(500, body: errorJson());
        await _tap(tester, find.text('Detail fails then retries.'));
        await _settle(tester);

        expect(
          find.text("We couldn't load this approval request"),
          findsOneWidget,
        );
        expect(
          tester
              .widget<EnvoyPrimaryButton>(
                find.byKey(const ValueKey<String>('approval-approve')),
              )
              .onPressed,
          isNull,
        );
        harness.transport.enqueueJson(200, body: item);
        await _tap(tester, _secondaryButton('Retry loading request'));
        await _settle(tester);
        expect(find.text('Exact action'), findsOneWidget);
        expect(
          tester
              .widget<EnvoyPrimaryButton>(
                find.byKey(const ValueKey<String>('approval-approve')),
              )
              .onPressed,
          isNotNull,
        );
      },
    );

    testWidgets(
      'decision failure keeps the request pending with inline retry that '
      'records the decision when tapped',
      (WidgetTester tester) async {
        final ApprovalsTestHarness harness = ApprovalsTestHarness();
        addTearDown(harness.dispose);
        final Map<String, Object?> item = pendingApprovalView(
          summary: 'Decision fails then retries.',
        );
        await harness.loadInitial(items: <Map<String, Object?>>[item]);
        await _pumpScreen(tester, harness);

        harness.transport.enqueueJson(200, body: item);
        await _tap(tester, find.text('Decision fails then retries.'));
        await _settle(tester);
        harness.transport.enqueueJson(500, body: errorJson());
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('approval-approve')),
        );
        await _settle(tester);

        expect(find.text("We couldn't record your decision"), findsOneWidget);
        expect(
          find.text(
            'Envoy is having trouble right now. Try again in a moment.',
          ),
          findsOneWidget,
        );
        expect(find.text('Approval request'), findsOneWidget);
        expect(find.text('Pending'), findsNWidgets(2));
        expect(harness.controller.pendingCount, 1);

        harness.transport.enqueueJson(
          200,
          body: decisionResultFor(
            decision: 'approve',
            summary: 'Decision fails then retries.',
          ),
        );
        await _tap(tester, find.widgetWithText(TextButton, 'Retry'));
        await _settle(tester);
        expect(find.text('Approval request'), findsNothing);
        expect(find.text('Approval recorded.'), findsOneWidget);
        expect(harness.controller.pendingCount, 0);
        final List<CoreHttpRequest> patches = harness.transport.requests
            .where(
              (CoreHttpRequest request) =>
                  request.method == CoreHttpMethod.patch,
            )
            .toList();
        expect(patches, hasLength(2));
      },
    );

    testWidgets(
      'already-decided conflict shows a clean notice and reconciles the '
      'decided request inside the overlay',
      (WidgetTester tester) async {
        final ApprovalsTestHarness harness = ApprovalsTestHarness();
        addTearDown(harness.dispose);
        final Map<String, Object?> item = pendingApprovalView(
          summary: 'Already decided elsewhere.',
        );
        await harness.loadInitial(items: <Map<String, Object?>>[item]);
        await _pumpScreen(tester, harness);

        harness.transport.enqueueJson(200, body: item);
        await _tap(tester, find.text('Already decided elsewhere.'));
        await _settle(tester);
        harness.transport.enqueueJson(
          409,
          body: errorJson(message: 'Approval request already decided.'),
        );
        harness.transport.enqueueJson(
          200,
          body: pendingApprovalView(
            summary: 'Already decided elsewhere.',
            status: 'approved',
            decidedAt: '2026-12-29T09:25:00.000Z',
          ),
        );
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('approval-approve')),
        );
        await _settle(tester);

        expect(
          find.text(
            'This request was already decided. The latest decision is shown.',
          ),
          findsOneWidget,
        );
        expect(find.text('Approved'), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('approval-close')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('approval-approve')),
          findsNothing,
        );
        expect(harness.controller.pendingCount, 0);
      },
    );

    testWidgets(
      'decided request overlay renders latest connected action executed, '
      'failed, and unknown outcomes',
      (WidgetTester tester) async {
        final ApprovalsTestHarness harness = ApprovalsTestHarness();
        addTearDown(harness.dispose);
        final Map<String, Object?> executed = pendingApprovalView(
          id: 'ar_executed',
          summary: 'Executed request.',
          status: 'approved',
          decidedAt: '2026-12-29T09:20:00.000Z',
          connectedAction: connectedActionJson(
            id: 'ca_executed',
            status: 'executed',
            resultSummary: 'Tickets purchased.',
          ),
        );
        final Map<String, Object?> failed = pendingApprovalView(
          id: 'ar_failed',
          summary: 'Failed request.',
          status: 'approved',
          decidedAt: '2026-12-29T09:21:00.000Z',
          connectedAction: connectedActionJson(
            id: 'ca_failed',
            status: 'failed',
            resultSummary: 'The card was declined.',
          ),
        );
        final Map<String, Object?> unknown = pendingApprovalView(
          id: 'ar_unknown',
          summary: 'Unknown request.',
          status: 'approved',
          decidedAt: '2026-12-29T09:22:00.000Z',
          connectedAction: connectedActionJson(
            id: 'ca_unknown',
            status: 'unknown',
            resultSummary: null,
          ),
        );
        await harness.loadInitial(
          items: <Map<String, Object?>>[executed, failed, unknown],
          pendingCount: 0,
        );
        await _pumpScreen(tester, harness);
        await _tap(tester, _segment('Decided'));
        await _settle(tester);

        harness.transport.enqueueJson(200, body: executed);
        await _tap(tester, find.text('Executed request.'));
        await _settle(tester);
        expect(find.text('Action outcome'), findsOneWidget);
        expect(find.text('Executed'), findsOneWidget);
        expect(find.text('Tickets purchased.'), findsOneWidget);
        await _tap(tester, _secondaryButton('Close'));
        await _settle(tester);

        harness.transport.enqueueJson(200, body: failed);
        await _tap(tester, find.text('Failed request.'));
        await _settle(tester);
        expect(find.text('Failed'), findsOneWidget);
        expect(find.text('The card was declined.'), findsOneWidget);
        await _tap(tester, _secondaryButton('Close'));
        await _settle(tester);

        harness.transport.enqueueJson(200, body: unknown);
        await _tap(tester, find.text('Unknown request.'));
        await _settle(tester);
        expect(find.text('Outcome unknown'), findsOneWidget);
        expect(
          find.text(
            "The outcome couldn't be confirmed. It won't be retried "
            'automatically.',
          ),
          findsOneWidget,
        );
      },
    );
  });
}
