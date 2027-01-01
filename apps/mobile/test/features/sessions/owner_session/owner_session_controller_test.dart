import 'dart:async';

import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/sessions/owner_session/owner_session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../core/network/fake_core_transport.dart';
import 'owner_session_test_harness.dart';

void main() {
  group('Screen 3 Owner Session controller (FEAT-003, FEAT-010, C-026, C-027, '
      'C-043)', () {
    test('loads C-026 session detail and C-027 current-session messages with '
        'correlation id and bearer token', () async {
      final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        messages: <Map<String, Object?>>[
          sessionMessageJson(id: 'sm_1', body: 'Plan dinner for Saturday.'),
          sessionMessageJson(
            id: 'sm_2',
            senderKind: 'personalAgent',
            senderAccountId: 'acc_1',
            senderPersonalAgentId: 'pa_1',
            body: 'Here is a plan.',
          ),
        ],
      );

      expect(harness.controller.hasLoaded, isTrue);
      expect(harness.controller.isLoading, isFalse);
      expect(harness.controller.loadIssue, isNull);
      expect(harness.controller.sessionTitle, 'Weekend plans');
      expect(
        harness.controller.messages.map(
          (SessionMessage message) => message.body,
        ),
        <String>['Plan dinner for Saturday.', 'Here is a plan.'],
      );
      expect(harness.transport.requests, hasLength(2));
      expect(harness.transport.requests[0].method, CoreHttpMethod.get);
      expect(harness.transport.requests[0].uri.path, '/v1/owner-sessions/os_1');
      expect(
        harness.transport.requests[1].uri.path,
        '/v1/owner-sessions/os_1/messages',
      );
      expect(
        harness.transport.requests[1].uri.queryParameters.containsKey('q'),
        isFalse,
      );
      for (final CoreHttpRequest request in harness.transport.requests) {
        expect(request.headers['X-Correlation-Id'], 'corr-owner-session-test');
        expect(request.headers['Authorization'], 'Bearer access-owner-session');
      }
    });

    test('initial load failure exposes an inline retry, maps failure kinds, '
        'and refresh recovers', () async {
      final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
      addTearDown(harness.dispose);
      harness.transport.enqueueJson(500, body: errorJson(code: 'error'));
      await harness.controller.initialize();

      expect(harness.controller.hasLoaded, isFalse);
      expect(
        harness.controller.loadIssue?.kind,
        OwnerSessionIssueKind.serviceUnavailable,
      );

      harness.transport.enqueueJson(200, body: ownerSessionJson(id: 'os_1'));
      harness.transport.enqueueJson(
        200,
        body: <String, Object?>{'items': <Object?>[]},
      );
      await harness.controller.refresh();
      expect(harness.controller.hasLoaded, isTrue);
      expect(harness.controller.loadIssue, isNull);
      expect(harness.controller.isLoading, isFalse);
    });

    test(
      'load failure kinds map from contract and transport failures',
      () async {
        final List<
          ({
            String label,
            CoreHttpResponse Function()? response,
            bool transportFailure,
            OwnerSessionIssueKind expected,
          })
        >
        scenarios =
            <
              ({
                String label,
                CoreHttpResponse Function()? response,
                bool transportFailure,
                OwnerSessionIssueKind expected,
              })
            >[
              (
                label: 'transport',
                response: null,
                transportFailure: true,
                expected: OwnerSessionIssueKind.network,
              ),
              (
                label: 'protocol',
                response: () => CoreHttpResponse(
                  statusCode: 200,
                  headers: const <String, String>{},
                  body: 'not-json',
                ),
                transportFailure: false,
                expected: OwnerSessionIssueKind.unexpectedResponse,
              ),
              (
                label: 'unauthorized',
                response: () => ownerSessionJsonResponse(
                  401,
                  errorJson(code: 'unauthorized', message: 'sign in'),
                ),
                transportFailure: false,
                expected: OwnerSessionIssueKind.unauthorized,
              ),
              (
                label: 'permission',
                response: () => ownerSessionJsonResponse(
                  403,
                  errorJson(code: 'forbidden', message: 'no'),
                ),
                transportFailure: false,
                expected: OwnerSessionIssueKind.permissionDenied,
              ),
              (
                label: 'not found',
                response: () => ownerSessionJsonResponse(
                  404,
                  errorJson(code: 'not_found', message: 'missing'),
                ),
                transportFailure: false,
                expected: OwnerSessionIssueKind.notFound,
              ),
              (
                label: 'conflict',
                response: () => ownerSessionJsonResponse(
                  409,
                  errorJson(code: 'conflict', message: 'changed'),
                ),
                transportFailure: false,
                expected: OwnerSessionIssueKind.conflict,
              ),
              (
                label: 'throttled',
                response: () => ownerSessionJsonResponse(
                  429,
                  errorJson(
                    code: 'throttled',
                    message: 'slow down',
                    retryAfterSeconds: 7,
                  ),
                ),
                transportFailure: false,
                expected: OwnerSessionIssueKind.throttled,
              ),
            ];
        for (final scenario in scenarios) {
          final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
          addTearDown(harness.dispose);
          harness.transport.handler = (CoreHttpRequest request, int _) async {
            if (scenario.transportFailure) {
              throw const CoreTransportException(message: 'down');
            }
            return scenario.response!();
          };
          await harness.controller.initialize();
          expect(
            harness.controller.loadIssue?.kind,
            scenario.expected,
            reason: scenario.label,
          );
          if (scenario.expected == OwnerSessionIssueKind.unauthorized) {
            expect(harness.controller.requiresReauth, isTrue);
          }
          if (scenario.expected == OwnerSessionIssueKind.throttled) {
            expect(harness.controller.loadIssue?.retryAfterSeconds, 7);
          }
        }
      },
    );

    test('offline start reads cached messages read-only and keeps the local '
        'draft; reconnect refreshes before enabling writes', () async {
      final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
      final OwnerSessionTestHarness online = OwnerSessionTestHarness(
        cacheStore: store,
      );
      await online.loadInitial(
        messages: <Map<String, Object?>>[
          sessionMessageJson(id: 'sm_owner', body: 'Earlier question'),
          sessionMessageJson(
            id: 'sm_agent',
            senderKind: 'personalAgent',
            senderAccountId: 'acc_1',
            senderPersonalAgentId: 'pa_1',
            body: 'Earlier answer',
          ),
        ],
      );
      await online.dispose();

      final OwnerSessionTestHarness offline = OwnerSessionTestHarness(
        connection: ConnectionStatus.offline,
        cacheStore: store,
      );
      addTearDown(offline.dispose);
      await offline.controller.initialize();

      expect(offline.controller.hasLoaded, isTrue);
      expect(offline.controller.isOffline, isTrue);
      expect(
        offline.controller.messages.map(
          (SessionMessage message) => message.body,
        ),
        <String>['Earlier question', 'Earlier answer'],
      );
      expect(offline.transport.requests, isEmpty);
      expect(offline.controller.canSubmitTurn, isFalse);
      expect(offline.controller.canRenameTitle, isFalse);
      expect(offline.controller.canSearch, isFalse);
      expect(
        offline.controller
            .writeDecision(OfflineActionKind.ownerSessionTurn)
            .blockReason,
        OfflineBlockReason.offline,
      );

      offline.controller.updateComposerDraft('Keep this draft');
      expect(offline.controller.composerDraft, 'Keep this draft');
      final OwnerSessionActionResult blocked = await offline.controller
          .submitTurn();
      expect(blocked.isSuccess, isFalse);
      expect(blocked.issue?.kind, OwnerSessionIssueKind.offline);
      expect(offline.controller.composerDraft, 'Keep this draft');
      expect(offline.transport.requests, isEmpty);

      offline.transport.enqueueJson(
        200,
        body: ownerSessionJson(id: 'os_1', title: 'Fresh title'),
      );
      offline.transport.enqueueJson(
        200,
        body: <String, Object?>{
          'items': <Object?>[
            sessionMessageJson(id: 'sm_fresh', body: 'Fresh message'),
          ],
        },
      );
      offline.connectivity.setStatus(ConnectionStatus.online);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(offline.transport.requests, hasLength(2));
      expect(offline.controller.isOffline, isFalse);
      expect(offline.controller.sessionTitle, 'Fresh title');
      expect(offline.controller.messages.single.body, 'Fresh message');
      expect(offline.controller.composerDraft, 'Keep this draft');
      expect(offline.controller.canSubmitTurn, isTrue);
    });

    test(
      'offline start without a cache has no loaded session or messages',
      () async {
        final OwnerSessionTestHarness harness = OwnerSessionTestHarness(
          connection: ConnectionStatus.offline,
        );
        addTearDown(harness.dispose);
        await harness.controller.initialize();

        expect(harness.controller.hasLoaded, isFalse);
        expect(harness.controller.isOffline, isTrue);
        expect(harness.controller.messages, isEmpty);
        expect(harness.controller.canSubmitTurn, isFalse);
        expect(harness.transport.requests, isEmpty);
      },
    );

    test(
      'rename validates non-empty title, preserves the previous title on '
      'validation and server failure, retries, and cancels cleanly',
      () async {
        final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();
        harness.controller.startRenameTitle();
        expect(harness.controller.isRenamingTitle, isTrue);
        expect(harness.controller.titleDraft, 'Weekend plans');

        harness.controller.updateTitleDraft('   ');
        final OwnerSessionActionResult invalid = await harness.controller
            .saveTitle();
        expect(invalid.isSuccess, isFalse);
        expect(invalid.issue?.kind, OwnerSessionIssueKind.titleRequired);
        expect(harness.controller.sessionTitle, 'Weekend plans');
        expect(harness.controller.isRenamingTitle, isTrue);
        expect(
          harness.controller.titleIssue?.kind,
          OwnerSessionIssueKind.titleRequired,
        );
        expect(harness.controller.canRetryTitle, isFalse);
        expect(harness.transport.requests, hasLength(2));

        harness.controller.updateTitleDraft('Saturday dinner');
        harness.transport.enqueueJson(500, body: errorJson(code: 'error'));
        final OwnerSessionActionResult failed = await harness.controller
            .saveTitle();
        expect(failed.isSuccess, isFalse);
        expect(failed.issue?.kind, OwnerSessionIssueKind.serviceUnavailable);
        expect(harness.controller.sessionTitle, 'Weekend plans');
        expect(harness.controller.isRenamingTitle, isTrue);
        expect(harness.controller.titleDraft, 'Saturday dinner');
        expect(harness.controller.canRetryTitle, isTrue);
        expect(harness.transport.requests.last.method, CoreHttpMethod.patch);
        expect(
          harness.transport.requests.last.uri.path,
          '/v1/owner-sessions/os_1',
        );
        expect(jsonBodyOf(harness.transport.requests.last), <String, Object?>{
          'title': 'Saturday dinner',
        });

        harness.transport.enqueueJson(
          200,
          body: ownerSessionJson(id: 'os_1', title: 'Saturday dinner'),
        );
        final OwnerSessionActionResult retried = await harness.controller
            .retryTitleRename();
        expect(retried.isSuccess, isTrue);
        expect(harness.controller.sessionTitle, 'Saturday dinner');
        expect(harness.controller.isRenamingTitle, isFalse);
        expect(harness.controller.titleDraft, isEmpty);
        expect(harness.controller.titleIssue, isNull);
        expect(harness.transport.requests, hasLength(4));

        harness.controller.startRenameTitle();
        harness.controller.updateTitleDraft('Discarded');
        harness.controller.cancelRenameTitle();
        expect(harness.controller.isRenamingTitle, isFalse);
        expect(harness.controller.titleDraft, isEmpty);
        expect(harness.controller.sessionTitle, 'Saturday dinner');
        expect(harness.transport.requests, hasLength(4));
      },
    );

    test('rename prevents duplicate saves while in flight and is blocked '
        'offline without changing the previous title', () async {
      final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial();
      harness.controller.startRenameTitle();
      harness.controller.updateTitleDraft('New title');

      final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
      harness.transport.handler = (CoreHttpRequest request, int _) =>
          gate.future;
      final Future<OwnerSessionActionResult> first = harness.controller
          .saveTitle();
      await Future<void>.delayed(Duration.zero);
      expect(harness.controller.isSavingTitle, isTrue);
      final OwnerSessionActionResult duplicate = await harness.controller
          .saveTitle();
      expect(duplicate.issue?.kind, OwnerSessionIssueKind.busy);
      expect(harness.transport.requests, hasLength(3));

      gate.complete(
        ownerSessionJsonResponse(
          200,
          ownerSessionJson(id: 'os_1', title: 'New title'),
        ),
      );
      expect((await first).isSuccess, isTrue);
      expect(harness.controller.sessionTitle, 'New title');

      harness.connectivity.setStatus(ConnectionStatus.offline);
      expect(harness.controller.canRenameTitle, isFalse);
      harness.controller.startRenameTitle();
      harness.controller.updateTitleDraft('Offline rename');
      final OwnerSessionActionResult offlineResult = await harness.controller
          .saveTitle();
      expect(offlineResult.isSuccess, isFalse);
      expect(offlineResult.issue?.kind, OwnerSessionIssueKind.offline);
      expect(harness.controller.sessionTitle, 'New title');
      expect(harness.controller.isRenamingTitle, isTrue);
    });

    test('turn submission shows working state, prevents duplicates, appends '
        'C-027 messages, exposes search results and memory proposal, and '
        'creates no proposal confirmation or invitation', () async {
      final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        messages: <Map<String, Object?>>[
          sessionMessageJson(id: 'sm_1', body: 'Hello'),
        ],
      );
      harness.controller.updateComposerDraft('Plan dinner for Saturday.');

      final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
      harness.transport.handler = (CoreHttpRequest request, int _) {
        if (request.method == CoreHttpMethod.post) {
          return gate.future;
        }
        return Future<CoreHttpResponse>.value(
          ownerSessionJsonResponse(
            200,
            ownerSessionJson(
              id: 'os_1',
              title: 'Plan dinner for Saturday.',
              previewText: 'Here is a plan for Saturday.',
            ),
          ),
        );
      };
      final Future<OwnerSessionActionResult> first = harness.controller
          .submitTurn();
      await Future<void>.delayed(Duration.zero);

      expect(harness.controller.isSubmittingTurn, isTrue);
      expect(harness.controller.isAgentWorking, isTrue);
      expect(harness.controller.canSubmitTurn, isFalse);
      expect(harness.transport.requests, hasLength(3));
      expect(harness.transport.requests.last.method, CoreHttpMethod.post);
      expect(
        harness.transport.requests.last.uri.path,
        '/v1/owner-sessions/os_1/messages',
      );
      expect(jsonBodyOf(harness.transport.requests.last), <String, Object?>{
        'body': 'Plan dinner for Saturday.',
      });

      final OwnerSessionActionResult duplicate = await harness.controller
          .submitTurn();
      expect(duplicate.issue?.kind, OwnerSessionIssueKind.busy);
      expect(harness.transport.requests, hasLength(3));

      gate.complete(
        ownerSessionJsonResponse(
          201,
          sessionTurnResultJson(
            ownerSessionId: 'os_1',
            ownerMessage: sessionMessageJson(
              id: 'sm_turn_owner',
              ownerSessionId: 'os_1',
              body: 'Plan dinner for Saturday.',
            ),
            agentMessage: sessionMessageJson(
              id: 'sm_turn_agent',
              ownerSessionId: 'os_1',
              senderKind: 'personalAgent',
              senderAccountId: 'acc_1',
              senderPersonalAgentId: 'pa_1',
              body: 'Here is a plan for Saturday.',
            ),
            searchResults: <Object?>[
              sessionMessageJson(
                id: 'sm_match',
                ownerSessionId: 'os_1',
                body: 'I like the corner table.',
              ),
            ],
            memoryProposal: memoryProposalJson(),
            friendThreadProposal: friendThreadProposalJson(),
            addParticipantProposal: addParticipantProposalJson(),
          ),
        ),
      );

      final OwnerSessionActionResult result = await first;
      expect(result.isSuccess, isTrue);
      expect(harness.controller.isSubmittingTurn, isFalse);
      expect(harness.controller.isAgentWorking, isFalse);
      expect(harness.controller.composerDraft, isEmpty);
      expect(
        harness.controller.messages.map(
          (SessionMessage message) => message.body,
        ),
        <String>[
          'Hello',
          'Plan dinner for Saturday.',
          'Here is a plan for Saturday.',
        ],
      );
      expect(harness.controller.hasSearchResults, isTrue);
      expect(
        harness.controller.searchResults?.single.body,
        'I like the corner table.',
      );
      expect(harness.controller.hasMemoryPrompt, isTrue);
      expect(harness.controller.memoryLabelDraft, 'Dinner preference');
      expect(
        harness.controller.memoryDetailDraft,
        'Prefers vegetarian restaurants.',
      );
      expect(harness.controller.memorySavedNotice, isFalse);
      expect(harness.controller.sessionTitle, 'Plan dinner for Saturday.');
      expect(
        harness.controller.session?.previewText,
        'Here is a plan for Saturday.',
      );
      expect(harness.transport.requests, hasLength(4));
      expect(harness.transport.requests.last.method, CoreHttpMethod.get);
      expect(
        harness.transport.requests.last.uri.path,
        '/v1/owner-sessions/os_1',
      );
    });

    test('first completed turn refreshes the C-026 session so the server-defaulted '
        'title and preview appear without reload and persist in the offline cache', () async {
      final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
      final OwnerSessionTestHarness online = OwnerSessionTestHarness(
        cacheStore: store,
      );
      await online.loadInitial(
        session: ownerSessionJson(id: 'os_1', title: '', previewText: ''),
      );
      expect(online.controller.sessionTitle, isEmpty);

      online.controller.updateComposerDraft('Plan my week');
      online.transport.enqueueJson(
        201,
        body: sessionTurnResultJson(
          ownerSessionId: 'os_1',
          ownerMessage: sessionMessageJson(
            id: 'sm_turn_owner',
            ownerSessionId: 'os_1',
            body: 'Plan my week',
          ),
          agentMessage: sessionMessageJson(
            id: 'sm_turn_agent',
            ownerSessionId: 'os_1',
            senderKind: 'personalAgent',
            senderAccountId: 'acc_1',
            senderPersonalAgentId: 'pa_1',
            body: 'Here is a calm plan for your week.',
          ),
        ),
      );
      online.transport.enqueueJson(
        200,
        body: ownerSessionJson(
          id: 'os_1',
          title: 'Plan my week',
          previewText: 'Here is a calm plan for your week.',
        ),
      );
      final OwnerSessionActionResult result = await online.controller
          .submitTurn();

      expect(result.isSuccess, isTrue);
      expect(online.controller.sessionTitle, 'Plan my week');
      expect(
        online.controller.session?.previewText,
        'Here is a calm plan for your week.',
      );
      expect(online.transport.requests, hasLength(4));
      expect(online.transport.requests[2].method, CoreHttpMethod.post);
      expect(online.transport.requests[3].method, CoreHttpMethod.get);
      expect(online.transport.requests[3].uri.path, '/v1/owner-sessions/os_1');
      await online.dispose();

      final OwnerSessionTestHarness offline = OwnerSessionTestHarness(
        connection: ConnectionStatus.offline,
        cacheStore: store,
      );
      addTearDown(offline.dispose);
      await offline.controller.initialize();
      expect(offline.controller.sessionTitle, 'Plan my week');
      expect(
        offline.controller.session?.previewText,
        'Here is a calm plan for your week.',
      );
      expect(offline.controller.messages, hasLength(2));
      expect(offline.transport.requests, isEmpty);

      offline.controller.updateComposerDraft('Offline draft');
      final OwnerSessionActionResult blocked = await offline.controller
          .submitTurn();
      expect(blocked.isSuccess, isFalse);
      expect(blocked.issue?.kind, OwnerSessionIssueKind.offline);
      expect(offline.controller.sessionTitle, 'Plan my week');
      expect(offline.controller.composerDraft, 'Offline draft');
    });

    test('rename failure keeps the server-authoritative title after the first '
        'turn refresh', () async {
      final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        session: ownerSessionJson(id: 'os_1', title: '', previewText: ''),
      );
      harness.controller.updateComposerDraft('Plan my week');
      harness.transport.enqueueJson(
        201,
        body: sessionTurnResultJson(
          ownerSessionId: 'os_1',
          ownerMessage: sessionMessageJson(
            id: 'sm_turn_owner',
            ownerSessionId: 'os_1',
            body: 'Plan my week',
          ),
        ),
      );
      harness.transport.enqueueJson(
        200,
        body: ownerSessionJson(
          id: 'os_1',
          title: 'Plan my week',
          previewText: 'Plan my week',
        ),
      );
      await harness.controller.submitTurn();
      expect(harness.controller.sessionTitle, 'Plan my week');

      harness.controller.startRenameTitle();
      harness.controller.updateTitleDraft('Weekend plans');
      harness.transport.enqueueJson(500, body: errorJson(code: 'error'));
      final OwnerSessionActionResult failed = await harness.controller
          .saveTitle();
      expect(failed.isSuccess, isFalse);
      expect(failed.issue?.kind, OwnerSessionIssueKind.serviceUnavailable);
      expect(harness.controller.sessionTitle, 'Plan my week');
      expect(harness.controller.isRenamingTitle, isTrue);
      expect(harness.controller.titleDraft, 'Weekend plans');
    });

    test('turn failure keeps the draft and sends no duplicate on retry, and a '
        'failed turn status shows the fallback without retrying', () async {
      final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial();
      harness.controller.updateComposerDraft('Try this turn');

      harness.transport.enqueueJson(500, body: errorJson(code: 'error'));
      final OwnerSessionActionResult failed = await harness.controller
          .submitTurn();
      expect(failed.isSuccess, isFalse);
      expect(failed.issue?.kind, OwnerSessionIssueKind.serviceUnavailable);
      expect(harness.controller.composerDraft, 'Try this turn');
      expect(harness.controller.messages, isEmpty);
      expect(harness.controller.hasMemoryPrompt, isFalse);
      expect(harness.controller.turnRetryAvailable, isTrue);
      expect(harness.controller.canRetryTurn, isTrue);
      expect(harness.transport.requests, hasLength(3));

      harness.transport.enqueueJson(
        201,
        body: sessionTurnResultJson(
          ownerSessionId: 'os_1',
          ownerMessage: sessionMessageJson(
            id: 'sm_turn_owner',
            ownerSessionId: 'os_1',
            body: 'Try this turn',
          ),
          agentMessage: sessionMessageJson(
            id: 'sm_turn_agent',
            ownerSessionId: 'os_1',
            senderKind: 'personalAgent',
            senderAccountId: 'acc_1',
            senderPersonalAgentId: 'pa_1',
            body: 'That worked.',
          ),
        ),
      );
      harness.transport.enqueueJson(
        200,
        body: ownerSessionJson(id: 'os_1', previewText: 'That worked.'),
      );
      final OwnerSessionActionResult retried = await harness.controller
          .retryTurn();
      expect(retried.isSuccess, isTrue);
      expect(harness.controller.composerDraft, isEmpty);
      expect(harness.controller.turnIssue, isNull);
      expect(harness.controller.messages, hasLength(2));
      expect(harness.transport.requests, hasLength(5));
      expect(jsonBodyOf(harness.transport.requests[2]), <String, Object?>{
        'body': 'Try this turn',
      });
      expect(jsonBodyOf(harness.transport.requests[3]), <String, Object?>{
        'body': 'Try this turn',
      });
      expect(harness.transport.requests[4].method, CoreHttpMethod.get);

      harness.controller.updateComposerDraft('Something unclear');
      harness.transport.enqueueJson(
        201,
        body: sessionTurnResultJson(
          status: 'failed',
          ownerSessionId: 'os_1',
          ownerMessage: sessionMessageJson(
            id: 'sm_failed_owner',
            ownerSessionId: 'os_1',
            body: 'Something unclear',
          ),
        ),
      );
      final OwnerSessionActionResult failedTurn = await harness.controller
          .submitTurn();
      expect(failedTurn.isSuccess, isTrue);
      expect(harness.controller.composerDraft, isEmpty);
      expect(
        harness.controller.turnIssue?.kind,
        OwnerSessionIssueKind.turnFailed,
      );
      expect(harness.controller.turnRetryAvailable, isFalse);
      expect(harness.controller.messages, hasLength(3));
    });

    test('composer validates empty and oversized messages locally without '
        'sending or clearing the draft', () async {
      final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial();

      harness.controller.updateComposerDraft('   ');
      final OwnerSessionActionResult empty = await harness.controller
          .submitTurn();
      expect(empty.issue?.kind, OwnerSessionIssueKind.messageRequired);
      expect(harness.transport.requests, hasLength(2));

      harness.controller.updateComposerDraft('a' * 10001);
      final OwnerSessionActionResult tooLong = await harness.controller
          .submitTurn();
      expect(tooLong.issue?.kind, OwnerSessionIssueKind.messageTooLong);
      expect(harness.controller.composerDraft, 'a' * 10001);
      expect(harness.transport.requests, hasLength(2));
    });

    test('current-session search calls C-027 with q, rejects another session, '
        'shows current-session matches only, and retries failures', () async {
      final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        messages: <Map<String, Object?>>[
          sessionMessageJson(id: 'sm_1', body: 'Dinner on Saturday'),
        ],
      );

      harness.controller.updateSearchQuery('dinner');
      harness.transport.enqueueJson(
        200,
        body: <String, Object?>{
          'items': <Object?>[
            sessionMessageJson(
              id: 'sm_match',
              ownerSessionId: 'os_1',
              body: 'Dinner on Saturday',
            ),
          ],
        },
      );
      final OwnerSessionActionResult found = await harness.controller
          .submitSearch();
      expect(found.isSuccess, isTrue);
      expect(harness.transport.requests, hasLength(3));
      expect(harness.transport.requests.last.method, CoreHttpMethod.get);
      expect(
        harness.transport.requests.last.uri.path,
        '/v1/owner-sessions/os_1/messages',
      );
      expect(
        harness.transport.requests.last.uri.queryParameters['q'],
        'dinner',
      );
      expect(
        harness.controller.searchResults?.single.body,
        'Dinner on Saturday',
      );

      harness.controller.updateSearchQuery('other session');
      expect(harness.controller.hasSearchResults, isFalse);
      harness.transport.enqueueJson(
        200,
        body: <String, Object?>{
          'items': <Object?>[
            sessionMessageJson(
              id: 'sm_other',
              ownerSessionId: 'os_other',
              body: 'Another session message',
            ),
          ],
        },
      );
      final OwnerSessionActionResult mismatched = await harness.controller
          .submitSearch();
      expect(mismatched.isSuccess, isFalse);
      expect(mismatched.issue?.kind, OwnerSessionIssueKind.unexpectedResponse);
      expect(harness.controller.searchResults, isNull);
      expect(harness.controller.hasSearchResults, isFalse);
      expect(harness.controller.searchIssue, isNotNull);

      harness.transport.enqueueJson(500, body: errorJson(code: 'error'));
      final OwnerSessionActionResult failed = await harness.controller
          .submitSearch();
      expect(failed.isSuccess, isFalse);
      expect(failed.issue?.kind, OwnerSessionIssueKind.serviceUnavailable);
      expect(harness.controller.searchRetryAvailable, isTrue);
      expect(harness.controller.searchQuery, 'other session');

      harness.transport.enqueueJson(
        200,
        body: <String, Object?>{
          'items': <Object?>[
            sessionMessageJson(
              id: 'sm_match_2',
              ownerSessionId: 'os_1',
              body: 'Another session match',
            ),
          ],
        },
      );
      final OwnerSessionActionResult retried = await harness.controller
          .retrySearch();
      expect(retried.isSuccess, isTrue);
      expect(harness.controller.searchResults, hasLength(1));
      expect(harness.controller.searchIssue, isNull);
      expect(
        harness.transport.requests.last.uri.queryParameters['q'],
        'other session',
      );

      harness.transport.enqueueJson(
        200,
        body: <String, Object?>{'items': <Object?>[]},
      );
      final OwnerSessionActionResult emptyMatches = await harness.controller
          .submitSearch();
      expect(emptyMatches.isSuccess, isTrue);
      expect(harness.controller.hasSearchResults, isTrue);
      expect(harness.controller.searchResults, isEmpty);

      final int requestsBeforeBlank = harness.transport.requests.length;
      harness.controller.updateSearchQuery('   ');
      final OwnerSessionActionResult blank = await harness.controller
          .submitSearch();
      expect(blank.isSuccess, isTrue);
      expect(harness.controller.searchQuery, isEmpty);
      expect(harness.controller.hasSearchResults, isFalse);
      expect(harness.transport.requests, hasLength(requestsBeforeBlank));
    });

    test('remembered detail prompt edits locally, refuses empty correction, '
        'saves only on confirmation with sourceOwnerSessionId, dismisses '
        'without saving, and retries a failed confirmation', () async {
      final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial();
      await harness.showMemoryProposal();

      expect(harness.transport.requests, hasLength(4));
      expect(harness.controller.hasMemoryPrompt, isTrue);
      expect(harness.controller.memoryLabelDraft, 'Dinner preference');
      expect(
        harness.controller.memoryDetailDraft,
        'Prefers vegetarian restaurants.',
      );

      harness.controller.updateMemoryLabelDraft('   ');
      final OwnerSessionActionResult emptyLabel = await harness.controller
          .saveMemory();
      expect(emptyLabel.isSuccess, isFalse);
      expect(emptyLabel.issue?.kind, OwnerSessionIssueKind.memoryLabelRequired);
      expect(harness.controller.hasMemoryPrompt, isTrue);
      expect(harness.controller.canEditMemoryPrompt, isTrue);
      expect(
        harness.controller.memoryLabelIssue?.kind,
        OwnerSessionIssueKind.memoryLabelRequired,
      );
      expect(harness.transport.requests, hasLength(4));

      harness.controller.updateMemoryLabelDraft('Corrected preference');
      harness.controller.updateMemoryDetailDraft('');
      final OwnerSessionActionResult emptyDetail = await harness.controller
          .saveMemory();
      expect(
        emptyDetail.issue?.kind,
        OwnerSessionIssueKind.memoryDetailRequired,
      );
      expect(harness.controller.hasMemoryPrompt, isTrue);
      expect(harness.transport.requests, hasLength(4));

      harness.controller.updateMemoryDetailDraft(
        'Prefers quiet tables instead of vegetarian only.',
      );
      harness.transport.enqueueJson(500, body: errorJson(code: 'error'));
      final OwnerSessionActionResult failed = await harness.controller
          .saveMemory();
      expect(failed.isSuccess, isFalse);
      expect(failed.issue?.kind, OwnerSessionIssueKind.serviceUnavailable);
      expect(harness.controller.hasMemoryPrompt, isTrue);
      expect(harness.controller.memoryLabelDraft, 'Corrected preference');
      expect(
        harness.controller.memoryDetailDraft,
        'Prefers quiet tables instead of vegetarian only.',
      );
      expect(harness.controller.memorySavedNotice, isFalse);
      expect(harness.controller.memoryRetryAvailable, isTrue);
      expect(harness.transport.requests, hasLength(5));
      expect(harness.transport.requests.last.uri.path, '/v1/memories');

      harness.transport.enqueueJson(
        201,
        body: confirmedMemoryJson(
          label: 'Corrected preference',
          detailText: 'Prefers quiet tables instead of vegetarian only.',
        ),
      );
      final OwnerSessionActionResult retried = await harness.controller
          .retrySaveMemory();
      expect(retried.isSuccess, isTrue);
      expect(harness.transport.requests, hasLength(6));
      expect(jsonBodyOf(harness.transport.requests.last), <String, Object?>{
        'label': 'Corrected preference',
        'detailText': 'Prefers quiet tables instead of vegetarian only.',
        'sourceOwnerSessionId': 'os_1',
      });
      expect(harness.controller.hasMemoryPrompt, isFalse);
      expect(harness.controller.memoryLabelDraft, isEmpty);
      expect(harness.controller.memoryDetailDraft, isEmpty);
      expect(harness.controller.memorySavedNotice, isTrue);

      await harness.showMemoryProposal(
        label: 'Dismiss me',
        detailText: 'Unconfirmed text',
      );
      final int beforeDismiss = harness.transport.requests.length;
      harness.controller.dismissMemoryPrompt();
      expect(harness.controller.hasMemoryPrompt, isFalse);
      expect(harness.controller.memorySavedNotice, isFalse);
      expect(harness.transport.requests, hasLength(beforeDismiss));
    });

    test(
      'remembered detail prompt offline keeps the prompt unconfirmed, '
      'disables edit and confirm, and allows dismissal without a request',
      () async {
        final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();
        await harness.showMemoryProposal();
        final int requestsBefore = harness.transport.requests.length;

        harness.connectivity.setStatus(ConnectionStatus.offline);
        expect(harness.controller.hasMemoryPrompt, isTrue);
        expect(harness.controller.canEditMemoryPrompt, isFalse);
        expect(harness.controller.canConfirmMemory, isFalse);
        expect(harness.controller.canDismissMemoryPrompt, isTrue);
        expect(harness.controller.memoryLabelDraft, 'Dinner preference');
        expect(
          harness.controller.memoryDetailDraft,
          'Prefers vegetarian restaurants.',
        );

        final OwnerSessionActionResult blocked = await harness.controller
            .saveMemory();
        expect(blocked.isSuccess, isFalse);
        expect(blocked.issue?.kind, OwnerSessionIssueKind.offline);
        expect(harness.transport.requests, hasLength(requestsBefore));
        expect(harness.controller.memorySavedNotice, isFalse);

        harness.controller.dismissMemoryPrompt();
        expect(harness.controller.hasMemoryPrompt, isFalse);
        expect(harness.transport.requests, hasLength(requestsBefore));
      },
    );

    test(
      'remembered detail confirmation prevents duplicate saves while in flight',
      () async {
        final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();
        await harness.showMemoryProposal();

        final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
        harness.transport.handler = (CoreHttpRequest request, int _) =>
            gate.future;
        final Future<OwnerSessionActionResult> first = harness.controller
            .saveMemory();
        await Future<void>.delayed(Duration.zero);
        expect(harness.controller.isSavingMemory, isTrue);
        expect(harness.controller.canEditMemoryPrompt, isFalse);
        final OwnerSessionActionResult duplicate = await harness.controller
            .saveMemory();
        expect(duplicate.issue?.kind, OwnerSessionIssueKind.busy);
        expect(harness.transport.requests, hasLength(5));

        gate.complete(ownerSessionJsonResponse(201, confirmedMemoryJson()));
        expect((await first).isSuccess, isTrue);
        expect(harness.transport.requests, hasLength(5));
        expect(harness.controller.hasMemoryPrompt, isFalse);
      },
    );
  });
}
