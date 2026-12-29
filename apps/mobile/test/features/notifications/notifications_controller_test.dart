import 'dart:async';
import 'dart:convert';

import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/push/push.dart';
import 'package:envoy/features/notifications/notifications.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/network/fake_core_transport.dart';
import '../../core/push/fake_push_gateway.dart';
import 'notifications_test_harness.dart';

class _DelayedPushGateway extends FakePushGateway {
  _DelayedPushGateway()
    : super(requestedPermission: PushPermissionStatus.authorized);

  final Completer<void> requestCompleter = Completer<void>();

  @override
  Future<PushPermissionStatus> requestPermission() async {
    requestPermissionCount++;
    await requestCompleter.future;
    permission = requestedPermission;
    return permission;
  }
}

class _TokenFailurePushGateway extends FakePushGateway {
  _TokenFailurePushGateway()
    : super(requestedPermission: PushPermissionStatus.authorized);

  @override
  Future<String?> getRegistrationToken() async {
    getTokenCount++;
    throw PushGatewayException(PushGatewayErrorCode.tokenUnavailable);
  }
}

void main() {
  group('Notification source destination resolution (Screen 12, Flow 5)', () {
    test('maps each kind and related record id to its declared screen', () {
      NotificationDestination destinationFor(
        String kind, {
        String? friendshipId,
        String? friendThreadId,
        String? approvalRequestId,
        String? connectedActionId,
        String? safetyReportId,
      }) {
        final Notification notification = Notification.fromJson(
          notificationFixtureJson(
            kind: kind,
            friendshipId: friendshipId,
            friendThreadId: friendThreadId,
            approvalRequestId: approvalRequestId,
            connectedActionId: connectedActionId,
            safetyReportId: safetyReportId,
          ),
        );
        final NotificationSourceResolution resolution =
            resolveNotificationDestination(notification);
        expect(resolution.isAvailable, isTrue, reason: kind);
        return resolution.destination!;
      }

      expect(
        destinationFor('friendInvitation', friendshipId: 'fr_1').kind,
        NotificationSourceKind.friendConnections,
      );
      expect(
        destinationFor('friendInvitation', friendshipId: 'fr_1').route,
        '/friends',
      );
      expect(
        destinationFor('joinRequest', friendshipId: 'fr_2').recordId,
        'fr_2',
      );
      expect(
        destinationFor('negotiationOutcome', friendThreadId: 'th_1').route,
        '/threads/th_1',
      );
      expect(
        destinationFor('approvalRequest', approvalRequestId: 'ar_1').route,
        '/approvals',
      );
      expect(
        destinationFor('actionResult', connectedActionId: 'ca_1').kind,
        NotificationSourceKind.actionLog,
      );
      expect(destinationFor('safety', safetyReportId: 'sr_1').route, '/safety');
      expect(destinationFor('safety', friendshipId: 'fr_3').route, '/friends');
      final NotificationDestination system = destinationFor('system');
      expect(system.kind, NotificationSourceKind.settings);
      expect(system.route, '/settings');
    });

    test(
      'reports unavailable when a deleted source cleared its related id',
      () {
        for (final String kind in <String>[
          'friendInvitation',
          'joinRequest',
          'negotiationOutcome',
          'approvalRequest',
          'actionResult',
          'safety',
        ]) {
          final Notification notification = Notification.fromJson(
            notificationFixtureJson(kind: kind, approvalRequestId: null),
          );
          expect(
            resolveNotificationDestination(notification).isAvailable,
            isFalse,
            reason: kind,
          );
        }
      },
    );
  });

  group('NotificationsController list, filters, pagination, mark all read', () {
    test(
      'loads newest first through C-050, updates the unread badge, and caches '
      'the display view',
      () async {
        final OfflineCache cache = OfflineCache(
          store: InMemoryOfflineCacheStore(),
          clock: () => DateTime.utc(2026, 12, 29, 12),
        );
        final NotificationsHarness harness = NotificationsHarness(cache: cache);
        addTearDown(harness.dispose);
        harness.transport.enqueue(
          notificationPageResponse(
            items: <Map<String, Object?>>[
              notificationFixtureJson(
                id: 'n_older',
                approvalRequestId: 'ar_1',
                summary: 'Older request',
                createdAt: '2026-12-29T09:00:00.000Z',
              ),
              notificationFixtureJson(
                id: 'n_newest',
                approvalRequestId: 'ar_2',
                summary: 'Newest request',
                createdAt: '2026-12-29T10:00:00.000Z',
              ),
            ],
            unreadCount: 2,
            nextCursor: 'cursor-1',
          ),
        );

        await harness.controller.initialize();

        expect(harness.controller.loadState, NotificationsLoadState.ready);
        expect(
          harness.controller.items.map((Notification item) => item.id),
          <String>['n_newest', 'n_older'],
        );
        expect(harness.controller.unreadCount, 2);
        expect(harness.controller.nextCursor, 'cursor-1');
        expect(harness.unreadCounts, <int>[2]);
        final CoreHttpRequest request = harness.transport.requests.single;
        expect(request.method, CoreHttpMethod.get);
        expect(request.uri.path, '/v1/notifications');
        expect(request.uri.queryParameters, <String, String>{
          'filter': 'all',
          'limit': '20',
        });
        expect(request.headers['Authorization'], 'Bearer access-1');
        expect(request.headers['X-Correlation-Id'], 'corr-notifications-test');

        final OfflineCacheEntry? cached = await cache.readReadView(
          NotificationsController.cacheKeyFor(NotificationFilter.all),
        );
        expect(cached, isNotNull);
        final NotificationPage page = NotificationPage.fromJson(
          cached!.payload,
        );
        expect(page.items.map((Notification item) => item.id), <String>[
          'n_newest',
          'n_older',
        ]);
        expect(page.unreadCount, 2);
        expect(page.nextCursor, 'cursor-1');
        expect(jsonEncode(cached.payload), isNot(contains('fcm-token')));
      },
    );

    test(
      'switches all/unread filters through C-050 and handles filtered empty',
      () async {
        final NotificationsHarness harness = NotificationsHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueue(
          notificationPageResponse(
            items: <Map<String, Object?>>[
              notificationFixtureJson(id: 'n_unread'),
              notificationFixtureJson(id: 'n_read', read: true),
            ],
            unreadCount: 1,
          ),
        );
        await harness.controller.initialize();

        harness.transport.enqueue(
          notificationPageResponse(
            items: <Map<String, Object?>>[
              notificationFixtureJson(id: 'n_unread'),
            ],
            unreadCount: 1,
          ),
        );
        await harness.controller.setFilter(NotificationFilter.unread);
        expect(harness.controller.filter, NotificationFilter.unread);
        expect(
          harness.controller.items.map((Notification item) => item.id),
          <String>['n_unread'],
        );
        expect(
          harness.transport.requests.last.uri.queryParameters['filter'],
          'unread',
        );

        // Selecting the same tab again sends no request.
        final int requestCount = harness.transport.requests.length;
        await harness.controller.setFilter(NotificationFilter.unread);
        expect(harness.transport.requests, hasLength(requestCount));

        harness.transport.enqueue(
          notificationPageResponse(
            items: <Map<String, Object?>>[
              notificationFixtureJson(id: 'n_read', read: true),
            ],
            unreadCount: 0,
          ),
        );
        await harness.controller.setFilter(NotificationFilter.all);
        expect(harness.controller.filter, NotificationFilter.all);
        expect(harness.controller.items, hasLength(1));

        harness.transport.enqueue(
          notificationPageResponse(
            items: const <Map<String, Object?>>[],
            unreadCount: 0,
          ),
        );
        await harness.controller.setFilter(NotificationFilter.unread);
        expect(harness.controller.filter, NotificationFilter.unread);
        expect(harness.controller.items, isEmpty);
        expect(harness.controller.unreadCount, 0);
        expect(harness.controller.failure, isNull);
      },
    );

    test(
      'loads older pages, dedupes rows, and retries a failed load more',
      () async {
        final NotificationsHarness harness = NotificationsHarness(pageSize: 2);
        addTearDown(harness.dispose);
        harness.transport.enqueue(
          notificationPageResponse(
            items: <Map<String, Object?>>[
              notificationFixtureJson(
                id: 'n_3',
                createdAt: '2026-12-29T10:00:00.000Z',
              ),
              notificationFixtureJson(
                id: 'n_2',
                createdAt: '2026-12-29T09:00:00.000Z',
              ),
            ],
            unreadCount: 3,
            nextCursor: 'cursor-1',
          ),
        );
        await harness.controller.initialize();

        harness.transport.enqueueJson(
          500,
          body: errorJson(code: 'server_error', message: 'Down.'),
        );
        await harness.controller.loadMore();
        expect(harness.controller.isLoadingMore, isFalse);
        expect(harness.controller.items, hasLength(2));
        expect(
          harness.controller.failure?.action,
          NotificationFailureAction.loadMore,
        );
        expect(harness.controller.failure?.message, contains('having trouble'));

        harness.transport.enqueue(
          notificationPageResponse(
            items: <Map<String, Object?>>[
              notificationFixtureJson(
                id: 'n_2',
                createdAt: '2026-12-29T09:00:00.000Z',
              ),
              notificationFixtureJson(
                id: 'n_1',
                createdAt: '2026-12-29T08:00:00.000Z',
              ),
            ],
            unreadCount: 3,
          ),
        );
        await harness.controller.retryFailure();

        expect(harness.controller.failure, isNull);
        expect(harness.controller.nextCursor, isNull);
        expect(harness.controller.canLoadMore, isFalse);
        expect(
          harness.controller.items.map((Notification item) => item.id),
          <String>['n_3', 'n_2', 'n_1'],
        );
        expect(
          harness.transport.requests.last.uri.queryParameters,
          <String, String>{'filter': 'all', 'cursor': 'cursor-1', 'limit': '2'},
        );
      },
    );

    test('marks all read through C-050 and refreshes before success', () async {
      final OfflineCache cache = OfflineCache(
        store: InMemoryOfflineCacheStore(),
        clock: () => DateTime.utc(2026, 12, 29, 12),
      );
      final NotificationsHarness harness = NotificationsHarness(cache: cache);
      addTearDown(harness.dispose);
      harness.transport.enqueue(
        notificationPageResponse(
          items: <Map<String, Object?>>[
            notificationFixtureJson(id: 'n_1'),
            notificationFixtureJson(id: 'n_2'),
          ],
          unreadCount: 2,
        ),
      );
      await harness.controller.initialize();

      harness.transport.enqueue(noContentResponse());
      harness.transport.enqueue(
        notificationPageResponse(
          items: <Map<String, Object?>>[
            notificationFixtureJson(id: 'n_1', read: true),
            notificationFixtureJson(id: 'n_2', read: true),
          ],
          unreadCount: 0,
        ),
      );
      await harness.controller.markAllRead();

      expect(harness.controller.failure, isNull);
      expect(harness.controller.unreadCount, 0);
      expect(
        harness.controller.items.every((Notification n) => n.readAt != null),
        isTrue,
      );
      expect(harness.unreadCounts, <int>[2, 0]);
      expect(
        harness.controller.takeFeedback(),
        'All notifications are marked as read.',
      );
      expect(harness.controller.takeFeedback(), isNull);
      final List<CoreHttpRequest> requests = harness.transport.requests;
      expect(requests[1].method, CoreHttpMethod.put);
      expect(requests[1].uri.path, '/v1/notifications');
      expect(requests[2].method, CoreHttpMethod.get);
      expect(requests[2].uri.path, '/v1/notifications');

      final OfflineCacheEntry? cached = await cache.readReadView(
        NotificationsController.cacheKeyFor(NotificationFilter.all),
      );
      final NotificationPage page = NotificationPage.fromJson(cached!.payload);
      expect(page.unreadCount, 0);
      expect(page.items.every((Notification n) => n.readAt != null), isTrue);
    });

    test('mark all read with none unread leaves the list unchanged and sends nothing', () async {
      final NotificationsHarness harness = NotificationsHarness();
      addTearDown(harness.dispose);
      harness.transport.enqueue(
        notificationPageResponse(
          items: <Map<String, Object?>>[
            notificationFixtureJson(id: 'n_1', read: true),
          ],
          unreadCount: 0,
        ),
      );
      await harness.controller.initialize();

      await harness.controller.markAllRead();

      expect(harness.transport.requests, hasLength(1));
      expect(harness.controller.failure, isNull);
      expect(harness.controller.items, hasLength(1));
      expect(harness.controller.unreadCount, 0);
      expect(harness.controller.takeFeedback(), isNull);
    });

    test(
      'mark all read failure keeps read state unchanged and retries on demand',
      () async {
        final NotificationsHarness harness = NotificationsHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueue(
          notificationPageResponse(
            items: <Map<String, Object?>>[
              notificationFixtureJson(id: 'n_1'),
              notificationFixtureJson(id: 'n_2'),
            ],
            unreadCount: 2,
          ),
        );
        await harness.controller.initialize();

        harness.transport.enqueueJson(
          500,
          body: errorJson(code: 'server_error', message: 'Down.'),
        );
        await harness.controller.markAllRead();
        expect(
          harness.controller.failure?.action,
          NotificationFailureAction.markAllRead,
        );
        expect(
          harness.controller.items.every((Notification n) => n.readAt == null),
          isTrue,
        );
        expect(harness.controller.unreadCount, 2);
        expect(harness.controller.takeFeedback(), isNull);

        harness.transport.enqueue(noContentResponse());
        harness.transport.enqueue(
          notificationPageResponse(
            items: <Map<String, Object?>>[
              notificationFixtureJson(id: 'n_1', read: true),
              notificationFixtureJson(id: 'n_2', read: true),
            ],
            unreadCount: 0,
          ),
        );
        await harness.controller.retryFailure();
        expect(harness.controller.failure, isNull);
        expect(harness.controller.unreadCount, 0);
        expect(
          harness.controller.items.every((Notification n) => n.readAt != null),
          isTrue,
        );
      },
    );
  });

  group('NotificationsController open notification and C-051', () {
    test(
      'marks an unread approval notification read, updates badge, and resolves '
      'Approvals',
      () async {
        final OfflineCache cache = OfflineCache(
          store: InMemoryOfflineCacheStore(),
          clock: () => DateTime.utc(2026, 12, 29, 12),
        );
        final NotificationsHarness harness = NotificationsHarness(cache: cache);
        addTearDown(harness.dispose);
        harness.transport.enqueue(
          notificationPageResponse(
            items: <Map<String, Object?>>[
              notificationFixtureJson(
                id: 'n_1',
                summary: 'Private summary that must not reach analytics.',
              ),
            ],
            unreadCount: 1,
          ),
        );
        await harness.controller.initialize();

        harness.transport.enqueue(
          jsonResponse(
            200,
            notificationFixtureJson(
              id: 'n_1',
              summary: 'Private summary that must not reach analytics.',
              read: true,
              readAt: '2026-12-29T10:00:00.000Z',
            ),
          ),
        );
        final NotificationOpenOutcome outcome = await harness.controller
            .openNotification('n_1');

        expect(outcome.shouldNavigate, isTrue);
        expect(outcome.destination?.kind, NotificationSourceKind.approvals);
        expect(outcome.destination?.route, '/approvals');
        expect(harness.controller.unreadCount, 0);
        expect(harness.unreadCounts, <int>[1, 0]);
        expect(harness.controller.items.single.readAt, isNotNull);
        expect(
          harness.controller.takeFeedback(),
          'Notification marked as read.',
        );
        final CoreHttpRequest request = harness.transport.requests.last;
        expect(request.method, CoreHttpMethod.put);
        expect(request.uri.path, '/v1/notifications/n_1/read');
        expect(request.headers['Authorization'], 'Bearer access-1');

        final OfflineCacheEntry? cached = await cache.readReadView(
          NotificationsController.cacheKeyFor(NotificationFilter.all),
        );
        final NotificationPage page = NotificationPage.fromJson(
          cached!.payload,
        );
        expect(page.unreadCount, 0);
        expect(page.items.single.readAt, isNotNull);
      },
    );

    test(
      'opens system notifications to Settings and removes from unread filter',
      () async {
        final NotificationsHarness harness = NotificationsHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueue(
          notificationPageResponse(
            items: <Map<String, Object?>>[
              notificationFixtureJson(
                id: 'n_system',
                kind: 'system',
                summary: 'Legal documents were updated.',
                approvalRequestId: null,
              ),
            ],
            unreadCount: 1,
          ),
        );
        await harness.controller.initialize();

        harness.transport.enqueue(
          notificationPageResponse(
            items: <Map<String, Object?>>[
              notificationFixtureJson(
                id: 'n_system',
                kind: 'system',
                summary: 'Legal documents were updated.',
                approvalRequestId: null,
              ),
            ],
            unreadCount: 1,
          ),
        );
        await harness.controller.setFilter(NotificationFilter.unread);

        harness.transport.enqueue(
          jsonResponse(
            200,
            notificationFixtureJson(
              id: 'n_system',
              kind: 'system',
              summary: 'Legal documents were updated.',
              approvalRequestId: null,
              read: true,
            ),
          ),
        );
        final NotificationOpenOutcome outcome = await harness.controller
            .openNotification('n_system');

        expect(outcome.destination?.kind, NotificationSourceKind.settings);
        expect(outcome.destination?.route, '/settings');
        expect(harness.controller.filter, NotificationFilter.unread);
        expect(harness.controller.items, isEmpty);
        expect(harness.controller.unreadCount, 0);
      },
    );

    test('opening a notification whose source was deleted marks it read and '
        'reports source unavailable without navigating', () async {
      final NotificationsHarness harness = NotificationsHarness();
      addTearDown(harness.dispose);
      harness.transport.enqueue(
        notificationPageResponse(
          items: <Map<String, Object?>>[
            notificationFixtureJson(
              id: 'n_deleted',
              kind: 'friendInvitation',
              summary: 'A friend invitation is waiting.',
              approvalRequestId: null,
            ),
          ],
          unreadCount: 1,
        ),
      );
      await harness.controller.initialize();

      harness.transport.enqueue(
        jsonResponse(
          200,
          notificationFixtureJson(
            id: 'n_deleted',
            kind: 'friendInvitation',
            summary: 'A friend invitation is waiting.',
            approvalRequestId: null,
            read: true,
          ),
        ),
      );
      final NotificationOpenOutcome outcome = await harness.controller
          .openNotification('n_deleted');

      expect(outcome.shouldNavigate, isFalse);
      expect(harness.controller.items.single.readAt, isNotNull);
      expect(harness.controller.unreadCount, 0);
      expect(
        harness.controller.sourceUnavailableMessage,
        contains('no longer available'),
      );
      expect(harness.controller.takeFeedback(), isNull);

      harness.controller.dismissSourceUnavailable();
      expect(harness.controller.sourceUnavailableMessage, isNull);
    });

    test('C-051 failure leaves read state unchanged and retry opens once confirmed', () async {
      final NotificationsHarness harness = NotificationsHarness();
      addTearDown(harness.dispose);
      harness.transport.enqueue(
        notificationPageResponse(
          items: <Map<String, Object?>>[notificationFixtureJson(id: 'n_1')],
          unreadCount: 1,
        ),
      );
      await harness.controller.initialize();

      harness.transport.enqueueJson(
        500,
        body: errorJson(code: 'server_error', message: 'Down.'),
      );
      final NotificationOpenOutcome failed = await harness.controller
          .openNotification('n_1');
      expect(failed.shouldNavigate, isFalse);
      expect(harness.controller.items.single.readAt, isNull);
      expect(harness.controller.unreadCount, 1);
      expect(
        harness.controller.failure?.action,
        NotificationFailureAction.openNotification,
      );
      expect(harness.controller.failure?.notificationId, 'n_1');

      harness.transport.enqueue(
        jsonResponse(200, notificationFixtureJson(id: 'n_1', read: true)),
      );
      final NotificationOpenOutcome? retried = await harness.controller
          .retryFailure();
      expect(retried?.destination?.route, '/approvals');
      expect(harness.controller.failure, isNull);
      expect(harness.controller.items.single.readAt, isNotNull);
    });

    test('prevents a duplicate open while C-051 is in flight', () async {
      final NotificationsHarness harness = NotificationsHarness();
      addTearDown(harness.dispose);
      harness.transport.enqueue(
        notificationPageResponse(
          items: <Map<String, Object?>>[notificationFixtureJson(id: 'n_1')],
          unreadCount: 1,
        ),
      );
      await harness.controller.initialize();

      final Completer<CoreHttpResponse> completer =
          Completer<CoreHttpResponse>();
      int c051Count = 0;
      harness.transport.handler = (CoreHttpRequest request, int index) {
        if (request.uri.path == '/v1/notifications/n_1/read') {
          c051Count++;
          return completer.future;
        }
        throw StateError('Unexpected request ${request.uri}');
      };

      final Future<NotificationOpenOutcome> first = harness.controller
          .openNotification('n_1');
      expect(harness.controller.openingNotificationId, 'n_1');
      expect(harness.controller.canOpenNotification, isFalse);
      final NotificationOpenOutcome second = await harness.controller
          .openNotification('n_1');
      expect(second.shouldNavigate, isFalse);
      expect(c051Count, 1);

      completer.complete(
        jsonResponse(200, notificationFixtureJson(id: 'n_1', read: true)),
      );
      final NotificationOpenOutcome outcome = await first;
      expect(outcome.destination?.route, '/approvals');
      expect(c051Count, 1);
    });
  });

  group('NotificationsController offline cache and connectivity', () {
    test(
      'cached notifications stay readable offline while opening and marking '
      'read are blocked, then reconnect refreshes before enabling writes',
      () async {
        final OfflineCache cache = OfflineCache(
          store: InMemoryOfflineCacheStore(),
          clock: () => DateTime.utc(2026, 12, 29, 12),
        );
        final NotificationsHarness harness = NotificationsHarness(cache: cache);
        addTearDown(harness.dispose);
        harness.transport.enqueue(
          notificationPageResponse(
            items: <Map<String, Object?>>[notificationFixtureJson(id: 'n_1')],
            unreadCount: 1,
          ),
        );
        await harness.controller.initialize();

        harness.connectivity.setStatus(ConnectionStatus.offline);
        await harness.settle();
        expect(harness.controller.isOffline, isTrue);
        expect(harness.controller.items, hasLength(1));
        expect(harness.controller.canOpenNotification, isFalse);
        expect(harness.controller.canMarkAllRead, isFalse);
        expect(
          (await harness.controller.openNotification('n_1')).shouldNavigate,
          isFalse,
        );
        await harness.controller.markAllRead();
        expect(harness.transport.requests, hasLength(1));

        harness.transport.enqueue(
          notificationPageResponse(
            items: <Map<String, Object?>>[
              notificationFixtureJson(id: 'n_1', read: true),
            ],
            unreadCount: 0,
          ),
        );
        harness.connectivity.setStatus(ConnectionStatus.online);
        await harness.settle();
        expect(harness.controller.isOffline, isFalse);
        expect(harness.transport.requests, hasLength(2));
        expect(harness.controller.unreadCount, 0);
        expect(harness.controller.canOpenNotification, isTrue);
        expect(harness.controller.items.single.readAt, isNotNull);
      },
    );

    test(
      'starts offline from the cached page without any network request',
      () async {
        final OfflineCache cache = OfflineCache(
          store: InMemoryOfflineCacheStore(),
          clock: () => DateTime.utc(2026, 12, 29, 12),
        );
        await cache.saveReadView(
          key: NotificationsController.cacheKeyFor(NotificationFilter.all),
          payload: notificationPageJson(
            items: <Map<String, Object?>>[
              notificationFixtureJson(id: 'n_cached'),
            ],
            unreadCount: 1,
          ),
        );
        final NotificationsHarness harness = NotificationsHarness(
          connection: ConnectionStatus.offline,
          cache: cache,
        );
        addTearDown(harness.dispose);

        await harness.controller.initialize();

        expect(harness.transport.requests, isEmpty);
        expect(harness.controller.isOffline, isTrue);
        expect(harness.controller.items.single.id, 'n_cached');
        expect(harness.controller.unreadCount, 1);
        expect(harness.controller.canOpenNotification, isFalse);
        expect(harness.controller.canMarkAllRead, isFalse);
        expect(harness.controller.failure, isNull);
      },
    );

    test('starts offline with no cache or unreadable cache as an empty offline view', () async {
      final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
      await store.write('notifications.all', '{not-json');
      final OfflineCache cache = OfflineCache(store: store);
      final NotificationsHarness harness = NotificationsHarness(
        connection: ConnectionStatus.offline,
        cache: cache,
      );
      addTearDown(harness.dispose);

      await harness.controller.initialize();

      expect(harness.transport.requests, isEmpty);
      expect(harness.controller.isOffline, isTrue);
      expect(harness.controller.items, isEmpty);
      expect(harness.controller.loadState, NotificationsLoadState.ready);
      expect(harness.controller.failure, isNull);
    });

    test(
      'offline filter switches read the matching cached view without network',
      () async {
        final OfflineCache cache = OfflineCache(
          store: InMemoryOfflineCacheStore(),
          clock: () => DateTime.utc(2026, 12, 29, 12),
        );
        await cache.saveReadView(
          key: NotificationsController.cacheKeyFor(NotificationFilter.all),
          payload: notificationPageJson(
            items: <Map<String, Object?>>[
              notificationFixtureJson(id: 'n_unread'),
              notificationFixtureJson(id: 'n_read', read: true),
            ],
            unreadCount: 1,
          ),
        );
        await cache.saveReadView(
          key: NotificationsController.cacheKeyFor(NotificationFilter.unread),
          payload: notificationPageJson(
            items: <Map<String, Object?>>[
              notificationFixtureJson(id: 'n_unread'),
            ],
            unreadCount: 1,
          ),
        );
        final NotificationsHarness harness = NotificationsHarness(
          connection: ConnectionStatus.offline,
          cache: cache,
        );
        addTearDown(harness.dispose);
        await harness.controller.initialize();

        await harness.controller.setFilter(NotificationFilter.unread);

        expect(harness.controller.filter, NotificationFilter.unread);
        expect(harness.controller.items.single.id, 'n_unread');
        expect(harness.transport.requests, isEmpty);
      },
    );
  });

  group('NotificationsController enable notifications (C-052, FEAT-013)', () {
    test('registers the provider token as an active DeviceRegistration through '
        'C-052 and keeps the in-app list complete', () async {
      final NotificationsHarness harness = NotificationsHarness();
      addTearDown(harness.dispose);
      harness.transport.enqueue(
        notificationPageResponse(
          items: <Map<String, Object?>>[notificationFixtureJson(id: 'n_1')],
          unreadCount: 1,
        ),
      );
      await harness.controller.initialize();

      harness.transport.enqueue(
        jsonResponse(201, deviceRegistrationJson(id: 'dr_1')),
      );
      await harness.controller.enableNotifications();

      expect(harness.push.requestPermissionCount, 1);
      expect(harness.push.getTokenCount, 1);
      final CoreHttpRequest deviceRequest = harness.transport.requests.last;
      expect(deviceRequest.method, CoreHttpMethod.post);
      expect(deviceRequest.uri.path, '/v1/devices');
      expect(jsonBodyOf(deviceRequest), <String, Object?>{
        'platform': 'ios',
        'pushToken': 'fcm-token-1',
      });
      expect(deviceRequest.headers['Authorization'], 'Bearer access-1');
      expect(
        deviceRequest.headers['X-Correlation-Id'],
        'corr-notifications-test',
      );
      expect(harness.controller.pushState, NotificationPushState.registered);
      expect(harness.controller.deviceRegistration?.id, 'dr_1');
      expect(
        harness.controller.deviceRegistration?.status,
        DeviceRegistrationStatus.active,
      );
      expect(
        harness.controller.takeFeedback(),
        'Push notifications are on for this device.',
      );
      expect(harness.controller.items, hasLength(1));
      expect(harness.controller.unreadCount, 1);
      expect(harness.controller.failure, isNull);
    });

    test('denied permission creates no DeviceRegistration and leaves the list complete', () async {
      final FakePushGateway push = FakePushGateway(
        requestedPermission: PushPermissionStatus.denied,
      );
      final NotificationsHarness harness = NotificationsHarness(push: push);
      addTearDown(harness.dispose);
      harness.transport.enqueue(
        notificationPageResponse(
          items: <Map<String, Object?>>[notificationFixtureJson(id: 'n_1')],
          unreadCount: 1,
        ),
      );
      await harness.controller.initialize();

      await harness.controller.enableNotifications();

      expect(harness.push.requestPermissionCount, 1);
      expect(harness.push.getTokenCount, 0);
      expect(harness.transport.requests, hasLength(1));
      expect(harness.controller.pushState, NotificationPushState.denied);
      expect(harness.controller.deviceRegistration, isNull);
      expect(harness.controller.items, hasLength(1));
      expect(harness.controller.unreadCount, 1);
      expect(harness.controller.failure, isNull);
    });

    test('initial permanently denied permission shows denied state without prompting', () async {
      final FakePushGateway push = FakePushGateway(
        permission: PushPermissionStatus.deniedPermanently,
      );
      final NotificationsHarness harness = NotificationsHarness(push: push);
      addTearDown(harness.dispose);
      harness.transport.enqueue(
        notificationPageResponse(
          items: <Map<String, Object?>>[notificationFixtureJson(id: 'n_1')],
          unreadCount: 1,
        ),
      );

      await harness.controller.initialize();

      expect(harness.push.getPermissionCount, 1);
      expect(harness.push.requestPermissionCount, 0);
      expect(harness.controller.pushState, NotificationPushState.denied);
      expect(harness.controller.items, hasLength(1));
    });

    test('C-052 failure keeps no active registration, leaves the list complete, and retries', () async {
      final NotificationsHarness harness = NotificationsHarness();
      addTearDown(harness.dispose);
      harness.transport.enqueue(
        notificationPageResponse(
          items: <Map<String, Object?>>[notificationFixtureJson(id: 'n_1')],
          unreadCount: 1,
        ),
      );
      await harness.controller.initialize();

      harness.transport.enqueueJson(
        500,
        body: errorJson(code: 'server_error', message: 'Down.'),
      );
      await harness.controller.enableNotifications();

      expect(harness.controller.pushState, NotificationPushState.error);
      expect(harness.controller.deviceRegistration, isNull);
      expect(
        harness.controller.pushErrorMessage,
        contains('in-app list is still complete'),
      );
      expect(harness.controller.items, hasLength(1));
      expect(harness.controller.unreadCount, 1);
      expect(harness.controller.takeFeedback(), isNull);

      harness.transport.enqueue(
        jsonResponse(201, deviceRegistrationJson(id: 'dr_2')),
      );
      await harness.controller.enableNotifications();
      expect(harness.controller.pushState, NotificationPushState.registered);
      expect(harness.controller.deviceRegistration?.id, 'dr_2');
      expect(harness.controller.pushErrorMessage, isNull);
      expect(harness.push.requestPermissionCount, 2);
    });

    test(
      'missing provider token fails registration without calling C-052',
      () async {
        final FakePushGateway push = FakePushGateway(
          requestedPermission: PushPermissionStatus.authorized,
          token: null,
        );
        final NotificationsHarness harness = NotificationsHarness(push: push);
        addTearDown(harness.dispose);
        harness.transport.enqueue(
          notificationPageResponse(
            items: <Map<String, Object?>>[notificationFixtureJson(id: 'n_1')],
            unreadCount: 1,
          ),
        );
        await harness.controller.initialize();

        await harness.controller.enableNotifications();

        expect(harness.controller.pushState, NotificationPushState.error);
        expect(harness.controller.deviceRegistration, isNull);
        expect(harness.transport.requests, hasLength(1));
        expect(harness.controller.items, hasLength(1));
      },
    );

    test('provider permission-denied error maps to denied guidance and token error to inline retry', () async {
      final FakePushGateway deniedPush = FakePushGateway();
      final NotificationsHarness deniedHarness = NotificationsHarness(
        push: deniedPush,
      );
      addTearDown(deniedHarness.dispose);
      deniedHarness.transport.enqueue(
        notificationPageResponse(
          items: <Map<String, Object?>>[notificationFixtureJson(id: 'n_1')],
          unreadCount: 1,
        ),
      );
      await deniedHarness.controller.initialize();
      deniedPush.error = PushGatewayException(
        PushGatewayErrorCode.permissionDenied,
      );
      await deniedHarness.controller.enableNotifications();
      expect(deniedHarness.controller.pushState, NotificationPushState.denied);
      expect(deniedHarness.controller.deviceRegistration, isNull);
      expect(deniedHarness.transport.requests, hasLength(1));
      expect(deniedHarness.controller.items, hasLength(1));

      final NotificationsHarness tokenHarness = NotificationsHarness(
        push: _TokenFailurePushGateway(),
      );
      addTearDown(tokenHarness.dispose);
      tokenHarness.transport.enqueue(
        notificationPageResponse(
          items: <Map<String, Object?>>[notificationFixtureJson(id: 'n_1')],
          unreadCount: 1,
        ),
      );
      await tokenHarness.controller.initialize();
      await tokenHarness.controller.enableNotifications();
      expect(tokenHarness.controller.pushState, NotificationPushState.error);
      expect(tokenHarness.controller.deviceRegistration, isNull);
      expect(tokenHarness.transport.requests, hasLength(1));
      expect(tokenHarness.controller.items, hasLength(1));
    });

    test('prevents a duplicate enable while permission is in flight and blocks offline', () async {
      final _DelayedPushGateway delayed = _DelayedPushGateway();
      final NotificationsHarness harness = NotificationsHarness(push: delayed);
      addTearDown(harness.dispose);
      harness.transport.enqueue(
        notificationPageResponse(
          items: <Map<String, Object?>>[notificationFixtureJson(id: 'n_1')],
          unreadCount: 1,
        ),
      );
      await harness.controller.initialize();
      harness.transport.enqueue(
        jsonResponse(201, deviceRegistrationJson(id: 'dr_3')),
      );

      final Future<void> first = harness.controller.enableNotifications();
      expect(harness.controller.isEnablingPush, isTrue);
      await harness.controller.enableNotifications();
      expect(delayed.requestPermissionCount, 1);

      delayed.requestCompleter.complete();
      await first;
      expect(harness.controller.pushState, NotificationPushState.registered);
      expect(harness.transport.requests, hasLength(2));

      final NotificationsHarness offline = NotificationsHarness(
        connection: ConnectionStatus.offline,
      );
      addTearDown(offline.dispose);
      await offline.controller.initialize();
      final int permissionRequests = offline.push.requestPermissionCount;
      await offline.controller.enableNotifications();
      expect(offline.push.requestPermissionCount, permissionRequests);
      expect(offline.controller.pushState, NotificationPushState.initial);
    });
  });
}
