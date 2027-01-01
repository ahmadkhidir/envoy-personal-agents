import 'dart:async';

import 'package:envoy/app/app_deep_links.dart';
import 'package:envoy/app/app_routes.dart';
import 'package:envoy/app/app_shell_controller.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/providers.dart';
import 'package:envoy/core/push/push.dart';
import 'package:envoy/features/notifications/notifications.dart';
import 'package:envoy/l10n/l10n.dart';
import 'package:envoy/theme/theme.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' hide Notification;

import 'notifications_test_harness.dart';

const Size _defaultSurface = Size(430, 932);

Future<void> _pumpScreen(
  WidgetTester tester,
  NotificationsTestHarness harness, {
  Key? key,
  ValueChanged<String>? onNavigate,
  String? initialNotificationId,
  Size size = _defaultSurface,
  bool settle = true,
  ThemeMode themeMode = ThemeMode.light,
  double textScale = 1.0,
  bool disableAnimations = true,
}) async {
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await pumpNotificationsSurface(
    tester,
    wrapNotificationsWidget(
      harness,
      NotificationsScreen(
        key: key,
        controller: harness.controller,
        onNavigate: onNavigate,
        initialNotificationId: initialNotificationId,
      ),
      themeMode: themeMode,
      onNavigate: onNavigate,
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

Finder _secondaryButton(String label) =>
    find.widgetWithText(EnvoySecondaryButton, label);

Finder _primaryButton(String label) =>
    find.widgetWithText(EnvoyPrimaryButton, label);

Finder _textButton(String label) => find.widgetWithText(EnvoyTextButton, label);

void main() {
  group('Screen 12 Notifications /notifications (FEAT-013, C-050–C-053)', () {
    testWidgets(
      'renders the navigation shell, push setup, newest-first list with '
      'unread state, kind, summary, time, and acting personal agent, and '
      'navigates shell destinations',
      (WidgetTester tester) async {
        final NotificationsTestHarness harness = NotificationsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          items: <Map<String, Object?>>[
            notificationFixture(
              id: 'n_old',
              kind: 'friendInvitation',
              summary: 'Sam invited you to connect.',
              friendshipId: 'fr_1',
              approvalRequestId: null,
              createdAt: '2026-12-29T09:00:00.000Z',
            ),
            notificationFixture(
              id: 'n_read',
              kind: 'actionResult',
              summary: 'Your calendar event was created.',
              read: true,
              connectedActionId: 'ca_1',
              approvalRequestId: null,
              createdAt: '2026-12-30T08:00:00.000Z',
            ),
            notificationFixture(
              id: 'n_new',
              kind: 'approvalRequest',
              summary: 'Your personal agent needs approval for a purchase.',
              createdAt: '2026-12-30T10:00:00.000Z',
            ),
          ],
          unreadCount: 2,
        );
        final List<String> navigated = <String>[];
        final SemanticsHandle semantics = tester.ensureSemantics();
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        expect(find.text('Notifications'), findsOneWidget);
        expect(find.text('Push notifications'), findsOneWidget);
        expect(find.text('Off for this device'), findsOneWidget);
        expect(find.text('All'), findsOneWidget);
        expect(find.text('Unread'), findsWidgets);
        expect(_textButton('Mark all read'), findsOneWidget);
        expect(find.text('Approval request'), findsOneWidget);
        expect(find.text('Friend invitation'), findsOneWidget);
        expect(find.text('Action result'), findsOneWidget);
        expect(
          find.text('Your personal agent needs approval for a purchase.'),
          findsOneWidget,
        );
        expect(find.text('Sam invited you to connect.'), findsOneWidget);
        expect(find.text('Your personal agent (AI)'), findsWidgets);
        expect(find.textContaining('2026'), findsWidgets);
        expect(
          find.bySemanticsLabel(RegExp('Acting personal agent.*pa_1')),
          findsWidgets,
        );
        expect(find.text('Unread'), findsNWidgets(3));

        final double newTop = tester
            .getTopLeft(
              find.text('Your personal agent needs approval for a purchase.'),
            )
            .dy;
        final double oldTop = tester
            .getTopLeft(find.text('Sam invited you to connect.'))
            .dy;
        expect(newTop, lessThan(oldTop));
        expect(harness.shell.unreadNotificationsCount, 2);

        await _tap(tester, find.byTooltip('Open navigation menu'));
        await _settle(tester);
        await _tap(
          tester,
          find.descendant(
            of: find.byType(Drawer),
            matching: find.text('Approvals'),
          ),
        );
        await _settle(tester);
        expect(navigated.last, AppRoutes.approvals);
        semantics.dispose();
      },
    );

    testWidgets(
      'empty state shows the No notifications route illustration and opens '
      'Owner Sessions',
      (WidgetTester tester) async {
        final NotificationsTestHarness harness = NotificationsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();
        final List<String> navigated = <String>[];
        final SemanticsHandle semantics = tester.ensureSemantics();
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        expect(find.text('No notifications yet'), findsOneWidget);
        expect(
          find.text(
            'Invitations, joining requests, approvals, and action outcomes '
            'will appear here.',
          ),
          findsOneWidget,
        );
        expect(
          find.byWidgetPredicate(
            (Widget widget) =>
                widget is Semantics &&
                widget.properties.label ==
                    'Open routes between personal agents waiting for the '
                        'first notification.',
          ),
          findsOneWidget,
        );
        await _tap(tester, _primaryButton('Open Owner Sessions'));
        expect(navigated.last, AppRoutes.ownerSessions);
        semantics.dispose();
      },
    );

    testWidgets(
      'tapping an unread notification marks it read through C-051 and opens '
      'its declared source route',
      (WidgetTester tester) async {
        final NotificationsTestHarness harness = NotificationsTestHarness();
        addTearDown(harness.dispose);
        final Map<String, Object?> item = notificationFixture(
          id: 'n_open',
          summary: 'Approve the purchase your agent prepared.',
        );
        await harness.loadInitial(
          items: <Map<String, Object?>>[item],
          unreadCount: 1,
        );
        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{
            ...item,
            'readAt': '2026-12-30T10:15:00.000Z',
          },
        );
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        await _tap(
          tester,
          find.text('Approve the purchase your agent prepared.'),
        );
        await _settle(tester);

        expect(navigated, <String>[AppRoutes.approvals]);
        expect(harness.controller.notifications.single.readAt, isNotNull);
        expect(harness.controller.unreadCount, 0);
        expect(harness.shell.unreadNotificationsCount, 0);
        expect(find.text('Unread'), findsOneWidget);
        expect(
          harness.transport.requests.last.uri.path,
          '/v1/notifications/n_open/read',
        );
      },
    );

    testWidgets(
      'every notification kind navigates to its declared route, with system '
      'opening Settings',
      (WidgetTester tester) async {
        final NotificationsTestHarness harness = NotificationsTestHarness();
        addTearDown(harness.dispose);
        final List<Map<String, Object?>> items = <Map<String, Object?>>[
          notificationFixture(
            id: 'n_friend',
            kind: 'friendInvitation',
            summary: 'Friend invitation source',
            friendshipId: 'fr_1',
            approvalRequestId: null,
          ),
          notificationFixture(
            id: 'n_join',
            kind: 'joinRequest',
            summary: 'Joining request source',
            friendThreadId: 'th_join',
            approvalRequestId: null,
          ),
          notificationFixture(
            id: 'n_negotiation',
            kind: 'negotiationOutcome',
            summary: 'Negotiation outcome source',
            friendThreadId: 'th_2',
            approvalRequestId: null,
          ),
          notificationFixture(
            id: 'n_action',
            kind: 'actionResult',
            summary: 'Action result source',
            connectedActionId: 'ca_1',
            approvalRequestId: null,
          ),
          notificationFixture(
            id: 'n_safety',
            kind: 'safety',
            summary: 'Safety update source',
            safetyReportId: 'sr_1',
            approvalRequestId: null,
          ),
          notificationFixture(
            id: 'n_system',
            kind: 'system',
            summary: 'System source',
            approvalRequestId: null,
          ),
        ];
        final List<String> routes = <String>[
          AppRoutes.friendConnections,
          AppRoutes.friendConnections,
          AppRoutes.friendThread('th_2'),
          AppRoutes.actionLog,
          AppRoutes.safetyHelp,
          AppRoutes.settings,
        ];
        await harness.loadInitial(items: items, unreadCount: items.length);
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        for (var index = 0; index < items.length; index++) {
          final Map<String, Object?> item = items[index];
          harness.transport.enqueueJson(
            200,
            body: <String, Object?>{
              ...item,
              'readAt': '2026-12-30T10:20:00.000Z',
            },
          );
          await _tap(tester, find.text(item['summary']! as String));
          await _settle(tester);
          expect(navigated.last, routes[index], reason: item['id']! as String);
        }
        expect(navigated, routes);
      },
    );

    testWidgets(
      'offline cached notifications stay readable while opening and marking '
      'read are disabled with a stated reason',
      (WidgetTester tester) async {
        final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
        final NotificationsTestHarness online = NotificationsTestHarness(
          cacheStore: store,
        );
        await online.loadInitial(
          items: <Map<String, Object?>>[
            notificationFixture(
              id: 'n_cached',
              summary: 'Saved notification while offline.',
            ),
          ],
          unreadCount: 1,
        );
        await online.dispose();

        final NotificationsTestHarness harness = NotificationsTestHarness(
          connection: ConnectionStatus.offline,
          cacheStore: store,
        );
        addTearDown(harness.dispose);
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        expect(find.text("You're offline"), findsOneWidget);
        expect(
          find.text(
            'Showing notifications saved on this device. Reconnect to open '
            'them or change what\'s read.',
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            'Opening notifications and changing what\'s read are unavailable '
            'until you reconnect.',
          ),
          findsWidgets,
        );
        expect(find.text('Saved notification while offline.'), findsOneWidget);

        final EnvoyTextButton markAll = tester.widget<EnvoyTextButton>(
          _textButton('Mark all read'),
        );
        expect(markAll.onPressed, isNull);
        expect(harness.controller.notifications.single.readAt, isNull);

        await _tap(tester, find.text('Saved notification while offline.'));
        await _settle(tester);
        expect(navigated, isEmpty);
        expect(harness.transport.requests, isEmpty);
        expect(harness.controller.notifications.single.readAt, isNull);
      },
    );

    testWidgets(
      'openError shows an inline retry, keeps the row unread, and opens the '
      'source after retry succeeds',
      (WidgetTester tester) async {
        final NotificationsTestHarness harness = NotificationsTestHarness();
        addTearDown(harness.dispose);
        final Map<String, Object?> item = notificationFixture(
          id: 'n_open_error',
          summary: 'Approval waiting for retry.',
        );
        await harness.loadInitial(
          items: <Map<String, Object?>>[item],
          unreadCount: 1,
        );
        harness.transport.enqueueJson(
          500,
          body: notificationCoreErrorBody(500),
        );
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        await _tap(tester, find.text('Approval waiting for retry.'));
        await _settle(tester);

        expect(find.text("We couldn't open that notification"), findsOneWidget);
        expect(
          find.text(
            'Envoy is having trouble right now. Try again in a moment.',
          ),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);
        expect(navigated, isEmpty);
        expect(harness.controller.notifications.single.readAt, isNull);
        expect(find.text('Unread'), findsNWidgets(2));

        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{
            ...item,
            'readAt': '2026-12-30T10:21:00.000Z',
          },
        );
        await _tap(tester, find.widgetWithText(TextButton, 'Retry'));
        await _settle(tester);
        expect(navigated, <String>[AppRoutes.approvals]);
        expect(harness.controller.openIssue, isNull);
        expect(harness.controller.notifications.single.readAt, isNotNull);
      },
    );

    testWidgets(
      'deleted source marks the notification read, keeps it in the list, '
      'shows the source-unavailable message, and opens nothing',
      (WidgetTester tester) async {
        final NotificationsTestHarness harness = NotificationsTestHarness();
        addTearDown(harness.dispose);
        final Map<String, Object?> item = notificationFixture(
          id: 'n_deleted_source',
          summary: 'This source was deleted.',
          approvalRequestId: null,
        );
        await harness.loadInitial(
          items: <Map<String, Object?>>[item],
          unreadCount: 1,
        );
        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{
            ...item,
            'readAt': '2026-12-30T10:22:00.000Z',
          },
        );
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        await _tap(tester, find.text('This source was deleted.'));
        await _settle(tester);

        expect(find.text('Source no longer available'), findsOneWidget);
        expect(
          find.text(
            'The item this notification pointed to was removed. The '
            'notification stays in your list and is marked read.',
          ),
          findsOneWidget,
        );
        expect(navigated, isEmpty);
        expect(find.text('This source was deleted.'), findsOneWidget);
        expect(harness.controller.notifications.single.readAt, isNotNull);
        expect(find.text('Unread'), findsOneWidget);
      },
    );

    testWidgets(
      'unread filter shows filteredEmpty with a way back to all notifications',
      (WidgetTester tester) async {
        final NotificationsTestHarness harness = NotificationsTestHarness();
        addTearDown(harness.dispose);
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
        await _pumpScreen(tester, harness);

        await _tap(
          tester,
          find.descendant(
            of: find.byType(SegmentedButton<NotificationFilter>),
            matching: find.text('Unread'),
          ),
        );
        await _settle(tester);
        expect(find.text('No unread notifications'), findsOneWidget);
        expect(
          find.text(
            "You're all caught up. Switch to all notifications to see what "
            "you've already read.",
          ),
          findsOneWidget,
        );
        await _tap(tester, _secondaryButton('View all notifications'));
        await _settle(tester);
        expect(find.text('Already read notification.'), findsOneWidget);
      },
    );

    testWidgets(
      'markAllError shows inline retry and keeps unread state; submitting '
      'disables actions and prevents a duplicate request',
      (WidgetTester tester) async {
        final NotificationsTestHarness harness = NotificationsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          items: <Map<String, Object?>>[
            notificationFixture(id: 'n_1', summary: 'First unread item.'),
            notificationFixture(id: 'n_2', summary: 'Second unread item.'),
          ],
          unreadCount: 2,
        );
        harness.transport.enqueueJson(
          500,
          body: notificationCoreErrorBody(500),
        );
        await _pumpScreen(tester, harness);

        await _tap(tester, _textButton('Mark all read'));
        await _settle(tester);
        expect(
          find.text("We couldn't mark notifications read"),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);
        expect(
          harness.controller.notifications.every(
            (Notification item) => item.readAt == null,
          ),
          isTrue,
        );
        expect(harness.controller.unreadCount, 2);

        final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
        var putCalls = 0;
        harness.transport.handler = (CoreHttpRequest request, int _) {
          putCalls++;
          return gate.future;
        };
        await tester.ensureVisible(_textButton('Mark all read'));
        await tester.tap(_textButton('Mark all read'));
        await tester.pump();
        final EnvoyTextButton busy = tester.widget<EnvoyTextButton>(
          _textButton('Mark all read'),
        );
        expect(busy.loading, isTrue);
        expect(busy.onPressed, isNull);
        await _tap(tester, find.text('First unread item.'));
        await tester.pump();
        expect(putCalls, 1);
        expect(harness.controller.notifications.first.readAt, isNull);

        gate.complete(notificationsNoContent());
        await _settle(tester);
        expect(putCalls, 1);
        expect(harness.controller.markAllIssue, isNull);
        expect(harness.controller.unreadCount, 0);
        expect(
          harness.controller.notifications.every(
            (Notification item) => item.readAt != null,
          ),
          isTrue,
        );
        expect(find.text('Unread'), findsOneWidget);
      },
    );

    testWidgets(
      'push denied shows guidance that the in-app list stays complete and '
      'opens device settings; push error shows retry and revocation path',
      (WidgetTester tester) async {
        final NotificationsTestHarness denied = NotificationsTestHarness(
          requestedPermission: PushPermissionStatus.deniedPermanently,
        );
        addTearDown(denied.dispose);
        await denied.loadInitial(
          items: <Map<String, Object?>>[
            notificationFixture(
              id: 'n_list',
              summary: 'In-app list remains complete.',
            ),
          ],
          unreadCount: 1,
        );
        await _pumpScreen(tester, denied);

        await _tap(tester, _secondaryButton('Enable push notifications'));
        await _settle(tester);
        expect(
          find.text('Push notifications are off for Envoy'),
          findsOneWidget,
        );
        expect(
          find.text(
            "You'll still see every notification in this list. To get device "
            'alerts, allow notifications for Envoy in your device settings.',
          ),
          findsOneWidget,
        );
        expect(find.text('Off in device settings'), findsOneWidget);
        expect(find.text('In-app list remains complete.'), findsOneWidget);
        expect(denied.controller.activeRegistration, isNull);
        await _tap(tester, _textButton('Open device settings'));
        await _settle(tester);
        expect(denied.settings.callCount, 1);

        final NotificationsTestHarness error = NotificationsTestHarness();
        addTearDown(error.dispose);
        await error.loadInitial(
          items: <Map<String, Object?>>[
            notificationFixture(
              id: 'n_error_list',
              summary: 'Still readable after push error.',
            ),
          ],
          unreadCount: 1,
        );
        error.transport.enqueueJson(500, body: notificationCoreErrorBody(500));
        await _pumpScreen(
          tester,
          error,
          key: const ValueKey<String>('notifications-push-error'),
        );

        await _tap(tester, _secondaryButton('Enable push notifications'));
        await _settle(tester);
        expect(
          find.text("We couldn't turn on push notifications"),
          findsOneWidget,
        );
        expect(
          find.text(
            "This device couldn't be saved for push notifications. The in-app "
            'list is still complete. Try again.',
          ),
          findsOneWidget,
        );
        expect(error.controller.activeRegistration, isNull);
        expect(find.text('Still readable after push error.'), findsOneWidget);
        expect(find.text('Off for this device'), findsOneWidget);

        error.transport.enqueueJson(
          201,
          body: deviceRegistrationFixture(id: 'dev_ui'),
        );
        await _tap(tester, find.widgetWithText(TextButton, 'Retry'));
        await _settle(tester);
        expect(error.controller.activeRegistration?.id, 'dev_ui');
        expect(find.text('On for this device'), findsOneWidget);
        expect(_secondaryButton('Turn off push notifications'), findsOneWidget);

        error.transport.enqueue(notificationsNoContent());
        await _tap(tester, _secondaryButton('Turn off push notifications'));
        await _settle(tester);
        expect(error.controller.activeRegistration, isNull);
        expect(error.push.deleteTokenCount, 1);
        expect(find.text('Off for this device'), findsOneWidget);
        expect(error.transport.requests.last.uri.path, '/v1/devices/dev_ui');
      },
    );

    testWidgets(
      'notification deep link opens the identified notification once through '
      'the notifications route builder after authentication',
      (WidgetTester tester) async {
        final NotificationsTestHarness harness = NotificationsTestHarness();
        addTearDown(harness.dispose);
        final Map<String, Object?> item = notificationFixture(
          id: 'n_deep',
          summary: 'Deep-linked approval request.',
        );
        var readCalls = 0;
        harness.transport.handler = (CoreHttpRequest request, int _) async {
          if (request.method == CoreHttpMethod.get &&
              request.uri.path.endsWith('/notifications')) {
            return notificationsJsonResponse(
              200,
              notificationPageJson(
                items: <Map<String, Object?>>[item],
                unreadCount: 1,
              ),
            );
          }
          if (request.method == CoreHttpMethod.put &&
              request.uri.path.endsWith('/notifications/n_deep/read')) {
            readCalls++;
            return notificationsJsonResponse(200, <String, Object?>{
              ...item,
              'readAt': '2026-12-30T10:30:00.000Z',
            });
          }
          return notificationsJsonResponse(404, notificationCoreErrorBody(404));
        };
        final GoRouter router = GoRouter(
          initialLocation: AppDeepLinks.notification('n_deep'),
          routes: <RouteBase>[
            GoRoute(
              path: AppRoutes.notifications,
              builder: (BuildContext context, GoRouterState state) =>
                  notificationsRoute(context, state.pathParameters),
            ),
            GoRoute(
              path: AppRoutes.approvals,
              builder: (BuildContext context, GoRouterState state) =>
                  const Scaffold(body: Text('Approvals destination')),
            ),
          ],
        );
        addTearDown(router.dispose);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.view.physicalSize = _defaultSurface;
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              coreServiceClientProvider.overrideWithValue(harness.client),
              pushGatewayProvider.overrideWithValue(harness.push),
              connectivityMonitorProvider.overrideWithValue(
                harness.connectivity,
              ),
              offlineCacheProvider.overrideWithValue(harness.offlineCache),
              activeAppShellControllerProvider.overrideWithValue(harness.shell),
            ],
            child: MaterialApp.router(
              theme: EnvoyTheme.light(),
              routerConfig: router,
              supportedLocales: envoySupportedLocales,
              localizationsDelegates: <LocalizationsDelegate<dynamic>>[
                ...envoyLocalizationsDelegates,
                ...notificationsLocalizationsDelegates,
              ],
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
        await _settle(tester);

        expect(find.text('Approvals destination'), findsOneWidget);
        expect(readCalls, 1);
        final int getCalls = harness.transport.requests
            .where(
              (CoreHttpRequest request) =>
                  request.method == CoreHttpMethod.get &&
                  request.uri.path.endsWith('/notifications'),
            )
            .length;
        expect(getCalls, greaterThanOrEqualTo(1));
        await tester.pump(const Duration(milliseconds: 300));
        expect(readCalls, 1);
      },
    );
  });
}
