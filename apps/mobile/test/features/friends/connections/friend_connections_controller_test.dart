import 'dart:async';

import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/friends/connections/friends_connections.dart';
import 'package:flutter_test/flutter_test.dart';

import 'friend_connections_test_harness.dart';

void main() {
  group('FriendConnectionsController loading and tabs (Screen 4, C-019)', () {
    test(
      'loads friendships and groups and filters tabs like the contract',
      () async {
        final FriendConnectionsHarness harness = FriendConnectionsHarness();
        addTearDown(harness.dispose);

        await harness.load(
          friendships: <Map<String, Object?>>[
            receivedPendingView(),
            sentPendingView(),
            activeFriendView(),
            blockedView(),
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

        expect(harness.transport.requests, hasLength(2));
        expect(harness.transport.requests[0].method, CoreHttpMethod.get);
        expect(harness.transport.requests[0].uri.path, '/v1/friendships');
        expect(
          harness.transport.requests[0].uri.queryParameters['view'],
          'all',
        );
        expect(
          harness.transport.requests[0].headers['X-Correlation-Id'],
          'corr-friends-test',
        );
        expect(harness.transport.requests[1].uri.path, '/v1/friend-groups');
        expect(harness.controller.hasLoaded, isTrue);
        expect(harness.controller.isOffline, isFalse);
        expect(harness.controller.allFriendships, hasLength(5));
        expect(harness.controller.friendGroups, hasLength(1));
        expect(harness.controller.sentPendingCount, 1);
        expect(
          harness.controller.consentingFriends.map(
            (AccountSummary friend) => friend.displayName,
          ),
          <String>['Alex'],
        );

        expect(
          harness.controller.visibleFriendships,
          hasLength(5),
          reason: 'All tab owns the default visual focus.',
        );

        harness.controller.selectTab(FriendConnectionsTab.received);
        expect(
          harness.controller.visibleFriendships.map(
            (FriendshipView view) => view.friendship.id,
          ),
          <String>['fr_received'],
        );
        expect(
          harness.controller.isReceivedPending(
            harness.controller.visibleFriendships.single,
          ),
          isTrue,
        );

        harness.controller.selectTab(FriendConnectionsTab.sent);
        expect(
          harness.controller.visibleFriendships.map(
            (FriendshipView view) => view.friendship.id,
          ),
          <String>['fr_sent'],
        );
      },
    );

    test('load failure shows retry and succeeds without stale state', () async {
      final FriendConnectionsHarness harness = FriendConnectionsHarness();
      addTearDown(harness.dispose);
      harness.transport.enqueueJson(
        500,
        body: errorJson(message: 'Server exploded.'),
      );

      await harness.controller.initialize();
      expect(harness.controller.hasLoaded, isFalse);
      expect(harness.controller.loadError, contains('trouble'));
      expect(
        harness.controller.canWrite(OfflineActionKind.ordinaryServerMutation),
        isFalse,
      );

      harness.queueInitialLoad(
        friendships: <Map<String, Object?>>[activeFriendView()],
      );
      await harness.controller.refresh();
      expect(harness.controller.hasLoaded, isTrue);
      expect(harness.controller.loadError, isNull);
      expect(harness.controller.allFriendships, hasLength(1));
      expect(
        harness.controller.canWrite(OfflineActionKind.ordinaryServerMutation),
        isTrue,
      );
    });

    test(
      '401 marks the session ended and explains re-authentication',
      () async {
        final FriendConnectionsHarness harness = FriendConnectionsHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueueJson(
          401,
          body: errorJson(code: 'unauthorized', message: 'Session expired.'),
        );
        harness.transport.enqueueJson(
          401,
          body: errorJson(code: 'unauthorized', message: 'Session expired.'),
        );

        await harness.controller.initialize();
        expect(harness.controller.requiresReauth, isTrue);
        expect(harness.controller.loadError, contains('Sign in again'));
        expect(harness.controller.hasLoaded, isFalse);
      },
    );
  });

  group('FriendConnectionsController invitations (FEAT-002, C-019)', () {
    test('validates exact email before any request', () async {
      final FriendConnectionsHarness harness = FriendConnectionsHarness();
      addTearDown(harness.dispose);
      await harness.load();

      final FriendActionResult empty = await harness.controller.submitInvite();
      expect(empty.isSuccess, isFalse);
      expect(
        harness.controller.inviteError,
        "Enter your friend's email address.",
      );

      harness.controller.updateInviteEmail('not-an-email');
      final FriendActionResult invalid = await harness.controller
          .submitInvite();
      expect(invalid.isSuccess, isFalse);
      expect(harness.controller.inviteError, 'Enter a valid email address.');
      expect(harness.transport.requests, hasLength(2));
    });

    test(
      'sends exact email, adds pending row, and reports created state',
      () async {
        final FriendConnectionsHarness harness = FriendConnectionsHarness();
        addTearDown(harness.dispose);
        await harness.load();
        final int before = harness.transport.requests.length;
        harness.transport.enqueueJson(
          201,
          body: sentPendingView(name: 'Jordan', accountId: 'acc_3'),
        );

        harness.controller.setInviteComposerOpen(true);
        harness.controller.updateInviteEmail('  jordan@example.com  ');
        final FriendActionResult result = await harness.controller
            .submitInvite();

        expect(result.isSuccess, isTrue);
        expect(harness.transport.requests, hasLength(before + 1));
        final CoreHttpRequest request = harness.transport.requests.last;
        expect(request.method, CoreHttpMethod.post);
        expect(request.uri.path, '/v1/friendships');
        expect(requestBodyJson(request)['email'], 'jordan@example.com');
        expect(harness.controller.inviteEmail, isEmpty);
        expect(harness.controller.isInviteComposerOpen, isFalse);
        expect(harness.controller.allFriendships, hasLength(1));
        expect(harness.controller.sentPendingCount, 1);
        expect(
          harness.controller.rememberedInviteEmail('fr_sent'),
          'jordan@example.com',
        );
        expect(
          harness.controller.takeFeedback(),
          contains('Invitation sent to Jordan'),
        );
      },
    );

    test('404 creates no friendship and exposes inline retry', () async {
      final FriendConnectionsHarness harness = FriendConnectionsHarness();
      addTearDown(harness.dispose);
      await harness.load();
      harness.transport.enqueueJson(
        404,
        body: errorJson(code: 'invite_email_not_found', message: 'No account.'),
      );

      harness.controller.setInviteComposerOpen(true);
      harness.controller.updateInviteEmail('nobody@example.com');
      final FriendActionResult failed = await harness.controller.submitInvite();
      expect(failed.isSuccess, isFalse);
      expect(harness.controller.allFriendships, isEmpty);
      expect(
        harness.controller.inviteError,
        contains('No account uses that email'),
      );
      expect(harness.controller.inviteRetryAvailable, isTrue);

      harness.transport.enqueueJson(
        201,
        body: sentPendingView(name: 'Jordan', accountId: 'acc_3'),
      );
      final FriendActionResult retried = await harness.controller
          .submitInvite();
      expect(retried.isSuccess, isTrue);
      expect(harness.controller.inviteError, isNull);
      expect(harness.controller.allFriendships, hasLength(1));
    });

    test(
      'repeated invite to an active friend reports active without duplicate',
      () async {
        final FriendConnectionsHarness harness = FriendConnectionsHarness();
        addTearDown(harness.dispose);
        await harness.load(
          friendships: <Map<String, Object?>>[
            activeFriendView(name: 'Alex', accountId: 'acc_4'),
          ],
        );
        harness.transport.enqueueJson(
          200,
          body: activeFriendView(name: 'Alex', accountId: 'acc_4'),
        );

        harness.controller.setInviteComposerOpen(true);
        harness.controller.updateInviteEmail('alex@example.com');
        final FriendActionResult result = await harness.controller
            .submitInvite();

        expect(result.isSuccess, isTrue);
        expect(harness.controller.allFriendships, hasLength(1));
        expect(result.message, contains('already connected with Alex'));
        expect(
          harness.controller.takeFeedback(),
          contains('already connected'),
        );
      },
    );
  });

  group('FriendConnectionsController consent (FEAT-002, C-020)', () {
    test('requires a consent choice before responding', () async {
      final FriendConnectionsHarness harness = FriendConnectionsHarness();
      addTearDown(harness.dispose);
      await harness.load(
        friendships: <Map<String, Object?>>[receivedPendingView()],
      );

      final FriendActionResult result = await harness.controller
          .respondToConsent('fr_received');
      expect(result.isSuccess, isFalse);
      expect(harness.transport.requests, hasLength(2));
    });

    test('does not confirm server-owned consent optimistically and updates after 200', () async {
      final FriendConnectionsHarness harness = FriendConnectionsHarness();
      addTearDown(harness.dispose);
      await harness.load(
        friendships: <Map<String, Object?>>[receivedPendingView()],
      );
      final Completer<CoreHttpResponse> completer =
          Completer<CoreHttpResponse>();
      DynamicCoreHandler((CoreHttpRequest request) {
        return completer.future;
      }).install(harness.transport);

      harness.controller.selectConsentChoice(
        'fr_received',
        ConsentChoice.consent,
      );
      final Future<FriendActionResult> pending = harness.controller
          .respondToConsent('fr_received');
      await Future<void>.delayed(Duration.zero);
      expect(harness.controller.isFriendBusy('fr_received'), isTrue);
      expect(
        harness.controller.friendshipById('fr_received')!.friendship.status,
        FriendshipStatus.pending,
        reason: 'No optimistic consent before the server responds.',
      );

      completer.complete(
        jsonResponse(
          200,
          activeFriendView(id: 'fr_received', name: 'Sam', accountId: 'acc_2'),
        ),
      );
      final FriendActionResult result = await pending;
      expect(result.isSuccess, isTrue);
      final CoreHttpRequest request = harness.transport.requests.last;
      expect(request.method, CoreHttpMethod.post);
      expect(request.uri.path, '/v1/friendships/fr_received/consent');
      expect(requestBodyJson(request)['decision'], 'consent');
      expect(
        harness.controller.friendshipById('fr_received')!.friendship.status,
        FriendshipStatus.active,
      );
      expect(harness.controller.consentChoiceFor('fr_received'), isNull);
      expect(harness.controller.takeFeedback(), contains('both consented'));
    });

    test('maps decline and withdraw decisions to the contract body', () async {
      final FriendConnectionsHarness harness = FriendConnectionsHarness();
      addTearDown(harness.dispose);
      await harness.load(
        friendships: <Map<String, Object?>>[receivedPendingView()],
      );
      harness.transport.enqueueJson(
        200,
        body: friendFriendshipViewJson(
          id: 'fr_received',
          status: 'withdrawn',
          direction: 'received',
          otherAccountId: 'acc_2',
          otherDisplayName: 'Sam',
          accountAConsent: 'declined',
          accountBConsent: 'consented',
        ),
      );
      harness.controller.selectConsentChoice(
        'fr_received',
        ConsentChoice.decline,
      );
      await harness.controller.respondToConsent('fr_received');
      expect(
        requestBodyJson(harness.transport.requests.last)['decision'],
        'decline',
      );

      harness.transport.enqueueJson(
        200,
        body: activeFriendView(
          id: 'fr_received',
          name: 'Sam',
          accountId: 'acc_2',
        ),
      );
      harness.controller.selectConsentChoice(
        'fr_received',
        ConsentChoice.withdraw,
      );
      await harness.controller.respondToConsent('fr_received');
      expect(
        requestBodyJson(harness.transport.requests.last)['decision'],
        'withdraw',
      );
    });

    test(
      'failed consent leaves state unchanged and retries the same action',
      () async {
        final FriendConnectionsHarness harness = FriendConnectionsHarness();
        addTearDown(harness.dispose);
        await harness.load(
          friendships: <Map<String, Object?>>[receivedPendingView()],
        );
        harness.controller.selectConsentChoice(
          'fr_received',
          ConsentChoice.consent,
        );
        harness.transport.enqueueJson(
          500,
          body: errorJson(message: 'Server exploded.'),
        );

        final FriendActionResult failed = await harness.controller
            .respondToConsent('fr_received');
        expect(failed.isSuccess, isFalse);
        expect(
          harness.controller.friendshipById('fr_received')!.friendship.status,
          FriendshipStatus.pending,
        );
        expect(harness.controller.inlineError, contains('trouble'));
        expect(harness.controller.canRetryInlineError, isTrue);

        harness.transport.enqueueJson(
          200,
          body: activeFriendView(
            id: 'fr_received',
            name: 'Sam',
            accountId: 'acc_2',
          ),
        );
        await harness.controller.retryInlineAction();
        expect(
          harness.controller.friendshipById('fr_received')!.friendship.status,
          FriendshipStatus.active,
        );
        expect(harness.controller.inlineError, isNull);
      },
    );
  });

  group('FriendConnectionsController pending, removal, and safety actions', () {
    test(
      'cancel invitation and remove friend use C-021 and keep server state',
      () async {
        final FriendConnectionsHarness harness = FriendConnectionsHarness();
        addTearDown(harness.dispose);
        await harness.load(
          friendships: <Map<String, Object?>>[
            sentPendingView(),
            activeFriendView(),
          ],
        );

        harness.transport.enqueueJson(
          200,
          body: withdrawnView(
            id: 'fr_sent',
            name: 'Jordan',
            accountId: 'acc_3',
          ),
        );
        final FriendActionResult canceled = await harness.controller
            .cancelInvitation('fr_sent');
        expect(canceled.isSuccess, isTrue);
        expect(harness.transport.requests.last.method, CoreHttpMethod.delete);
        expect(
          harness.transport.requests.last.uri.path,
          '/v1/friendships/fr_sent',
        );
        expect(harness.controller.sentPendingCount, 0);
        expect(harness.controller.takeFeedback(), contains('canceled'));

        harness.transport.enqueueJson(
          200,
          body: withdrawnView(
            id: 'fr_active',
            name: 'Alex',
            accountId: 'acc_4',
          ),
        );
        final FriendActionResult removed = await harness.controller
            .removeFriend('fr_active');
        expect(removed.isSuccess, isTrue);
        expect(
          harness.controller.friendshipById('fr_active')!.friendship.status,
          FriendshipStatus.withdrawn,
        );
        expect(
          harness.controller.takeFeedback(),
          contains('Personal agent contact is stopped'),
        );
      },
    );

    test('block, unblock, and withdraw consent use C-022/C-020', () async {
      final FriendConnectionsHarness harness = FriendConnectionsHarness();
      addTearDown(harness.dispose);
      await harness.load(
        friendships: <Map<String, Object?>>[
          activeFriendView(),
          blockedView(id: 'fr_blocked', name: 'Riley', accountId: 'acc_5'),
        ],
      );

      harness.transport.enqueueJson(
        200,
        body: blockedView(id: 'fr_active', name: 'Alex', accountId: 'acc_4'),
      );
      await harness.controller.blockFriendship('fr_active');
      expect(harness.transport.requests.last.method, CoreHttpMethod.post);
      expect(
        harness.transport.requests.last.uri.path,
        '/v1/friendships/fr_active/block',
      );
      expect(
        harness.controller.friendshipById('fr_active')!.friendship.status,
        FriendshipStatus.blocked,
      );

      harness.transport.enqueueJson(
        200,
        body: friendFriendshipViewJson(
          id: 'fr_blocked',
          status: 'pending',
          direction: 'sent',
          otherAccountId: 'acc_5',
          otherDisplayName: 'Riley',
          accountAConsent: 'pending',
          accountBConsent: 'pending',
        ),
      );
      await harness.controller.unblockFriendship('fr_blocked');
      expect(harness.transport.requests.last.method, CoreHttpMethod.delete);
      expect(
        harness.transport.requests.last.uri.path,
        '/v1/friendships/fr_blocked/block',
      );
      final Friendship blocked = harness.controller
          .friendshipById('fr_blocked')!
          .friendship;
      expect(blocked.status, FriendshipStatus.pending);
      expect(blocked.accountAConsentStatus, ConsentStatus.pending);
      expect(blocked.accountBConsentStatus, ConsentStatus.pending);

      harness.transport.enqueueJson(
        200,
        body: withdrawnView(id: 'fr_active', name: 'Alex', accountId: 'acc_4'),
      );
      await harness.controller.withdrawConsent('fr_active');
      expect(
        harness.transport.requests.last.uri.path,
        '/v1/friendships/fr_active/consent',
      );
      expect(
        requestBodyJson(harness.transport.requests.last)['decision'],
        'withdraw',
      );
    });

    test('resends invitation using exact email and validates input', () async {
      final FriendConnectionsHarness harness = FriendConnectionsHarness();
      addTearDown(harness.dispose);
      await harness.load(
        friendships: <Map<String, Object?>>[sentPendingView()],
      );

      final FriendActionResult invalid = await harness.controller
          .resendInvitation('fr_sent', 'bad');
      expect(invalid.isSuccess, isFalse);
      expect(invalid.message, 'Enter a valid email address.');

      harness.transport.enqueueJson(
        404,
        body: errorJson(code: 'invite_email_not_found', message: 'No account.'),
      );
      final FriendActionResult missing = await harness.controller
          .resendInvitation('fr_sent', 'jordan@example.com');
      expect(missing.isSuccess, isFalse);
      expect(missing.message, contains('No account uses that email'));

      harness.transport.enqueueJson(200, body: sentPendingView());
      final FriendActionResult resent = await harness.controller
          .resendInvitation('fr_sent', 'jordan@example.com');
      expect(resent.isSuccess, isTrue);
      expect(
        requestBodyJson(harness.transport.requests.last)['email'],
        'jordan@example.com',
      );
      expect(
        harness.controller.takeFeedback(),
        contains('Invitation resent to Jordan'),
      );
    });
  });

  group('FriendConnectionsController safety reports (FEAT-011, C-054)', () {
    test(
      'files a report against the friendship with optional reason and details',
      () async {
        final FriendConnectionsHarness harness = FriendConnectionsHarness();
        addTearDown(harness.dispose);
        await harness.load(
          friendships: <Map<String, Object?>>[
            activeFriendView(id: 'fr_active', name: 'Alex', accountId: 'acc_4'),
          ],
        );
        final FriendshipView view = harness.controller.friendshipById(
          'fr_active',
        )!;
        harness.transport.enqueueJson(201, body: safetyReportResponseJson());

        final FriendActionResult result = await harness.controller
            .submitSafetyReport(
              view,
              reason: ReportReasonChoice.unwantedContact,
              description: '  Repeated unwanted messages.  ',
            );
        expect(result.isSuccess, isTrue);
        final CoreHttpRequest request = harness.transport.requests.last;
        expect(request.method, CoreHttpMethod.post);
        expect(request.uri.path, '/v1/safety-reports');
        final Map<String, Object?> body = requestBodyJson(request);
        expect(body['reportedAccountId'], 'acc_4');
        expect(body['reportedFriendshipId'], 'fr_active');
        expect(body['reasonCode'], 'unwantedContact');
        expect(body['descriptionText'], 'Repeated unwanted messages.');
        expect(harness.controller.takeFeedback(), contains('Report submitted'));
      },
    );

    test(
      'report without a reason remains valid and omits reasonCode',
      () async {
        final FriendConnectionsHarness harness = FriendConnectionsHarness();
        addTearDown(harness.dispose);
        await harness.load(
          friendships: <Map<String, Object?>>[
            activeFriendView(id: 'fr_active', name: 'Alex', accountId: 'acc_4'),
          ],
        );
        final FriendshipView view = harness.controller.friendshipById(
          'fr_active',
        )!;
        harness.transport.enqueueJson(
          201,
          body: safetyReportResponseJson(reasonCode: null),
        );

        final FriendActionResult result = await harness.controller
            .submitSafetyReport(view, reason: ReportReasonChoice.noReason);
        expect(result.isSuccess, isTrue);
        final Map<String, Object?> body = requestBodyJson(
          harness.transport.requests.last,
        );
        expect(body.containsKey('reasonCode'), isFalse);
        expect(body.containsKey('descriptionText'), isFalse);
      },
    );

    test('report failure keeps state and retries inline', () async {
      final FriendConnectionsHarness harness = FriendConnectionsHarness();
      addTearDown(harness.dispose);
      await harness.load(
        friendships: <Map<String, Object?>>[
          activeFriendView(id: 'fr_active', name: 'Alex', accountId: 'acc_4'),
        ],
      );
      final FriendshipView view = harness.controller.friendshipById(
        'fr_active',
      )!;
      harness.transport.enqueueJson(500, body: errorJson(message: 'boom'));

      final FriendActionResult failed = await harness.controller
          .submitSafetyReport(view, reason: ReportReasonChoice.spam);
      expect(failed.isSuccess, isFalse);
      expect(harness.controller.inlineError, contains('trouble'));
      expect(
        harness.controller.friendshipById('fr_active')!.friendship.status,
        FriendshipStatus.active,
      );

      harness.transport.enqueueJson(201, body: safetyReportResponseJson());
      await harness.controller.retryInlineAction();
      expect(harness.controller.inlineError, isNull);
      expect(harness.transport.requests.last.uri.path, '/v1/safety-reports');
      expect(harness.controller.takeFeedback(), contains('Report submitted'));
    });
  });

  group('FriendConnectionsController friend groups (C-023, C-024)', () {
    test(
      'validates group name and only offers consenting active friends',
      () async {
        final FriendConnectionsHarness harness = FriendConnectionsHarness();
        addTearDown(harness.dispose);
        await harness.load(
          friendships: <Map<String, Object?>>[
            activeFriendView(id: 'fr_active', name: 'Alex', accountId: 'acc_4'),
            sentPendingView(id: 'fr_sent', name: 'Jordan', accountId: 'acc_3'),
            blockedView(id: 'fr_blocked', name: 'Riley', accountId: 'acc_5'),
          ],
        );
        harness.controller.startCreateGroup();
        final FriendActionResult empty = await harness.controller.saveGroup();
        expect(empty.isSuccess, isFalse);
        expect(harness.controller.groupNameError, 'Enter a group name.');
        expect(
          harness.controller.consentingFriends.map(
            (AccountSummary friend) => friend.id,
          ),
          <String>['acc_4'],
        );
      },
    );

    test('creates, updates, and deletes a friend group', () async {
      final FriendConnectionsHarness harness = FriendConnectionsHarness();
      addTearDown(harness.dispose);
      await harness.load(
        friendships: <Map<String, Object?>>[
          activeFriendView(id: 'fr_active', name: 'Alex', accountId: 'acc_4'),
        ],
      );

      harness.controller.startCreateGroup();
      harness.controller.updateGroupName('  Weekend crew  ');
      harness.controller.toggleGroupMember('acc_4', true);
      harness.transport.enqueueJson(
        201,
        body: friendGroupViewJson(
          members: <({String accountId, String displayName})>[
            (accountId: 'acc_4', displayName: 'Alex'),
          ],
        ),
      );
      final FriendActionResult created = await harness.controller.saveGroup();
      expect(created.isSuccess, isTrue);
      final CoreHttpRequest createRequest = harness.transport.requests.last;
      expect(createRequest.method, CoreHttpMethod.post);
      expect(createRequest.uri.path, '/v1/friend-groups');
      expect(requestBodyJson(createRequest)['name'], 'Weekend crew');
      expect(requestBodyJson(createRequest)['memberAccountIds'], <String>[
        'acc_4',
      ]);
      expect(harness.controller.friendGroups, hasLength(1));
      expect(harness.controller.isGroupComposerOpen, isFalse);
      expect(harness.controller.takeFeedback(), contains('Weekend crew'));

      final FriendGroupView group = harness.controller.friendGroups.single;
      harness.controller.startEditGroup(group);
      harness.controller.updateGroupName('Close friends');
      harness.controller.toggleGroupMember('acc_4', false);
      harness.transport.enqueueJson(
        200,
        body: friendGroupViewJson(id: 'fg_1', name: 'Close friends'),
      );
      final FriendActionResult updated = await harness.controller.saveGroup();
      expect(updated.isSuccess, isTrue);
      final CoreHttpRequest updateRequest = harness.transport.requests.last;
      expect(updateRequest.method, CoreHttpMethod.patch);
      expect(updateRequest.uri.path, '/v1/friend-groups/fg_1');
      expect(requestBodyJson(updateRequest)['memberAccountIds'], isEmpty);
      expect(
        harness.controller.friendGroups.single.friendGroup.name,
        'Close friends',
      );
      harness.controller.takeFeedback();

      harness.transport.enqueue(CoreHttpResponse(statusCode: 204));
      final FriendActionResult deleted = await harness.controller
          .deleteFriendGroup('fg_1');
      expect(deleted.isSuccess, isTrue);
      expect(harness.transport.requests.last.method, CoreHttpMethod.delete);
      expect(
        harness.transport.requests.last.uri.path,
        '/v1/friend-groups/fg_1',
      );
      expect(harness.controller.friendGroups, isEmpty);
      expect(
        harness.controller.takeFeedback(),
        contains('Deleted friend group'),
      );
    });

    test('delete failure leaves groups unchanged and inline retry deletes after retry', () async {
      final FriendConnectionsHarness harness = FriendConnectionsHarness();
      addTearDown(harness.dispose);
      await harness.load(
        friendships: <Map<String, Object?>>[activeFriendView()],
        friendGroups: <Map<String, Object?>>[
          friendGroupViewJson(id: 'fg_1', name: 'Weekend crew'),
        ],
      );
      harness.transport.enqueueJson(500, body: errorJson(message: 'boom'));
      final FriendActionResult failed = await harness.controller
          .deleteFriendGroup('fg_1');
      expect(failed.isSuccess, isFalse);
      expect(harness.controller.friendGroups, hasLength(1));
      expect(harness.controller.inlineError, contains('trouble'));

      harness.transport.enqueue(CoreHttpResponse(statusCode: 204));
      await harness.controller.retryInlineAction();
      expect(harness.controller.friendGroups, isEmpty);
      expect(harness.controller.inlineError, isNull);
    });

    test(
      'loads scoped policy rules for confirmation and retries read failure',
      () async {
        var calls = 0;
        final FriendConnectionsHarness harness = FriendConnectionsHarness(
          scopedPolicyLoader: (String groupId) async {
            calls++;
            if (calls == 1) {
              throw const CoreTransportException(message: 'offline');
            }
            return <ScopedPolicyRule>[
              const ScopedPolicyRule(
                id: 'pr_1',
                actionCategory: 'scheduling',
                effect: 'allow',
              ),
            ];
          },
        );
        addTearDown(harness.dispose);
        await harness.load();

        final List<ScopedPolicyRule>? failed = await harness.controller
            .loadScopedPolicyRules('fg_1');
        expect(failed, isNull);
        expect(harness.controller.inlineError, contains("Couldn't connect"));

        await harness.controller.retryInlineAction();
        final List<ScopedPolicyRule>? rules = await harness.controller
            .loadScopedPolicyRules('fg_1');
        expect(rules, hasLength(1));
        expect(rules!.single.description, 'Scheduling — Allow');
      },
    );
  });

  group('FriendConnectionsController offline and reconnect invariants', () {
    test(
      'reads cached friendships offline and blocks every server mutation',
      () async {
        final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
        final OfflineCache cache = OfflineCache(store: store);
        final FriendConnectionsHarness online = FriendConnectionsHarness(
          offlineCache: cache,
        );
        addTearDown(online.dispose);
        await online.load(
          friendships: <Map<String, Object?>>[
            activeFriendView(),
            receivedPendingView(),
          ],
          friendGroups: <Map<String, Object?>>[friendGroupViewJson()],
        );

        final FriendConnectionsHarness offline = FriendConnectionsHarness(
          connection: ConnectionStatus.offline,
          offlineCache: OfflineCache(store: store),
        );
        addTearDown(offline.dispose);
        await offline.controller.initialize();

        expect(offline.controller.isOffline, isTrue);
        expect(offline.controller.hasLoaded, isTrue);
        expect(offline.controller.allFriendships, hasLength(2));
        expect(offline.controller.friendGroups, hasLength(1));
        expect(offline.transport.requests, isEmpty);

        offline.controller.updateInviteEmail('friend@example.com');
        final FriendActionResult invited = await offline.controller
            .submitInvite();
        expect(invited.isSuccess, isFalse);
        expect(invited.message, contains("You're offline"));
        expect(offline.transport.requests, isEmpty);

        offline.controller.selectConsentChoice(
          'fr_received',
          ConsentChoice.consent,
        );
        final FriendActionResult consent = await offline.controller
            .respondToConsent('fr_received');
        expect(consent.isSuccess, isFalse);
        expect(consent.message, contains("You're offline"));
        expect(offline.transport.requests, isEmpty);
        expect(
          offline.controller.friendshipById('fr_received')!.friendship.status,
          FriendshipStatus.pending,
        );

        final FriendActionResult removed = await offline.controller
            .removeFriend('fr_active');
        expect(removed.isSuccess, isFalse);
        expect(
          offline.controller.friendshipById('fr_active')!.friendship.status,
          FriendshipStatus.active,
        );

        final FriendActionResult deleted = await offline.controller
            .deleteFriendGroup('fg_1');
        expect(deleted.isSuccess, isFalse);
        expect(offline.controller.friendGroups, hasLength(1));
      },
    );

    test('reconnect refreshes reads before enabling writes', () async {
      final FriendConnectionsHarness harness = FriendConnectionsHarness(
        connection: ConnectionStatus.offline,
      );
      addTearDown(harness.dispose);
      await harness.controller.initialize();
      expect(harness.controller.canShowContent, isFalse);
      expect(harness.controller.canWrite(OfflineActionKind.consent), isFalse);

      final Completer<CoreHttpResponse> friendshipsCompleter =
          Completer<CoreHttpResponse>();
      var calls = 0;
      DynamicCoreHandler((CoreHttpRequest request) async {
        calls++;
        if (calls == 1) {
          return friendshipsCompleter.future;
        }
        return jsonResponse(200, <String, Object?>{'items': <Object?>[]});
      }).install(harness.transport);
      harness.connectivity.setStatus(ConnectionStatus.online);
      await pumpEventQueue();
      expect(harness.controller.isReconciling, isTrue);
      expect(
        harness.controller.canWrite(OfflineActionKind.consent),
        isFalse,
        reason: 'Writes wait for reconnect reconciliation.',
      );

      friendshipsCompleter.complete(
        jsonResponse(200, <String, Object?>{
          'items': <Object?>[receivedPendingView()],
        }),
      );
      await pumpEventQueue();
      expect(harness.controller.isReconciling, isFalse);
      expect(harness.controller.hasLoaded, isTrue);
      expect(harness.controller.allFriendships, hasLength(1));
      expect(harness.controller.canWrite(OfflineActionKind.consent), isTrue);
    });

    test(
      'failed reconnect keeps writes disabled until a successful refresh',
      () async {
        final FriendConnectionsHarness harness = FriendConnectionsHarness();
        addTearDown(harness.dispose);
        await harness.load();
        expect(harness.controller.hasLoaded, isTrue);

        harness.transport.enqueueJson(500, body: errorJson(message: 'boom'));
        harness.connectivity.setStatus(ConnectionStatus.offline);
        harness.connectivity.setStatus(ConnectionStatus.online);
        await pumpEventQueue();
        expect(harness.controller.canWrite(OfflineActionKind.consent), isFalse);
        expect(
          harness.controller.writeBlockReason(OfflineActionKind.consent),
          contains('latest data could not be refreshed'),
        );

        harness.queueInitialLoad();
        await harness.controller.refresh();
        expect(harness.controller.canWrite(OfflineActionKind.consent), isTrue);
      },
    );
  });
}
