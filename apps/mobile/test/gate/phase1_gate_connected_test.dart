import 'package:envoy/app/app_route_error_view.dart';
import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/features/approvals/approvals.dart';
import 'package:envoy/features/friends/friends.dart';
import 'package:envoy/features/notifications/notifications.dart';
import 'package:envoy/features/safety/safety.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' hide Notification;

import '../app/shell_test_harness.dart';
import 'phase1_gate_support.dart';

void main() {
  group('Phase 1 gate acceptance: friends, notifications, and safety', () {
    testWidgets(
      'friend invite, consent activation, group creation, and delete cascade '
      'run through C-019 to C-024 and C-035',
      (WidgetTester tester) async {
        final GateBackend backend = GateBackend();
        backend.seedFriendship(
          id: 'fr_received',
          otherId: 'acc_4',
          otherName: 'Riley',
          direction: 'received',
          status: 'pending',
          aConsent: 'consented',
          bConsent: 'pending',
        );
        final ShellHarness harness = ShellHarness();
        final (ShellHarness app, GoRouter router) = await pumpGateApp(
          tester,
          backend: backend,
          harness: harness,
          initialLocation: AppRoutes.friendConnections,
          authenticate: true,
        );

        expect(find.byType(FriendConnectionsScreen), findsOneWidget);
        expect(find.text('Riley'), findsOneWidget);
        expect(find.text('Awaiting your response'), findsOneWidget);

        await tapGate(
          tester,
          find.widgetWithText(EnvoySecondaryButton, 'Invite a friend'),
        );
        await enterGateText(
          tester,
          find.byKey(const ValueKey<String>('friends-invite-email')),
          'sam@example.com',
        );
        await tapGate(
          tester,
          find.widgetWithText(EnvoyPrimaryButton, 'Send invitation'),
        );
        await pumpGateFrames(tester, frames: 8);

        expect(find.text('Sam'), findsOneWidget);
        expect(find.text('Waiting for Sam'), findsOneWidget);
        final CoreHttpRequest inviteRequest = app.transport.requests.firstWhere(
          (CoreHttpRequest request) =>
              request.method == CoreHttpMethod.post &&
              request.uri.path == '/friendships',
        );
        expect(gateBody(inviteRequest), <String, Object?>{
          'email': 'sam@example.com',
        });

        await tapGate(
          tester,
          find.byKey(
            const ValueKey<String>('friends-consent-fr_received-consent'),
          ),
        );
        await tapGate(
          tester,
          find.widgetWithText(EnvoyPrimaryButton, 'Save consent response'),
        );
        await pumpGateFrames(tester, frames: 8);

        expect(
          app.transport.requests.any((CoreHttpRequest request) {
            return request.method == CoreHttpMethod.post &&
                request.uri.path == '/friendships/fr_received/consent' &&
                gateBody(request)['decision'] == 'consent';
          }),
          isTrue,
        );
        expect(find.text('Active: both consented'), findsWidgets);
        expect(
          find.text(
            'You and Riley both consented. Personal agents can connect.',
          ),
          findsOneWidget,
        );
        expect(
          backend.friendships.firstWhere(
            (Map<String, Object?> item) => item['id'] == 'fr_received',
          )['status'],
          'active',
        );

        await tester.pump(const Duration(seconds: 5));
        await pumpGateFrames(tester, frames: 12);
        await tapGate(
          tester,
          find.widgetWithText(EnvoySecondaryButton, 'Create a friend group'),
        );
        await pumpGateFrames(tester, frames: 4);
        await enterGateText(
          tester,
          find.byKey(const ValueKey<String>('friends-group-name')),
          'Crew',
        );
        await tapGate(
          tester,
          find.byKey(const ValueKey<String>('friends-group-member-acc_4')),
        );
        await tapGate(
          tester,
          find.widgetWithText(EnvoyPrimaryButton, 'Save friend group'),
        );
        await pumpGateFrames(tester, frames: 8);

        expect(backend.friendGroups, hasLength(1));
        expect(backend.friendGroups.single['name'], 'Crew');
        expect(backend.scopedPolicyRules.values.single, isNotEmpty);
        expect(find.text('Crew'), findsOneWidget);
        expect(find.text('Members: Riley'), findsOneWidget);

        await tester.pump(const Duration(seconds: 5));
        await pumpGateFrames(tester, frames: 12);
        await tapGate(
          tester,
          find.widgetWithText(EnvoyTextButton, 'Delete group'),
        );
        await pumpGateFrames(tester, frames: 4);
        expect(find.text('Delete Crew?'), findsOneWidget);
        expect(
          app.transport.requests.any(
            (CoreHttpRequest request) =>
                request.method == CoreHttpMethod.get &&
                request.uri.path == '/policy-rules',
          ),
          isTrue,
        );
        expect(
          find.textContaining('These policy rules are scoped to this group:'),
          findsOneWidget,
        );
        expect(find.textContaining('• Messaging: Deny'), findsOneWidget);
        await tapGate(
          tester,
          find.widgetWithText(EnvoyDestructiveButton, 'Delete friend group'),
        );
        await pumpGateFrames(tester, frames: 8);

        expect(backend.friendGroups, isEmpty);
        expect(backend.scopedPolicyRules, isEmpty);
        expect(backend.deletedFriendGroupIds, hasLength(1));
        final String deletedId = backend.deletedFriendGroupIds.single;
        expect(
          app.transport.requests.any(
            (CoreHttpRequest request) =>
                request.method == CoreHttpMethod.delete &&
                request.uri.path == '/friend-groups/$deletedId',
          ),
          isTrue,
        );
        expect(find.text('No friend groups yet'), findsOneWidget);
        expect(find.text('Crew'), findsNothing);
        expect(gateLocation(router), AppRoutes.friendConnections);
        expectCorrelationIds(app);
      },
    );

    testWidgets(
      'notifications list newest first, unread filter, single read with source '
      'navigation, mark all read, and device push registration/revocation',
      (WidgetTester tester) async {
        final GateBackend backend = GateBackend();
        backend
          ..seedNotification(
            id: 'n_old',
            kind: 'friendInvitation',
            summary: 'Sam invited you to connect.',
            createdAt: '2026-12-30T09:00:00.000Z',
            read: true,
          )
          ..seedNotification(
            id: 'n_mid',
            kind: 'system',
            summary: 'Account security notice.',
            createdAt: '2026-12-30T10:00:00.000Z',
          )
          ..seedNotification(
            id: 'n_new',
            kind: 'approvalRequest',
            summary: 'Your personal agent needs approval.',
            createdAt: '2026-12-30T11:00:00.000Z',
            actingPersonalAgentId: 'pa_1',
            approvalRequestId: 'ar_1',
          );
        final ShellHarness harness = ShellHarness();
        final (ShellHarness app, GoRouter router) = await pumpGateApp(
          tester,
          backend: backend,
          harness: harness,
          initialLocation: AppRoutes.notifications,
          authenticate: true,
        );

        expect(find.byType(NotificationsScreen), findsOneWidget);
        expect(
          find.text('Your personal agent needs approval.'),
          findsOneWidget,
        );
        expect(find.text('Your personal agent (AI)'), findsWidgets);
        expect(app.controller.unreadNotificationsCount, 2);
        expect(
          tester
              .getTopLeft(find.text('Your personal agent needs approval.'))
              .dy,
          lessThan(tester.getTopLeft(find.text('Account security notice.')).dy),
        );

        await tapGate(
          tester,
          find.descendant(
            of: find.byType(SegmentedButton<NotificationFilter>),
            matching: find.text('Unread'),
          ),
        );
        await pumpGateFrames(tester, frames: 6);
        expect(
          app.transport.requests.any(
            (CoreHttpRequest request) =>
                request.method == CoreHttpMethod.get &&
                request.uri.path == '/notifications' &&
                request.uri.queryParameters['filter'] == 'unread',
          ),
          isTrue,
        );
        expect(find.text('Sam invited you to connect.'), findsNothing);

        await tapGate(
          tester,
          find.byKey(const ValueKey<String>('notifications-push-enable')),
        );
        await pumpGateFrames(tester, frames: 8);
        final CoreHttpRequest register = app.transport.requests.firstWhere(
          (CoreHttpRequest request) =>
              request.method == CoreHttpMethod.post &&
              request.uri.path == '/devices',
        );
        expect(gateBody(register)['pushToken'], 'fcm-token-1');
        expect(gateBody(register)['platform'], isNotNull);
        expect(find.text('On for this device'), findsOneWidget);

        await tapGate(
          tester,
          find.byKey(const ValueKey<String>('notifications-push-disable')),
        );
        await pumpGateFrames(tester, frames: 8);
        expect(
          app.transport.requests.any(
            (CoreHttpRequest request) =>
                request.method == CoreHttpMethod.delete &&
                request.uri.path == '/devices/dev_1',
          ),
          isTrue,
        );
        expect(app.push.deleteTokenCount, 1);
        expect(find.text('Off for this device'), findsOneWidget);

        await tapGate(
          tester,
          find.descendant(
            of: find.byType(SegmentedButton<NotificationFilter>),
            matching: find.text('All'),
          ),
        );
        await pumpGateFrames(tester, frames: 6);
        await tapGate(tester, find.text('Your personal agent needs approval.'));
        await pumpGateFrames(tester, frames: 10);

        expect(
          app.transport.requests.any(
            (CoreHttpRequest request) =>
                request.method == CoreHttpMethod.put &&
                request.uri.path == '/notifications/n_new/read',
          ),
          isTrue,
        );
        expect(backend.notifications.last['readAt'], isNotNull);
        expect(gateLocation(router), AppRoutes.approvals);
        expect(find.byType(ApprovalsScreen), findsOneWidget);
        expect(find.byType(AppRouteErrorView), findsNothing);
        expect(app.controller.unreadNotificationsCount, 1);

        router.go(AppRoutes.actionLog);
        await pumpGateFrames(tester, frames: 6);
        expect(find.byType(AppRouteErrorView), findsOneWidget);

        router.go(AppRoutes.notifications);
        await pumpGateFrames(tester, frames: 12);
        expect(find.byType(NotificationsScreen), findsOneWidget);
        await tapGate(
          tester,
          find.byKey(const ValueKey<String>('notifications-mark-all-read')),
        );
        await pumpGateFrames(tester, frames: 8);
        expect(
          app.transport.requests.any(
            (CoreHttpRequest request) =>
                request.method == CoreHttpMethod.put &&
                request.uri.path == '/notifications',
          ),
          isTrue,
        );
        expect(
          backend.notifications.every(
            (Map<String, Object?> item) => item['readAt'] != null,
          ),
          isTrue,
        );
        expect(app.controller.unreadNotificationsCount, 0);

        await tapGate(
          tester,
          find.descendant(
            of: find.byType(SegmentedButton<NotificationFilter>),
            matching: find.text('Unread'),
          ),
        );
        await pumpGateFrames(tester, frames: 6);
        expect(find.text('No unread notifications'), findsOneWidget);
        expectCorrelationIds(app);
      },
    );

    testWidgets(
      'safety report and block from Friend Connections flow into Safety & Help '
      'report history and unblock through C-022',
      (WidgetTester tester) async {
        final GateBackend backend = GateBackend();
        backend.seedFriendship(
          id: 'fr_active',
          otherId: 'acc_2',
          otherName: 'Zoe',
          direction: 'sent',
          status: 'active',
          aConsent: 'consented',
          bConsent: 'consented',
        );
        final ShellHarness harness = ShellHarness();
        final (ShellHarness app, GoRouter router) = await pumpGateApp(
          tester,
          backend: backend,
          harness: harness,
          initialLocation: AppRoutes.friendConnections,
          authenticate: true,
        );

        await tapGate(tester, find.byTooltip('Actions for Zoe'));
        await pumpGateFrames(tester, frames: 4);
        await tapGate(tester, find.text('Report and block'));
        await pumpGateFrames(tester, frames: 4);
        expect(find.text('Report and block Zoe'), findsOneWidget);
        await tapGate(
          tester,
          find.byKey(const ValueKey<String>('friends-report-reason-spam')),
        );
        await enterGateText(
          tester,
          find.byKey(const ValueKey<String>('friends-report-details')),
          '  repeated unwanted messages  ',
        );
        await tapGate(
          tester,
          find.widgetWithText(EnvoyPrimaryButton, 'Submit report'),
        );
        await pumpGateFrames(tester, frames: 8);

        expect(backend.safetyReports, hasLength(1));
        expect(backend.safetyReports.single['reasonCode'], 'spam');
        expect(
          backend.safetyReports.single['descriptionText'],
          'repeated unwanted messages',
        );
        expect(
          find.text("Report submitted. Envoy's safety team will review it."),
          findsOneWidget,
        );

        await tapGate(tester, find.byTooltip('Actions for Zoe'));
        await pumpGateFrames(tester, frames: 4);
        await tapGate(tester, find.text('Report and block'));
        await pumpGateFrames(tester, frames: 4);
        await tapGate(
          tester,
          find.widgetWithText(EnvoyDestructiveButton, 'Block Zoe'),
        );
        await pumpGateFrames(tester, frames: 8);

        expect(backend.friendships.single['blockedBy'], 'acc_1');
        expect(backend.friendships.single['status'], 'blocked');
        expect(find.text('Blocked by you'), findsOneWidget);

        await tapGate(
          tester,
          find.widgetWithText(EnvoyTextButton, 'Safety & Help'),
        );
        await pumpGateFrames(tester, frames: 10);
        expect(gateLocation(router), AppRoutes.safetyHelp);
        expect(find.byType(SafetyScreen), findsOneWidget);
        expect(find.text('Blocked accounts'), findsOneWidget);
        expect(find.text('Zoe'), findsOneWidget);
        expect(find.text('Spam'), findsOneWidget);
        expect(find.text('Open'), findsOneWidget);

        await tapGate(
          tester,
          find.widgetWithText(EnvoySecondaryButton, 'Unblock'),
        );
        await pumpGateFrames(tester, frames: 8);

        expect(
          app.transport.requests.any(
            (CoreHttpRequest request) =>
                request.method == CoreHttpMethod.delete &&
                request.uri.path == '/friendships/fr_active/block',
          ),
          isTrue,
        );
        expect(backend.friendships.single['blockedBy'], isNull);
        expect(backend.friendships.single['status'], 'pending');
        expect(find.text('Zoe'), findsNothing);
        expect(
          find.text(
            'Zoe is unblocked. Both owners must consent again before personal '
            'agent contact can resume.',
          ),
          findsOneWidget,
        );
        expectCorrelationIds(app);
      },
    );
  });
}
