import 'dart:async';

import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/platform/platform.dart';
import 'package:envoy/core/push/push.dart';
import 'package:envoy/features/notifications/notifications.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/network/fake_core_transport.dart';
import 'notifications_test_harness.dart';

Notification _notification(Map<String, Object?> json) {
  return Notification.fromJson(json, contractId: 'C-050');
}

void main() {
  group('Screen 12 Notifications controller (FEAT-013, C-050–C-053)', () {
    test('loads C-050 newest first with bearer token and correlation id, and '
        'reports the server unread count', () async {
      final NotificationsTestHarness harness = NotificationsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        items: <Map<String, Object?>>[
          notificationFixture(
            id: 'n_old',
            createdAt: '2026-12-29T09:00:00.000Z',
          ),
          notificationFixture(
            id: 'n_new',
            createdAt: '2026-12-30T09:00:00.000Z',
            read: true,
          ),
        ],
        unreadCount: 2,
      );

      expect(harness.controller.hasLoaded, isTrue);
      expect(harness.controller.loadIssue, isNull);
      expect(
        harness.controller.notifications.map((Notification item) => item.id),
        <String>['n_new', 'n_old'],
      );
      expect(harness.controller.unreadCount, 2);
      expect(harness.controller.hasUnread, isTrue);

      final CoreHttpRequest request = harness.transport.requests.single;
      expect(request.method, CoreHttpMethod.get);
      expect(request.uri.path, '/v1/notifications');
      expect(request.uri.queryParameters['filter'], 'all');
      expect(request.headers['X-Correlation-Id'], 'corr-notifications-test');
      expect(request.headers['Authorization'], 'Bearer access-notifications');
      expect(harness.push.getPermissionCount, 1);
    });

    test('unread filter requests C-050 filter=unread once, caches all, and '
        'shows filtered-empty for no unread rows', () async {
      final NotificationsTestHarness harness = NotificationsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        items: <Map<String, Object?>>[
          notificationFixture(id: 'n_read', read: true),
          notificationFixture(id: 'n_unread'),
        ],
        unreadCount: 1,
      );

      harness.transport.enqueueJson(
        200,
        body: notificationPageJson(
          items: <Map<String, Object?>>[notificationFixture(id: 'n_unread')],
          unreadCount: 1,
        ),
      );
      await harness.controller.selectFilter(NotificationFilter.unread);
      expect(harness.controller.selectedFilter, NotificationFilter.unread);
      expect(harness.controller.notifications.single.id, 'n_unread');
      expect(
        harness.transport.requests.last.uri.queryParameters['filter'],
        'unread',
      );

      await harness.controller.selectFilter(NotificationFilter.all);
      expect(harness.transport.requests, hasLength(2));
      expect(
        harness.controller.notifications.map((Notification item) => item.id),
        <String>['n_read', 'n_unread'],
      );

      harness.transport.enqueueJson(
        200,
        body: notificationPageJson(items: const <Map<String, Object?>>[]),
      );
      await harness.controller.selectFilter(NotificationFilter.unread);
      // The cached unread page still has its row; refresh shows empty.
      await harness.controller.refresh();
      expect(harness.controller.notifications, isEmpty);
      expect(harness.transport.requests, hasLength(3));
    });

    test('loads older pages with cursor and suppresses duplicates', () async {
      final NotificationsTestHarness harness = NotificationsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        items: <Map<String, Object?>>[
          notificationFixture(id: 'n_3', createdAt: '2026-12-30T09:00:00.000Z'),
          notificationFixture(id: 'n_2', createdAt: '2026-12-29T09:00:00.000Z'),
        ],
        unreadCount: 2,
        nextCursor: 'cursor-1',
      );

      harness.transport.enqueueJson(
        200,
        body: notificationPageJson(
          items: <Map<String, Object?>>[
            notificationFixture(
              id: 'n_2',
              createdAt: '2026-12-29T09:00:00.000Z',
            ),
            notificationFixture(
              id: 'n_1',
              createdAt: '2026-12-28T09:00:00.000Z',
            ),
          ],
          unreadCount: 1,
          nextCursor: 'cursor-2',
        ),
      );
      final NotificationsActionResult result = await harness.controller
          .loadOlder();
      expect(result.isSuccess, isTrue);
      expect(
        harness.controller.notifications.map((Notification item) => item.id),
        <String>['n_3', 'n_2', 'n_1'],
      );
      expect(harness.controller.unreadCount, 1);
      expect(harness.controller.hasMore, isTrue);
      final CoreHttpRequest request = harness.transport.requests.last;
      expect(request.uri.queryParameters['cursor'], 'cursor-1');
      expect(request.uri.queryParameters['filter'], 'all');
    });

    test('marks read through C-051 and resolves every declared source '
        'destination, system opens Settings', () async {
      final NotificationsTestHarness harness = NotificationsTestHarness();
      addTearDown(harness.dispose);
      final List<Map<String, Object?>> items = <Map<String, Object?>>[
        notificationFixture(
          id: 'n_friend',
          kind: 'friendInvitation',
          friendshipId: 'fr_1',
          approvalRequestId: null,
        ),
        notificationFixture(
          id: 'n_join',
          kind: 'joinRequest',
          friendThreadId: 'th_join',
          approvalRequestId: null,
        ),
        notificationFixture(
          id: 'n_negotiation',
          kind: 'negotiationOutcome',
          friendThreadId: 'th_2',
          approvalRequestId: null,
        ),
        notificationFixture(
          id: 'n_approval',
          kind: 'approvalRequest',
          approvalRequestId: 'ar_1',
        ),
        notificationFixture(
          id: 'n_action',
          kind: 'actionResult',
          connectedActionId: 'ca_1',
          approvalRequestId: null,
        ),
        notificationFixture(
          id: 'n_safety',
          kind: 'safety',
          safetyReportId: 'sr_1',
          approvalRequestId: null,
        ),
        notificationFixture(
          id: 'n_system',
          kind: 'system',
          approvalRequestId: null,
        ),
      ];
      final Map<String, String> expectedRoutes = <String, String>{
        'n_friend': AppRoutes.friendConnections,
        'n_join': AppRoutes.friendConnections,
        'n_negotiation': AppRoutes.friendThread('th_2'),
        'n_approval': AppRoutes.approvals,
        'n_action': AppRoutes.actionLog,
        'n_safety': AppRoutes.safetyHelp,
        'n_system': AppRoutes.settings,
      };
      await harness.loadInitial(items: items, unreadCount: items.length);

      var remainingUnread = items.length;
      for (final Map<String, Object?> item in items) {
        final String id = item['id']! as String;
        remainingUnread--;
        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{
            ...item,
            'readAt': '2026-12-30T10:10:00.000Z',
          },
        );
        final Notification notification = _notification(item);
        final NotificationOpenResult result = await harness.controller
            .openNotification(notification);
        expect(result.opensSource, isTrue, reason: id);
        expect(result.route, expectedRoutes[id], reason: id);
        expect(result.notification?.readAt, isNotNull, reason: id);
        expect(harness.controller.unreadCount, remainingUnread, reason: id);
        final Notification stored = harness.controller.notificationById(id)!;
        expect(stored.readAt, isNotNull, reason: id);
        final CoreHttpRequest request = harness.transport.requests.last;
        expect(request.method, CoreHttpMethod.put, reason: id);
        expect(request.uri.path, '/v1/notifications/$id/read', reason: id);
      }
      expect(harness.controller.markAllIssue, isNull);
    });

    test('deleted source response marks the notification read, keeps the row, '
        'reports source unavailable, and opens nothing', () async {
      final NotificationsTestHarness harness = NotificationsTestHarness();
      addTearDown(harness.dispose);
      final Map<String, Object?> item = notificationFixture(
        id: 'n_gone',
        kind: 'approvalRequest',
        approvalRequestId: null,
      );
      await harness.loadInitial(
        items: <Map<String, Object?>>[item],
        unreadCount: 1,
      );
      harness.transport.enqueueJson(
        200,
        body: <String, Object?>{...item, 'readAt': '2026-12-30T10:10:00.000Z'},
      );
      final NotificationOpenResult result = await harness.controller
          .openNotification(_notification(item));

      expect(result.isSourceUnavailable, isTrue);
      expect(result.opensSource, isFalse);
      expect(result.route, isNull);
      expect(result.notification?.readAt, isNotNull);
      expect(harness.controller.notifications, hasLength(1));
      expect(harness.controller.notifications.single.readAt, isNotNull);
      expect(harness.controller.unreadCount, 0);
      expect(harness.controller.sourceUnavailableNotification?.id, 'n_gone');

      harness.controller.dismissSourceUnavailableNotice();
      expect(harness.controller.sourceUnavailableNotification, isNull);
    });

    test(
      'open failure leaves the notification unread and opens nothing; retry '
      'opens the source after success and duplicate opens are prevented',
      () async {
        final NotificationsTestHarness harness = NotificationsTestHarness();
        addTearDown(harness.dispose);
        final Map<String, Object?> item = notificationFixture(id: 'n_retry');
        await harness.loadInitial(
          items: <Map<String, Object?>>[item],
          unreadCount: 1,
        );

        harness.transport.enqueueJson(
          500,
          body: notificationCoreErrorBody(500),
        );
        final NotificationOpenResult failed = await harness.controller
            .openNotification(_notification(item));
        expect(failed.outcome, NotificationOpenOutcome.failed);
        expect(failed.issue?.kind, NotificationsIssueKind.serviceUnavailable);
        expect(harness.controller.notifications.single.readAt, isNull);
        expect(harness.controller.unreadCount, 1);
        expect(harness.controller.openIssue, isNotNull);
        expect(harness.controller.openIssueNotificationId, 'n_retry');

        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{
            ...item,
            'readAt': '2026-12-30T10:12:00.000Z',
          },
        );
        final NotificationOpenResult retried = await harness.controller
            .retryOpenNotification();
        expect(retried.outcome, NotificationOpenOutcome.opened);
        expect(retried.route, AppRoutes.approvals);
        expect(harness.controller.openIssue, isNull);
        expect(harness.controller.notifications.single.readAt, isNotNull);
        expect(harness.controller.unreadCount, 0);

        final NotificationsTestHarness inFlight = NotificationsTestHarness();
        addTearDown(inFlight.dispose);
        final Map<String, Object?> second = notificationFixture(id: 'n_busy');
        await inFlight.loadInitial(
          items: <Map<String, Object?>>[second],
          unreadCount: 1,
        );
        final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
        var c051Calls = 0;
        inFlight.transport.handler = (CoreHttpRequest request, int _) {
          c051Calls++;
          return gate.future;
        };
        final Future<NotificationOpenResult> first = inFlight.controller
            .openNotification(_notification(second));
        await Future<void>.delayed(Duration.zero);
        final NotificationOpenResult duplicate = await inFlight.controller
            .openNotification(_notification(second));
        expect(duplicate.issue?.kind, NotificationsIssueKind.busy);
        gate.complete(
          notificationsJsonResponse(200, <String, Object?>{
            ...second,
            'readAt': '2026-12-30T10:13:00.000Z',
          }),
        );
        final NotificationOpenResult completed = await first;
        expect(completed.opensSource, isTrue);
        expect(c051Calls, 1);
      },
    );

    test('mark all read updates every row and the unread count; none unread is '
        'a no-op; failure keeps unread state and retry recovers', () async {
      final NotificationsTestHarness harness = NotificationsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        items: <Map<String, Object?>>[
          notificationFixture(id: 'n_1'),
          notificationFixture(
            id: 'n_2',
            kind: 'system',
            approvalRequestId: null,
          ),
        ],
        unreadCount: 2,
      );
      final int requestsBefore = harness.transport.requests.length;
      harness.transport.enqueue(notificationsNoContent());
      final NotificationsActionResult success = await harness.controller
          .markAllRead();
      expect(success.isSuccess, isTrue);
      expect(harness.transport.requests, hasLength(requestsBefore + 1));
      final CoreHttpRequest put = harness.transport.requests.last;
      expect(put.method, CoreHttpMethod.put);
      expect(put.uri.path, '/v1/notifications');
      expect(harness.controller.unreadCount, 0);
      expect(
        harness.controller.notifications.every(
          (Notification item) => item.readAt != null,
        ),
        isTrue,
      );
      expect(harness.controller.hasUnread, isFalse);

      final NotificationsActionResult noOp = await harness.controller
          .markAllRead();
      expect(noOp.isSuccess, isTrue);
      expect(harness.transport.requests, hasLength(requestsBefore + 1));

      final NotificationsTestHarness failing = NotificationsTestHarness();
      addTearDown(failing.dispose);
      await failing.loadInitial(
        items: <Map<String, Object?>>[notificationFixture(id: 'n_keep')],
        unreadCount: 1,
      );
      failing.transport.enqueueJson(500, body: notificationCoreErrorBody(500));
      final NotificationsActionResult failed = await failing.controller
          .markAllRead();
      expect(failed.isSuccess, isFalse);
      expect(
        failing.controller.markAllIssue?.kind,
        NotificationsIssueKind.serviceUnavailable,
      );
      expect(failing.controller.notifications.single.readAt, isNull);
      expect(failing.controller.unreadCount, 1);
      expect(failing.controller.hasUnread, isTrue);

      failing.transport.enqueue(notificationsNoContent());
      final NotificationsActionResult retried = await failing.controller
          .markAllRead();
      expect(retried.isSuccess, isTrue);
      expect(failing.controller.markAllIssue, isNull);
      expect(failing.controller.unreadCount, 0);
      expect(failing.controller.notifications.single.readAt, isNotNull);
    });

    test(
      'load failures map to inline issues and retry recovers; failure leaves '
      'loaded rows and read state unchanged',
      () async {
        final NotificationsTestHarness initial = NotificationsTestHarness();
        addTearDown(initial.dispose);
        initial.transport.enqueueJson(
          500,
          body: notificationCoreErrorBody(500),
        );
        await initial.controller.initialize();
        expect(initial.controller.hasLoaded, isFalse);
        expect(
          initial.controller.loadIssue?.kind,
          NotificationsIssueKind.serviceUnavailable,
        );

        initial.transport.enqueueJson(
          200,
          body: notificationPageJson(
            items: <Map<String, Object?>>[notificationFixture(id: 'n_ok')],
            unreadCount: 1,
          ),
        );
        await initial.controller.refresh();
        expect(initial.controller.hasLoaded, isTrue);
        expect(initial.controller.loadIssue, isNull);
        expect(initial.controller.notifications, hasLength(1));

        initial.transport.enqueueJson(
          403,
          body: notificationCoreErrorBody(403),
        );
        await initial.controller.refresh();
        expect(
          initial.controller.loadIssue?.kind,
          NotificationsIssueKind.permissionDenied,
        );
        expect(initial.controller.notifications.single.readAt, isNull);
        expect(initial.controller.unreadCount, 1);

        final NotificationsTestHarness unauthorized =
            NotificationsTestHarness();
        addTearDown(unauthorized.dispose);
        unauthorized.transport.handler =
            (CoreHttpRequest request, int _) async =>
                notificationsJsonResponse(401, notificationCoreErrorBody(401));
        await unauthorized.controller.initialize();
        expect(unauthorized.controller.requiresReauth, isTrue);
        expect(
          unauthorized.controller.loadIssue?.kind,
          NotificationsIssueKind.unauthorized,
        );

        final NotificationsTestHarness throttled = NotificationsTestHarness();
        addTearDown(throttled.dispose);
        throttled.transport.enqueueJson(
          429,
          body: <String, Object?>{
            'code': 'throttled',
            'message': 'slow down',
            'retryAfterSeconds': 9,
          },
        );
        await throttled.controller.initialize();
        expect(
          throttled.controller.loadIssue?.kind,
          NotificationsIssueKind.throttled,
        );
        expect(throttled.controller.loadIssue?.retryAfterSeconds, 9);
      },
    );

    test(
      'offline start reads cached notifications read-only, blocks opening and '
      'marking read, and reconnect refreshes before enabling writes',
      () async {
        final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
        final NotificationsTestHarness online = NotificationsTestHarness(
          cacheStore: store,
        );
        await online.loadInitial(
          items: <Map<String, Object?>>[notificationFixture(id: 'n_cached')],
          unreadCount: 1,
        );
        await online.dispose();

        final NotificationsTestHarness offline = NotificationsTestHarness(
          connection: ConnectionStatus.offline,
          cacheStore: store,
        );
        addTearDown(offline.dispose);
        await offline.controller.initialize();
        expect(offline.transport.requests, isEmpty);
        expect(offline.controller.hasLoaded, isTrue);
        expect(offline.controller.isOffline, isTrue);
        expect(offline.controller.notifications.single.id, 'n_cached');
        expect(offline.controller.canWriteNotificationState, isFalse);
        expect(
          offline.controller.notificationStateDecision.blockReason,
          OfflineBlockReason.offline,
        );

        final NotificationOpenResult open = await offline.controller
            .openNotification(offline.controller.notifications.single);
        expect(open.outcome, NotificationOpenOutcome.failed);
        expect(open.issue?.kind, NotificationsIssueKind.offline);
        final NotificationsActionResult markAll = await offline.controller
            .markAllRead();
        expect(markAll.isSuccess, isFalse);
        expect(markAll.issue?.kind, NotificationsIssueKind.offline);
        expect(offline.controller.notifications.single.readAt, isNull);
        expect(offline.transport.requests, isEmpty);

        offline.transport.enqueueJson(
          200,
          body: notificationPageJson(
            items: <Map<String, Object?>>[
              notificationFixture(id: 'n_cached', read: true),
            ],
            unreadCount: 0,
          ),
        );
        offline.connectivity.setStatus(ConnectionStatus.online);
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        expect(offline.transport.requests, hasLength(1));
        expect(offline.controller.isOffline, isFalse);
        expect(offline.controller.canWriteNotificationState, isTrue);
        expect(offline.controller.notifications.single.readAt, isNotNull);
      },
    );

    test('push permission request registers active DeviceRegistration through '
        'C-052 and revokes it through C-053', () async {
      final NotificationsTestHarness harness = NotificationsTestHarness(
        pushToken: 'token-abc',
        devicePlatform: Platform.android,
      );
      addTearDown(harness.dispose);
      await harness.loadInitial(
        items: <Map<String, Object?>>[notificationFixture()],
        unreadCount: 1,
      );
      expect(harness.push.getPermissionCount, 1);
      expect(harness.controller.isPushEnabled, isFalse);

      harness.transport.enqueueJson(
        201,
        body: deviceRegistrationFixture(platform: 'android'),
      );
      final NotificationsActionResult enabled = await harness.controller
          .enablePush();
      expect(enabled.isSuccess, isTrue);
      expect(harness.push.requestPermissionCount, 1);
      expect(harness.push.getTokenCount, 1);
      expect(harness.controller.isPushEnabled, isTrue);
      expect(harness.controller.activeRegistration?.id, 'dev_1');
      expect(harness.controller.pushPermission?.isAuthorized, isTrue);
      final CoreHttpRequest register = harness.transport.requests.last;
      expect(register.method, CoreHttpMethod.post);
      expect(register.uri.path, '/v1/devices');
      expect(jsonBodyOf(register), <String, Object?>{
        'platform': 'android',
        'pushToken': 'token-abc',
      });

      harness.transport.enqueue(notificationsNoContent());
      final NotificationsActionResult disabled = await harness.controller
          .disablePush();
      expect(disabled.isSuccess, isTrue);
      expect(harness.controller.isPushEnabled, isFalse);
      expect(harness.controller.activeRegistration, isNull);
      expect(harness.push.deleteTokenCount, 1);
      final CoreHttpRequest revoke = harness.transport.requests.last;
      expect(revoke.method, CoreHttpMethod.delete);
      expect(revoke.uri.path, '/v1/devices/dev_1');
    });

    test('denied push permission shows guidance state without C-052 and leaves '
        'the in-app list complete', () async {
      final NotificationsTestHarness harness = NotificationsTestHarness(
        requestedPermission: PushPermissionStatus.deniedPermanently,
      );
      addTearDown(harness.dispose);
      await harness.loadInitial(
        items: <Map<String, Object?>>[notificationFixture()],
        unreadCount: 1,
      );
      final int requestsBefore = harness.transport.requests.length;
      final NotificationsActionResult result = await harness.controller
          .enablePush();
      expect(result.isSuccess, isTrue);
      expect(harness.push.requestPermissionCount, 1);
      expect(harness.push.getTokenCount, 0);
      expect(harness.transport.requests, hasLength(requestsBefore));
      expect(harness.controller.pushDenied, isTrue);
      expect(harness.controller.activeRegistration, isNull);
      expect(harness.controller.isPushEnabled, isFalse);
      expect(harness.controller.pushIssue, isNull);
      expect(harness.controller.notifications, hasLength(1));
    });

    test(
      'push registration failure keeps no active registration, exposes retry, '
      'and retry registers; missing token and unavailable settings are errors',
      () async {
        final NotificationsTestHarness harness = NotificationsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          items: <Map<String, Object?>>[notificationFixture()],
          unreadCount: 1,
        );
        harness.transport.enqueueJson(
          500,
          body: notificationCoreErrorBody(500),
        );
        final NotificationsActionResult failed = await harness.controller
            .enablePush();
        expect(failed.isSuccess, isFalse);
        expect(harness.controller.activeRegistration, isNull);
        expect(harness.controller.isPushEnabled, isFalse);
        expect(
          harness.controller.pushIssue?.kind,
          PushSetupIssueKind.registrationFailed,
        );
        expect(
          harness.controller.pushIssue?.retryAction,
          PushSetupRetryAction.enable,
        );
        expect(harness.controller.notifications, hasLength(1));

        harness.transport.enqueueJson(
          201,
          body: deviceRegistrationFixture(id: 'dev_retry'),
        );
        final NotificationsActionResult retried = await harness.controller
            .retryPushIssue();
        expect(retried.isSuccess, isTrue);
        expect(harness.controller.activeRegistration?.id, 'dev_retry');
        expect(harness.controller.pushIssue, isNull);

        final NotificationsTestHarness noToken = NotificationsTestHarness(
          pushToken: null,
        );
        addTearDown(noToken.dispose);
        await noToken.loadInitial(
          items: <Map<String, Object?>>[notificationFixture()],
          unreadCount: 1,
        );
        final int noTokenRequests = noToken.transport.requests.length;
        await noToken.controller.enablePush();
        expect(noToken.transport.requests, hasLength(noTokenRequests));
        expect(noToken.controller.activeRegistration, isNull);
        expect(
          noToken.controller.pushIssue?.kind,
          PushSetupIssueKind.tokenUnavailable,
        );
        expect(noToken.controller.notifications, hasLength(1));

        final NotificationsTestHarness settings = NotificationsTestHarness(
          initialPermission: PushPermissionStatus.denied,
          requestedPermission: PushPermissionStatus.denied,
        );
        addTearDown(settings.dispose);
        await settings.loadInitial();
        expect(settings.controller.pushDenied, isTrue);
        settings.settings.result = NotificationSettingsResult.failed;
        final NotificationsActionResult openFailed = await settings.controller
            .openPushSettings();
        expect(openFailed.isSuccess, isFalse);
        expect(
          settings.controller.pushIssue?.kind,
          PushSetupIssueKind.settingsUnavailable,
        );
        settings.settings.result = NotificationSettingsResult.opened;
        final NotificationsActionResult openRetried = await settings.controller
            .retryPushIssue();
        expect(openRetried.isSuccess, isTrue);
        expect(settings.settings.callCount, 2);
        expect(settings.controller.pushIssue, isNull);
        expect(settings.controller.notifications, isEmpty);
      },
    );

    test('offline blocks device registration enable and revocation with no '
        'Core requests', () async {
      final NotificationsTestHarness harness = NotificationsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        items: <Map<String, Object?>>[notificationFixture()],
        unreadCount: 1,
      );
      harness.transport.enqueueJson(201, body: deviceRegistrationFixture());
      await harness.controller.enablePush();
      final int requestsBefore = harness.transport.requests.length;
      harness.connectivity.setStatus(ConnectionStatus.offline);

      final NotificationsActionResult disable = await harness.controller
          .disablePush();
      expect(disable.isSuccess, isFalse);
      expect(disable.issue?.kind, NotificationsIssueKind.offline);
      expect(harness.transport.requests, hasLength(requestsBefore));
      expect(harness.controller.activeRegistration?.id, 'dev_1');

      final NotificationsActionResult enable = await harness.controller
          .enablePush();
      expect(enable.isSuccess, isFalse);
      expect(enable.issue?.kind, NotificationsIssueKind.offline);
      expect(harness.transport.requests, hasLength(requestsBefore));
    });

    test(
      'deep-link lookup loads older pages until it finds the notification and '
      'opens its source once',
      () async {
        final NotificationsTestHarness harness = NotificationsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          items: <Map<String, Object?>>[
            notificationFixture(
              id: 'n_3',
              createdAt: '2026-12-30T09:00:00.000Z',
            ),
          ],
          unreadCount: 3,
          nextCursor: 'c1',
        );
        harness.transport.enqueueJson(
          200,
          body: notificationPageJson(
            items: <Map<String, Object?>>[
              notificationFixture(
                id: 'n_2',
                createdAt: '2026-12-29T09:00:00.000Z',
              ),
            ],
            unreadCount: 3,
            nextCursor: 'c2',
          ),
        );
        harness.transport.enqueueJson(
          200,
          body: notificationPageJson(
            items: <Map<String, Object?>>[
              notificationFixture(
                id: 'n_target',
                createdAt: '2026-12-28T09:00:00.000Z',
              ),
            ],
            unreadCount: 3,
          ),
        );
        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{
            ...notificationFixture(
              id: 'n_target',
              createdAt: '2026-12-28T09:00:00.000Z',
            ),
            'readAt': '2026-12-30T10:20:00.000Z',
          },
        );
        final NotificationOpenResult result = await harness.controller
            .openNotificationById('n_target');
        expect(result.outcome, NotificationOpenOutcome.opened);
        expect(result.route, AppRoutes.approvals);
        expect(harness.controller.notifications, hasLength(3));
        expect(harness.transport.requests, hasLength(4));
        expect(
          harness.transport.requests[1].uri.queryParameters['cursor'],
          'c1',
        );
        expect(
          harness.transport.requests[2].uri.queryParameters['cursor'],
          'c2',
        );
        expect(
          harness.transport.requests[3].uri.path,
          '/v1/notifications/n_target/read',
        );
      },
    );
  });
}
