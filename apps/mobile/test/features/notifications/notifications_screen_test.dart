import 'dart:async';

import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/push/push.dart';
import 'package:envoy/features/notifications/notifications.dart';
import 'package:envoy/theme/theme.dart';
import 'package:envoy/widgets/envoy_app_navigation_shell.dart';
import 'package:envoy/widgets/route_illustration.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart' hide Notification;

import '../../core/network/fake_core_transport.dart';
import '../../core/push/fake_push_gateway.dart';
import 'notifications_test_harness.dart';

const Key _rowN1 = ValueKey<String>('notification-row-n_1');
const Key _enablePush = ValueKey<String>('notifications-enable-push');
const Key _markAllRead = ValueKey<String>('notifications-mark-all-read');
const Key _loadMore = ValueKey<String>('notifications-load-more');
const Key _failureBanner = ValueKey<String>('notifications-failure');
const Key _offlineBanner = ValueKey<String>('notifications-offline');
const Key _sourceUnavailableBanner = ValueKey<String>(
  'notifications-source-unavailable',
);

Widget _host(
  NotificationsHarness harness, {
  Key? key,
  ThemeMode themeMode = ThemeMode.light,
  bool wrapInNavigationShell = true,
  ValueChanged<NotificationDestination>? onOpenDestination,
  VoidCallback? onOpenDeviceSettings,
  Map<String, WidgetBuilder> routes = const <String, WidgetBuilder>{},
}) {
  return UncontrolledProviderScope(
    container: harness.container,
    child: MaterialApp(
      key: key,
      theme: EnvoyTheme.light(),
      darkTheme: EnvoyTheme.dark(),
      themeMode: themeMode,
      routes: routes,
      home: NotificationsScreen(
        wrapInNavigationShell: wrapInNavigationShell,
        onOpenDestination: onOpenDestination,
        onOpenDeviceSettings: onOpenDeviceSettings,
      ),
    ),
  );
}

Future<void> _pumpReady(WidgetTester tester, Widget widget) async {
  await tester.pumpWidget(widget);
  await tester.pumpAndSettle();
}

Finder _screenScrollable() {
  return find
      .descendant(
        of: find.byType(CustomScrollView),
        matching: find.byType(Scrollable),
      )
      .first;
}

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isNotEmpty) {
    await tester.ensureVisible(finder);
    await tester.pump();
    return;
  }
  await tester.scrollUntilVisible(finder, 120, scrollable: _screenScrollable());
  await tester.pump();
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await _scrollTo(tester, finder);
  await tester.tap(finder, warnIfMissed: false);
  await tester.pumpAndSettle();
}

Future<void> _tapPendingFrame(WidgetTester tester, Finder finder) async {
  await _scrollTo(tester, finder);
  await tester.tap(finder, warnIfMissed: false);
  await tester.pump();
}

void main() {
  group('NotificationsScreen rendered states (Screen 12, FEAT-013)', () {
    testWidgets(
      'renders every declared Screen 12 state at narrow, standard, and widest '
      'mobile targets in light and dark modes with enlarged text',
      (tester) async {
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;

        for (final _RenderedState state in _RenderedState.values) {
          final _StateFixture fixture = await _fixtureFor(state);
          addTearDown(fixture.dispose);

          for (final Size size in <Size>[
            const Size(320, 568),
            const Size(390, 844),
            const Size(1023, 1366),
          ]) {
            tester.view.physicalSize = size;
            for (final ThemeMode mode in <ThemeMode>[
              ThemeMode.light,
              ThemeMode.dark,
            ]) {
              await tester.pumpWidget(
                _host(
                  fixture.harness,
                  key: ValueKey<String>('$state-$mode-$size'),
                  themeMode: mode,
                  routes: <String, WidgetBuilder>{
                    AppRoutes.ownerSessions: (_) => const Scaffold(
                      body: Text('Owner Sessions destination'),
                    ),
                  },
                ),
              );
              if (state == _RenderedState.loading) {
                await tester.pump();
                await tester.pump();
              } else {
                await tester.pumpAndSettle();
              }
              expect(
                tester.takeException(),
                isNull,
                reason: '$state $mode at $size',
              );
              expect(find.text('Notifications'), findsOneWidget);
              expect(find.byType(EnvoyAppNavigationShell), findsOneWidget);

              final Key? stateKey = switch (state) {
                _RenderedState.loading => const ValueKey<String>(
                  'notifications-loading',
                ),
                _RenderedState.empty => const ValueKey<String>(
                  'notifications-empty',
                ),
                _RenderedState.filteredEmpty => const ValueKey<String>(
                  'notifications-filtered-empty',
                ),
                _RenderedState.error => const ValueKey<String>(
                  'notifications-error',
                ),
                _RenderedState.offlineNoCache => const ValueKey<String>(
                  'notifications-offline-empty',
                ),
                _RenderedState.pushDenied => const ValueKey<String>(
                  'notifications-push-denied',
                ),
                _RenderedState.pushError => const ValueKey<String>(
                  'notifications-push-error',
                ),
                _RenderedState.pushRegistered => const ValueKey<String>(
                  'notifications-push-registered',
                ),
                _ => null,
              };
              switch (state) {
                case _RenderedState.loading:
                  await _scrollTo(tester, find.byKey(stateKey!));
                  expect(find.byKey(stateKey), findsOneWidget);
                  expect(find.text('Loading notifications'), findsOneWidget);
                case _RenderedState.empty:
                  await _scrollTo(tester, find.byKey(stateKey!));
                  expect(find.byKey(stateKey), findsOneWidget);
                  expect(find.text('No notifications yet'), findsOneWidget);
                  final EnvoyRouteIllustration illustration = tester
                      .widget<EnvoyRouteIllustration>(
                        find.byType(EnvoyRouteIllustration),
                      );
                  expect(
                    illustration.illustration,
                    RouteIllustration.noNotificationsRoute,
                  );
                case _RenderedState.populatedAll:
                  await _scrollTo(tester, find.byKey(_rowN1));
                  expect(find.byKey(_rowN1), findsOneWidget);
                  expect(
                    find.text('Approval needed for tomorrow'),
                    findsOneWidget,
                  );
                  expect(
                    find.textContaining('Personal agent (AI)'),
                    findsWidgets,
                  );
                case _RenderedState.populatedUnread:
                  await _scrollTo(tester, find.byKey(_rowN1));
                  expect(find.byKey(_rowN1), findsOneWidget);
                  expect(
                    find.text('Approval needed for tomorrow'),
                    findsOneWidget,
                  );
                  expect(
                    fixture.harness.controller.filter,
                    NotificationFilter.unread,
                  );
                case _RenderedState.filteredEmpty:
                  await _scrollTo(tester, find.byKey(stateKey!));
                  expect(find.byKey(stateKey), findsOneWidget);
                  expect(find.text('No unread notifications'), findsOneWidget);
                  await _scrollTo(tester, find.text('Show all notifications'));
                  expect(find.text('Show all notifications'), findsOneWidget);
                case _RenderedState.error:
                  await _scrollTo(tester, find.byKey(stateKey!));
                  expect(find.byKey(stateKey), findsOneWidget);
                  expect(
                    find.text("Couldn't load notifications"),
                    findsOneWidget,
                  );
                  await _scrollTo(tester, find.text('Try again'));
                  expect(find.text('Try again'), findsOneWidget);
                case _RenderedState.offlineCached:
                  expect(find.byKey(_offlineBanner), findsOneWidget);
                  expect(find.text("You're offline"), findsOneWidget);
                  await _scrollTo(tester, find.byKey(_rowN1));
                  expect(find.byKey(_rowN1), findsOneWidget);
                case _RenderedState.offlineNoCache:
                  expect(find.byKey(_offlineBanner), findsOneWidget);
                  await _scrollTo(tester, find.byKey(stateKey!));
                  expect(find.byKey(stateKey), findsOneWidget);
                case _RenderedState.pushDenied:
                  await _scrollTo(tester, find.byKey(_rowN1));
                  expect(find.byKey(_rowN1), findsOneWidget);
                  await _scrollTo(tester, find.byKey(stateKey!));
                  expect(find.byKey(stateKey), findsOneWidget);
                  expect(
                    find.text('Notifications are off for Envoy'),
                    findsOneWidget,
                  );
                case _RenderedState.pushError:
                  await _scrollTo(tester, find.byKey(_rowN1));
                  expect(find.byKey(_rowN1), findsOneWidget);
                  await _scrollTo(tester, find.byKey(stateKey!));
                  expect(find.byKey(stateKey), findsOneWidget);
                  expect(
                    find.text("Push notifications couldn't be turned on"),
                    findsOneWidget,
                  );
                case _RenderedState.pushRegistered:
                  await _scrollTo(tester, find.byKey(_rowN1));
                  expect(find.byKey(_rowN1), findsOneWidget);
                  await _scrollTo(tester, find.byKey(stateKey!));
                  expect(find.byKey(stateKey), findsOneWidget);
                  expect(
                    find.text('Push notifications are on'),
                    findsOneWidget,
                  );
                case _RenderedState.sourceUnavailable:
                  expect(find.byKey(_sourceUnavailableBanner), findsOneWidget);
                  expect(
                    find.text('Source no longer available'),
                    findsOneWidget,
                  );
                  await _scrollTo(tester, find.byKey(_rowN1));
                  expect(find.byKey(_rowN1), findsOneWidget);
                case _RenderedState.loadMore:
                  await _scrollTo(tester, find.byKey(_rowN1));
                  expect(find.byKey(_rowN1), findsOneWidget);
                  await _scrollTo(tester, find.byKey(_loadMore));
                  expect(find.byKey(_loadMore), findsOneWidget);
                case _RenderedState.loadMoreError:
                  await _scrollTo(tester, find.byKey(_failureBanner));
                  expect(find.byKey(_failureBanner), findsOneWidget);
                  expect(
                    find.text("Couldn't load older notifications"),
                    findsOneWidget,
                  );
                  await _scrollTo(tester, find.byKey(_rowN1));
                  expect(find.byKey(_rowN1), findsOneWidget);
              }
            }
          }
          if (state == _RenderedState.loading) {
            fixture.completeLoading!();
            await tester.pumpAndSettle();
          }
        }
      },
    );

    testWidgets(
      'shows the No notifications route illustration and opens Owner Sessions',
      (tester) async {
        final NotificationsHarness harness = NotificationsHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueue(
          notificationPageResponse(
            items: const <Map<String, Object?>>[],
            unreadCount: 0,
          ),
        );
        await harness.controller.initialize();
        await _pumpReady(
          tester,
          _host(
            harness,
            routes: <String, WidgetBuilder>{
              AppRoutes.ownerSessions: (_) =>
                  const Scaffold(body: Text('Owner Sessions destination')),
            },
          ),
        );

        final EnvoyRouteIllustration illustration = tester
            .widget<EnvoyRouteIllustration>(
              find.byType(EnvoyRouteIllustration),
            );
        expect(
          illustration.illustration,
          RouteIllustration.noNotificationsRoute,
        );
        expect(find.text('No notifications yet'), findsOneWidget);
        await _tapVisible(tester, find.text('Open sessions'));
        expect(find.text('Owner Sessions destination'), findsOneWidget);
      },
    );

    testWidgets(
      'names the acting personal agent with the AI marker and truncates long summaries in the list',
      (tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        final NotificationsHarness harness = NotificationsHarness();
        addTearDown(harness.dispose);
        const String longSummary =
            'Your personal agent needs approval before it can confirm the '
            'weekend plan with the other personal agents, because the proposed '
            'time falls outside the availability you set for Saturday morning '
            'and the alternative overlaps with a confirmed arrangement.';
        harness.transport.enqueue(
          notificationPageResponse(
            items: <Map<String, Object?>>[
              notificationFixtureJson(
                id: 'n_1',
                summary: longSummary,
                actingPersonalAgentId: 'pa_42',
              ),
            ],
            unreadCount: 1,
          ),
        );
        await harness.controller.initialize();
        await _pumpReady(tester, _host(harness));

        expect(find.text('Personal agent (AI) · pa_42'), findsOneWidget);
        final Text summary = tester.widget<Text>(find.text(longSummary));
        expect(summary.maxLines, 3);
        expect(summary.overflow, TextOverflow.ellipsis);
        final node = tester.getSemantics(find.byKey(_rowN1));
        expect(node.label, contains('Unread'));
        expect(node.label, contains('Personal agent (AI) · pa_42'));
        expect(node.label, contains(longSummary));
        semantics.dispose();
      },
    );
  });

  group('NotificationsScreen interactions (Screen 12, C-050/C-051/C-052)', () {
    testWidgets(
      'mark all read disables while working, refreshes, and updates shell badge and feedback',
      (tester) async {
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
        await _pumpReady(tester, _host(harness));

        EnvoyAppNavigationShell shell = tester.widget<EnvoyAppNavigationShell>(
          find.byType(EnvoyAppNavigationShell),
        );
        expect(shell.selectedDestination, EnvoyShellDestination.notifications);
        expect(shell.unreadNotificationsCount, 2);

        final Completer<CoreHttpResponse> putCompleter =
            Completer<CoreHttpResponse>();
        harness.transport.handler = (CoreHttpRequest request, int index) {
          if (request.method == CoreHttpMethod.put) {
            return putCompleter.future;
          }
          return Future<CoreHttpResponse>.value(
            notificationPageResponse(
              items: <Map<String, Object?>>[
                notificationFixtureJson(id: 'n_1', read: true),
                notificationFixtureJson(id: 'n_2', read: true),
              ],
              unreadCount: 0,
            ),
          );
        };

        await _tapPendingFrame(tester, find.byKey(_markAllRead));
        expect(harness.controller.isMarkingAll, isTrue);
        expect(find.text('Marking all read…'), findsOneWidget);
        final TextButton busyButton = tester.widget<TextButton>(
          find.byKey(_markAllRead),
        );
        expect(busyButton.onPressed, isNull);

        putCompleter.complete(noContentResponse());
        await tester.pumpAndSettle();
        expect(harness.controller.unreadCount, 0);
        shell = tester.widget<EnvoyAppNavigationShell>(
          find.byType(EnvoyAppNavigationShell),
        );
        expect(shell.unreadNotificationsCount, 0);
        expect(
          find.text('All notifications are marked as read.'),
          findsOneWidget,
        );
        expect(find.byKey(_failureBanner), findsNothing);

        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'switches to unread, shows filtered empty, and returns to all notifications',
      (tester) async {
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
        await _pumpReady(tester, _host(harness));

        harness.transport.enqueue(
          notificationPageResponse(
            items: const <Map<String, Object?>>[],
            unreadCount: 0,
          ),
        );
        await _tapVisible(
          tester,
          find.descendant(
            of: find.byType(SegmentedButton<NotificationFilter>),
            matching: find.text('Unread'),
          ),
        );
        expect(harness.controller.filter, NotificationFilter.unread);
        expect(find.text('No unread notifications'), findsOneWidget);

        harness.transport.enqueue(
          notificationPageResponse(
            items: <Map<String, Object?>>[
              notificationFixtureJson(id: 'n_2', read: true),
            ],
            unreadCount: 0,
          ),
        );
        await _tapVisible(tester, find.text('Show all notifications'));
        expect(harness.controller.filter, NotificationFilter.all);
        expect(find.text('Approval request'), findsOneWidget);
      },
    );

    testWidgets(
      'opens a notification only after C-051 confirms read and updates the shell badge',
      (tester) async {
        final NotificationsHarness harness = NotificationsHarness();
        addTearDown(harness.dispose);
        final List<NotificationDestination> opened =
            <NotificationDestination>[];
        harness.transport.enqueue(
          notificationPageResponse(
            items: <Map<String, Object?>>[notificationFixtureJson(id: 'n_1')],
            unreadCount: 1,
          ),
        );
        await harness.controller.initialize();
        await _pumpReady(tester, _host(harness, onOpenDestination: opened.add));

        harness.transport.enqueue(
          jsonResponse(200, notificationFixtureJson(id: 'n_1', read: true)),
        );
        await _tapVisible(tester, find.byKey(_rowN1));

        expect(opened, hasLength(1));
        expect(opened.single.route, '/approvals');
        expect(opened.single.kind, NotificationSourceKind.approvals);
        expect(harness.controller.unreadCount, 0);
        final EnvoyAppNavigationShell shell = tester
            .widget<EnvoyAppNavigationShell>(
              find.byType(EnvoyAppNavigationShell),
            );
        expect(shell.unreadNotificationsCount, 0);
        expect(
          harness.transport.requests.where(
            (CoreHttpRequest r) => r.uri.path == '/v1/notifications/n_1/read',
          ),
          hasLength(1),
        );
        expect(find.text('Notification marked as read.'), findsOneWidget);

        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'C-051 failure keeps read state, shows inline retry, and opens source only once on retry',
      (tester) async {
        final NotificationsHarness harness = NotificationsHarness();
        addTearDown(harness.dispose);
        final List<NotificationDestination> opened =
            <NotificationDestination>[];
        harness.transport.enqueue(
          notificationPageResponse(
            items: <Map<String, Object?>>[notificationFixtureJson(id: 'n_1')],
            unreadCount: 1,
          ),
        );
        await harness.controller.initialize();
        await _pumpReady(tester, _host(harness, onOpenDestination: opened.add));

        harness.transport.enqueueJson(
          500,
          body: errorJson(code: 'server_error', message: 'Down.'),
        );
        await _tapVisible(tester, find.byKey(_rowN1));
        expect(opened, isEmpty);
        expect(harness.controller.items.single.readAt, isNull);
        expect(harness.controller.unreadCount, 1);
        expect(find.byKey(_failureBanner), findsOneWidget);
        expect(find.text("Couldn't open notification"), findsOneWidget);
        expect(find.textContaining('having trouble'), findsOneWidget);

        harness.transport.enqueue(
          jsonResponse(200, notificationFixtureJson(id: 'n_1', read: true)),
        );
        await _tapVisible(tester, find.text('Try again'));
        expect(opened, hasLength(1));
        expect(opened.single.route, '/approvals');
        expect(
          harness.transport.requests.where(
            (CoreHttpRequest r) => r.uri.path == '/v1/notifications/n_1/read',
          ),
          hasLength(2),
        );
        expect(find.byKey(_failureBanner), findsNothing);
      },
    );

    testWidgets(
      'deleted source marks read and shows the source-unavailable message without navigating',
      (tester) async {
        final NotificationsHarness harness = NotificationsHarness();
        addTearDown(harness.dispose);
        final List<NotificationDestination> opened =
            <NotificationDestination>[];
        harness.transport.enqueue(
          notificationPageResponse(
            items: <Map<String, Object?>>[
              notificationFixtureJson(
                id: 'n_1',
                kind: 'friendInvitation',
                summary: 'A friend invitation is waiting.',
                approvalRequestId: null,
              ),
            ],
            unreadCount: 1,
          ),
        );
        await harness.controller.initialize();
        await _pumpReady(tester, _host(harness, onOpenDestination: opened.add));

        harness.transport.enqueue(
          jsonResponse(
            200,
            notificationFixtureJson(
              id: 'n_1',
              kind: 'friendInvitation',
              summary: 'A friend invitation is waiting.',
              approvalRequestId: null,
              read: true,
            ),
          ),
        );
        await _tapVisible(tester, find.byKey(_rowN1));

        expect(opened, isEmpty);
        expect(harness.controller.items.single.readAt, isNotNull);
        expect(find.byKey(_sourceUnavailableBanner), findsOneWidget);
        expect(find.text('Source no longer available'), findsOneWidget);
        expect(
          find.text(
            "That notification's source is no longer available. It's marked "
            'as read.',
          ),
          findsOneWidget,
        );

        await _tapVisible(tester, find.text('Dismiss'));
        expect(find.byKey(_sourceUnavailableBanner), findsNothing);
      },
    );

    testWidgets(
      'load more appends older rows without duplicates and hides when no cursor remains',
      (tester) async {
        final NotificationsHarness harness = NotificationsHarness(pageSize: 1);
        addTearDown(harness.dispose);
        harness.transport.enqueue(
          notificationPageResponse(
            items: <Map<String, Object?>>[
              notificationFixtureJson(
                id: 'n_2',
                createdAt: '2026-12-29T10:00:00.000Z',
              ),
            ],
            unreadCount: 2,
            nextCursor: 'cursor-1',
          ),
        );
        await harness.controller.initialize();
        await _pumpReady(tester, _host(harness));

        harness.transport.enqueue(
          notificationPageResponse(
            items: <Map<String, Object?>>[
              notificationFixtureJson(
                id: 'n_2',
                createdAt: '2026-12-29T10:00:00.000Z',
              ),
              notificationFixtureJson(
                id: 'n_1',
                createdAt: '2026-12-29T09:00:00.000Z',
              ),
            ],
            unreadCount: 2,
          ),
        );
        await _tapVisible(tester, find.byKey(_loadMore));

        expect(
          harness.controller.items.map((Notification item) => item.id),
          <String>['n_2', 'n_1'],
        );
        expect(find.byKey(_loadMore), findsNothing);
        expect(
          harness.transport.requests.last.uri.queryParameters['cursor'],
          'cursor-1',
        );
      },
    );

    testWidgets(
      'offline cached notifications stay readable while opening and marking read are disabled',
      (tester) async {
        final OfflineCache cache = OfflineCache(
          store: InMemoryOfflineCacheStore(),
          clock: () => DateTime.utc(2026, 12, 29, 12),
        );
        await cache.saveReadView(
          key: NotificationsController.cacheKeyFor(NotificationFilter.all),
          payload: notificationPageJson(
            items: <Map<String, Object?>>[notificationFixtureJson(id: 'n_1')],
            unreadCount: 1,
          ),
        );
        final NotificationsHarness harness = NotificationsHarness(
          connection: ConnectionStatus.offline,
          cache: cache,
        );
        addTearDown(harness.dispose);
        final List<NotificationDestination> opened =
            <NotificationDestination>[];
        await harness.controller.initialize();
        await _pumpReady(tester, _host(harness, onOpenDestination: opened.add));

        expect(find.byKey(_offlineBanner), findsOneWidget);
        expect(
          find.textContaining(
            'Reconnect to open a notification or mark it as read',
          ),
          findsOneWidget,
        );
        expect(find.byKey(_rowN1), findsOneWidget);
        expect(
          tester
              .widget<InkWell>(
                find.descendant(
                  of: find.byKey(_rowN1),
                  matching: find.byType(InkWell),
                ),
              )
              .onTap,
          isNull,
        );
        expect(
          tester.widget<TextButton>(find.byKey(_markAllRead)).onPressed,
          isNull,
        );
        expect(
          tester.widget<OutlinedButton>(find.byKey(_enablePush)).onPressed,
          isNull,
        );

        await tester.tap(find.byKey(_rowN1), warnIfMissed: false);
        await tester.tap(find.byKey(_markAllRead), warnIfMissed: false);
        await tester.pump();
        expect(opened, isEmpty);
        expect(harness.transport.requests, isEmpty);
        expect(harness.controller.items.single.readAt, isNull);
      },
    );

    testWidgets(
      'denied push permission shows device-settings guidance, keeps the list, and opens settings callback',
      (tester) async {
        final FakePushGateway push = FakePushGateway(
          requestedPermission: PushPermissionStatus.denied,
        );
        final NotificationsHarness harness = NotificationsHarness(push: push);
        addTearDown(harness.dispose);
        var openedSettings = 0;
        harness.transport.enqueue(
          notificationPageResponse(
            items: <Map<String, Object?>>[notificationFixtureJson(id: 'n_1')],
            unreadCount: 1,
          ),
        );
        await harness.controller.initialize();
        await _pumpReady(
          tester,
          _host(harness, onOpenDeviceSettings: () => openedSettings++),
        );

        await _tapVisible(tester, find.byKey(_enablePush));
        expect(harness.controller.pushState, NotificationPushState.denied);
        expect(find.text('Notifications are off for Envoy'), findsOneWidget);
        expect(
          find.textContaining('Your in-app list is still complete'),
          findsOneWidget,
        );
        expect(find.textContaining('device settings'), findsWidgets);
        expect(find.byKey(_rowN1), findsOneWidget);
        expect(harness.transport.requests, hasLength(1));

        await _tapVisible(tester, find.text('Open device settings'));
        expect(openedSettings, 1);
      },
    );

    testWidgets(
      'push registration failure keeps the list and retries inline to registered',
      (tester) async {
        final NotificationsHarness harness = NotificationsHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueue(
          notificationPageResponse(
            items: <Map<String, Object?>>[notificationFixtureJson(id: 'n_1')],
            unreadCount: 1,
          ),
        );
        await harness.controller.initialize();
        await _pumpReady(tester, _host(harness));

        harness.transport.enqueueJson(
          500,
          body: errorJson(code: 'server_error', message: 'Down.'),
        );
        await _tapVisible(tester, find.byKey(_enablePush));
        expect(harness.controller.pushState, NotificationPushState.error);
        expect(
          find.text("Push notifications couldn't be turned on"),
          findsOneWidget,
        );
        expect(
          find.textContaining('in-app list is still complete'),
          findsOneWidget,
        );
        expect(find.byKey(_rowN1), findsOneWidget);
        expect(harness.controller.deviceRegistration, isNull);

        harness.transport.enqueue(
          jsonResponse(201, deviceRegistrationJson(id: 'dr_1')),
        );
        await _tapVisible(tester, find.text('Try again'));
        expect(harness.controller.pushState, NotificationPushState.registered);
        expect(find.text('Push notifications are on'), findsOneWidget);
        expect(find.byKey(_rowN1), findsOneWidget);
        expect(
          harness.transport.requests.where(
            (CoreHttpRequest r) => r.uri.path == '/v1/devices',
          ),
          hasLength(2),
        );

        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'shows load-more failure inline with retry while keeping rows',
      (tester) async {
        final NotificationsHarness harness = NotificationsHarness(pageSize: 1);
        addTearDown(harness.dispose);
        harness.transport.enqueue(
          notificationPageResponse(
            items: <Map<String, Object?>>[notificationFixtureJson(id: 'n_1')],
            unreadCount: 1,
            nextCursor: 'cursor-1',
          ),
        );
        await harness.controller.initialize();
        await _pumpReady(tester, _host(harness));

        harness.transport.enqueueJson(
          500,
          body: errorJson(code: 'server_error', message: 'Down.'),
        );
        await _tapVisible(tester, find.byKey(_loadMore));
        expect(find.byKey(_rowN1), findsOneWidget);
        expect(find.byKey(_failureBanner), findsOneWidget);
        expect(find.text("Couldn't load older notifications"), findsOneWidget);

        harness.transport.enqueue(
          notificationPageResponse(
            items: <Map<String, Object?>>[
              notificationFixtureJson(
                id: 'n_0',
                createdAt: '2026-12-29T08:00:00.000Z',
              ),
            ],
            unreadCount: 1,
          ),
        );
        await _tapVisible(tester, find.text('Try again'));
        expect(harness.controller.items, hasLength(2));
        expect(find.byKey(_failureBanner), findsNothing);
      },
    );

    testWidgets(
      'reduced motion replaces animated loading progress with a static working indicator',
      (tester) async {
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        final NotificationsHarness harness = NotificationsHarness();
        addTearDown(harness.dispose);
        final Completer<CoreHttpResponse> completer =
            Completer<CoreHttpResponse>();
        harness.transport.handler = (CoreHttpRequest request, int index) =>
            completer.future;

        await tester.pumpWidget(_host(harness));
        await tester.pump();
        await tester.pump();

        expect(
          find.byKey(const ValueKey<String>('notifications-loading')),
          findsOneWidget,
        );
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.byIcon(LucideIcons.hourglass), findsWidgets);
        expect(find.text('Loading notifications'), findsOneWidget);

        completer.complete(
          notificationPageResponse(
            items: const <Map<String, Object?>>[],
            unreadCount: 0,
          ),
        );
        await tester.pumpAndSettle();
      },
    );
  });
}

enum _RenderedState {
  loading,
  empty,
  populatedAll,
  populatedUnread,
  filteredEmpty,
  error,
  offlineCached,
  offlineNoCache,
  pushDenied,
  pushError,
  pushRegistered,
  sourceUnavailable,
  loadMore,
  loadMoreError,
}

class _StateFixture {
  _StateFixture(this.harness, {this.completeLoading});

  final NotificationsHarness harness;
  final VoidCallback? completeLoading;

  Future<void> dispose() => harness.dispose();
}

Future<_StateFixture> _fixtureFor(_RenderedState state) async {
  switch (state) {
    case _RenderedState.loading:
      final NotificationsHarness harness = NotificationsHarness();
      final Completer<CoreHttpResponse> completer =
          Completer<CoreHttpResponse>();
      harness.transport.handler = (CoreHttpRequest request, int index) =>
          completer.future;
      return _StateFixture(
        harness,
        completeLoading: () => completer.complete(
          notificationPageResponse(
            items: const <Map<String, Object?>>[],
            unreadCount: 0,
          ),
        ),
      );
    case _RenderedState.empty:
      final NotificationsHarness harness = NotificationsHarness();
      harness.transport.enqueue(
        notificationPageResponse(
          items: const <Map<String, Object?>>[],
          unreadCount: 0,
        ),
      );
      await harness.controller.initialize();
      return _StateFixture(harness);
    case _RenderedState.populatedAll:
      final NotificationsHarness harness = NotificationsHarness();
      harness.transport.enqueue(
        notificationPageResponse(
          items: <Map<String, Object?>>[
            notificationFixtureJson(
              id: 'n_1',
              summary: 'Approval needed for tomorrow',
              createdAt: '2026-12-29T10:00:00.000Z',
            ),
            notificationFixtureJson(
              id: 'n_2',
              kind: 'friendInvitation',
              summary: 'You received a friend invitation.',
              approvalRequestId: null,
              friendshipId: 'fr_1',
              read: true,
              createdAt: '2026-12-29T09:00:00.000Z',
            ),
          ],
          unreadCount: 1,
        ),
      );
      await harness.controller.initialize();
      return _StateFixture(harness);
    case _RenderedState.populatedUnread:
      final NotificationsHarness harness = NotificationsHarness();
      harness.transport.enqueue(
        notificationPageResponse(
          items: <Map<String, Object?>>[notificationFixtureJson(id: 'n_1')],
          unreadCount: 1,
        ),
      );
      await harness.controller.initialize();
      harness.transport.enqueue(
        notificationPageResponse(
          items: <Map<String, Object?>>[
            notificationFixtureJson(
              id: 'n_1',
              summary: 'Approval needed for tomorrow',
            ),
          ],
          unreadCount: 1,
        ),
      );
      await harness.controller.setFilter(NotificationFilter.unread);
      return _StateFixture(harness);
    case _RenderedState.filteredEmpty:
      final NotificationsHarness harness = NotificationsHarness();
      harness.transport.enqueue(
        notificationPageResponse(
          items: <Map<String, Object?>>[
            notificationFixtureJson(id: 'n_read', read: true),
          ],
          unreadCount: 0,
        ),
      );
      await harness.controller.initialize();
      harness.transport.enqueue(
        notificationPageResponse(
          items: const <Map<String, Object?>>[],
          unreadCount: 0,
        ),
      );
      await harness.controller.setFilter(NotificationFilter.unread);
      return _StateFixture(harness);
    case _RenderedState.error:
      final NotificationsHarness harness = NotificationsHarness();
      harness.transport.enqueueJson(
        500,
        body: errorJson(code: 'server_error', message: 'Down.'),
      );
      await harness.controller.initialize();
      return _StateFixture(harness);
    case _RenderedState.offlineCached:
      final OfflineCache cache = OfflineCache(
        store: InMemoryOfflineCacheStore(),
        clock: () => DateTime.utc(2026, 12, 29, 12),
      );
      await cache.saveReadView(
        key: NotificationsController.cacheKeyFor(NotificationFilter.all),
        payload: notificationPageJson(
          items: <Map<String, Object?>>[notificationFixtureJson(id: 'n_1')],
          unreadCount: 1,
        ),
      );
      final NotificationsHarness harness = NotificationsHarness(
        connection: ConnectionStatus.offline,
        cache: cache,
      );
      await harness.controller.initialize();
      return _StateFixture(harness);
    case _RenderedState.offlineNoCache:
      final NotificationsHarness harness = NotificationsHarness(
        connection: ConnectionStatus.offline,
      );
      await harness.controller.initialize();
      return _StateFixture(harness);
    case _RenderedState.pushDenied:
      final FakePushGateway push = FakePushGateway(
        requestedPermission: PushPermissionStatus.denied,
      );
      final NotificationsHarness harness = NotificationsHarness(push: push);
      harness.transport.enqueue(
        notificationPageResponse(
          items: <Map<String, Object?>>[notificationFixtureJson(id: 'n_1')],
          unreadCount: 1,
        ),
      );
      await harness.controller.initialize();
      await harness.controller.enableNotifications();
      return _StateFixture(harness);
    case _RenderedState.pushError:
      final NotificationsHarness harness = NotificationsHarness();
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
      return _StateFixture(harness);
    case _RenderedState.pushRegistered:
      final NotificationsHarness harness = NotificationsHarness();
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
      return _StateFixture(harness);
    case _RenderedState.sourceUnavailable:
      final NotificationsHarness harness = NotificationsHarness();
      harness.transport.enqueue(
        notificationPageResponse(
          items: <Map<String, Object?>>[
            notificationFixtureJson(
              id: 'n_1',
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
            id: 'n_1',
            kind: 'friendInvitation',
            summary: 'A friend invitation is waiting.',
            approvalRequestId: null,
            read: true,
          ),
        ),
      );
      await harness.controller.openNotification('n_1');
      return _StateFixture(harness);
    case _RenderedState.loadMore:
      final NotificationsHarness harness = NotificationsHarness();
      harness.transport.enqueue(
        notificationPageResponse(
          items: <Map<String, Object?>>[notificationFixtureJson(id: 'n_1')],
          unreadCount: 1,
          nextCursor: 'cursor-1',
        ),
      );
      await harness.controller.initialize();
      return _StateFixture(harness);
    case _RenderedState.loadMoreError:
      final NotificationsHarness harness = NotificationsHarness();
      harness.transport.enqueue(
        notificationPageResponse(
          items: <Map<String, Object?>>[notificationFixtureJson(id: 'n_1')],
          unreadCount: 1,
          nextCursor: 'cursor-1',
        ),
      );
      await harness.controller.initialize();
      harness.transport.enqueueJson(
        500,
        body: errorJson(code: 'server_error', message: 'Down.'),
      );
      await harness.controller.loadMore();
      return _StateFixture(harness);
  }
}
