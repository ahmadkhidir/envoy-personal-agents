import 'dart:async';

import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/friends/friends.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/fake_core_transport.dart';
import 'friends_test_harness.dart';

const List<Size> _targets = <Size>[Size(320, 640), Size(430, 932)];

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

const List<ThemeMode> _modes = <ThemeMode>[ThemeMode.light, ThemeMode.dark];
const List<double> _scales = <double>[1.0, 2.0];

Future<FriendsTestHarness> _buildState(String state) async {
  switch (state) {
    case 'loading':
      final FriendsTestHarness harness = FriendsTestHarness();
      harness.transport.handler = (CoreHttpRequest request, int _) =>
          Completer<CoreHttpResponse>().future;
      return harness;
    case 'empty':
      final FriendsTestHarness harness = FriendsTestHarness();
      await harness.loadInitial();
      return harness;
    case 'error':
      final FriendsTestHarness harness = FriendsTestHarness();
      harness.transport.enqueueJson(500, body: friendsCoreErrorBody(500));
      await harness.controller.initialize();
      return harness;
    case 'offlineCached':
      final FriendsTestHarness online = FriendsTestHarness();
      await online.loadInitial(
        friendships: <Map<String, Object?>>[
          friendshipViewFixture(id: 'fr_active', displayName: 'Zoe'),
          receivedPendingFixture(id: 'fr_received', displayName: 'Riley'),
        ],
        groups: <Map<String, Object?>>[friendGroupViewFixture()],
      );
      await online.dispose();
      final FriendsTestHarness harness = FriendsTestHarness(
        connection: ConnectionStatus.offline,
        cacheStore: online.offlineStore,
      );
      await harness.controller.initialize();
      return harness;
    case 'offlineNoCache':
      final FriendsTestHarness harness = FriendsTestHarness(
        connection: ConnectionStatus.offline,
      );
      await harness.controller.initialize();
      return harness;
    case 'friendships':
      final FriendsTestHarness harness = FriendsTestHarness();
      await harness.loadInitial(
        friendships: <Map<String, Object?>>[
          friendshipViewFixture(id: 'fr_active', displayName: 'Zoe'),
          receivedPendingFixture(id: 'fr_received', displayName: 'Riley'),
          sentPendingFixture(id: 'fr_sent', displayName: 'Sam'),
          blockedByMeFixture(id: 'fr_blocked', displayName: 'Morgan'),
          blockedByOtherFixture(id: 'fr_blocked_other', displayName: 'Casey'),
          friendshipViewFixture(
            id: 'fr_withdrawn',
            displayName: 'Alex',
            status: 'withdrawn',
            aConsent: 'withdrawn',
            bConsent: 'consented',
          ),
        ],
        groups: <Map<String, Object?>>[friendGroupViewFixture()],
      );
      return harness;
    case 'inviteError':
      final FriendsTestHarness harness = FriendsTestHarness();
      await harness.loadInitial();
      harness.controller.setInviteComposerOpen(true);
      harness.controller.updateInviteEmail('missing@example.com');
      harness.transport.enqueueJson(404, body: friendsCoreErrorBody(404));
      await harness.controller.submitInvite();
      return harness;
    case 'consentError':
      final FriendsTestHarness harness = FriendsTestHarness();
      await harness.loadInitial(
        friendships: <Map<String, Object?>>[
          receivedPendingFixture(id: 'fr_received', displayName: 'Riley'),
        ],
      );
      harness.controller.selectConsentChoice(
        'fr_received',
        ConsentChoice.consent,
      );
      harness.transport.enqueueJson(500, body: friendsCoreErrorBody(500));
      await harness.controller.respondToConsent('fr_received');
      return harness;
    case 'filteredEmpty':
      final FriendsTestHarness harness = FriendsTestHarness();
      await harness.loadInitial(
        friendships: <Map<String, Object?>>[
          friendshipViewFixture(id: 'fr_active', displayName: 'Zoe'),
        ],
      );
      harness.controller.selectTab(FriendConnectionsTab.received);
      return harness;
    case 'groupsEmpty':
      final FriendsTestHarness harness = FriendsTestHarness();
      await harness.loadInitial(
        friendships: <Map<String, Object?>>[
          friendshipViewFixture(id: 'fr_active', displayName: 'Zoe'),
        ],
      );
      return harness;
    case 'groupComposer':
      final FriendsTestHarness harness = FriendsTestHarness();
      await harness.loadInitial(
        friendships: <Map<String, Object?>>[
          friendshipViewFixture(id: 'fr_active', displayName: 'Zoe'),
        ],
      );
      harness.controller.startCreateGroup();
      harness.controller.updateGroupName('Weekend crew');
      harness.controller.toggleGroupMember('acc_2', true);
      return harness;
    default:
      throw ArgumentError.value(state, 'state', 'Unknown render state.');
  }
}

String _expectedTextFor(String state) {
  return switch (state) {
    'loading' => 'Loading your friend connections…',
    'empty' => 'No friend connections yet',
    'error' => "We couldn't load your friend connections",
    'offlineCached' =>
      'Showing saved friendships and friend groups. Reconnect to make changes.',
    'offlineNoCache' => 'Reconnect to load your friend connections.',
    'friendships' => 'Active: both consented',
    'inviteError' => "We couldn't send that invitation",
    'consentError' => "We couldn't finish that change",
    'filteredEmpty' => 'No received invitations',
    'groupsEmpty' => 'No friend groups yet',
    'groupComposer' => 'Create friend group',
    _ => 'Friend Connections',
  };
}

void main() {
  testWidgets(
    'every declared Screen 4 state renders at 320 and 430 px portrait, light '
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
        'friendships',
        'inviteError',
        'consentError',
        'filteredEmpty',
        'groupsEmpty',
        'groupComposer',
      ];
      for (final String state in states) {
        final FriendsTestHarness harness = await _buildState(state);
        for (final Size size in _targets) {
          for (final ThemeMode mode in _modes) {
            for (final double scale in _scales) {
              final String reason =
                  '$state @ ${size.width.toInt()}px ${mode.name} x$scale';
              await pumpFriendsSurface(
                tester,
                wrapFriendsWidget(
                  harness,
                  FriendConnectionsScreen(
                    key: ValueKey<String>(
                      'friends-$state-${size.width}-${mode.name}-$scale',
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
              expect(
                find.text('Friend Connections'),
                findsWidgets,
                reason: reason,
              );
            }
          }
        }
        await harness.dispose();
      }
    },
  );

  testWidgets(
    'every declared Screen 4 overlay state renders at 320 and 430 px portrait, '
    'light and dark, with enlarged text without overflow',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const List<String> states = <String>[
        'overflow',
        'blockWithdrawOffline',
        'reportOffline',
        'removeOffline',
        'deleteGroup',
        'resendError',
      ];
      for (final String state in states) {
        for (final Size size in _targets) {
          for (final ThemeMode mode in _modes) {
            for (final double scale in _scales) {
              final String reason =
                  '$state @ ${size.width.toInt()}px ${mode.name} x$scale';
              final FriendsTestHarness harness = FriendsTestHarness();
              if (state == 'resendError') {
                await harness.loadInitial(
                  friendships: <Map<String, Object?>>[
                    sentPendingFixture(id: 'fr_sent', displayName: 'Zoe'),
                  ],
                );
              } else {
                await harness.loadInitial(
                  friendships: <Map<String, Object?>>[
                    friendshipViewFixture(id: 'fr_active', displayName: 'Zoe'),
                  ],
                  groups: state == 'deleteGroup'
                      ? <Map<String, Object?>>[
                          friendGroupViewFixture(id: 'fg_1', name: 'Crew'),
                        ]
                      : const <Map<String, Object?>>[],
                );
              }
              if (state == 'deleteGroup') {
                harness.transport.enqueueJson(
                  200,
                  body: <String, Object?>{
                    'items': <Object?>[
                      policyRuleJson(
                        id: 'pr_1',
                        actionCategory: 'messaging',
                        scopeType: 'friendGroup',
                        scopeFriendGroupId: 'fg_1',
                        effect: 'deny',
                      ),
                    ],
                  },
                );
              }
              if (state == 'blockWithdrawOffline' ||
                  state == 'reportOffline' ||
                  state == 'removeOffline') {
                harness.connectivity.setStatus(ConnectionStatus.offline);
                await tester.pump();
              }
              await pumpFriendsSurface(
                tester,
                wrapFriendsWidget(
                  harness,
                  FriendConnectionsScreen(
                    key: ValueKey<String>(
                      'friends-overlay-$state-${size.width}-${mode.name}-$scale',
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
              await tester.pumpAndSettle();
              final Finder textButton = find.widgetWithText(
                EnvoyTextButton,
                'Delete group',
              );
              final Finder primary = find.widgetWithText(
                EnvoyPrimaryButton,
                'Resend invitation',
              );
              switch (state) {
                case 'resendError':
                  await _tapVisible(
                    tester,
                    find.widgetWithText(
                      EnvoySecondaryButton,
                      'Resend invitation',
                    ),
                  );
                  await tester.enterText(
                    find.byKey(const ValueKey<String>('friends-resend-email')),
                    'missing@example.com',
                  );
                  harness.transport.enqueueJson(
                    404,
                    body: friendsCoreErrorBody(404),
                  );
                  await _tapVisible(tester, primary);
                case 'removeOffline':
                  await _tapVisible(tester, find.byTooltip('Actions for Zoe'));
                  await _tapVisible(tester, find.text('Remove friend'));
                case 'deleteGroup':
                  await _tapVisible(tester, textButton);
                case 'overflow':
                  await _tapVisible(tester, find.byTooltip('Actions for Zoe'));
                case 'blockWithdrawOffline':
                  await _tapVisible(tester, find.byTooltip('Actions for Zoe'));
                  await _tapVisible(
                    tester,
                    find.text('Block or withdraw consent'),
                  );
                case 'reportOffline':
                  await _tapVisible(tester, find.byTooltip('Actions for Zoe'));
                  await _tapVisible(tester, find.text('Report and block'));
              }
              expect(tester.takeException(), isNull, reason: reason);
              final String expected = switch (state) {
                'overflow' => 'Actions for Zoe',
                'blockWithdrawOffline' =>
                  "You're offline. Reconnect to block or withdraw consent.",
                'reportOffline' =>
                  "You're offline. Reconnect to report or block.",
                'removeOffline' =>
                  "You're offline. Reconnect to remove a friend.",
                'deleteGroup' => '• Messaging: Deny',
                'resendError' =>
                  'No account uses that email address. Check the spelling and '
                      'try again.',
                _ => '',
              };
              expect(
                find.textContaining(expected),
                findsWidgets,
                reason: reason,
              );
              await tester.pumpWidget(const SizedBox.shrink());
              await tester.pump();
              await harness.dispose();
            }
          }
        }
      }
    },
  );
}
