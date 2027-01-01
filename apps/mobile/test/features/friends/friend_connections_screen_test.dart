import 'dart:async';

import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/friends/friends.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/fake_core_transport.dart';
import 'friends_test_harness.dart';

const Size _defaultSurface = Size(430, 932);

Future<void> _pumpScreen(
  WidgetTester tester,
  FriendsTestHarness harness, {
  Key? key,
  ValueChanged<String>? onNavigate,
  Size size = _defaultSurface,
  bool settle = true,
  ThemeMode themeMode = ThemeMode.light,
  double textScale = 1.0,
  bool disableAnimations = true,
}) async {
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await pumpFriendsSurface(
    tester,
    wrapFriendsWidget(
      harness,
      FriendConnectionsScreen(
        key: key,
        controller: harness.controller,
        onNavigate: onNavigate,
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

Finder _primaryButton(String label) =>
    find.widgetWithText(EnvoyPrimaryButton, label);

Finder _secondaryButton(String label) =>
    find.widgetWithText(EnvoySecondaryButton, label);

Finder _textButton(String label) => find.widgetWithText(EnvoyTextButton, label);

Finder _destructiveButton(String label) =>
    find.widgetWithText(EnvoyDestructiveButton, label);

Finder _rawTextButton(String label) => find.widgetWithText(TextButton, label);

Finder _dialogTextButton(String label) => find.descendant(
  of: find.byType(AlertDialog),
  matching: find.widgetWithText(TextButton, label),
);

void main() {
  group('Screen 4 Friend Connections /friends (FEAT-002, FEAT-011, C-019–C-024, '
      'C-054)', () {
    testWidgets(
      'renders the navigation shell, friendship list, consent states, friend '
      'groups, and navigates Safety & Help and shell destinations',
      (WidgetTester tester) async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          friendships: <Map<String, Object?>>[
            friendshipViewFixture(id: 'fr_active', displayName: 'Zoe'),
            receivedPendingFixture(id: 'fr_received', displayName: 'Riley'),
            sentPendingFixture(id: 'fr_sent', displayName: 'Sam'),
            blockedByMeFixture(id: 'fr_blocked', displayName: 'Morgan'),
            blockedByOtherFixture(id: 'fr_blocked_other', displayName: 'Casey'),
          ],
          groups: <Map<String, Object?>>[friendGroupViewFixture()],
        );
        final List<String> navigated = <String>[];
        final SemanticsHandle semantics = tester.ensureSemantics();
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        expect(find.text('Friend Connections'), findsOneWidget);
        expect(_secondaryButton('Invite a friend'), findsOneWidget);
        expect(_textButton('Safety & Help'), findsOneWidget);
        expect(find.text('Consent pending'), findsOneWidget);
        expect(
          find.text(
            '1 invitation is waiting for the other owner to consent before '
            'personal agents can connect.',
          ),
          findsOneWidget,
        );
        expect(find.text('Zoe'), findsOneWidget);
        expect(find.text('Riley'), findsOneWidget);
        expect(find.text('Sam'), findsOneWidget);
        expect(find.text('Morgan'), findsOneWidget);
        expect(find.text('Casey'), findsOneWidget);
        expect(find.text('Active: both consented'), findsWidgets);
        expect(find.text('Awaiting your response'), findsOneWidget);
        expect(find.text('Waiting for Sam'), findsOneWidget);
        expect(find.text('Blocked by you'), findsOneWidget);
        expect(find.text('Blocked'), findsOneWidget);
        expect(find.text("Riley's consent"), findsOneWidget);
        expect(find.text('Consent response'), findsOneWidget);
        expect(find.text('Accept'), findsOneWidget);
        expect(find.text('Decline'), findsOneWidget);
        expect(find.text('Withdraw'), findsOneWidget);
        expect(
          find.text('Only the owner who blocked can unblock this connection.'),
          findsOneWidget,
        );
        expect(find.byTooltip('Actions for Zoe'), findsOneWidget);
        expect(find.text('Friend groups'), findsOneWidget);
        expect(find.text('Weekend crew'), findsOneWidget);
        expect(find.text('Members: Sam'), findsOneWidget);

        await _tap(tester, _textButton('Safety & Help'));
        expect(navigated.last, AppRoutes.safetyHelp);

        final Map<String, String> destinations = <String, String>{
          'Owner Sessions': AppRoutes.ownerSessions,
          'Friend Connections': AppRoutes.friendConnections,
          'Approvals': AppRoutes.approvals,
          'Action Log': AppRoutes.actionLog,
          'Notifications': AppRoutes.notifications,
          'Settings': AppRoutes.settings,
        };
        for (final MapEntry<String, String> entry in destinations.entries) {
          await _tap(tester, find.byTooltip('Open navigation menu'));
          await _settle(tester);
          await _tap(
            tester,
            find.descendant(
              of: find.byType(Drawer),
              matching: find.text(entry.key),
            ),
          );
          await _settle(tester);
          expect(navigated.last, entry.value);
        }
        semantics.dispose();
      },
    );

    testWidgets(
      'empty state shows the route illustration and invite action; inviting '
      'by exact email adds the pending friendship and feedback',
      (WidgetTester tester) async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();
        final SemanticsHandle semantics = tester.ensureSemantics();
        await _pumpScreen(tester, harness);

        expect(find.text('No friend connections yet'), findsOneWidget);
        expect(
          find.text(
            'Personal agents connect only after both owners consent. Invite '
            'a friend by the exact email they use for Envoy.',
          ),
          findsOneWidget,
        );
        expect(
          find.byWidgetPredicate(
            (Widget widget) =>
                widget is Semantics &&
                widget.properties.label ==
                    'Two personal agents waiting for mutual consent, pointing '
                        'toward inviting a friend.',
          ),
          findsOneWidget,
        );
        expect(find.text('No friend groups yet'), findsOneWidget);
        expect(_secondaryButton('Create a friend group'), findsOneWidget);

        await _tap(tester, _primaryButton('Invite a friend'));
        await _settle(tester);
        expect(
          find.byKey(const ValueKey<String>('friends-invite-composer')),
          findsOneWidget,
        );
        expect(find.text('Invite a friend'), findsWidgets);

        harness.transport.enqueueJson(
          201,
          body: sentPendingFixture(id: 'fr_new', displayName: 'Sam'),
        );
        await tester.enterText(
          find.byKey(const ValueKey<String>('friends-invite-email')),
          'sam@example.com',
        );
        await _tap(tester, _primaryButton('Send invitation'));
        await _settle(tester);

        expect(
          find.byKey(const ValueKey<String>('friends-invite-composer')),
          findsNothing,
        );
        expect(find.text('Sam'), findsOneWidget);
        expect(find.text('Waiting for Sam'), findsOneWidget);
        expect(
          find.text(
            'Invitation sent to Sam. They need to consent before personal '
            'agents can connect.',
          ),
          findsOneWidget,
        );
        semantics.dispose();
      },
    );

    testWidgets(
      'invite validation, 404 no-account error, and inline retry with no '
      'friendship created until success',
      (WidgetTester tester) async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();
        await _pumpScreen(tester, harness);

        await _tap(tester, _secondaryButton('Invite a friend'));
        await _settle(tester);
        final Finder emailField = find.byKey(
          const ValueKey<String>('friends-invite-email'),
        );

        await _tap(tester, _primaryButton('Send invitation'));
        await _settle(tester);
        expect(find.text("Enter your friend's email address."), findsWidgets);

        await tester.enterText(emailField, 'not-an-email');
        await _tap(tester, _primaryButton('Send invitation'));
        await _settle(tester);
        expect(find.text('Enter a valid email address.'), findsWidgets);
        expect(harness.controller.allFriendships, isEmpty);

        harness.transport.enqueueJson(404, body: friendsCoreErrorBody(404));
        await tester.enterText(emailField, 'missing@example.com');
        await _tap(tester, _primaryButton('Send invitation'));
        await _settle(tester);

        expect(harness.controller.allFriendships, isEmpty);
        expect(find.text('We couldn’t send that invitation'), findsNothing);
        expect(find.text("We couldn't send that invitation"), findsOneWidget);
        expect(
          find.text(
            'No account uses that email address. Check the spelling and try '
            'again.',
          ),
          findsOneWidget,
        );
        expect(_rawTextButton('Retry'), findsOneWidget);

        harness.transport.enqueueJson(
          201,
          body: sentPendingFixture(id: 'fr_new', displayName: 'Sam'),
        );
        await _tap(tester, _rawTextButton('Retry'));
        await _settle(tester);
        expect(harness.controller.allFriendships, hasLength(1));
        expect(find.text('Sam'), findsOneWidget);
      },
    );

    testWidgets(
      'all, received, and sent views filter the friendship list and show '
      'filtered-empty with a way back to all',
      (WidgetTester tester) async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          friendships: <Map<String, Object?>>[
            friendshipViewFixture(id: 'fr_active', displayName: 'Zoe'),
            receivedPendingFixture(id: 'fr_received', displayName: 'Riley'),
          ],
        );
        await _pumpScreen(tester, harness);

        expect(find.text('Zoe'), findsOneWidget);
        expect(find.text('Riley'), findsOneWidget);

        await _tap(tester, find.text('Received'));
        await _settle(tester);
        expect(find.text('Riley'), findsOneWidget);
        expect(find.text('Zoe'), findsNothing);

        await _tap(tester, find.text('Sent'));
        await _settle(tester);
        expect(find.text('No sent invitations waiting'), findsOneWidget);
        expect(
          find.text(
            "Pending invitations you send appear here until they're answered.",
          ),
          findsOneWidget,
        );
        expect(_secondaryButton('View all connections'), findsOneWidget);

        await _tap(tester, _secondaryButton('View all connections'));
        await _settle(tester);
        expect(find.text('Zoe'), findsOneWidget);
        expect(find.text('Riley'), findsOneWidget);
      },
    );

    testWidgets(
      'received invitation consent accept submits C-020 with submitting '
      'disabled and no optimistic consent, then updates after response',
      (WidgetTester tester) async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          friendships: <Map<String, Object?>>[
            receivedPendingFixture(id: 'fr_received', displayName: 'Riley'),
          ],
        );
        await _pumpScreen(tester, harness);

        await _tap(
          tester,
          find.byKey(
            const ValueKey<String>('friends-consent-fr_received-consent'),
          ),
        );
        await _settle(tester);
        final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
        harness.transport.handler = (CoreHttpRequest request, int _) =>
            gate.future;
        await _tap(tester, _primaryButton('Save consent response'));
        await _settle(tester);

        expect(find.text('Working'), findsOneWidget);
        expect(harness.controller.isFriendBusy('fr_received'), isTrue);
        expect(find.text('Awaiting your response'), findsOneWidget);
        expect(
          harness.controller.ownConsent(
            harness.controller.friendshipById('fr_received')!,
          ),
          ConsentStatus.pending,
        );
        final int requestsWhilePending = harness.transport.requests.length;
        await _tap(tester, _primaryButton('Save consent response'));
        expect(harness.transport.requests, hasLength(requestsWhilePending));

        gate.complete(
          friendshipsJsonResponse(
            200,
            friendshipViewFixture(
              id: 'fr_received',
              displayName: 'Riley',
              direction: 'received',
              status: 'active',
              accountAId: 'acc_2',
              accountBId: 'acc_1',
            ),
          ),
        );
        await _settle(tester);
        expect(find.text('Active: both consented'), findsOneWidget);
        expect(
          find.text(
            'You and Riley both consented. Personal agents can connect.',
          ),
          findsOneWidget,
        );
        harness.transport.handler = null;
      },
    );

    testWidgets(
      'consent decline and withdraw choices send the selected decision',
      (WidgetTester tester) async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          friendships: <Map<String, Object?>>[
            receivedPendingFixture(id: 'fr_received', displayName: 'Riley'),
          ],
        );
        await _pumpScreen(tester, harness);
        await _tap(
          tester,
          find.byKey(
            const ValueKey<String>('friends-consent-fr_received-decline'),
          ),
        );
        await _settle(tester);
        harness.transport.enqueueJson(
          200,
          body: friendshipViewFixture(
            id: 'fr_received',
            displayName: 'Riley',
            direction: 'received',
            status: 'withdrawn',
            accountAId: 'acc_2',
            accountBId: 'acc_1',
            aConsent: 'consented',
            bConsent: 'declined',
          ),
        );
        await _tap(tester, _primaryButton('Save consent response'));
        await _settle(tester);
        expect(jsonBodyOf(harness.transport.requests.last), <String, Object?>{
          'decision': 'decline',
        });
        expect(find.text('Withdrawn'), findsWidgets);
        expect(
          find.text(
            'This connection ended. Invite Riley again by exact '
            'email to start over.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'consent error shows an inline error with retry and preserves the '
      'invitation until the retry succeeds',
      (WidgetTester tester) async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          friendships: <Map<String, Object?>>[
            receivedPendingFixture(id: 'fr_received', displayName: 'Riley'),
          ],
        );
        await _pumpScreen(tester, harness);
        await _tap(
          tester,
          find.byKey(
            const ValueKey<String>('friends-consent-fr_received-consent'),
          ),
        );
        await _settle(tester);
        harness.transport.enqueueJson(500, body: friendsCoreErrorBody(500));
        await _tap(tester, _primaryButton('Save consent response'));
        await _settle(tester);

        expect(find.text("We couldn't finish that change"), findsOneWidget);
        expect(
          find.text(
            'Envoy is having trouble right now. Try again in a moment.',
          ),
          findsOneWidget,
        );
        expect(find.text('Awaiting your response'), findsOneWidget);
        expect(_rawTextButton('Retry'), findsOneWidget);

        harness.transport.enqueueJson(
          200,
          body: friendshipViewFixture(
            id: 'fr_received',
            displayName: 'Riley',
            direction: 'received',
            status: 'active',
            accountAId: 'acc_2',
            accountBId: 'acc_1',
          ),
        );
        await _tap(tester, _rawTextButton('Retry'));
        await _settle(tester);
        expect(find.text("We couldn't finish that change"), findsNothing);
        expect(find.text('Active: both consented'), findsOneWidget);
      },
    );

    testWidgets(
      'sent invitation cancel uses C-021 and resend sheet posts the exact '
      'email with inline error and retry',
      (WidgetTester tester) async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          friendships: <Map<String, Object?>>[
            sentPendingFixture(id: 'fr_sent', displayName: 'Sam'),
          ],
        );
        await _pumpScreen(tester, harness);

        expect(find.text('Waiting for Sam to consent'), findsOneWidget);
        await _tap(tester, _secondaryButton('Resend invitation'));
        await _settle(tester);
        expect(find.text('Resend invitation'), findsWidgets);
        expect(
          find.text(
            'Enter the exact email address you invited for Sam. Envoy uses '
            'it to find the same account and send the invitation again.',
          ),
          findsOneWidget,
        );
        harness.transport.enqueueJson(404, body: friendsCoreErrorBody(404));
        await tester.enterText(
          find.byKey(const ValueKey<String>('friends-resend-email')),
          'missing@example.com',
        );
        await _tap(tester, _primaryButton('Resend invitation'));
        await _settle(tester);
        expect(
          find.text(
            'No account uses that email address. Check the spelling and try '
            'again.',
          ),
          findsOneWidget,
        );

        harness.transport.enqueueJson(
          200,
          body: sentPendingFixture(id: 'fr_sent', displayName: 'Sam'),
        );
        await _tap(tester, _rawTextButton('Retry'));
        await _settle(tester);
        expect(find.text('Waiting for Sam to consent'), findsOneWidget);
        expect(find.text('Invitation resent to Sam.'), findsOneWidget);
        expect(jsonBodyOf(harness.transport.requests.last), <String, Object?>{
          'email': 'missing@example.com',
        });

        harness.transport.enqueueJson(
          200,
          body: friendshipViewFixture(
            id: 'fr_sent',
            displayName: 'Sam',
            status: 'withdrawn',
            aConsent: 'withdrawn',
            bConsent: 'pending',
          ),
        );
        await _tap(tester, _secondaryButton('Cancel invitation'));
        await _settle(tester);
        expect(find.text('Withdrawn'), findsWidgets);
        expect(find.text('Invitation for Sam canceled.'), findsOneWidget);
      },
    );

    testWidgets(
      'overflow sheet keeps safety actions in the sheet; remove friend '
      'confirmation shows error retry, blocks offline, and removes on success',
      (WidgetTester tester) async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          friendships: <Map<String, Object?>>[
            friendshipViewFixture(id: 'fr_active', displayName: 'Zoe'),
          ],
        );
        await _pumpScreen(tester, harness);

        await _tap(tester, find.byTooltip('Actions for Zoe'));
        await _settle(tester);
        expect(find.text('Actions for Zoe'), findsOneWidget);
        expect(find.text('Remove friend'), findsOneWidget);
        expect(find.text('Block or withdraw consent'), findsOneWidget);
        expect(find.text('Report and block'), findsOneWidget);

        await _tap(tester, find.text('Remove friend'));
        await _settle(tester);
        expect(find.text('Remove Zoe?'), findsOneWidget);
        expect(
          find.text(
            'This stops future personal agent contact between you and Zoe.',
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            'To connect again later, you will both need to consent again.',
          ),
          findsOneWidget,
        );

        harness.transport.enqueueJson(500, body: friendsCoreErrorBody(500));
        await _tap(tester, _destructiveButton('Remove friend'));
        await _settle(tester);
        expect(find.text("We couldn't remove Zoe. Try again."), findsOneWidget);
        expect(find.text('Remove Zoe?'), findsOneWidget);
        expect(
          harness.controller.allFriendships.single.friendship.status,
          FriendshipStatus.active,
        );

        harness.transport.enqueueJson(
          200,
          body: friendshipViewFixture(
            id: 'fr_active',
            displayName: 'Zoe',
            status: 'withdrawn',
            aConsent: 'withdrawn',
            bConsent: 'consented',
          ),
        );
        await _tap(tester, _dialogTextButton('Retry'));
        await _settle(tester);
        expect(find.text('Remove Zoe?'), findsNothing);
        expect(find.text('Withdrawn'), findsWidgets);
        expect(
          find.text('Removed Zoe. Personal agent contact is stopped.'),
          findsOneWidget,
        );

        harness.connectivity.setStatus(ConnectionStatus.offline);
        await tester.pump();
        final int requests = harness.transport.requests.length;
        await _tap(tester, find.byTooltip('Actions for Zoe'));
        await _settle(tester);
        expect(
          find.text(
            'Inviting friends, changing consent, blocking, reporting, and '
            'managing groups are unavailable until you reconnect.',
          ),
          findsWidgets,
        );
        await _tap(tester, find.text('Cancel'));
        await _settle(tester);
        expect(harness.transport.requests, hasLength(requests));
      },
    );

    testWidgets(
      'block or withdraw overlay has loading, error retry, offline disabled, '
      'and updates the row only after confirmation',
      (WidgetTester tester) async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          friendships: <Map<String, Object?>>[
            friendshipViewFixture(id: 'fr_active', displayName: 'Zoe'),
          ],
        );
        await _pumpScreen(tester, harness);
        await _tap(tester, find.byTooltip('Actions for Zoe'));
        await _settle(tester);
        await _tap(tester, find.text('Block or withdraw consent'));
        await _settle(tester);
        expect(find.text('Block or withdraw consent'), findsOneWidget);
        expect(
          find.text(
            'Blocking stops all personal agent contact with Zoe right away. '
            'Withdrawing consent stops future personal agent contact until '
            'you and Zoe both consent again.',
          ),
          findsOneWidget,
        );
        expect(_destructiveButton('Block Zoe'), findsOneWidget);
        expect(_secondaryButton('Withdraw consent'), findsOneWidget);

        final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
        harness.transport.handler = (CoreHttpRequest request, int _) =>
            gate.future;
        await _tap(tester, _destructiveButton('Block Zoe'));
        await _settle(tester);
        expect(find.text('Blocking Zoe…'), findsOneWidget);
        final EnvoyDestructiveButton blockButton = tester
            .widget<EnvoyDestructiveButton>(_destructiveButton('Block Zoe'));
        expect(blockButton.onPressed, isNull);
        expect(
          tester
              .widget<EnvoySecondaryButton>(
                _secondaryButton('Withdraw consent'),
              )
              .onPressed,
          isNull,
        );
        final int requests = harness.transport.requests.length;
        await tester.tap(_destructiveButton('Block Zoe'));
        await tester.pump();
        expect(harness.transport.requests, hasLength(requests));

        harness.transport.handler = null;
        gate.complete(
          CoreHttpResponse(
            statusCode: 500,
            headers: const <String, String>{},
            body: '{"code":"failed","message":"failed"}',
          ),
        );
        await _settle(tester);
        expect(find.text('Blocking Zoe…'), findsNothing);
        expect(find.text("We couldn't finish that change"), findsOneWidget);

        harness.transport.handler = null;
        harness.transport.enqueueJson(500, body: friendsCoreErrorBody(500));
        await _tap(tester, _secondaryButton('Withdraw consent'));
        await _settle(tester);
        expect(find.text("We couldn't finish that change"), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);

        harness.transport.enqueueJson(
          200,
          body: friendshipViewFixture(
            id: 'fr_active',
            displayName: 'Zoe',
            status: 'withdrawn',
            aConsent: 'withdrawn',
            bConsent: 'consented',
          ),
        );
        await _tap(tester, _rawTextButton('Retry'));
        await _settle(tester);
        expect(find.text('Block or withdraw consent'), findsNothing);
        expect(find.text('Withdrawn'), findsWidgets);
        expect(
          find.text(
            'Consent withdrawn. Personal agent contact with Zoe is stopped.',
          ),
          findsOneWidget,
        );

        await harness.controller.initialize();
        harness.connectivity.setStatus(ConnectionStatus.offline);
        await tester.pump();
        await _tap(tester, find.byTooltip('Actions for Zoe'));
        await _settle(tester);
        await _tap(tester, find.text('Block or withdraw consent'));
        await _settle(tester);
        expect(
          find.text("You're offline. Reconnect to block or withdraw consent."),
          findsOneWidget,
        );
        expect(
          tester
              .widget<EnvoyDestructiveButton>(_destructiveButton('Block Zoe'))
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widget<EnvoySecondaryButton>(
                _secondaryButton('Withdraw consent'),
              )
              .onPressed,
          isNull,
        );
        expect(
          harness.transport.requests.last.uri.path,
          isNot('/v1/friendships/fr_active/block'),
        );
      },
    );

    testWidgets(
      'report and block overlay collects reason and description, posts C-054, '
      'handles loading, error retry, and offline disabled',
      (WidgetTester tester) async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          friendships: <Map<String, Object?>>[
            friendshipViewFixture(id: 'fr_active', displayName: 'Zoe'),
          ],
        );
        await _pumpScreen(tester, harness);

        await _tap(tester, find.byTooltip('Actions for Zoe'));
        await _settle(tester);
        await _tap(tester, find.text('Report and block'));
        await _settle(tester);
        expect(find.text('Report and block Zoe'), findsOneWidget);
        expect(
          find.text(
            "Reports go to Envoy's trust and safety team and are handled for "
            'this connection only. Blocking stops personal agent contact '
            'with Zoe right away.',
          ),
          findsOneWidget,
        );
        expect(find.text('What happened?'), findsOneWidget);
        expect(find.text('Impersonation'), findsOneWidget);
        expect(find.text('Unwanted contact'), findsOneWidget);
        expect(find.text('Harmful content'), findsOneWidget);
        expect(find.text('Spam'), findsOneWidget);
        expect(find.text('Something else'), findsOneWidget);

        await _tap(
          tester,
          find.byKey(const ValueKey<String>('friends-report-reason-spam')),
        );
        await _settle(tester);
        await tester.enterText(
          find.byKey(const ValueKey<String>('friends-report-details')),
          '  repeated unwanted messages  ',
        );
        final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
        harness.transport.handler = (CoreHttpRequest request, int _) =>
            gate.future;
        await _tap(tester, _primaryButton('Submit report'));
        await _settle(tester);
        expect(find.text('Submitting your report…'), findsOneWidget);
        expect(harness.transport.requests.length, 3);
        await tester.tap(_primaryButton('Submit report'));
        await tester.pump();
        expect(harness.transport.requests.length, 3);

        harness.transport.handler = null;
        gate.complete(
          CoreHttpResponse(
            statusCode: 500,
            headers: const <String, String>{},
            body: '{"code":"failed","message":"failed"}',
          ),
        );
        await _settle(tester);
        expect(find.text("We couldn't finish that change"), findsOneWidget);
        expect(_rawTextButton('Retry'), findsOneWidget);

        harness.transport.enqueueJson(201, body: safetyReportJson());
        await _tap(tester, _rawTextButton('Retry'));
        await _settle(tester);
        expect(find.text('Report and block Zoe'), findsNothing);
        expect(
          find.text("Report submitted. Envoy's safety team will review it."),
          findsOneWidget,
        );
        final Map<String, Object?> body = jsonBodyOf(
          harness.transport.requests.last,
        );
        expect(body['reportedAccountId'], 'acc_2');
        expect(body['reportedFriendshipId'], 'fr_active');
        expect(body['reasonCode'], 'spam');
        expect(body['descriptionText'], 'repeated unwanted messages');

        harness.connectivity.setStatus(ConnectionStatus.offline);
        await tester.pump();
        await _tap(tester, find.byTooltip('Actions for Zoe'));
        await _settle(tester);
        await _tap(tester, find.text('Report and block'));
        await _settle(tester);
        expect(
          find.text("You're offline. Reconnect to report or block."),
          findsOneWidget,
        );
        expect(
          tester
              .widget<EnvoyPrimaryButton>(_primaryButton('Submit report'))
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widget<EnvoyDestructiveButton>(_destructiveButton('Block Zoe'))
              .onPressed,
          isNull,
        );
      },
    );

    testWidgets(
      'unblock uses C-022, reports failure inline, and updates after success',
      (WidgetTester tester) async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          friendships: <Map<String, Object?>>[
            blockedByMeFixture(id: 'fr_blocked', displayName: 'Morgan'),
          ],
        );
        await _pumpScreen(tester, harness);
        expect(find.text('Blocked by you'), findsOneWidget);
        harness.transport.enqueueJson(500, body: friendsCoreErrorBody(500));
        await _tap(tester, _secondaryButton('Unblock Morgan'));
        await _settle(tester);
        expect(find.text("We couldn't finish that change"), findsOneWidget);
        expect(find.text('Blocked by you'), findsOneWidget);

        harness.transport.enqueueJson(
          200,
          body: friendshipViewFixture(
            id: 'fr_blocked',
            displayName: 'Morgan',
            otherId: 'acc_3',
            status: 'pending',
            accountAId: 'acc_1',
            accountBId: 'acc_3',
            aConsent: 'pending',
            bConsent: 'pending',
          ),
        );
        await _tap(tester, _rawTextButton('Retry'));
        await _settle(tester);
        expect(find.text('Blocked by you'), findsNothing);
        expect(
          find.text(
            'Unblocked Morgan. Both of you need to consent again before '
            'personal agents can connect.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'friend groups: empty prompt, create with name validation and members, '
      'update, and delete confirmation naming each scoped policy rule',
      (WidgetTester tester) async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          friendships: <Map<String, Object?>>[
            friendshipViewFixture(id: 'fr_active', displayName: 'Zoe'),
          ],
        );
        await _pumpScreen(tester, harness);

        expect(find.text('No friend groups yet'), findsOneWidget);
        expect(
          find.text(
            'Create a first friend group from friends who have both '
            'consented to personal agent contact.',
          ),
          findsOneWidget,
        );
        expect(_secondaryButton('Create a friend group'), findsOneWidget);

        await _tap(tester, _secondaryButton('Create a friend group'));
        await _settle(tester);
        expect(find.text('Create friend group'), findsOneWidget);
        expect(find.text('Zoe'), findsWidgets);
        await _tap(tester, _primaryButton('Save friend group'));
        await _settle(tester);
        expect(find.text('Enter a group name.'), findsOneWidget);

        await tester.enterText(
          find.byKey(const ValueKey<String>('friends-group-name')),
          'Crew',
        );
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('friends-group-member-acc_2')),
        );
        await _settle(tester);
        harness.transport.enqueueJson(
          201,
          body: friendGroupViewFixture(
            id: 'fg_1',
            name: 'Crew',
            members: const <({String id, String displayName})>[
              (id: 'acc_2', displayName: 'Zoe'),
            ],
          ),
        );
        await _tap(tester, _primaryButton('Save friend group'));
        await _settle(tester);
        expect(find.text('Create friend group'), findsNothing);
        expect(find.text('Crew'), findsOneWidget);
        expect(find.text('Members: Zoe'), findsOneWidget);
        expect(find.text('Saved friend group "Crew".'), findsOneWidget);

        await _tap(tester, _secondaryButton('Edit'));
        await _settle(tester);
        expect(find.text('Edit friend group'), findsOneWidget);
        await tester.enterText(
          find.byKey(const ValueKey<String>('friends-group-name')),
          'Close friends',
        );
        harness.transport.enqueueJson(
          200,
          body: friendGroupViewFixture(
            id: 'fg_1',
            name: 'Close friends',
            members: const <({String id, String displayName})>[
              (id: 'acc_2', displayName: 'Zoe'),
            ],
          ),
        );
        await _tap(tester, _primaryButton('Save friend group'));
        await _settle(tester);
        expect(find.text('Close friends'), findsOneWidget);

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
              policyRuleJson(
                id: 'pr_2',
                actionCategory: 'scheduling',
                scopeType: 'friendGroup',
                scopeFriendGroupId: 'fg_1',
                effect: 'approvalRequired',
              ),
              policyRuleJson(
                id: 'pr_other_group',
                actionCategory: 'purchases',
                scopeType: 'friendGroup',
                scopeFriendGroupId: 'fg_other',
                effect: 'allow',
              ),
            ],
          },
        );
        await _tap(tester, _textButton('Delete group'));
        await _settle(tester);
        expect(find.text('Delete Close friends?'), findsOneWidget);
        expect(
          find.text(
            'This deletes the friend group "Close friends" and its '
            'memberships.',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining('These policy rules are scoped to this group:'),
          findsOneWidget,
        );
        expect(find.textContaining('• Messaging: Deny'), findsOneWidget);
        expect(
          find.textContaining('• Scheduling: Approval required'),
          findsOneWidget,
        );
        expect(find.textContaining('• Purchases: Allow'), findsNothing);
        expect(
          find.textContaining(
            'Actions those rules covered fall back to the next matching rule '
            'or deny.',
          ),
          findsOneWidget,
        );
        expect(harness.transport.requests.last.uri.path, '/v1/policy-rules');
        final int policyRuleRequests = harness.transport.requests
            .where(
              (CoreHttpRequest request) =>
                  request.uri.path == '/v1/policy-rules',
            )
            .length;
        expect(policyRuleRequests, 1);

        harness.transport.enqueueJson(500, body: friendsCoreErrorBody(500));
        await _tap(tester, _destructiveButton('Delete friend group'));
        await _settle(tester);
        expect(
          find.text("We couldn't delete Close friends. Try again."),
          findsOneWidget,
        );
        expect(find.text('Close friends'), findsWidgets);
        expect(find.text('Members: Zoe'), findsOneWidget);

        harness.transport.enqueue(
          CoreHttpResponse(
            statusCode: 204,
            headers: const <String, String>{},
            body: '',
          ),
        );
        await _tap(tester, _rawTextButton('Retry'));
        await _settle(tester);
        expect(find.text('Delete Close friends?'), findsNothing);
        expect(find.text('Close friends'), findsNothing);
        expect(find.text('No friend groups yet'), findsOneWidget);
        expect(
          find.text('Deleted friend group "Close friends".'),
          findsOneWidget,
        );
        expect(
          harness.transport.requests
              .where(
                (CoreHttpRequest request) =>
                    request.uri.path == '/v1/policy-rules',
              )
              .length,
          1,
        );
        expect(harness.transport.requests.last.method, CoreHttpMethod.delete);
        expect(
          harness.transport.requests.last.uri.path,
          '/v1/friend-groups/fg_1',
        );
      },
    );

    testWidgets(
      'delete friend group with no scoped policy rules names none and '
      'proceeds with C-024',
      (WidgetTester tester) async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          groups: <Map<String, Object?>>[
            friendGroupViewFixture(id: 'fg_1', name: 'Crew'),
          ],
        );
        await _pumpScreen(tester, harness);

        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{
            'items': <Object?>[
              policyRuleJson(
                id: 'pr_other_group',
                actionCategory: 'messaging',
                scopeType: 'friendGroup',
                scopeFriendGroupId: 'fg_other',
                effect: 'deny',
              ),
            ],
          },
        );
        await _tap(tester, _textButton('Delete group'));
        await _settle(tester);
        expect(find.text('Delete Crew?'), findsOneWidget);
        expect(
          find.textContaining('No policy rules are scoped to this group.'),
          findsOneWidget,
        );
        expect(find.textContaining('• Messaging: Deny'), findsNothing);
        expect(
          tester
              .widget<EnvoyDestructiveButton>(
                _destructiveButton('Delete friend group'),
              )
              .onPressed,
          isNotNull,
        );

        harness.transport.enqueue(
          CoreHttpResponse(
            statusCode: 204,
            headers: const <String, String>{},
            body: '',
          ),
        );
        await _tap(tester, _destructiveButton('Delete friend group'));
        await _settle(tester);
        expect(find.text('Delete Crew?'), findsNothing);
        expect(find.text('No friend groups yet'), findsOneWidget);
        expect(harness.transport.requests.last.method, CoreHttpMethod.delete);
        expect(
          harness.transport.requests.last.uri.path,
          '/v1/friend-groups/fg_1',
        );
      },
    );

    testWidgets(
      'scoped policy rule load failure shows inline retry, prevents deletion, '
      'and retry opens confirmation with the server rules',
      (WidgetTester tester) async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          groups: <Map<String, Object?>>[
            friendGroupViewFixture(id: 'fg_1', name: 'Crew'),
          ],
        );
        await _pumpScreen(tester, harness);

        harness.transport.enqueueJson(500, body: friendsCoreErrorBody(500));
        await _tap(tester, _textButton('Delete group'));
        await _settle(tester);
        expect(find.text('Delete Crew?'), findsNothing);
        expect(find.text("We couldn't finish that change"), findsOneWidget);
        expect(
          find.text(
            "Envoy is having trouble right now. Try again in a moment.",
          ),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);
        expect(
          harness.transport.requests.where(
            (CoreHttpRequest request) =>
                request.uri.path == '/v1/friend-groups/fg_1' &&
                request.method == CoreHttpMethod.delete,
          ),
          isEmpty,
        );

        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{
            'items': <Object?>[
              policyRuleJson(
                id: 'pr_1',
                actionCategory: 'dataSharing',
                scopeType: 'friendGroup',
                scopeFriendGroupId: 'fg_1',
                effect: 'approvalRequired',
              ),
            ],
          },
        );
        await _tap(tester, _rawTextButton('Retry'));
        await _settle(tester);
        expect(find.text("We couldn't finish that change"), findsNothing);
        expect(find.text('Delete Crew?'), findsOneWidget);
        expect(
          find.textContaining('• Data sharing: Approval required'),
          findsOneWidget,
        );
        expect(
          tester
              .widget<EnvoyDestructiveButton>(
                _destructiveButton('Delete friend group'),
              )
              .onPressed,
          isNotNull,
        );
        await _tap(tester, _rawTextButton('Cancel'));
        await _settle(tester);
        expect(find.text('Crew'), findsOneWidget);
      },
    );

    testWidgets(
      'delete friend group confirmation is offline-disabled with a reason and '
      'makes no C-035 or C-024 request',
      (WidgetTester tester) async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          groups: <Map<String, Object?>>[
            friendGroupViewFixture(id: 'fg_1', name: 'Crew'),
          ],
        );
        await _pumpScreen(tester, harness);
        harness.connectivity.setStatus(ConnectionStatus.offline);
        await tester.pump();
        final int requests = harness.transport.requests.length;
        await _tap(tester, _textButton('Delete group'));
        await _settle(tester);
        expect(find.text('Delete Crew?'), findsOneWidget);
        expect(
          find.textContaining('No policy rules are scoped to this group.'),
          findsNothing,
        );
        expect(
          find.text("You're offline. Reconnect to delete a friend group."),
          findsOneWidget,
        );
        expect(
          tester
              .widget<EnvoyDestructiveButton>(
                _destructiveButton('Delete friend group'),
              )
              .onPressed,
          isNull,
        );
        await _tap(tester, _rawTextButton('Cancel'));
        await _settle(tester);
        expect(harness.transport.requests, hasLength(requests));
      },
    );

    testWidgets(
      'offline cached friendships stay readable, invite and consent actions '
      'are disabled with a stated reason, and reconnect refreshes',
      (WidgetTester tester) async {
        final FriendsTestHarness online = FriendsTestHarness();
        await online.loadInitial(
          friendships: <Map<String, Object?>>[
            friendshipViewFixture(id: 'fr_active', displayName: 'Zoe'),
            sentPendingFixture(id: 'fr_sent', displayName: 'Sam'),
          ],
          groups: <Map<String, Object?>>[friendGroupViewFixture()],
        );
        await online.dispose();
        final FriendsTestHarness harness = FriendsTestHarness(
          connection: ConnectionStatus.offline,
          cacheStore: online.offlineStore,
        );
        addTearDown(harness.dispose);
        await harness.controller.initialize();
        await _pumpScreen(tester, harness);

        expect(find.text("You're offline"), findsWidgets);
        expect(
          find.text(
            'Showing saved friendships and friend groups. Reconnect to make '
            'changes.',
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            'Inviting friends, changing consent, blocking, reporting, and '
            'managing groups are unavailable until you reconnect.',
          ),
          findsWidgets,
        );
        expect(find.text('Zoe'), findsOneWidget);
        expect(find.text('Sam'), findsOneWidget);
        expect(find.text('Weekend crew'), findsOneWidget);
        expect(
          tester
              .widget<EnvoySecondaryButton>(_secondaryButton('Invite a friend'))
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widget<EnvoySecondaryButton>(
                _secondaryButton('Resend invitation'),
              )
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widget<EnvoySecondaryButton>(
                _secondaryButton('Cancel invitation'),
              )
              .onPressed,
          isNull,
        );
        expect(harness.transport.requests, isEmpty);

        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{
            'items': <Object?>[
              friendshipViewFixture(id: 'fr_active', displayName: 'Zoe'),
            ],
          },
        );
        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{'items': <Object?>[]},
        );
        harness.connectivity.setStatus(ConnectionStatus.online);
        await _settle(tester);
        expect(find.text("You're offline"), findsNothing);
        expect(
          tester
              .widget<EnvoySecondaryButton>(_secondaryButton('Invite a friend'))
              .onPressed,
          isNotNull,
        );
        expect(find.text('Sam'), findsNothing);
      },
    );

    testWidgets(
      'screen loading, load error with retry, and submitting disables '
      'actions and prevents duplicate group saves',
      (WidgetTester tester) async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        final Completer<void> gate = Completer<void>();
        harness.transport.handler = (CoreHttpRequest request, int _) async {
          await gate.future;
          if (request.uri.path == '/v1/friendships') {
            return friendshipsJsonResponse(200, <String, Object?>{
              'items': <Object?>[
                friendshipViewFixture(id: 'fr_active', displayName: 'Zoe'),
              ],
            });
          }
          return friendshipsJsonResponse(200, <String, Object?>{
            'items': <Object?>[],
          });
        };
        await _pumpScreen(tester, harness, settle: false);
        await tester.pump(const Duration(milliseconds: 450));
        expect(find.text('Loading your friend connections…'), findsOneWidget);

        gate.complete();
        await _settle(tester);
        expect(find.text('Zoe'), findsOneWidget);
        harness.transport.handler = null;

        // Load error and retry path.
        final FriendsTestHarness errorHarness = FriendsTestHarness();
        addTearDown(errorHarness.dispose);
        errorHarness.transport.enqueueJson(
          500,
          body: friendsCoreErrorBody(500),
        );
        await _pumpScreen(
          tester,
          errorHarness,
          key: const ValueKey<String>('friends-error-screen'),
        );
        expect(
          find.text("We couldn't load your friend connections"),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);
        errorHarness.transport.enqueueJson(
          200,
          body: <String, Object?>{'items': <Object?>[]},
        );
        errorHarness.transport.enqueueJson(
          200,
          body: <String, Object?>{'items': <Object?>[]},
        );
        await _tap(tester, _secondaryButton('Retry'));
        await _settle(tester);
        expect(find.text('No friend connections yet'), findsOneWidget);

        // Duplicate group save prevention while in flight.
        await _tap(tester, _secondaryButton('Invite a friend'));
        await _settle(tester);
        await _tap(tester, _secondaryButton('Close invite'));
        await _settle(tester);
        await _tap(tester, _secondaryButton('Create a friend group'));
        await _settle(tester);
        await tester.enterText(
          find.byKey(const ValueKey<String>('friends-group-name')),
          'Crew',
        );
        final Completer<CoreHttpResponse> saveGate =
            Completer<CoreHttpResponse>();
        errorHarness.transport.handler = (CoreHttpRequest request, int _) =>
            saveGate.future;
        await _tap(tester, _primaryButton('Save friend group'));
        await _settle(tester);
        final EnvoyPrimaryButton saveButton = tester.widget<EnvoyPrimaryButton>(
          _primaryButton('Save friend group'),
        );
        expect(saveButton.loading, isTrue);
        expect(saveButton.onPressed, isNull);
        final int requests = errorHarness.transport.requests.length;
        await tester.tap(_primaryButton('Save friend group'));
        await tester.pump();
        expect(errorHarness.transport.requests, hasLength(requests));
        saveGate.complete(
          friendshipsJsonResponse(
            201,
            friendGroupViewFixture(id: 'fg_1', name: 'Crew'),
          ),
        );
        await _settle(tester);
        expect(find.text('Crew'), findsOneWidget);
      },
    );
  });
}
