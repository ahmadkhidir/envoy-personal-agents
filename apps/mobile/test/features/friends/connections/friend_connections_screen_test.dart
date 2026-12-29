import 'dart:async';

import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/friends/connections/friends_connections.dart';
import 'package:envoy/theme/theme.dart';
import 'package:envoy/widgets/destructive_confirmation.dart';
import 'package:envoy/widgets/route_illustration.dart';
import 'package:envoy/widgets/state_views.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'friend_connections_test_harness.dart';

enum _RenderedState {
  loading,
  empty,
  populated,
  filteredEmpty,
  offline,
  offlineCached,
  error,
}

Widget _host(
  FriendConnectionsHarness harness, {
  Key? key,
  ThemeMode themeMode = ThemeMode.light,
  VoidCallback? onOpenSafetyHelp,
}) {
  return UncontrolledProviderScope(
    container: harness.container,
    child: MaterialApp(
      key: key,
      theme: EnvoyTheme.light(),
      darkTheme: EnvoyTheme.dark(),
      themeMode: themeMode,
      home: FriendConnectionsScreen(onOpenSafetyHelp: onOpenSafetyHelp),
    ),
  );
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
}

Future<void> _enterText(WidgetTester tester, Key key, String value) async {
  final Finder field = find.byKey(key);
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
  await tester.pump();
}

void main() {
  testWidgets(
    'renders every Phase 1 Screen 4 state at narrow, standard, and widest '
    'targets in light and dark modes with enlarged text',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;

      final InMemoryOfflineCacheStore cacheStore = InMemoryOfflineCacheStore();
      final FriendConnectionsHarness donor = FriendConnectionsHarness(
        offlineCache: OfflineCache(store: cacheStore),
      );
      addTearDown(donor.dispose);
      await donor.load(
        friendships: <Map<String, Object?>>[activeFriendView()],
        friendGroups: <Map<String, Object?>>[friendGroupViewJson()],
      );

      for (final _RenderedState state in _RenderedState.values) {
        final FriendConnectionsHarness harness = switch (state) {
          _RenderedState.loading => FriendConnectionsHarness(),
          _RenderedState.empty => FriendConnectionsHarness(),
          _RenderedState.populated => FriendConnectionsHarness(),
          _RenderedState.filteredEmpty => FriendConnectionsHarness(),
          _RenderedState.offline => FriendConnectionsHarness(
            connection: ConnectionStatus.offline,
          ),
          _RenderedState.offlineCached => FriendConnectionsHarness(
            connection: ConnectionStatus.offline,
            offlineCache: OfflineCache(store: cacheStore),
          ),
          _RenderedState.error => FriendConnectionsHarness(),
        };
        addTearDown(harness.dispose);

        final Completer<CoreHttpResponse>? loadingCompleter =
            state == _RenderedState.loading
            ? Completer<CoreHttpResponse>()
            : null;

        switch (state) {
          case _RenderedState.loading:
            DynamicCoreHandler((CoreHttpRequest request) {
              return loadingCompleter!.future;
            }).install(harness.transport);
          case _RenderedState.empty:
            await harness.load();
          case _RenderedState.populated:
            await harness.load(
              friendships: <Map<String, Object?>>[
                receivedPendingView(),
                sentPendingView(),
                activeFriendView(),
                blockedView(),
                blockedView(
                  id: 'fr_blocked_other',
                  name: 'Casey',
                  accountId: 'acc_7',
                  blockedBy: 'acc_7',
                ),
                withdrawnView(),
              ],
              friendGroups: <Map<String, Object?>>[
                friendGroupViewJson(
                  members: <({String accountId, String displayName})>[
                    (accountId: 'acc_4', displayName: 'Alex'),
                  ],
                ),
              ],
            );
          case _RenderedState.filteredEmpty:
            await harness.load(
              friendships: <Map<String, Object?>>[activeFriendView()],
            );
            harness.controller.selectTab(FriendConnectionsTab.sent);
          case _RenderedState.offline:
          case _RenderedState.offlineCached:
            break;
          case _RenderedState.error:
            harness.transport.enqueueJson(
              500,
              body: errorJson(message: 'Server exploded.'),
            );
        }

        final String expectedText = switch (state) {
          _RenderedState.loading => 'Loading friend connections',
          _RenderedState.empty => 'No friend connections yet',
          _RenderedState.populated => 'Consent pending',
          _RenderedState.filteredEmpty => 'No sent invitations waiting',
          _RenderedState.offline => "You're offline",
          _RenderedState.offlineCached => 'Alex',
          _RenderedState.error => "Couldn't load friend connections",
        };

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
              _host(harness,
                key: ValueKey<String>('$state-$mode-$size'),
                themeMode: mode,
              ),
            );
            if (state == _RenderedState.loading) {
              await tester.pump();
            } else {
              await tester.pumpAndSettle();
            }
            expect(
              tester.takeException(),
              isNull,
              reason: '$state $mode at $size',
            );
            if (state == _RenderedState.populated) {
              expect(find.text('Sam'), findsOneWidget);
              expect(find.text('Jordan'), findsOneWidget);
              expect(find.text('Alex'), findsOneWidget);
              expect(find.text('Consent pending'), findsOneWidget);
              expect(find.text('Weekend crew'), findsOneWidget);
            } else if (state == _RenderedState.empty) {
              final EnvoyRouteIllustration illustration = tester
                  .widget<EnvoyRouteIllustration>(
                    find.byType(EnvoyRouteIllustration),
                  );
              expect(
                illustration.illustration,
                RouteIllustration.noFriendConnectionsRoute,
              );
              expect(find.text(expectedText), findsOneWidget);
              expect(find.text('No friend groups yet'), findsOneWidget);
            } else {
              expect(find.text(expectedText), findsWidgets);
            }
            if (state == _RenderedState.offline) {
              expect(find.byType(EnvoyStateView), findsOneWidget);
            }
          }
        }
      }
    },
  );

  testWidgets('empty state invite action validates and sends exact email', (
    tester,
  ) async {
    final FriendConnectionsHarness harness = FriendConnectionsHarness();
    addTearDown(harness.dispose);
    await harness.load();

    await tester.pumpWidget(_host(harness));
    await tester.pumpAndSettle();

    await _tapVisible(
      tester,
      find.widgetWithText(FilledButton, 'Invite a friend'),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('invite-email')), findsOneWidget);

    await _tapVisible(
      tester,
      find.byKey(const ValueKey<String>('invite-submit')),
    );
    await tester.pump();
    expect(find.text("Enter your friend's email address."), findsOneWidget);

    await _enterText(
      tester,
      const ValueKey<String>('invite-email'),
      'not-an-email',
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey<String>('invite-submit')),
    );
    await tester.pump();
    expect(find.text('Enter a valid email address.'), findsOneWidget);

    harness.transport.enqueueJson(
      201,
      body: sentPendingView(name: 'Jordan', accountId: 'acc_3'),
    );
    await _enterText(
      tester,
      const ValueKey<String>('invite-email'),
      'jordan@example.com',
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey<String>('invite-submit')),
    );
    await tester.pumpAndSettle();

    expect(
      requestBodyJson(harness.transport.requests.last)['email'],
      'jordan@example.com',
    );
    expect(find.text('Jordan'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('invite-composer')), findsNothing);
    expect(find.textContaining('Invitation sent to Jordan'), findsOneWidget);
  });

  testWidgets(
    'tabs filter friendships, consent response records only acting owner, '
    'resend opens exact-email sheet, and cancel updates row',
    (tester) async {
      final FriendConnectionsHarness harness = FriendConnectionsHarness();
      addTearDown(harness.dispose);
      await harness.load(
        friendships: <Map<String, Object?>>[
          receivedPendingView(),
          sentPendingView(),
          activeFriendView(),
        ],
      );

      await tester.pumpWidget(_host(harness));
      await tester.pumpAndSettle();
      expect(find.text('Sam'), findsOneWidget);
      expect(find.text('Jordan'), findsOneWidget);
      expect(find.text('Alex'), findsOneWidget);

      await _tapVisible(tester, find.text('Received'));
      await tester.pumpAndSettle();
      expect(find.text('Sam'), findsOneWidget);
      expect(find.text('Jordan'), findsNothing);
      expect(find.text('Alex'), findsNothing);

      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('consent-fr_received-consent')),
      );
      await tester.pump();
      harness.transport.enqueueJson(
        200,
        body: activeFriendView(
          id: 'fr_received',
          name: 'Sam',
          accountId: 'acc_2',
        ),
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('consent-submit-fr_received')),
      );
      await tester.pumpAndSettle();
      expect(
        requestBodyJson(harness.transport.requests.last)['decision'],
        'consent',
      );
      expect(find.text('No received invitations'), findsOneWidget);
      expect(
        harness.controller.friendshipById('fr_sent')!.friendship.status,
        FriendshipStatus.pending,
      );

      await _tapVisible(tester, find.text('All'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('friendship-fr_received')),
          matching: find.text('Active — both consented'),
        ),
        findsOneWidget,
      );

      await _tapVisible(tester, find.text('Sent'));
      await tester.pumpAndSettle();
      expect(find.text('Jordan'), findsOneWidget);
      expect(find.text('Sam'), findsNothing);

      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('resend-invite-fr_sent')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Resend invitation'), findsOneWidget);
      await _enterText(
        tester,
        const ValueKey<String>('resend-email'),
        'jordan@example.com',
      );
      harness.transport.enqueueJson(200, body: sentPendingView());
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('resend-submit')),
      );
      await tester.pumpAndSettle();
      expect(
        requestBodyJson(harness.transport.requests.last)['email'],
        'jordan@example.com',
      );
      expect(find.text('Resend invitation'), findsNothing);

      harness.transport.enqueueJson(
        200,
        body: withdrawnView(id: 'fr_sent', name: 'Jordan', accountId: 'acc_3'),
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('cancel-invite-fr_sent')),
      );
      await tester.pumpAndSettle();
      expect(find.text('No sent invitations waiting'), findsOneWidget);
    },
  );

  testWidgets('resend sheet shows inline error with retry inside the sheet', (
    tester,
  ) async {
    final FriendConnectionsHarness harness = FriendConnectionsHarness();
    addTearDown(harness.dispose);
    await harness.load(friendships: <Map<String, Object?>>[sentPendingView()]);

    await tester.pumpWidget(_host(harness));
    await tester.pumpAndSettle();
    await _tapVisible(
      tester,
      find.byKey(const ValueKey<String>('resend-invite-fr_sent')),
    );
    await tester.pumpAndSettle();
    await _enterText(
      tester,
      const ValueKey<String>('resend-email'),
      'jordan@example.com',
    );
    harness.transport.enqueueJson(
      404,
      body: errorJson(code: 'invite_email_not_found', message: 'No account.'),
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey<String>('resend-submit')),
    );
    await tester.pumpAndSettle();

    final Finder sheet = find.byType(ResendInviteSheet);
    expect(
      find.descendant(
        of: sheet,
        matching: find.textContaining('No account uses that email'),
      ),
      findsOneWidget,
    );
    final Finder retry = find.descendant(
      of: sheet,
      matching: find.text('Try again'),
    );
    expect(retry, findsOneWidget);

    harness.transport.enqueueJson(200, body: sentPendingView());
    await _tapVisible(tester, retry);
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(
      requestBodyJson(harness.transport.requests.last)['email'],
      'jordan@example.com',
    );
  });

  testWidgets(
    'friend groups create, edit, and delete with destructive confirmation '
    'naming every scoped policy rule',
    (tester) async {
      final FriendConnectionsHarness harness = FriendConnectionsHarness(
        scopedPolicyLoader: (String groupId) async => <ScopedPolicyRule>[
          const ScopedPolicyRule(
            id: 'pr_1',
            actionCategory: 'scheduling',
            effect: 'allow',
          ),
          const ScopedPolicyRule(
            id: 'pr_2',
            actionCategory: 'purchases',
            effect: 'approvalRequired',
          ),
        ],
      );
      addTearDown(harness.dispose);
      await harness.load(
        friendships: <Map<String, Object?>>[activeFriendView()],
      );

      await tester.pumpWidget(_host(harness));
      await tester.pumpAndSettle();
      expect(find.text('No friend groups yet'), findsOneWidget);

      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('group-empty-create')),
      );
      await tester.pumpAndSettle();
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('group-save')),
      );
      await tester.pump();
      expect(find.text('Enter a group name.'), findsOneWidget);

      await _enterText(
        tester,
        const ValueKey<String>('group-name-field'),
        'Weekend crew',
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('group-member-acc_4')),
      );
      await tester.pump();
      harness.transport.enqueueJson(
        201,
        body: friendGroupViewJson(
          members: <({String accountId, String displayName})>[
            (accountId: 'acc_4', displayName: 'Alex'),
          ],
        ),
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('group-save')),
      );
      await tester.pumpAndSettle();
      expect(
        requestBodyJson(harness.transport.requests.last)['name'],
        'Weekend crew',
      );
      expect(
        requestBodyJson(harness.transport.requests.last)['memberAccountIds'],
        <String>['acc_4'],
      );
      expect(find.text('Weekend crew'), findsOneWidget);
      expect(find.text('Members: Alex'), findsOneWidget);

      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('group-edit-fg_1')),
      );
      await tester.pumpAndSettle();
      await _enterText(
        tester,
        const ValueKey<String>('group-name-field'),
        'Close friends',
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('group-member-acc_4')),
      );
      harness.transport.enqueueJson(
        200,
        body: friendGroupViewJson(id: 'fg_1', name: 'Close friends'),
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('group-save')),
      );
      await tester.pumpAndSettle();
      expect(harness.transport.requests.last.method, CoreHttpMethod.patch);
      expect(find.text('Close friends'), findsOneWidget);

      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('group-delete-fg_1')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Delete "Close friends"?'), findsOneWidget);
      expect(find.textContaining('Scheduling — Allow'), findsOneWidget);
      expect(
        find.textContaining('Purchases — Approval required'),
        findsOneWidget,
      );
      expect(
        find.textContaining('fall back to the next matching rule or deny'),
        findsOneWidget,
      );

      harness.transport.enqueueJson(500, body: errorJson(message: 'boom'));
      await _tapVisible(
        tester,
        find.widgetWithText(FilledButton, 'Delete friend group'),
      );
      await tester.pumpAndSettle();
      expect(harness.controller.friendGroups, hasLength(1));
      expect(
        find.descendant(
          of: find.byType(EnvoyDestructiveConfirmation),
          matching: find.textContaining('having trouble right now'),
        ),
        findsOneWidget,
      );

      harness.transport.enqueue(CoreHttpResponse(statusCode: 204));
      await _tapVisible(
        tester,
        find.widgetWithText(FilledButton, 'Delete friend group'),
      );
      await tester.pumpAndSettle();
      expect(harness.controller.friendGroups, isEmpty);
      expect(find.textContaining('Deleted friend group'), findsOneWidget);
    },
  );

  testWidgets(
    'row overflow keeps safety actions in sheets; block/withdraw and report '
    'errors retry inline and unblock clears the block',
    (tester) async {
      final FriendConnectionsHarness harness = FriendConnectionsHarness();
      addTearDown(harness.dispose);
      await harness.load(
        friendships: <Map<String, Object?>>[
          activeFriendView(),
          blockedView(id: 'fr_blocked', name: 'Riley', accountId: 'acc_5'),
        ],
      );

      await tester.pumpWidget(_host(harness));
      await tester.pumpAndSettle();
      expect(find.textContaining('Report or block'), findsNothing);

      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('friend-actions-fr_active')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Actions for Alex'), findsOneWidget);
      expect(find.text('Report or block friend'), findsOneWidget);
      expect(find.text('Block or withdraw consent'), findsOneWidget);
      expect(find.text('Remove friend'), findsOneWidget);

      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('friend-overflow-block-withdraw')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BlockOrWithdrawSheet), findsOneWidget);
      harness.transport.enqueueJson(500, body: errorJson(message: 'boom'));
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('block-withdraw-block')),
      );
      await tester.pumpAndSettle();
      final Finder blockSheet = find.byType(BlockOrWithdrawSheet);
      expect(
        find.descendant(
          of: blockSheet,
          matching: find.textContaining('having trouble right now'),
        ),
        findsOneWidget,
      );
      expect(
        harness.controller.friendshipById('fr_active')!.friendship.status,
        FriendshipStatus.active,
      );

      harness.transport.enqueueJson(
        200,
        body: blockedView(id: 'fr_active', name: 'Alex', accountId: 'acc_4'),
      );
      await _tapVisible(
        tester,
        find.descendant(of: blockSheet, matching: find.text('Try again')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BlockOrWithdrawSheet), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('friendship-fr_active')),
          matching: find.text('Blocked by you'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('unblock-fr_active')),
        findsOneWidget,
      );

      harness.transport.enqueueJson(
        200,
        body: friendFriendshipViewJson(
          id: 'fr_active',
          status: 'pending',
          direction: 'sent',
          otherAccountId: 'acc_4',
          otherDisplayName: 'Alex',
          accountAConsent: 'pending',
          accountBConsent: 'pending',
        ),
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('unblock-fr_active')),
      );
      await tester.pumpAndSettle();
      expect(harness.transport.requests.last.method, CoreHttpMethod.delete);
      expect(
        harness.transport.requests.last.uri.path,
        '/v1/friendships/fr_active/block',
      );

      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('friend-actions-fr_active')),
      );
      await tester.pumpAndSettle();
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('friend-overflow-report')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ReportAndBlockSheet), findsOneWidget);
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('report-reason-spam')),
      );
      await tester.pump();
      await _enterText(
        tester,
        const ValueKey<String>('report-details'),
        'Repeated unwanted messages.',
      );
      harness.transport.enqueueJson(500, body: errorJson(message: 'boom'));
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('report-submit')),
      );
      await tester.pumpAndSettle();
      final Finder reportSheet = find.byType(ReportAndBlockSheet);
      expect(
        find.descendant(
          of: reportSheet,
          matching: find.textContaining('having trouble right now'),
        ),
        findsOneWidget,
      );
      harness.transport.enqueueJson(201, body: safetyReportResponseJson());
      await _tapVisible(
        tester,
        find.descendant(of: reportSheet, matching: find.text('Try again')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ReportAndBlockSheet), findsNothing);
      final Map<String, Object?> reportBody = requestBodyJson(
        harness.transport.requests.last,
      );
      expect(reportBody['reportedAccountId'], 'acc_4');
      expect(reportBody['reportedFriendshipId'], 'fr_active');
      expect(reportBody['reasonCode'], 'spam');
      expect(reportBody['descriptionText'], 'Repeated unwanted messages.');
    },
  );

  testWidgets(
    'remove friend destructive confirmation keeps the friendship on failure '
    'and closes after retry succeeds',
    (tester) async {
      final FriendConnectionsHarness harness = FriendConnectionsHarness();
      addTearDown(harness.dispose);
      await harness.load(
        friendships: <Map<String, Object?>>[activeFriendView()],
      );

      await tester.pumpWidget(_host(harness));
      await tester.pumpAndSettle();
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('friend-actions-fr_active')),
      );
      await tester.pumpAndSettle();
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('friend-overflow-remove')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Remove Alex?'), findsOneWidget);

      harness.transport.enqueueJson(500, body: errorJson(message: 'boom'));
      await _tapVisible(
        tester,
        find.widgetWithText(FilledButton, 'Remove friend'),
      );
      await tester.pumpAndSettle();
      expect(
        harness.controller.friendshipById('fr_active')!.friendship.status,
        FriendshipStatus.active,
      );
      expect(
        find.descendant(
          of: find.byType(EnvoyDestructiveConfirmation),
          matching: find.textContaining('having trouble right now'),
        ),
        findsOneWidget,
      );

      harness.transport.enqueueJson(
        200,
        body: withdrawnView(id: 'fr_active', name: 'Alex', accountId: 'acc_4'),
      );
      await _tapVisible(
        tester,
        find.widgetWithText(FilledButton, 'Remove friend'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Remove Alex?'), findsNothing);
      expect(
        harness.controller.friendshipById('fr_active')!.friendship.status,
        FriendshipStatus.withdrawn,
      );
    },
  );

  testWidgets(
    'offline cached view stays readable while invite, consent, group save, '
    'remove and group delete are blocked with stated reasons',
    (tester) async {
      final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
      final FriendConnectionsHarness online = FriendConnectionsHarness(
        offlineCache: OfflineCache(store: store),
      );
      addTearDown(online.dispose);
      await online.load(
        friendships: <Map<String, Object?>>[
          receivedPendingView(),
          activeFriendView(),
          blockedView(id: 'fr_blocked', name: 'Riley', accountId: 'acc_5'),
        ],
        friendGroups: <Map<String, Object?>>[friendGroupViewJson()],
      );

      final FriendConnectionsHarness offline = FriendConnectionsHarness(
        connection: ConnectionStatus.offline,
        offlineCache: OfflineCache(store: store),
        scopedPolicyLoader: (String groupId) async =>
            const <ScopedPolicyRule>[],
      );
      addTearDown(offline.dispose);
      await offline.controller.initialize();

      await tester.pumpWidget(_host(offline));
      await tester.pumpAndSettle();
      expect(find.text('Sam'), findsOneWidget);
      expect(find.text('Alex'), findsOneWidget);
      expect(find.text('Riley'), findsOneWidget);
      expect(find.text("You're offline"), findsOneWidget);

      final Finder consentRadio = find.byKey(
        const ValueKey<String>('consent-fr_received-consent'),
      );
      final RadioListTile<ConsentChoice> radio = tester.widget(consentRadio);
      expect(radio.enabled, isFalse);
      final OutlinedButton resendButton = tester.widget<OutlinedButton>(
        find.byKey(const ValueKey<String>('unblock-fr_blocked')),
      );
      expect(resendButton.onPressed, isNull);

      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('invite-friend-toggle')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining("You're offline"), findsWidgets);
      final FilledButton inviteSubmit = tester.widget<FilledButton>(
        find.descendant(
          of: find.byKey(const ValueKey<String>('invite-submit')),
          matching: find.byType(FilledButton),
        ),
      );
      expect(inviteSubmit.onPressed, isNull);

      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('friend-actions-fr_active')),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining("You're offline. Reconnect to make this change"),
        findsOneWidget,
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('friend-overflow-remove')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Remove Alex?'), findsOneWidget);
      final FilledButton removeConfirm = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Remove friend'),
      );
      expect(removeConfirm.onPressed, isNull);
      await _tapVisible(tester, find.text('Cancel'));
      await tester.pumpAndSettle();

      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('group-delete-fg_1')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('No policy rules are scoped'), findsOneWidget);
      final FilledButton deleteConfirm = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Delete friend group'),
      );
      expect(deleteConfirm.onPressed, isNull);
      expect(offline.transport.requests, isEmpty);
    },
  );

  testWidgets('initial load error shows inline retry and recovers', (
    tester,
  ) async {
    final FriendConnectionsHarness harness = FriendConnectionsHarness();
    addTearDown(harness.dispose);
    harness.transport.enqueueJson(500, body: errorJson(message: 'boom'));

    await tester.pumpWidget(_host(harness));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't load friend connections"), findsOneWidget);
    expect(find.byType(EnvoyStateView), findsOneWidget);

    harness.queueInitialLoad();
    await _tapVisible(tester, find.text('Try again'));
    await tester.pumpAndSettle();
    expect(harness.controller.hasLoaded, isTrue);
    expect(find.text('No friend connections yet'), findsOneWidget);
  });

  testWidgets('reduced motion replaces the working progress loop with a static '
      'indicator and controls keep minimum touch targets', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final FriendConnectionsHarness harness = FriendConnectionsHarness();
    addTearDown(harness.dispose);
    await harness.load(
      friendships: <Map<String, Object?>>[receivedPendingView()],
    );
    final Completer<CoreHttpResponse> consentCompleter =
        Completer<CoreHttpResponse>();
    DynamicCoreHandler((CoreHttpRequest request) {
      return consentCompleter.future;
    }).install(harness.transport);

    await tester.pumpWidget(_host(harness));
    await tester.pumpAndSettle();
    await _tapVisible(
      tester,
      find.byKey(const ValueKey<String>('consent-fr_received-consent')),
    );
    await tester.pump();
    await _tapVisible(
      tester,
      find.byKey(const ValueKey<String>('consent-submit-fr_received')),
    );
    await tester.pump();
    expect(find.text('Saving consent…'), findsOneWidget);
    expect(find.byIcon(LucideIcons.hourglass), findsWidgets);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    final Size overflowSize = tester.getSize(
      find.byKey(const ValueKey<String>('friend-actions-fr_received')),
    );
    expect(overflowSize.width, greaterThanOrEqualTo(44));
    expect(overflowSize.height, greaterThanOrEqualTo(44));
    final Size inviteSize = tester.getSize(
      find.byKey(const ValueKey<String>('invite-friend-toggle')),
    );
    expect(inviteSize.height, greaterThanOrEqualTo(44));

    consentCompleter.complete(
      jsonResponse(
        200,
        activeFriendView(id: 'fr_received', name: 'Sam', accountId: 'acc_2'),
      ),
    );
    await tester.pumpAndSettle();
  });

  testWidgets('safety link opens Safety & Help through callback or route', (
    tester,
  ) async {
    final FriendConnectionsHarness harness = FriendConnectionsHarness();
    addTearDown(harness.dispose);
    await harness.load();
    var opened = 0;
    await tester.pumpWidget(
      _host(harness, onOpenSafetyHelp: () => opened++),
    );
    await tester.pumpAndSettle();
    await _tapVisible(
      tester,
      find.byKey(const ValueKey<String>('open-safety-help')),
    );
    expect(opened, 1);
  });
}
