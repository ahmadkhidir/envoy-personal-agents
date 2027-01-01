import 'dart:async';

import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/friends/friends.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/network/fake_core_transport.dart';
import 'friends_test_harness.dart';

CoreHttpResponse _noContent() {
  return CoreHttpResponse(
    statusCode: 204,
    headers: <String, String>{},
    body: '',
  );
}

void main() {
  group(
    'Screen 4 Friend Connections controller (FEAT-002, FEAT-011, C-019–C-024, '
    'C-054)',
    () {
      test(
        'loads C-019 friendships and C-023 groups with correlation id and '
        'bearer token, filters tabs, and lists consenting friends only',
        () async {
          final FriendsTestHarness harness = FriendsTestHarness();
          addTearDown(harness.dispose);
          await harness.loadInitial(
            friendships: <Map<String, Object?>>[
              friendshipViewFixture(id: 'fr_active', displayName: 'Zoe'),
              receivedPendingFixture(id: 'fr_received', displayName: 'Riley'),
              sentPendingFixture(id: 'fr_sent', displayName: 'Sam'),
              friendshipViewFixture(
                id: 'fr_one_sided',
                displayName: 'Alex',
                status: 'pending',
                aConsent: 'consented',
                bConsent: 'declined',
              ),
            ],
            groups: <Map<String, Object?>>[friendGroupViewFixture()],
          );

          expect(harness.controller.hasLoaded, isTrue);
          expect(harness.controller.loadIssue, isNull);
          expect(harness.controller.allFriendships, hasLength(4));
          expect(harness.controller.friendGroups, hasLength(1));
          expect(harness.controller.sentPendingCount, 1);
          expect(
            harness.controller.consentingFriends.map(
              (AccountSummary value) => value.displayName,
            ),
            <String>['Zoe'],
          );
          expect(
            harness.controller.visibleFriendships.map(
              (FriendshipView view) => view.friendship.id,
            ),
            <String>['fr_active', 'fr_received', 'fr_sent', 'fr_one_sided'],
          );

          harness.controller.selectTab(FriendConnectionsTab.received);
          expect(
            harness.controller.visibleFriendships.map(
              (FriendshipView view) => view.friendship.id,
            ),
            <String>['fr_received'],
          );
          harness.controller.selectTab(FriendConnectionsTab.sent);
          expect(
            harness.controller.visibleFriendships.map(
              (FriendshipView view) => view.friendship.id,
            ),
            <String>['fr_sent'],
          );
          harness.controller.selectTab(FriendConnectionsTab.all);
          expect(harness.controller.visibleFriendships, hasLength(4));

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
          expect(
            harness.transport.requests[0].headers['Authorization'],
            'Bearer access-friends',
          );
          expect(harness.transport.requests[1].uri.path, '/v1/friend-groups');
        },
      );

      test(
        'empty load marks loaded with no friendships and no groups',
        () async {
          final FriendsTestHarness harness = FriendsTestHarness();
          addTearDown(harness.dispose);
          await harness.loadInitial();

          expect(harness.controller.hasLoaded, isTrue);
          expect(harness.controller.isLoading, isFalse);
          expect(harness.controller.allFriendships, isEmpty);
          expect(harness.controller.friendGroups, isEmpty);
          expect(harness.controller.visibleFriendships, isEmpty);
          expect(harness.controller.consentingFriends, isEmpty);
          expect(harness.controller.loadIssue, isNull);
        },
      );

      test('load failures map to issues and refresh recovers', () async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueueJson(500, body: friendsCoreErrorBody(500));
        await harness.controller.initialize();

        expect(harness.controller.hasLoaded, isFalse);
        expect(
          harness.controller.loadIssue?.kind,
          FriendsIssueKind.serviceUnavailable,
        );

        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{'items': <Object?>[]},
        );
        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{'items': <Object?>[]},
        );
        await harness.controller.refresh();
        expect(harness.controller.hasLoaded, isTrue);
        expect(harness.controller.loadIssue, isNull);
      });

      test('load maps transport, protocol, unauthorized, permission, and '
          'throttled failures', () async {
        for (final ({
              String label,
              Future<CoreHttpResponse> Function(CoreHttpRequest request)
              handler,
              FriendsIssueKind expected,
            })
            scenario
            in <
              ({
                String label,
                Future<CoreHttpResponse> Function(CoreHttpRequest request)
                handler,
                FriendsIssueKind expected,
              })
            >[
              (
                label: 'transport',
                handler: (CoreHttpRequest request) async =>
                    throw const CoreTransportException(message: 'down'),
                expected: FriendsIssueKind.network,
              ),
              (
                label: 'protocol',
                handler: (CoreHttpRequest request) async => CoreHttpResponse(
                  statusCode: 200,
                  headers: <String, String>{},
                  body: 'not-json',
                ),
                expected: FriendsIssueKind.unexpectedResponse,
              ),
              (
                label: 'unauthorized',
                handler: (CoreHttpRequest request) async =>
                    friendshipsJsonResponse(401, friendsCoreErrorBody(401)),
                expected: FriendsIssueKind.unauthorized,
              ),
              (
                label: 'permission',
                handler: (CoreHttpRequest request) async =>
                    friendshipsJsonResponse(403, friendsCoreErrorBody(403)),
                expected: FriendsIssueKind.permissionDenied,
              ),
              (
                label: 'throttled',
                handler: (CoreHttpRequest request) async =>
                    friendshipsJsonResponse(429, <String, Object?>{
                      'code': 'throttled',
                      'message': 'slow down',
                      'retryAfterSeconds': 7,
                    }),
                expected: FriendsIssueKind.throttled,
              ),
            ]) {
          final FriendsTestHarness harness = FriendsTestHarness();
          addTearDown(harness.dispose);
          harness.transport.handler = (CoreHttpRequest request, int _) =>
              scenario.handler(request);
          await harness.controller.initialize();
          expect(
            harness.controller.loadIssue?.kind,
            scenario.expected,
            reason: scenario.label,
          );
          if (scenario.expected == FriendsIssueKind.unauthorized) {
            expect(harness.controller.requiresReauth, isTrue);
          }
        }
      });

      test('offline start reads cached friendships and groups read-only and '
          'reconnect refreshes before enabling writes', () async {
        final store = InMemoryOfflineCacheStore();
        final FriendsTestHarness online = FriendsTestHarness(cacheStore: store);
        await online.loadInitial(
          friendships: <Map<String, Object?>>[
            sentPendingFixture(id: 'fr_sent', displayName: 'Sam'),
          ],
          groups: <Map<String, Object?>>[friendGroupViewFixture()],
        );
        await online.dispose();

        final FriendsTestHarness offline = FriendsTestHarness(
          connection: ConnectionStatus.offline,
          cacheStore: store,
        );
        addTearDown(offline.dispose);
        await offline.controller.initialize();

        expect(offline.controller.hasLoaded, isTrue);
        expect(offline.controller.isOffline, isTrue);
        expect(offline.controller.allFriendships, hasLength(1));
        expect(offline.controller.friendGroups, hasLength(1));
        expect(offline.controller.canWrite(OfflineActionKind.consent), isFalse);
        expect(
          offline.controller
              .writeDecision(OfflineActionKind.consent)
              .blockReason,
          OfflineBlockReason.offline,
        );
        expect(offline.transport.requests, isEmpty);

        final FriendActionResult blocked = await offline.controller
            .cancelInvitation('fr_sent');
        expect(blocked.isSuccess, isFalse);
        expect(blocked.issue?.kind, FriendsIssueKind.offline);
        expect(offline.transport.requests, isEmpty);

        offline.transport.enqueueJson(
          200,
          body: <String, Object?>{
            'items': <Object?>[
              friendshipViewFixture(id: 'fr_active', displayName: 'Zoe'),
            ],
          },
        );
        offline.transport.enqueueJson(
          200,
          body: <String, Object?>{'items': <Object?>[]},
        );
        offline.connectivity.setStatus(ConnectionStatus.online);
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        expect(offline.transport.requests, hasLength(2));
        expect(offline.controller.isOffline, isFalse);
        expect(offline.controller.hasLoaded, isTrue);
        expect(
          offline.controller.allFriendships.single.friendship.id,
          'fr_active',
        );
        expect(offline.controller.canWrite(OfflineActionKind.consent), isTrue);
      });

      test('invite validates email locally, sends C-019, remembers the email, '
          'and prevents a duplicate submit while in flight', () async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();

        expect(
          (await harness.controller.submitInvite()).issue?.kind,
          FriendsIssueKind.invalidEmailRequired,
        );
        harness.controller.updateInviteEmail('not-an-email');
        expect(
          (await harness.controller.submitInvite()).issue?.kind,
          FriendsIssueKind.invalidEmailFormat,
        );
        expect(harness.transport.requests, hasLength(2));

        harness.controller.updateInviteEmail('  sam@example.com ');
        harness.controller.setInviteComposerOpen(true);
        final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
        harness.transport.handler = (CoreHttpRequest request, int _) =>
            gate.future;
        final Future<FriendActionResult> first = harness.controller
            .submitInvite();
        await Future<void>.delayed(Duration.zero);
        expect(harness.controller.isInviting, isTrue);
        final FriendActionResult duplicate = await harness.controller
            .submitInvite();
        expect(duplicate.issue?.kind, FriendsIssueKind.busy);
        expect(harness.transport.requests, hasLength(3));

        gate.complete(
          friendshipsJsonResponse(
            201,
            sentPendingFixture(id: 'fr_new', displayName: 'Sam'),
          ),
        );
        final FriendActionResult result = await first;
        expect(result.isSuccess, isTrue);
        expect(harness.controller.isInviting, isFalse);
        expect(harness.controller.isInviteComposerOpen, isFalse);
        expect(harness.controller.inviteEmail, isEmpty);
        expect(
          harness.controller.rememberedInviteEmail('fr_new'),
          'sam@example.com',
        );
        expect(
          harness.controller.allFriendships.single.friendship.id,
          'fr_new',
        );
        expect(jsonBodyOf(harness.transport.requests.last), <String, Object?>{
          'email': 'sam@example.com',
        });
        expect(
          harness.controller.takeFeedback()?.kind,
          FriendsFeedbackKind.invitationSent,
        );
      });

      test('invite 404 creates no friendship and exposes an inline retry that '
          'recovers', () async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();
        harness.controller.updateInviteEmail('missing@example.com');
        harness.transport.enqueueJson(404, body: friendsCoreErrorBody(404));

        final FriendActionResult failed = await harness.controller
            .submitInvite();
        expect(failed.isSuccess, isFalse);
        expect(failed.issue?.kind, FriendsIssueKind.emailNotFound);
        expect(harness.controller.allFriendships, isEmpty);
        expect(
          harness.controller.inviteIssue?.kind,
          FriendsIssueKind.emailNotFound,
        );
        expect(harness.controller.inviteRetryAvailable, isTrue);

        harness.transport.enqueueJson(
          201,
          body: sentPendingFixture(id: 'fr_new', displayName: 'Sam'),
        );
        await harness.controller.submitInvite();
        expect(harness.controller.inviteIssue, isNull);
        expect(harness.controller.allFriendships, hasLength(1));
      });

      test('repeated invite for a known pending friendship reports a resend '
          'and an active friendship reports already connected', () async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          friendships: <Map<String, Object?>>[
            sentPendingFixture(id: 'fr_sent', displayName: 'Sam'),
          ],
        );
        harness.controller.updateInviteEmail('sam@example.com');
        harness.transport.enqueueJson(
          200,
          body: sentPendingFixture(id: 'fr_sent', displayName: 'Sam'),
        );
        await harness.controller.submitInvite();
        expect(
          harness.controller.takeFeedback()?.kind,
          FriendsFeedbackKind.invitationResent,
        );

        harness.controller.updateInviteEmail('zoe@example.com');
        harness.transport.enqueueJson(
          200,
          body: friendshipViewFixture(id: 'fr_active', displayName: 'Zoe'),
        );
        await harness.controller.submitInvite();
        expect(
          harness.controller.takeFeedback()?.kind,
          FriendsFeedbackKind.alreadyConnected,
        );
      });

      test('invite failures map network, server, protocol, and 401 without '
          'creating a friendship', () async {
        final List<
          ({
            Future<CoreHttpResponse> Function() response,
            FriendsIssueKind expected,
          })
        >
        scenarios =
            <
              ({
                Future<CoreHttpResponse> Function() response,
                FriendsIssueKind expected,
              })
            >[
              (
                response: () async =>
                    throw const CoreTransportException(message: 'offline'),
                expected: FriendsIssueKind.network,
              ),
              (
                response: () async =>
                    friendshipsJsonResponse(503, friendsCoreErrorBody(503)),
                expected: FriendsIssueKind.serviceUnavailable,
              ),
              (
                response: () async => CoreHttpResponse(
                  statusCode: 201,
                  headers: <String, String>{},
                  body: 'not-json',
                ),
                expected: FriendsIssueKind.unexpectedResponse,
              ),
              (
                response: () async =>
                    friendshipsJsonResponse(401, friendsCoreErrorBody(401)),
                expected: FriendsIssueKind.unauthorized,
              ),
            ];
        for (final scenario in scenarios) {
          final FriendsTestHarness harness = FriendsTestHarness();
          addTearDown(harness.dispose);
          await harness.loadInitial();
          harness.controller.updateInviteEmail('sam@example.com');
          harness.transport.handler = (CoreHttpRequest request, int _) =>
              scenario.response();
          final FriendActionResult result = await harness.controller
              .submitInvite();
          expect(result.issue?.kind, scenario.expected);
          expect(harness.controller.allFriendships, isEmpty);
          expect(harness.controller.inviteRetryAvailable, isTrue);
        }
      });

      test('consent records only the acting owner decision through C-020 and '
          'never changes state optimistically', () async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          friendships: <Map<String, Object?>>[
            receivedPendingFixture(id: 'fr_received', displayName: 'Riley'),
          ],
        );
        final FriendshipView before = harness.controller.friendshipById(
          'fr_received',
        )!;
        expect(harness.controller.isReceivedPending(before), isTrue);
        expect(harness.controller.consentChoiceFor('fr_received'), isNull);

        harness.controller.selectConsentChoice(
          'fr_received',
          ConsentChoice.consent,
        );
        final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
        harness.transport.handler = (CoreHttpRequest request, int _) =>
            gate.future;
        final Future<FriendActionResult> first = harness.controller
            .respondToConsent('fr_received');
        await Future<void>.delayed(Duration.zero);
        expect(harness.controller.isFriendBusy('fr_received'), isTrue);
        final FriendshipView during = harness.controller.friendshipById(
          'fr_received',
        )!;
        expect(during.friendship.status, FriendshipStatus.pending);
        expect(harness.controller.ownConsent(during), ConsentStatus.pending);
        final FriendActionResult duplicate = await harness.controller
            .respondToConsent('fr_received');
        expect(duplicate.issue?.kind, FriendsIssueKind.busy);
        expect(harness.transport.requests, hasLength(3));

        gate.complete(
          friendshipsJsonResponse(
            200,
            friendshipViewFixture(
              id: 'fr_received',
              displayName: 'Riley',
              otherId: 'acc_2',
              direction: 'received',
              status: 'active',
              accountAId: 'acc_2',
              accountBId: 'acc_1',
              aConsent: 'consented',
              bConsent: 'consented',
            ),
          ),
        );
        final FriendActionResult result = await first;
        expect(result.isSuccess, isTrue);
        expect(harness.controller.isFriendBusy('fr_received'), isFalse);
        final FriendshipView after = harness.controller.friendshipById(
          'fr_received',
        )!;
        expect(after.friendship.status, FriendshipStatus.active);
        expect(harness.controller.ownConsent(after), ConsentStatus.consented);
        expect(jsonBodyOf(harness.transport.requests.last), <String, Object?>{
          'decision': 'consent',
        });
        expect(
          harness.transport.requests.last.uri.path,
          '/v1/friendships/fr_received/consent',
        );
        expect(
          harness.controller.takeFeedback()?.kind,
          FriendsFeedbackKind.bothConsented,
        );
      });

      test('consent decline and withdraw send their wire decisions', () async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          friendships: <Map<String, Object?>>[
            receivedPendingFixture(id: 'fr_received', displayName: 'Riley'),
          ],
        );
        harness.controller.selectConsentChoice(
          'fr_received',
          ConsentChoice.decline,
        );
        harness.transport.enqueueJson(
          200,
          body: friendshipViewFixture(
            id: 'fr_received',
            displayName: 'Riley',
            otherId: 'acc_2',
            direction: 'received',
            status: 'withdrawn',
            accountAId: 'acc_2',
            accountBId: 'acc_1',
            aConsent: 'consented',
            bConsent: 'declined',
          ),
        );
        await harness.controller.respondToConsent('fr_received');
        expect(jsonBodyOf(harness.transport.requests.last), <String, Object?>{
          'decision': 'decline',
        });
        expect(
          harness.controller.takeFeedback()?.kind,
          FriendsFeedbackKind.invitationDeclined,
        );

        harness.transport.enqueueJson(
          200,
          body: friendshipViewFixture(
            id: 'fr_received',
            displayName: 'Riley',
            otherId: 'acc_2',
            direction: 'received',
            status: 'withdrawn',
            accountAId: 'acc_2',
            accountBId: 'acc_1',
            aConsent: 'consented',
            bConsent: 'withdrawn',
          ),
        );
        await harness.controller.withdrawConsent('fr_received');
        expect(jsonBodyOf(harness.transport.requests.last), <String, Object?>{
          'decision': 'withdraw',
        });
        expect(
          harness.controller.takeFeedback()?.kind,
          FriendsFeedbackKind.consentWithdrawn,
        );
      });

      test('consent error keeps the received invitation unchanged and inline '
          'retry recovers', () async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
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

        final FriendActionResult failed = await harness.controller
            .respondToConsent('fr_received');
        expect(failed.isSuccess, isFalse);
        expect(failed.issue?.kind, FriendsIssueKind.serviceUnavailable);
        final FriendshipView unchanged = harness.controller.friendshipById(
          'fr_received',
        )!;
        expect(unchanged.friendship.status, FriendshipStatus.pending);
        expect(harness.controller.ownConsent(unchanged), ConsentStatus.pending);
        expect(
          harness.controller.inlineIssue?.kind,
          FriendsIssueKind.serviceUnavailable,
        );
        expect(harness.controller.canRetryInlineIssue, isTrue);
        expect(
          harness.controller.consentChoiceFor('fr_received'),
          ConsentChoice.consent,
        );

        harness.transport.enqueueJson(
          200,
          body: friendshipViewFixture(
            id: 'fr_received',
            displayName: 'Riley',
            otherId: 'acc_2',
            direction: 'received',
            status: 'active',
            accountAId: 'acc_2',
            accountBId: 'acc_1',
          ),
        );
        await harness.controller.retryInlineAction();
        expect(harness.controller.inlineIssue, isNull);
        expect(
          harness.controller.friendshipById('fr_received')!.friendship.status,
          FriendshipStatus.active,
        );
        expect(harness.transport.requests, hasLength(4));
      });

      test('consent is blocked offline without a request', () async {
        final FriendsTestHarness online = FriendsTestHarness();
        await online.loadInitial(
          friendships: <Map<String, Object?>>[
            receivedPendingFixture(id: 'fr_received', displayName: 'Riley'),
          ],
        );
        await online.dispose();
        final FriendsTestHarness seeded = FriendsTestHarness(
          connection: ConnectionStatus.offline,
          cacheStore: online.offlineStore,
        );
        addTearDown(seeded.dispose);
        await seeded.controller.initialize();
        expect(seeded.controller.hasLoaded, isTrue);
        seeded.controller.selectConsentChoice(
          'fr_received',
          ConsentChoice.consent,
        );
        final FriendActionResult result = await seeded.controller
            .respondToConsent('fr_received');
        expect(result.issue?.kind, FriendsIssueKind.offline);
        expect(seeded.transport.requests, isEmpty);
      });

      test('cancel invitation uses C-021, reports feedback, and retries after '
          'failure', () async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          friendships: <Map<String, Object?>>[
            sentPendingFixture(id: 'fr_sent', displayName: 'Sam'),
          ],
        );
        harness.transport.enqueueJson(500, body: friendsCoreErrorBody(500));
        final FriendActionResult failed = await harness.controller
            .cancelInvitation('fr_sent');
        expect(failed.issue?.kind, FriendsIssueKind.serviceUnavailable);
        expect(
          harness.controller.friendshipById('fr_sent')!.friendship.status,
          FriendshipStatus.pending,
        );
        expect(harness.controller.inlineIssue, isNotNull);

        harness.transport.enqueueJson(
          200,
          body: friendshipViewFixture(
            id: 'fr_sent',
            displayName: 'Sam',
            direction: 'sent',
            status: 'withdrawn',
            aConsent: 'withdrawn',
            bConsent: 'pending',
          ),
        );
        await harness.controller.retryInlineAction();
        expect(
          harness.controller.friendshipById('fr_sent')!.friendship.status,
          FriendshipStatus.withdrawn,
        );
        expect(harness.controller.inlineIssue, isNull);
        expect(
          harness.controller.takeFeedback()?.kind,
          FriendsFeedbackKind.invitationCanceled,
        );
        expect(harness.transport.requests.last.method, CoreHttpMethod.delete);
      });

      test(
        'remove friend uses C-021 and keeps the friendship active on failure',
        () async {
          final FriendsTestHarness harness = FriendsTestHarness();
          addTearDown(harness.dispose);
          await harness.loadInitial(
            friendships: <Map<String, Object?>>[
              friendshipViewFixture(id: 'fr_active', displayName: 'Zoe'),
            ],
          );
          harness.transport.enqueueJson(500, body: friendsCoreErrorBody(500));
          final FriendActionResult failed = await harness.controller
              .removeFriend('fr_active');
          expect(failed.isSuccess, isFalse);
          expect(
            harness.controller.friendshipById('fr_active')!.friendship.status,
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
          await harness.controller.retryInlineAction();
          expect(
            harness.controller.friendshipById('fr_active')!.friendship.status,
            FriendshipStatus.withdrawn,
          );
          expect(
            harness.controller.takeFeedback()?.kind,
            FriendsFeedbackKind.friendRemoved,
          );
        },
      );

      test('resend invitation validates, posts C-019, remembers the email, '
          'and maps 404 to emailNotFound', () async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          friendships: <Map<String, Object?>>[
            sentPendingFixture(id: 'fr_sent', displayName: 'Sam'),
          ],
        );

        expect(
          (await harness.controller.resendInvitation(
            'fr_sent',
            ' ',
          )).issue?.kind,
          FriendsIssueKind.invalidEmailRequired,
        );
        expect(
          (await harness.controller.resendInvitation(
            'fr_sent',
            'bad',
          )).issue?.kind,
          FriendsIssueKind.invalidEmailFormat,
        );
        expect(harness.transport.requests, hasLength(2));

        harness.transport.enqueueJson(404, body: friendsCoreErrorBody(404));
        expect(
          (await harness.controller.resendInvitation(
            'fr_sent',
            'missing@example.com',
          )).issue?.kind,
          FriendsIssueKind.emailNotFound,
        );

        harness.transport.enqueueJson(
          200,
          body: sentPendingFixture(id: 'fr_sent', displayName: 'Sam'),
        );
        final FriendActionResult result = await harness.controller
            .resendInvitation('fr_sent', 'sam@example.com');
        expect(result.isSuccess, isTrue);
        expect(
          harness.controller.rememberedInviteEmail('fr_sent'),
          'sam@example.com',
        );
        expect(jsonBodyOf(harness.transport.requests.last), <String, Object?>{
          'email': 'sam@example.com',
        });
        expect(
          harness.controller.takeFeedback()?.kind,
          FriendsFeedbackKind.invitationResent,
        );
      });

      test('block updates only after server confirmation and reports failure '
          'without optimistic state', () async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          friendships: <Map<String, Object?>>[
            friendshipViewFixture(id: 'fr_active', displayName: 'Zoe'),
          ],
        );
        final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
        harness.transport.handler = (CoreHttpRequest request, int _) =>
            gate.future;
        final Future<FriendActionResult> pending = harness.controller
            .blockFriendship('fr_active');
        await Future<void>.delayed(Duration.zero);
        expect(
          harness.controller.friendshipById('fr_active')!.friendship.status,
          FriendshipStatus.active,
        );
        gate.complete(
          friendshipsJsonResponse(
            200,
            friendshipViewFixture(
              id: 'fr_active',
              displayName: 'Zoe',
              status: 'blocked',
              aConsent: 'withdrawn',
              bConsent: 'consented',
              blockedBy: 'acc_1',
            ),
          ),
        );
        await pending;
        final FriendshipView blocked = harness.controller.friendshipById(
          'fr_active',
        )!;
        expect(blocked.friendship.status, FriendshipStatus.blocked);
        expect(harness.controller.blockedByActingOwner(blocked), isTrue);
        expect(
          harness.controller.takeFeedback()?.kind,
          FriendsFeedbackKind.blocked,
        );
        expect(harness.transport.requests.last.method, CoreHttpMethod.post);
        expect(
          harness.transport.requests.last.uri.path,
          '/v1/friendships/fr_active/block',
        );

        harness.transport.handler = null;
        harness.transport.enqueueJson(500, body: friendsCoreErrorBody(500));
        final FriendActionResult failed = await harness.controller
            .blockFriendship('fr_active');
        expect(failed.issue?.kind, FriendsIssueKind.serviceUnavailable);
      });

      test(
        'unblock uses DELETE C-022 and surfaces an inline retry on failure',
        () async {
          final FriendsTestHarness harness = FriendsTestHarness();
          addTearDown(harness.dispose);
          await harness.loadInitial(
            friendships: <Map<String, Object?>>[
              blockedByMeFixture(id: 'fr_blocked', displayName: 'Morgan'),
            ],
          );
          harness.transport.enqueueJson(500, body: friendsCoreErrorBody(500));
          final FriendActionResult failed = await harness.controller
              .unblockFriendship('fr_blocked');
          expect(failed.issue?.kind, FriendsIssueKind.serviceUnavailable);
          expect(
            harness.controller.friendshipById('fr_blocked')!.friendship.status,
            FriendshipStatus.blocked,
          );
          expect(harness.controller.inlineIssue, isNotNull);

          harness.transport.enqueueJson(
            200,
            body: friendshipViewFixture(
              id: 'fr_blocked',
              displayName: 'Morgan',
              otherId: 'acc_3',
              direction: 'sent',
              status: 'pending',
              accountAId: 'acc_1',
              accountBId: 'acc_3',
              aConsent: 'pending',
              bConsent: 'pending',
            ),
          );
          await harness.controller.retryInlineAction();
          expect(
            harness.controller.friendshipById('fr_blocked')!.friendship.status,
            FriendshipStatus.pending,
          );
          expect(
            harness.controller.takeFeedback()?.kind,
            FriendsFeedbackKind.unblocked,
          );
          expect(harness.transport.requests.last.method, CoreHttpMethod.delete);
          expect(
            harness.transport.requests.last.uri.path,
            '/v1/friendships/fr_blocked/block',
          );
        },
      );

      test('safety report C-054 posts reason and trimmed description, omits '
          'blank values, validates length, and prevents duplicates', () async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          friendships: <Map<String, Object?>>[
            friendshipViewFixture(id: 'fr_active', displayName: 'Zoe'),
          ],
        );
        final FriendshipView view = harness.controller.friendshipById(
          'fr_active',
        )!;

        harness.transport.enqueueJson(201, body: safetyReportJson());
        await harness.controller.submitSafetyReport(
          view,
          reason: ReportReasonChoice.spam,
          description: '  repeated messages  ',
        );
        final Map<String, Object?> body = jsonBodyOf(
          harness.transport.requests.last,
        );
        expect(body['reportedAccountId'], 'acc_2');
        expect(body['reportedFriendshipId'], 'fr_active');
        expect(body['reasonCode'], 'spam');
        expect(body['descriptionText'], 'repeated messages');
        expect(harness.transport.requests.last.uri.path, '/v1/safety-reports');
        expect(
          harness.controller.takeFeedback()?.kind,
          FriendsFeedbackKind.reportSubmitted,
        );

        harness.transport.enqueueJson(201, body: safetyReportJson(id: 'sr_2'));
        await harness.controller.submitSafetyReport(
          view,
          reason: ReportReasonChoice.noReason,
          description: '   ',
        );
        final Map<String, Object?> noReasonBody = jsonBodyOf(
          harness.transport.requests.last,
        );
        expect(noReasonBody.containsKey('reasonCode'), isFalse);
        expect(noReasonBody.containsKey('descriptionText'), isFalse);

        final FriendActionResult tooLong = await harness.controller
            .submitSafetyReport(
              view,
              reason: ReportReasonChoice.other,
              description: 'a' * 2001,
            );
        expect(tooLong.issue?.kind, FriendsIssueKind.descriptionTooLong);

        final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
        harness.transport.handler = (CoreHttpRequest request, int _) =>
            gate.future;
        final Future<FriendActionResult> first = harness.controller
            .submitSafetyReport(view, reason: ReportReasonChoice.spam);
        await Future<void>.delayed(Duration.zero);
        final FriendActionResult duplicate = await harness.controller
            .submitSafetyReport(view, reason: ReportReasonChoice.spam);
        expect(duplicate.issue?.kind, FriendsIssueKind.busy);
        gate.complete(
          friendshipsJsonResponse(201, safetyReportJson(id: 'sr_3')),
        );
        expect((await first).isSuccess, isTrue);
      });

      test(
        'friend group validation and create C-023 save members sorted',
        () async {
          final FriendsTestHarness harness = FriendsTestHarness();
          addTearDown(harness.dispose);
          await harness.loadInitial(
            friendships: <Map<String, Object?>>[
              friendshipViewFixture(
                id: 'fr_a',
                displayName: 'Zoe',
                otherId: 'acc_z',
              ),
              friendshipViewFixture(
                id: 'fr_b',
                displayName: 'Sam',
                otherId: 'acc_s',
              ),
            ],
          );
          harness.controller.startCreateGroup();
          expect(harness.controller.isGroupComposerOpen, isTrue);
          expect(
            (await harness.controller.saveGroup()).issue?.kind,
            FriendsIssueKind.invalidGroupNameRequired,
          );
          harness.controller.updateGroupName('x' * 51);
          expect(
            (await harness.controller.saveGroup()).issue?.kind,
            FriendsIssueKind.invalidGroupNameTooLong,
          );
          expect(harness.transport.requests, hasLength(2));

          harness.controller.updateGroupName('  Crew  ');
          harness.controller.toggleGroupMember('acc_z', true);
          harness.controller.toggleGroupMember('acc_s', true);
          harness.transport.enqueueJson(
            201,
            body: friendGroupViewFixture(
              id: 'fg_new',
              name: 'Crew',
              members: const <({String id, String displayName})>[
                (id: 'acc_s', displayName: 'Sam'),
                (id: 'acc_z', displayName: 'Zoe'),
              ],
            ),
          );
          final FriendActionResult result = await harness.controller
              .saveGroup();
          expect(result.isSuccess, isTrue);
          expect(harness.controller.isGroupComposerOpen, isFalse);
          expect(harness.controller.friendGroups, hasLength(1));
          expect(jsonBodyOf(harness.transport.requests.last), <String, Object?>{
            'name': 'Crew',
            'memberAccountIds': <String>['acc_s', 'acc_z'],
          });
          expect(
            harness.controller.takeFeedback()?.kind,
            FriendsFeedbackKind.groupSaved,
          );
        },
      );

      test('friend group save failure keeps the composer and retries; update '
          'C-024 replaces name and members', () async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          friendships: <Map<String, Object?>>[
            friendshipViewFixture(
              id: 'fr_a',
              displayName: 'Zoe',
              otherId: 'acc_z',
            ),
          ],
          groups: <Map<String, Object?>>[
            friendGroupViewFixture(
              id: 'fg_1',
              name: 'Old',
              members: const <({String id, String displayName})>[
                (id: 'acc_z', displayName: 'Zoe'),
              ],
            ),
          ],
        );
        harness.controller.startEditGroup(
          harness.controller.friendGroups.single,
        );
        expect(harness.controller.groupNameDraft, 'Old');
        expect(harness.controller.selectedMemberIds, <String>{'acc_z'});
        harness.controller.updateGroupName('New');
        harness.transport.enqueueJson(500, body: friendsCoreErrorBody(500));
        final FriendActionResult failed = await harness.controller.saveGroup();
        expect(failed.issue?.kind, FriendsIssueKind.serviceUnavailable);
        expect(harness.controller.isGroupComposerOpen, isTrue);
        expect(harness.controller.groupIssue, isNotNull);
        expect(harness.controller.groupRetryAvailable, isTrue);
        expect(harness.controller.friendGroups.single.friendGroup.name, 'Old');

        harness.transport.enqueueJson(
          200,
          body: friendGroupViewFixture(
            id: 'fg_1',
            name: 'New',
            members: const <({String id, String displayName})>[
              (id: 'acc_z', displayName: 'Zoe'),
            ],
          ),
        );
        await harness.controller.saveGroup();
        expect(harness.controller.groupIssue, isNull);
        expect(harness.controller.friendGroups.single.friendGroup.name, 'New');
        final CoreHttpRequest update = harness.transport.requests.last;
        expect(update.method, CoreHttpMethod.patch);
        expect(update.uri.path, '/v1/friend-groups/fg_1');
        expect(jsonBodyOf(update), <String, Object?>{
          'name': 'New',
          'memberAccountIds': <String>['acc_z'],
        });
      });

      test('scoped policy rules read C-035 and filter to the selected friend '
          'group', () async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          groups: <Map<String, Object?>>[friendGroupViewFixture()],
        );
        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{
            'items': <Object?>[
              policyRuleJson(
                id: 'pr_group_1',
                actionCategory: 'messaging',
                scopeType: 'friendGroup',
                scopeFriendGroupId: 'fg_1',
                effect: 'deny',
              ),
              policyRuleJson(
                id: 'pr_group_1_scheduling',
                actionCategory: 'scheduling',
                scopeType: 'friendGroup',
                scopeFriendGroupId: 'fg_1',
                effect: 'approvalRequired',
              ),
              policyRuleJson(
                id: 'pr_other_group',
                actionCategory: 'dataSharing',
                scopeType: 'friendGroup',
                scopeFriendGroupId: 'fg_other',
                effect: 'allow',
              ),
              policyRuleJson(
                id: 'pr_friend',
                actionCategory: 'purchases',
                scopeType: 'friend',
                scopeAccountId: 'acc_2',
                effect: 'allow',
              ),
              policyRuleJson(
                id: 'pr_all',
                actionCategory: 'messaging',
                scopeType: 'allFriends',
                effect: 'allow',
              ),
            ],
          },
        );
        final List<PolicyRule>? rules = await harness.controller
            .loadScopedPolicyRules('fg_1');
        expect(rules, isNotNull);
        expect(rules!.map((PolicyRule rule) => rule.id), <String>[
          'pr_group_1',
          'pr_group_1_scheduling',
        ]);
        expect(rules[0].actionCategory, PolicyActionCategory.messaging);
        expect(rules[0].effect, PolicyEffect.deny);
        expect(rules[1].actionCategory, PolicyActionCategory.scheduling);
        expect(rules[1].effect, PolicyEffect.approvalRequired);
        expect(harness.controller.inlineIssue, isNull);
        final CoreHttpRequest request = harness.transport.requests.last;
        expect(request.method, CoreHttpMethod.get);
        expect(request.uri.path, '/v1/policy-rules');
        expect(request.headers['X-Correlation-Id'], 'corr-friends-test');
        expect(request.headers['Authorization'], 'Bearer access-friends');
      });

      test('scoped policy rule read failure exposes an inline retry and '
          'recovers without inventing rules locally', () async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          groups: <Map<String, Object?>>[friendGroupViewFixture()],
        );
        harness.transport.enqueueJson(500, body: friendsCoreErrorBody(500));
        expect(await harness.controller.loadScopedPolicyRules('fg_1'), isNull);
        expect(
          harness.controller.inlineIssue?.kind,
          FriendsIssueKind.serviceUnavailable,
        );
        expect(harness.controller.canRetryInlineIssue, isTrue);

        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{'items': <Object?>[]},
        );
        await harness.controller.retryInlineAction();
        expect(harness.controller.inlineIssue, isNull);
        expect(harness.transport.requests.last.uri.path, '/v1/policy-rules');

        harness.connectivity.setStatus(ConnectionStatus.offline);
        await Future<void>.delayed(Duration.zero);
        final int requests = harness.transport.requests.length;
        expect(await harness.controller.loadScopedPolicyRules('fg_1'), isNull);
        expect(harness.controller.inlineIssue?.kind, FriendsIssueKind.offline);
        expect(harness.transport.requests, hasLength(requests));
      });

      test('scoped policy rule read rejects malformed C-035 payloads and '
          'keeps deletion blocked with an inline retry', () async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          groups: <Map<String, Object?>>[friendGroupViewFixture()],
        );
        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{
            'items': <Object?>[
              <String, Object?>{
                ...policyRuleJson(
                  id: 'pr_group',
                  scopeType: 'friendGroup',
                  scopeFriendGroupId: 'fg_1',
                ),
                'unexpectedField': true,
              },
            ],
          },
        );
        expect(await harness.controller.loadScopedPolicyRules('fg_1'), isNull);
        expect(
          harness.controller.inlineIssue?.kind,
          FriendsIssueKind.unexpectedResponse,
        );
        expect(harness.controller.canRetryInlineIssue, isTrue);
      });

      test('delete friend group uses C-024, keeps group on failure, blocks '
          'offline, and removes on success', () async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          groups: <Map<String, Object?>>[
            friendGroupViewFixture(id: 'fg_1', name: 'Crew'),
          ],
        );
        harness.transport.enqueueJson(500, body: friendsCoreErrorBody(500));
        final FriendActionResult failed = await harness.controller
            .deleteFriendGroup('fg_1');
        expect(failed.issue?.kind, FriendsIssueKind.serviceUnavailable);
        expect(harness.controller.friendGroups, hasLength(1));
        expect(
          harness.controller.friendGroups.single.members
              .map(
                (FriendGroupMemberView member) =>
                    member.membership.memberAccountId,
              )
              .toList(),
          <String>['acc_2'],
        );

        harness.transport.enqueue(_noContent());
        final FriendActionResult success = await harness.controller
            .deleteFriendGroup('fg_1');
        expect(success.isSuccess, isTrue);
        expect(harness.controller.friendGroups, isEmpty);
        expect(
          harness.controller.takeFeedback()?.kind,
          FriendsFeedbackKind.groupDeleted,
        );
        expect(harness.transport.requests.last.method, CoreHttpMethod.delete);
        expect(
          harness.transport.requests.last.uri.path,
          '/v1/friend-groups/fg_1',
        );

        harness.connectivity.setStatus(ConnectionStatus.offline);
        final FriendActionResult offline = await harness.controller
            .deleteFriendGroup('fg_1');
        expect(offline.issue?.kind, FriendsIssueKind.offline);
        expect(harness.transport.requests, hasLength(4));
      });

      test('offline cache saves friendship and group projections without '
          'credentials or tokens', () async {
        final FriendsTestHarness harness = FriendsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          friendships: <Map<String, Object?>>[
            friendshipViewFixture(id: 'fr_active', displayName: 'Zoe'),
          ],
          groups: <Map<String, Object?>>[friendGroupViewFixture()],
        );
        final OfflineCacheEntry? entry = await harness.offlineCache!
            .readReadView('friends.connections.v1');
        expect(entry, isNotNull);
        expect(entry!.payload['friendships'], isA<List<Object?>>());
        expect(entry.payload['friendGroups'], isA<List<Object?>>());
        final String raw = (await harness.offlineStore.read(
          'friends.connections.v1',
        ))!;
        expect(raw.contains('access-friends'), isFalse);
        expect(raw.contains('refresh-friends'), isFalse);
      });
    },
  );
}
