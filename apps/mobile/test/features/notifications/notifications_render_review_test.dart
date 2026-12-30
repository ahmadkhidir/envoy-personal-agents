import 'dart:async';

import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/push/push.dart';
import 'package:envoy/features/notifications/notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Notification;

import 'notifications_test_harness.dart';

const List<Size> _targets = <Size>[Size(320, 640), Size(430, 932)];
const List<ThemeMode> _modes = <ThemeMode>[ThemeMode.light, ThemeMode.dark];
const List<double> _scales = <double>[1.0, 2.0];

Future<NotificationsTestHarness> _buildState(String state) async {
  switch (state) {
    case 'loading':
      final NotificationsTestHarness harness = NotificationsTestHarness();
      harness.transport.handler = (CoreHttpRequest request, int _) =>
          Completer<CoreHttpResponse>().future;
      return harness;
    case 'empty':
      final NotificationsTestHarness harness = NotificationsTestHarness();
      await harness.loadInitial();
      return harness;
    case 'error':
      final NotificationsTestHarness harness = NotificationsTestHarness();
      harness.transport.enqueueJson(500, body: notificationCoreErrorBody(500));
      await harness.controller.initialize();
      return harness;
    case 'offlineCached':
      final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
      final NotificationsTestHarness online = NotificationsTestHarness(
        cacheStore: store,
      );
      await online.loadInitial(
        items: <Map<String, Object?>>[
          notificationFixture(
            id: 'n_cached',
            summary: 'Cached notification readable offline.',
          ),
        ],
        unreadCount: 1,
      );
      await online.dispose();
      final NotificationsTestHarness harness = NotificationsTestHarness(
        connection: ConnectionStatus.offline,
        cacheStore: store,
      );
      await harness.controller.initialize();
      return harness;
    case 'offlineNoCache':
      final NotificationsTestHarness harness = NotificationsTestHarness(
        connection: ConnectionStatus.offline,
      );
      await harness.controller.initialize();
      return harness;
    case 'notifications':
      final NotificationsTestHarness harness = NotificationsTestHarness();
      await harness.loadInitial(
        items: <Map<String, Object?>>[
          notificationFixture(
            id: 'n_2',
            kind: 'actionResult',
            summary: 'Your calendar event was created.',
            read: true,
            connectedActionId: 'ca_1',
            approvalRequestId: null,
            createdAt: '2026-12-30T08:00:00.000Z',
          ),
          notificationFixture(
            id: 'n_1',
            summary: 'Your personal agent needs approval for a purchase.',
            createdAt: '2026-12-30T10:00:00.000Z',
          ),
          notificationFixture(
            id: 'n_0',
            kind: 'safety',
            summary: 'A safety case received an update.',
            safetyReportId: 'sr_1',
            approvalRequestId: null,
            actingPersonalAgentId: null,
            createdAt: '2026-12-30T11:00:00.000Z',
          ),
        ],
        unreadCount: 2,
        nextCursor: 'cursor-older',
      );
      return harness;
    case 'filteredEmpty':
      final NotificationsTestHarness harness = NotificationsTestHarness();
      await harness.loadInitial(
        items: <Map<String, Object?>>[
          notificationFixture(
            id: 'n_read',
            summary: 'Already read notification.',
            read: true,
          ),
        ],
        unreadCount: 0,
      );
      harness.transport.enqueueJson(
        200,
        body: notificationPageJson(items: const <Map<String, Object?>>[]),
      );
      await harness.controller.selectFilter(NotificationFilter.unread);
      return harness;
    case 'openError':
      final NotificationsTestHarness harness = NotificationsTestHarness();
      final Map<String, Object?> item = notificationFixture(
        id: 'n_open_error',
        summary: 'Approval waiting for a retry.',
      );
      await harness.loadInitial(
        items: <Map<String, Object?>>[item],
        unreadCount: 1,
      );
      harness.transport.enqueueJson(500, body: notificationCoreErrorBody(500));
      await harness.controller.openNotification(
        Notification.fromJson(item, contractId: 'C-050'),
      );
      return harness;
    case 'unavailable':
      final NotificationsTestHarness harness = NotificationsTestHarness();
      final Map<String, Object?> item = notificationFixture(
        id: 'n_unavailable',
        summary: 'Source was deleted before opening.',
        approvalRequestId: null,
      );
      await harness.loadInitial(
        items: <Map<String, Object?>>[item],
        unreadCount: 1,
      );
      harness.transport.enqueueJson(
        200,
        body: <String, Object?>{...item, 'readAt': '2026-12-30T10:05:00.000Z'},
      );
      await harness.controller.openNotification(
        Notification.fromJson(item, contractId: 'C-050'),
      );
      return harness;
    case 'markAllError':
      final NotificationsTestHarness harness = NotificationsTestHarness();
      await harness.loadInitial(
        items: <Map<String, Object?>>[
          notificationFixture(id: 'n_1'),
          notificationFixture(
            id: 'n_2',
            summary: 'Second unread notification.',
            kind: 'system',
            approvalRequestId: null,
          ),
        ],
        unreadCount: 2,
      );
      harness.transport.enqueueJson(500, body: notificationCoreErrorBody(500));
      await harness.controller.markAllRead();
      return harness;
    case 'markAllSubmitting':
      final NotificationsTestHarness harness = NotificationsTestHarness();
      await harness.loadInitial(
        items: <Map<String, Object?>>[notificationFixture(id: 'n_1')],
        unreadCount: 1,
      );
      harness.transport.handler = (CoreHttpRequest request, int _) =>
          Completer<CoreHttpResponse>().future;
      unawaited(harness.controller.markAllRead());
      return harness;
    case 'pushDenied':
      final NotificationsTestHarness harness = NotificationsTestHarness(
        initialPermission: PushPermissionStatus.deniedPermanently,
      );
      await harness.loadInitial(
        items: <Map<String, Object?>>[
          notificationFixture(
            id: 'n_push_denied',
            summary: 'In-app list remains complete.',
          ),
        ],
        unreadCount: 1,
      );
      return harness;
    case 'pushError':
      final NotificationsTestHarness harness = NotificationsTestHarness();
      await harness.loadInitial(
        items: <Map<String, Object?>>[
          notificationFixture(
            id: 'n_push_error',
            summary: 'List survives push registration error.',
          ),
        ],
        unreadCount: 1,
      );
      harness.transport.enqueueJson(500, body: notificationCoreErrorBody(500));
      await harness.controller.enablePush();
      return harness;
    case 'pushActive':
      final NotificationsTestHarness harness = NotificationsTestHarness();
      await harness.loadInitial(
        items: <Map<String, Object?>>[
          notificationFixture(
            id: 'n_push_on',
            summary: 'Push is active for this device.',
          ),
        ],
        unreadCount: 1,
      );
      harness.transport.enqueueJson(201, body: deviceRegistrationFixture());
      await harness.controller.enablePush();
      return harness;
    default:
      throw ArgumentError.value(state, 'state', 'Unknown render state.');
  }
}

String _expectedTextFor(String state) {
  return switch (state) {
    'loading' => 'Loading your notifications…',
    'empty' => 'No notifications yet',
    'error' => "We couldn't load your notifications",
    'offlineCached' =>
      'Showing notifications saved on this device. Reconnect to open them or '
          "change what's read.",
    'offlineNoCache' => 'Reconnect to load your notifications.',
    'notifications' => 'Your personal agent needs approval for a purchase.',
    'filteredEmpty' => 'No unread notifications',
    'openError' => "We couldn't open that notification",
    'unavailable' => 'Source no longer available',
    'markAllError' => "We couldn't mark notifications read",
    'markAllSubmitting' => 'Mark all read',
    'pushDenied' => 'Push notifications are off for Envoy',
    'pushError' => "We couldn't turn on push notifications",
    'pushActive' => 'On for this device',
    _ => 'Notifications',
  };
}

void main() {
  testWidgets(
    'every declared Screen 12 state renders at 320 and 430 px portrait, light '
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
        'notifications',
        'filteredEmpty',
        'openError',
        'unavailable',
        'markAllError',
        'markAllSubmitting',
        'pushDenied',
        'pushError',
        'pushActive',
      ];
      for (final String state in states) {
        final NotificationsTestHarness harness = await _buildState(state);
        for (final Size size in _targets) {
          for (final ThemeMode mode in _modes) {
            for (final double scale in _scales) {
              final String reason =
                  '$state @ ${size.width.toInt()}px ${mode.name} x$scale';
              await pumpNotificationsSurface(
                tester,
                wrapNotificationsWidget(
                  harness,
                  NotificationsScreen(
                    key: ValueKey<String>(
                      'notifications-$state-${size.width}-${mode.name}-$scale',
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
              expect(find.text('Notifications'), findsWidgets, reason: reason);
            }
          }
        }
        await harness.dispose();
      }
    },
  );
}
