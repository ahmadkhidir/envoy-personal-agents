import 'dart:async';

import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/sessions/owner_sessions/owner_sessions.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../core/network/fake_core_transport.dart';
import 'owner_sessions_test_harness.dart';

void main() {
  group('Screen 2 Owner Sessions controller (FEAT-003, C-025, C-026)', () {
    test('loads C-025 owner sessions with correlation id and bearer token, '
        'preserving server order and excluding deleted records', () async {
      final OwnerSessionsTestHarness harness = OwnerSessionsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        sessions: <Map<String, Object?>>[
          ownerSessionFixture(id: 'os_new', title: 'Newest plans'),
          ownerSessionFixture(
            id: 'os_deleted',
            title: 'Removed',
            status: 'deleted',
            deletedAt: '2026-12-30T10:00:00.000Z',
          ),
          ownerSessionFixture(
            id: 'os_old',
            title: 'Older plans',
            previewText: null,
          ),
        ],
      );

      expect(harness.controller.hasLoaded, isTrue);
      expect(harness.controller.isLoading, isFalse);
      expect(harness.controller.loadIssue, isNull);
      expect(
        harness.controller.sessions.map((OwnerSession item) => item.id),
        <String>['os_new', 'os_old'],
      );
      expect(harness.controller.sessionById('os_old')?.previewText, isNull);
      expect(harness.controller.sessionById('missing'), isNull);
      expect(harness.transport.requests, hasLength(1));
      final CoreHttpRequest request = harness.transport.requests.single;
      expect(request.method, CoreHttpMethod.get);
      expect(request.uri.path, '/v1/owner-sessions');
      expect(request.headers['X-Correlation-Id'], 'corr-sessions-test');
      expect(request.headers['Authorization'], 'Bearer access-sessions');
    });

    test('empty load marks loaded with no sessions', () async {
      final OwnerSessionsTestHarness harness = OwnerSessionsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial();

      expect(harness.controller.hasLoaded, isTrue);
      expect(harness.controller.sessions, isEmpty);
      expect(harness.controller.loadIssue, isNull);
    });

    test('load failures map to issues and explicit refresh recovers', () async {
      final OwnerSessionsTestHarness harness = OwnerSessionsTestHarness();
      addTearDown(harness.dispose);
      harness.transport.enqueueJson(503, body: ownerSessionsCoreErrorBody(503));
      await harness.controller.initialize();

      expect(harness.controller.hasLoaded, isFalse);
      expect(
        harness.controller.loadIssue?.kind,
        OwnerSessionsIssueKind.serviceUnavailable,
      );

      harness.transport.enqueueJson(
        200,
        body: <String, Object?>{
          'items': <Object?>[ownerSessionFixture(id: 'os_1')],
        },
      );
      await harness.controller.refresh();
      expect(harness.controller.hasLoaded, isTrue);
      expect(harness.controller.loadIssue, isNull);
      expect(harness.controller.sessions, hasLength(1));
    });

    test('load maps transport, protocol, unauthorized, permission, conflict, '
        'validation, throttled, and server failures', () async {
      for (final ({
            String label,
            Future<CoreHttpResponse> Function(CoreHttpRequest request) handler,
            OwnerSessionsIssueKind expected,
          })
          scenario
          in <
            ({
              String label,
              Future<CoreHttpResponse> Function(CoreHttpRequest request)
              handler,
              OwnerSessionsIssueKind expected,
            })
          >[
            (
              label: 'transport',
              handler: (CoreHttpRequest request) async =>
                  throw const CoreTransportException(message: 'down'),
              expected: OwnerSessionsIssueKind.network,
            ),
            (
              label: 'protocol',
              handler: (CoreHttpRequest request) async => CoreHttpResponse(
                statusCode: 200,
                headers: <String, String>{},
                body: 'not-json',
              ),
              expected: OwnerSessionsIssueKind.unexpectedResponse,
            ),
            (
              label: 'contract violation',
              handler: (CoreHttpRequest request) async =>
                  ownerSessionsJsonResponse(200, <String, Object?>{
                    'items': <Object?>[
                      <String, Object?>{'id': 'os_1', 'unknown': true},
                    ],
                  }),
              expected: OwnerSessionsIssueKind.unexpectedResponse,
            ),
            (
              label: 'unauthorized',
              handler: (CoreHttpRequest request) async =>
                  ownerSessionsJsonResponse(
                    401,
                    ownerSessionsCoreErrorBody(401),
                  ),
              expected: OwnerSessionsIssueKind.unauthorized,
            ),
            (
              label: 'permission',
              handler: (CoreHttpRequest request) async =>
                  ownerSessionsJsonResponse(
                    403,
                    ownerSessionsCoreErrorBody(403),
                  ),
              expected: OwnerSessionsIssueKind.permissionDenied,
            ),
            (
              label: 'not found',
              handler: (CoreHttpRequest request) async =>
                  ownerSessionsJsonResponse(
                    404,
                    ownerSessionsCoreErrorBody(404),
                  ),
              expected: OwnerSessionsIssueKind.notFound,
            ),
            (
              label: 'conflict',
              handler: (CoreHttpRequest request) async =>
                  ownerSessionsJsonResponse(
                    409,
                    ownerSessionsCoreErrorBody(409),
                  ),
              expected: OwnerSessionsIssueKind.conflict,
            ),
            (
              label: 'bad request',
              handler: (CoreHttpRequest request) async =>
                  ownerSessionsJsonResponse(
                    400,
                    ownerSessionsCoreErrorBody(400),
                  ),
              expected: OwnerSessionsIssueKind.invalidRequest,
            ),
            (
              label: 'unprocessable',
              handler: (CoreHttpRequest request) async =>
                  ownerSessionsJsonResponse(
                    422,
                    ownerSessionsCoreErrorBody(422),
                  ),
              expected: OwnerSessionsIssueKind.invalidRequest,
            ),
            (
              label: 'throttled',
              handler: (CoreHttpRequest request) async =>
                  ownerSessionsJsonResponse(429, <String, Object?>{
                    'code': 'throttled',
                    'message': 'slow down',
                    'retryAfterSeconds': 7,
                  }),
              expected: OwnerSessionsIssueKind.throttled,
            ),
            (
              label: 'server',
              handler: (CoreHttpRequest request) async =>
                  ownerSessionsJsonResponse(
                    500,
                    ownerSessionsCoreErrorBody(500),
                  ),
              expected: OwnerSessionsIssueKind.serviceUnavailable,
            ),
          ]) {
        final OwnerSessionsTestHarness harness = OwnerSessionsTestHarness();
        addTearDown(harness.dispose);
        harness.transport.handler = (CoreHttpRequest request, int _) =>
            scenario.handler(request);
        await harness.controller.initialize();
        expect(
          harness.controller.loadIssue?.kind,
          scenario.expected,
          reason: scenario.label,
        );
        if (scenario.expected == OwnerSessionsIssueKind.unauthorized) {
          expect(harness.controller.requiresReauth, isTrue);
        }
        if (scenario.expected == OwnerSessionsIssueKind.throttled) {
          expect(harness.controller.loadIssue?.retryAfterSeconds, 7);
        }
      }
    });

    test(
      'offline start reads cached sessions read-only, blocks every mutation '
      'without a request, and reconnect refreshes before enabling writes',
      () async {
        final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
        final OwnerSessionsTestHarness online = OwnerSessionsTestHarness(
          cacheStore: store,
        );
        await online.loadInitial(
          sessions: <Map<String, Object?>>[
            ownerSessionFixture(id: 'os_1', title: 'Saved plans'),
          ],
        );
        final String? rawCache = await store.read('sessions.owner.v1');
        expect(rawCache, isNotNull);
        expect(rawCache, contains('Saved plans'));
        expect(rawCache, isNot(contains('access-sessions')));
        await online.dispose();

        final OwnerSessionsTestHarness offline = OwnerSessionsTestHarness(
          connection: ConnectionStatus.offline,
          cacheStore: store,
        );
        addTearDown(offline.dispose);
        await offline.controller.initialize();

        expect(offline.transport.requests, isEmpty);
        expect(offline.controller.hasLoaded, isTrue);
        expect(offline.controller.isOffline, isTrue);
        expect(offline.controller.loadIssue, isNull);
        expect(offline.controller.sessions.single.title, 'Saved plans');
        expect(
          offline.controller
              .writeDecision(OfflineActionKind.ownerSessionMutation)
              .blockReason,
          OfflineBlockReason.offline,
        );
        expect(
          offline.controller.canWrite(OfflineActionKind.ownerSessionMutation),
          isFalse,
        );

        final OwnerSessionsActionResult createResult = await offline.controller
            .createSession();
        expect(createResult.issue?.kind, OwnerSessionsIssueKind.offline);
        offline.controller.startRename('os_1');
        offline.controller.updateRenameDraft('Offline title');
        final OwnerSessionsActionResult renameResult = await offline.controller
            .saveRename();
        expect(renameResult.issue?.kind, OwnerSessionsIssueKind.offline);
        expect(offline.controller.sessionById('os_1')?.title, 'Saved plans');
        final OwnerSessionsActionResult deleteResult = await offline.controller
            .deleteSession('os_1');
        expect(deleteResult.issue?.kind, OwnerSessionsIssueKind.offline);
        expect(offline.transport.requests, isEmpty);
        offline.controller.cancelRename();

        offline.transport.enqueueJson(
          200,
          body: <String, Object?>{
            'items': <Object?>[
              ownerSessionFixture(id: 'os_2', title: 'Fresh from server'),
            ],
          },
        );
        offline.connectivity.setStatus(ConnectionStatus.online);
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);

        expect(offline.transport.requests, hasLength(1));
        expect(offline.transport.requests.single.method, CoreHttpMethod.get);
        expect(offline.controller.isOffline, isFalse);
        expect(
          offline.controller.canWrite(OfflineActionKind.ownerSessionMutation),
          isTrue,
        );
        expect(offline.controller.sessions.single.id, 'os_2');
      },
    );

    test('offline start without a cache reports no loaded sessions and '
        'no fabricated empty list', () async {
      final OwnerSessionsTestHarness offline = OwnerSessionsTestHarness(
        connection: ConnectionStatus.offline,
      );
      addTearDown(offline.dispose);
      await offline.controller.initialize();

      expect(offline.controller.hasLoaded, isFalse);
      expect(offline.controller.sessions, isEmpty);
      expect(offline.controller.loadIssue, isNull);
      expect(offline.controller.isOffline, isTrue);
      expect(offline.transport.requests, isEmpty);
    });

    test(
      'create sends C-025 without a title, refreshes the read, and prevents a '
      'duplicate submit while in flight',
      () async {
        final OwnerSessionsTestHarness harness = OwnerSessionsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          sessions: <Map<String, Object?>>[ownerSessionFixture(id: 'os_1')],
        );

        final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
        harness.transport.handler = (CoreHttpRequest request, int _) {
          if (request.method == CoreHttpMethod.post) {
            return gate.future;
          }
          return Future<CoreHttpResponse>.value(
            ownerSessionsJsonResponse(200, <String, Object?>{
              'items': <Object?>[
                ownerSessionFixture(id: 'os_new', title: 'New session'),
                ownerSessionFixture(id: 'os_1'),
              ],
            }),
          );
        };

        final Future<OwnerSessionsActionResult> first = harness.controller
            .createSession();
        await Future<void>.delayed(Duration.zero);
        expect(harness.controller.isCreating, isTrue);
        final OwnerSessionsActionResult duplicate = await harness.controller
            .createSession();
        expect(duplicate.issue?.kind, OwnerSessionsIssueKind.busy);
        expect(harness.transport.requests, hasLength(2));

        gate.complete(
          ownerSessionsJsonResponse(
            201,
            ownerSessionFixture(id: 'os_new', title: 'New session'),
          ),
        );
        final OwnerSessionsActionResult result = await first;
        expect(result.isSuccess, isTrue);
        expect(result.session?.id, 'os_new');
        expect(harness.controller.isCreating, isFalse);
        expect(harness.controller.createIssue, isNull);
        final CoreHttpRequest post = harness.transport.requests[1];
        expect(post.method, CoreHttpMethod.post);
        expect(post.uri.path, '/v1/owner-sessions');
        expect(post.body, isNull);
        expect(harness.transport.requests[2].method, CoreHttpMethod.get);
        expect(
          harness.controller.sessions.map((OwnerSession item) => item.id),
          <String>['os_new', 'os_1'],
        );
      },
    );

    test('create failure keeps the list, exposes an inline issue, and retry '
        'recovers after the server confirms', () async {
      final OwnerSessionsTestHarness harness = OwnerSessionsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        sessions: <Map<String, Object?>>[ownerSessionFixture(id: 'os_1')],
      );
      harness.transport.enqueueJson(500, body: ownerSessionsCoreErrorBody(500));

      final OwnerSessionsActionResult failed = await harness.controller
          .createSession();
      expect(failed.isSuccess, isFalse);
      expect(failed.issue?.kind, OwnerSessionsIssueKind.serviceUnavailable);
      expect(
        harness.controller.createIssue?.kind,
        OwnerSessionsIssueKind.serviceUnavailable,
      );
      expect(harness.controller.canRetryCreate, isTrue);
      expect(harness.controller.sessions, hasLength(1));

      harness.transport.enqueueJson(
        201,
        body: ownerSessionFixture(id: 'os_new', title: 'New session'),
      );
      harness.transport.enqueueJson(
        200,
        body: <String, Object?>{
          'items': <Object?>[
            ownerSessionFixture(id: 'os_new', title: 'New session'),
            ownerSessionFixture(id: 'os_1'),
          ],
        },
      );
      final OwnerSessionsActionResult retried = await harness.controller
          .createSession();
      expect(retried.isSuccess, isTrue);
      expect(harness.controller.createIssue, isNull);
      expect(harness.controller.sessions, hasLength(2));
    });

    test('create failures map network, protocol, and 401 without adding a '
        'session', () async {
      final List<
        ({
          Future<CoreHttpResponse> Function() response,
          OwnerSessionsIssueKind expected,
        })
      >
      scenarios =
          <
            ({
              Future<CoreHttpResponse> Function() response,
              OwnerSessionsIssueKind expected,
            })
          >[
            (
              response: () async =>
                  throw const CoreTransportException(message: 'offline'),
              expected: OwnerSessionsIssueKind.network,
            ),
            (
              response: () async => CoreHttpResponse(
                statusCode: 201,
                headers: <String, String>{},
                body: 'not-json',
              ),
              expected: OwnerSessionsIssueKind.unexpectedResponse,
            ),
            (
              response: () async => ownerSessionsJsonResponse(
                401,
                ownerSessionsCoreErrorBody(401),
              ),
              expected: OwnerSessionsIssueKind.unauthorized,
            ),
          ];
      for (final scenario in scenarios) {
        final OwnerSessionsTestHarness harness = OwnerSessionsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();
        harness.transport.handler = (CoreHttpRequest request, int _) =>
            scenario.response();
        final OwnerSessionsActionResult result = await harness.controller
            .createSession();
        expect(result.issue?.kind, scenario.expected);
        expect(harness.controller.sessions, isEmpty);
        expect(harness.controller.createIssue?.kind, scenario.expected);
      }
    });

    test('rename validates a non-empty title up to 100 characters locally and '
        'keeps the previous title without sending a request', () async {
      final OwnerSessionsTestHarness harness = OwnerSessionsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        sessions: <Map<String, Object?>>[
          ownerSessionFixture(id: 'os_1', title: 'Weekend plans'),
        ],
      );
      harness.controller.startRename('os_1');
      expect(harness.controller.renamingSessionId, 'os_1');
      expect(harness.controller.renameDraft, 'Weekend plans');

      harness.controller.updateRenameDraft('   ');
      final OwnerSessionsActionResult empty = await harness.controller
          .saveRename();
      expect(empty.issue?.kind, OwnerSessionsIssueKind.titleRequired);
      expect(
        harness.controller.renameIssue?.kind,
        OwnerSessionsIssueKind.titleRequired,
      );
      expect(
        ownerSessionsIssueIsRetryable(harness.controller.renameIssue!),
        isFalse,
      );
      expect(harness.transport.requests, hasLength(1));
      expect(harness.controller.sessionById('os_1')?.title, 'Weekend plans');

      harness.controller.updateRenameDraft('x' * 101);
      expect(harness.controller.renameIssue, isNull);
      final OwnerSessionsActionResult tooLong = await harness.controller
          .saveRename();
      expect(tooLong.issue?.kind, OwnerSessionsIssueKind.titleTooLong);
      expect(harness.transport.requests, hasLength(1));
      expect(harness.controller.sessionById('os_1')?.title, 'Weekend plans');

      harness.controller.cancelRename();
      expect(harness.controller.renamingSessionId, isNull);
      expect(harness.controller.renameDraft, isEmpty);
    });

    test(
      'rename sends C-026, refreshes the read, updates the title, and queues '
      'renamed feedback',
      () async {
        final OwnerSessionsTestHarness harness = OwnerSessionsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          sessions: <Map<String, Object?>>[
            ownerSessionFixture(id: 'os_1', title: 'Weekend plans'),
          ],
        );
        harness.controller.startRename('os_1');
        harness.controller.updateRenameDraft('  Saturday plans  ');
        harness.transport.enqueueJson(
          200,
          body: ownerSessionFixture(id: 'os_1', title: 'Saturday plans'),
        );
        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{
            'items': <Object?>[
              ownerSessionFixture(id: 'os_1', title: 'Saturday plans'),
            ],
          },
        );

        final OwnerSessionsActionResult result = await harness.controller
            .saveRename();
        expect(result.isSuccess, isTrue);
        expect(result.session?.title, 'Saturday plans');
        expect(harness.transport.requests, hasLength(3));
        final CoreHttpRequest patch = harness.transport.requests[1];
        expect(patch.method, CoreHttpMethod.patch);
        expect(patch.uri.path, '/v1/owner-sessions/os_1');
        expect(jsonBodyOf(patch), <String, Object?>{'title': 'Saturday plans'});
        expect(harness.transport.requests[2].method, CoreHttpMethod.get);
        expect(harness.controller.renamingSessionId, isNull);
        expect(harness.controller.renameIssue, isNull);
        expect(harness.controller.sessionById('os_1')?.title, 'Saturday plans');
        final OwnerSessionsFeedback? feedback = harness.controller
            .takeFeedback();
        expect(feedback?.kind, OwnerSessionsFeedbackKind.renamed);
        expect(feedback?.title, 'Saturday plans');
      },
    );

    test('rename failure preserves the previous title and draft, exposes an inline '
        'retry, and retry saves the new title', () async {
      final OwnerSessionsTestHarness harness = OwnerSessionsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        sessions: <Map<String, Object?>>[
          ownerSessionFixture(id: 'os_1', title: 'Weekend plans'),
        ],
      );
      harness.controller.startRename('os_1');
      harness.controller.updateRenameDraft('Saturday plans');
      harness.transport.enqueueJson(500, body: ownerSessionsCoreErrorBody(500));

      final OwnerSessionsActionResult failed = await harness.controller
          .saveRename();
      expect(failed.isSuccess, isFalse);
      expect(failed.issue?.kind, OwnerSessionsIssueKind.serviceUnavailable);
      expect(
        harness.controller.renameIssue?.kind,
        OwnerSessionsIssueKind.serviceUnavailable,
      );
      expect(harness.controller.canRetryRename, isTrue);
      expect(harness.controller.renamingSessionId, 'os_1');
      expect(harness.controller.renameDraft, 'Saturday plans');
      expect(harness.controller.sessionById('os_1')?.title, 'Weekend plans');

      harness.transport.enqueueJson(
        200,
        body: ownerSessionFixture(id: 'os_1', title: 'Saturday plans'),
      );
      harness.transport.enqueueJson(
        200,
        body: <String, Object?>{
          'items': <Object?>[
            ownerSessionFixture(id: 'os_1', title: 'Saturday plans'),
          ],
        },
      );
      final OwnerSessionsActionResult retried = await harness.controller
          .saveRename();
      expect(retried.isSuccess, isTrue);
      expect(harness.controller.sessionById('os_1')?.title, 'Saturday plans');
      expect(harness.controller.renameIssue, isNull);
    });

    test(
      'delete sends C-026, refreshes the read, removes the session, and queues '
      'deleted feedback',
      () async {
        final OwnerSessionsTestHarness harness = OwnerSessionsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          sessions: <Map<String, Object?>>[
            ownerSessionFixture(id: 'os_1', title: 'Weekend plans'),
            ownerSessionFixture(id: 'os_2', title: 'Other plans'),
          ],
        );
        harness.transport.enqueueJson(
          200,
          body: ownerSessionFixture(
            id: 'os_1',
            title: 'Weekend plans',
            status: 'deleted',
            deletedAt: '2026-12-30T10:00:00.000Z',
          ),
        );
        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{
            'items': <Object?>[
              ownerSessionFixture(id: 'os_2', title: 'Other plans'),
            ],
          },
        );

        final OwnerSessionsActionResult result = await harness.controller
            .deleteSession('os_1');
        expect(result.isSuccess, isTrue);
        expect(harness.transport.requests, hasLength(3));
        final CoreHttpRequest delete = harness.transport.requests[1];
        expect(delete.method, CoreHttpMethod.delete);
        expect(delete.uri.path, '/v1/owner-sessions/os_1');
        expect(harness.transport.requests[2].method, CoreHttpMethod.get);
        expect(
          harness.controller.sessions.map((OwnerSession item) => item.id),
          <String>['os_2'],
        );
        final OwnerSessionsFeedback? feedback = harness.controller
            .takeFeedback();
        expect(feedback?.kind, OwnerSessionsFeedbackKind.deleted);
        expect(feedback?.title, 'Weekend plans');
      },
    );

    test('delete failure keeps the session listed and a retry removes it; a '
        'duplicate delete while in flight is refused', () async {
      final OwnerSessionsTestHarness harness = OwnerSessionsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        sessions: <Map<String, Object?>>[
          ownerSessionFixture(id: 'os_1', title: 'Weekend plans'),
        ],
      );
      harness.transport.enqueueJson(503, body: ownerSessionsCoreErrorBody(503));
      final OwnerSessionsActionResult failed = await harness.controller
          .deleteSession('os_1');
      expect(failed.isSuccess, isFalse);
      expect(failed.issue?.kind, OwnerSessionsIssueKind.serviceUnavailable);
      expect(harness.controller.sessions, hasLength(1));
      expect(harness.controller.takeFeedback(), isNull);

      final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
      harness.transport.handler = (CoreHttpRequest request, int _) {
        if (request.method == CoreHttpMethod.delete) {
          return gate.future;
        }
        return Future<CoreHttpResponse>.value(
          ownerSessionsJsonResponse(200, <String, Object?>{
            'items': <Object?>[],
          }),
        );
      };
      final Future<OwnerSessionsActionResult> first = harness.controller
          .deleteSession('os_1');
      await Future<void>.delayed(Duration.zero);
      expect(harness.controller.isDeleting('os_1'), isTrue);
      final int requestsDuringDelete = harness.transport.requests.length;
      final OwnerSessionsActionResult duplicate = await harness.controller
          .deleteSession('os_1');
      expect(duplicate.issue?.kind, OwnerSessionsIssueKind.busy);
      expect(harness.transport.requests, hasLength(requestsDuringDelete));

      gate.complete(
        ownerSessionsJsonResponse(
          200,
          ownerSessionFixture(
            id: 'os_1',
            title: 'Weekend plans',
            status: 'deleted',
            deletedAt: '2026-12-30T10:00:00.000Z',
          ),
        ),
      );
      final OwnerSessionsActionResult retried = await first;
      expect(retried.isSuccess, isTrue);
      expect(harness.controller.isDeleting('os_1'), isFalse);
      expect(harness.controller.sessions, isEmpty);
      expect(
        harness.controller.takeFeedback()?.kind,
        OwnerSessionsFeedbackKind.deleted,
      );
    });

    test(
      'delete of a missing session is refused locally with no request',
      () async {
        final OwnerSessionsTestHarness harness = OwnerSessionsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();

        final OwnerSessionsActionResult result = await harness.controller
            .deleteSession('os_missing');
        expect(result.issue?.kind, OwnerSessionsIssueKind.notFound);
        expect(harness.transport.requests, hasLength(1));
      },
    );

    test('mutation 401 ends the session and reports unauthorized', () async {
      final OwnerSessionsTestHarness harness = OwnerSessionsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        sessions: <Map<String, Object?>>[ownerSessionFixture(id: 'os_1')],
      );
      harness.transport.handler = (CoreHttpRequest request, int _) async =>
          ownerSessionsJsonResponse(401, ownerSessionsCoreErrorBody(401));
      harness.controller.startRename('os_1');
      harness.controller.updateRenameDraft('Renamed');
      final OwnerSessionsActionResult result = await harness.controller
          .saveRename();
      expect(result.issue?.kind, OwnerSessionsIssueKind.unauthorized);
      expect(harness.controller.requiresReauth, isTrue);
      expect(harness.controller.sessionById('os_1')?.title, 'Weekend plans');
    });
  });
}
