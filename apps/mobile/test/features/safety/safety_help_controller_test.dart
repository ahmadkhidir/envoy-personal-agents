import 'dart:async';

import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/safety/safety.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'safety_help_test_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Screen 16 initial load (C-019, C-054, C-011)', () {
    test('loads blocked owners, report history, and account locale with auth, '
        'correlation, and no unrelated sessions', () async {
      final SafetyHelpHarness harness = SafetyHelpHarness(
        blockedItems: <Map<String, Object?>>[
          blockedViewJson(id: 'fr_1', displayName: 'Sam'),
        ],
        reportItems: <Map<String, Object?>>[
          safetyReportJson(
            id: 'sr_open',
            reasonCode: 'unwantedContact',
            status: 'open',
          ),
          safetyReportJson(
            id: 'sr_actioned',
            reasonCode: 'spam',
            status: 'actioned',
            createdAt: '2026-12-28T08:00:00.000Z',
            closedAt: '2026-12-28T12:30:00.000Z',
          ),
        ],
      );
      addTearDown(harness.dispose);

      await harness.controller.initialize();

      final CoreHttpRequest blockedRequest = harness
          .requestsFor(CoreHttpMethod.get, '/friendships')
          .single;
      expect(blockedRequest.uri.queryParameters['view'], 'blocked');
      expect(blockedRequest.headers['Authorization'], 'Bearer access-1');
      expect(blockedRequest.headers['X-Correlation-Id'], 'corr-safety-test');
      final CoreHttpRequest reportsRequest = harness
          .requestsFor(CoreHttpMethod.get, '/safety-reports')
          .single;
      expect(reportsRequest.headers['Authorization'], 'Bearer access-1');
      expect(reportsRequest.headers['X-Correlation-Id'], 'corr-safety-test');
      final CoreHttpRequest accountRequest = harness
          .requestsFor(CoreHttpMethod.get, '/account')
          .single;
      expect(accountRequest.headers['Authorization'], 'Bearer access-1');
      expect(
        harness.transport.requests.where(
          (CoreHttpRequest request) => request.uri.path.contains('/sessions'),
        ),
        isEmpty,
      );

      final SafetyHelpController controller = harness.controller;
      expect(controller.blockedState, SafetyHelpListState.ready);
      expect(controller.reportsState, SafetyHelpListState.ready);
      expect(controller.hasBlockedData, isTrue);
      expect(controller.hasReportData, isTrue);
      expect(controller.blockedOwners, hasLength(1));
      expect(controller.blockedOwners.single.otherAccount.displayName, 'Sam');
      expect(controller.reports, hasLength(2));
      expect(controller.reports.first.id, 'sr_open');
      expect(
        controller.reports.last.closedAt,
        DateTime.utc(2026, 12, 28, 12, 30),
      );
      expect(controller.blockedError, isNull);
      expect(controller.reportsError, isNull);
      expect(
        controller.crisisResources.region,
        SafetyCrisisRegion.unitedStates,
      );
      expect(controller.crisisResources.isDefaultFallback, isFalse);
      expect(controller.crisisResources.groups.single.heading, 'United States');
    });

    test(
      'reports empty blocked and report regions while keeping resources',
      () async {
        final SafetyHelpHarness harness = SafetyHelpHarness(
          blockedItems: const <Map<String, Object?>>[],
          reportItems: const <Map<String, Object?>>[],
        );
        addTearDown(harness.dispose);

        await harness.controller.initialize();

        final SafetyHelpController controller = harness.controller;
        expect(controller.hasBlockedData, isTrue);
        expect(controller.blockedOwners, isEmpty);
        expect(controller.hasReportData, isTrue);
        expect(controller.reports, isEmpty);
        expect(controller.isEmptySafetyData, isTrue);
        expect(controller.blockedState, SafetyHelpListState.ready);
        expect(controller.reportsState, SafetyHelpListState.ready);
        expect(
          controller.crisisResources.region,
          SafetyCrisisRegion.unitedStates,
        );
      },
    );
  });

  group('Screen 16 region failures and retry', () {
    test('isolates blocked and report failures, retries each region, and keeps '
        'crisis resources available', () async {
      final SafetyHelpHarness harness = SafetyHelpHarness();
      harness.blockedResponse = errorResponse(
        500,
        code: 'server_error',
        message: 'Down.',
      );
      harness.reportsResponse = errorResponse(
        403,
        code: 'forbidden',
        message: 'You cannot view reports right now.',
      );
      addTearDown(harness.dispose);

      await harness.controller.initialize();

      final SafetyHelpController controller = harness.controller;
      expect(controller.blockedState, SafetyHelpListState.error);
      expect(controller.hasBlockedData, isFalse);
      expect(controller.blockedError, contains('service is having trouble'));
      expect(controller.reportsState, SafetyHelpListState.error);
      expect(controller.hasReportData, isFalse);
      expect(controller.reportsError, 'You cannot view reports right now.');
      expect(
        controller.crisisResources.region,
        SafetyCrisisRegion.unitedStates,
      );
      expect(controller.takeFeedback(), isNotNull);

      harness.blockedResponse = null;
      harness.reportsResponse = null;
      await Future.wait<void>(<Future<void>>[
        controller.loadBlockedOwners(),
        controller.loadReportHistory(),
      ]);
      expect(controller.blockedState, SafetyHelpListState.ready);
      expect(controller.blockedOwners, hasLength(1));
      expect(controller.blockedError, isNull);
      expect(controller.reportsState, SafetyHelpListState.ready);
      expect(controller.reports, hasLength(1));
      expect(controller.reportsError, isNull);

      harness.reportsResponse = errorResponse(
        429,
        code: 'rate_limited',
        retryAfterSeconds: 30,
      );
      await controller.loadReportHistory();
      expect(
        controller.reportsError,
        'Too many attempts. Try again in 30 seconds.',
      );
      expect(controller.reports, hasLength(1));

      harness.reportsResponse = null;
      harness.reportsThrowsTransport = true;
      await controller.loadReportHistory();
      expect(
        controller.reportsError,
        "Couldn't connect to Envoy. Check your connection and try again.",
      );
      expect(controller.reports, hasLength(1));

      harness.reportsThrowsTransport = false;
      await controller.loadReportHistory();
      expect(controller.reportsState, SafetyHelpListState.ready);
      expect(controller.reportsError, isNull);
    });

    test(
      'account locale failure falls back without failing safety regions',
      () async {
        final SafetyHelpHarness harness = SafetyHelpHarness(locale: 'de-DE');
        harness.accountResponse = errorResponse(
          500,
          code: 'server_error',
          message: 'Down.',
        );
        addTearDown(harness.dispose);

        await harness.controller.initialize();

        final SafetyHelpController controller = harness.controller;
        expect(controller.blockedState, SafetyHelpListState.ready);
        expect(controller.reportsState, SafetyHelpListState.ready);
        expect(controller.blockedError, isNull);
        expect(controller.reportsError, isNull);
        expect(controller.crisisResources.isDefaultFallback, isTrue);
        expect(controller.crisisResources.groups, hasLength(2));
      },
    );
  });

  group('Screen 16 crisis resource resolution (FEAT-011)', () {
    test('matches US and EU regions and falls back to both defaults', () {
      final SafetyCrisisResources us = resolveSafetyCrisisResources('en-US');
      expect(us.region, SafetyCrisisRegion.unitedStates);
      expect(us.isDefaultFallback, isFalse);
      expect(us.groups, hasLength(1));
      expect(us.groups.single.heading, 'United States');
      expect(us.groups.single.lines.first.detail, 'Call 911.');
      expect(us.groups.single.lines.last.detail, contains('988'));

      for (final String locale in <String>[
        'de-DE',
        'fr-FR',
        'en-IE',
        'es-ES',
        'en-EU',
      ]) {
        final SafetyCrisisResources eu = resolveSafetyCrisisResources(locale);
        expect(eu.region, SafetyCrisisRegion.europeanUnion, reason: locale);
        expect(eu.isDefaultFallback, isFalse, reason: locale);
        expect(eu.groups.single.heading, 'European Union', reason: locale);
        expect(
          eu.groups.single.lines.first.detail,
          contains('112'),
          reason: locale,
        );
        expect(
          eu.groups.single.lines.last.detail,
          contains('116 123'),
          reason: locale,
        );
      }

      for (final String? locale in <String?>[
        null,
        '',
        'en',
        'en-GB',
        'ja-JP',
        'pt-BR',
        'xx-YY',
      ]) {
        final SafetyCrisisResources fallback = resolveSafetyCrisisResources(
          locale,
        );
        expect(
          fallback.region,
          SafetyCrisisRegion.defaultRegions,
          reason: locale,
        );
        expect(fallback.isDefaultFallback, isTrue, reason: locale);
        expect(fallback.groups, hasLength(2), reason: locale);
        expect(fallback.heading, 'Default crisis resources');
      }
    });

    test('uses the account locale returned by C-011', () async {
      final SafetyHelpHarness harness = SafetyHelpHarness(locale: 'fr-FR');
      addTearDown(harness.dispose);

      await harness.controller.initialize();

      expect(
        harness.controller.crisisResources.region,
        SafetyCrisisRegion.europeanUnion,
      );
    });
  });

  group('Screen 16 unblock (C-022, FEAT-011)', () {
    test(
      'confirms unblock through C-022, prevents duplicate submits, removes the '
      'row, and explains consent is required again',
      () async {
        final SafetyHelpHarness harness = SafetyHelpHarness(
          blockedItems: <Map<String, Object?>>[
            blockedViewJson(id: 'fr_1', displayName: 'Sam'),
            blockedViewJson(
              id: 'fr_2',
              otherAccountId: 'acc_3',
              displayName: 'Alex',
            ),
          ],
        );
        addTearDown(harness.dispose);
        await harness.controller.initialize();

        final Completer<CoreHttpResponse> completer =
            Completer<CoreHttpResponse>();
        harness.unblockHandler = (CoreHttpRequest request) => completer.future;

        final Future<void> first = harness.controller.unblockOwner('fr_1');
        await pumpEventQueue();
        final SafetyHelpController controller = harness.controller;
        expect(controller.isUnblocking, isTrue);
        expect(controller.unblockingFriendshipId, 'fr_1');
        expect(controller.canUnblockOwner, isFalse);
        expect(
          harness.requestsFor(CoreHttpMethod.delete, '/block'),
          hasLength(1),
        );
        final CoreHttpRequest request = harness
            .requestsFor(CoreHttpMethod.delete, '/block')
            .single;
        expect(request.uri.path, endsWith('/friendships/fr_1/block'));
        expect(request.headers['Authorization'], 'Bearer access-1');
        expect(request.headers['X-Correlation-Id'], 'corr-safety-test');

        await controller.unblockOwner('fr_2');
        await controller.unblockOwner('fr_1');
        expect(
          harness.requestsFor(CoreHttpMethod.delete, '/block'),
          hasLength(1),
        );

        completer.complete(
          jsonResponse(200, unblockedViewJson(id: 'fr_1', displayName: 'Sam')),
        );
        await first;

        expect(controller.isUnblocking, isFalse);
        expect(controller.unblockingFriendshipId, isNull);
        expect(controller.blockedOwners, hasLength(1));
        expect(
          controller.blockedOwners.single.otherAccount.displayName,
          'Alex',
        );
        expect(controller.unblockErrorFor('fr_1'), isNull);
        expect(controller.canUnblockOwner, isTrue);
        final String? feedback = controller.takeFeedback();
        expect(feedback, contains('Unblocked Sam'));
        expect(feedback, contains('consent again'));
      },
    );

    test('keeps the owner blocked on failure, exposes the inline retry, and '
        'clears the block on retry', () async {
      final SafetyHelpHarness harness = SafetyHelpHarness();
      addTearDown(harness.dispose);
      await harness.controller.initialize();

      harness.unblockResponse = errorResponse(
        500,
        code: 'server_error',
        message: 'Down.',
      );
      await harness.controller.unblockOwner('fr_1');

      final SafetyHelpController controller = harness.controller;
      expect(controller.blockedOwners, hasLength(1));
      expect(controller.isUnblocking, isFalse);
      expect(controller.blockedOwners.single.otherAccount.displayName, 'Sam');
      final String? error = controller.unblockErrorFor('fr_1');
      expect(error, contains('service is having trouble'));
      expect(error, contains('Sam is still blocked'));
      expect(controller.takeFeedback(), error);
      expect(controller.canUnblockOwner, isTrue);

      harness.unblockResponse = errorResponse(
        409,
        code: 'conflict',
        message: 'Not blocked.',
      );
      await controller.unblockOwner('fr_1');
      expect(
        controller.unblockErrorFor('fr_1'),
        'That block is no longer active. Refresh your blocked accounts.',
      );
      expect(controller.blockedOwners, hasLength(1));
      controller.takeFeedback();

      harness.unblockResponse = null;
      await controller.unblockOwner('fr_1');
      expect(controller.blockedOwners, isEmpty);
      expect(controller.unblockErrorFor('fr_1'), isNull);
      expect(controller.hasBlockedData, isTrue);
      expect(controller.takeFeedback(), contains('Unblocked Sam'));
    });

    test(
      'keeps the owner blocked when C-022 still reports blocked state',
      () async {
        final SafetyHelpHarness harness = SafetyHelpHarness();
        addTearDown(harness.dispose);
        await harness.controller.initialize();

        harness.unblockResponse = jsonResponse(
          200,
          blockedViewJson(id: 'fr_1', displayName: 'Sam'),
        );
        await harness.controller.unblockOwner('fr_1');

        final SafetyHelpController controller = harness.controller;
        expect(controller.blockedOwners, hasLength(1));
        expect(
          controller.unblockErrorFor('fr_1'),
          contains("Envoy didn't clear Sam's block"),
        );
        expect(controller.canUnblockOwner, isTrue);
      },
    );
  });

  group('Screen 16 offline cache and reconciliation', () {
    test(
      'reads cached blocked owners, report history, and locale offline while '
      'disabling unblock and keeping Contact support available',
      () async {
        final OfflineCache cache = OfflineCache(
          store: InMemoryOfflineCacheStore(),
        );
        final SafetyHelpHarness online = SafetyHelpHarness(
          cache: cache,
          locale: 'de-DE',
          blockedItems: <Map<String, Object?>>[
            blockedViewJson(id: 'fr_1', displayName: 'Sam'),
          ],
          reportItems: <Map<String, Object?>>[
            safetyReportJson(id: 'sr_1', reasonCode: 'spam'),
          ],
        );
        addTearDown(online.dispose);
        await online.controller.initialize();

        final SafetyHelpHarness offline = SafetyHelpHarness(
          connection: ConnectionStatus.offline,
          cache: cache,
          locale: 'en-US',
          blockedItems: const <Map<String, Object?>>[],
          reportItems: const <Map<String, Object?>>[],
        );
        addTearDown(offline.dispose);
        await offline.controller.initialize();

        expect(offline.transport.requests, isEmpty);
        final SafetyHelpController controller = offline.controller;
        expect(controller.isOffline, isTrue);
        expect(controller.hasBlockedData, isTrue);
        expect(controller.blockedOwners.single.otherAccount.displayName, 'Sam');
        expect(controller.hasReportData, isTrue);
        expect(controller.reports.single.id, 'sr_1');
        expect(
          controller.crisisResources.region,
          SafetyCrisisRegion.europeanUnion,
        );
        expect(controller.canUnblockOwner, isFalse);
        expect(controller.canContactSupport, isTrue);

        await controller.unblockOwner('fr_1');
        expect(offline.transport.requests, isEmpty);
        expect(controller.blockedOwners, hasLength(1));
        expect(controller.takeFeedback(), contains("You're offline"));

        await controller.contactSupport();
        expect(offline.supportCalls, <String>[safetySupportAddress]);
        expect(offline.transport.requests, isEmpty);
        expect(controller.takeFeedback(), 'Opening support…');
      },
    );

    test(
      'starts offline with no cache without making network requests',
      () async {
        final SafetyHelpHarness harness = SafetyHelpHarness(
          connection: ConnectionStatus.offline,
        );
        addTearDown(harness.dispose);

        await harness.controller.initialize();

        expect(harness.transport.requests, isEmpty);
        final SafetyHelpController controller = harness.controller;
        expect(controller.hasBlockedData, isFalse);
        expect(controller.hasReportData, isFalse);
        expect(controller.blockedState, SafetyHelpListState.idle);
        expect(controller.reportsState, SafetyHelpListState.idle);
        expect(controller.crisisResources.isDefaultFallback, isTrue);
        expect(controller.canRetryBlocked, isFalse);
        expect(controller.canRetryReports, isFalse);
        expect(controller.canUnblockOwner, isFalse);
        expect(controller.canContactSupport, isTrue);
      },
    );

    test('reconnect refreshes reads before enabling unblock and keeps cached '
        'content readable while offline', () async {
      final SafetyHelpHarness harness = SafetyHelpHarness();
      addTearDown(harness.dispose);
      await harness.controller.initialize();
      final SafetyHelpController controller = harness.controller;
      expect(controller.blockedOwners, hasLength(1));

      harness.connectivity.setStatus(ConnectionStatus.offline);
      expect(controller.isOffline, isTrue);
      expect(controller.hasBlockedData, isTrue);
      expect(controller.blockedOwners, hasLength(1));
      expect(controller.hasReportData, isTrue);
      expect(controller.canUnblockOwner, isFalse);
      expect(controller.takeFeedback(), contains("You're offline"));

      final Completer<CoreHttpResponse> blockedCompleter =
          Completer<CoreHttpResponse>();
      final Completer<CoreHttpResponse> reportsCompleter =
          Completer<CoreHttpResponse>();
      harness.blockedHandler = (CoreHttpRequest request) =>
          blockedCompleter.future;
      harness.reportsHandler = (CoreHttpRequest request) =>
          reportsCompleter.future;
      final int beforeRequests = harness.transport.requests.length;

      harness.connectivity.setStatus(ConnectionStatus.online);
      await pumpEventQueue();

      expect(controller.isOffline, isFalse);
      expect(controller.isReconciling, isTrue);
      expect(controller.blockedState, SafetyHelpListState.loading);
      expect(controller.reportsState, SafetyHelpListState.loading);
      expect(controller.canUnblockOwner, isFalse);
      expect(harness.transport.requests.length, greaterThan(beforeRequests));

      await controller.unblockOwner('fr_1');
      expect(harness.requestsFor(CoreHttpMethod.delete, '/block'), isEmpty);

      blockedCompleter.complete(
        jsonResponse(200, <String, Object?>{
          'items': <Map<String, Object?>>[
            blockedViewJson(id: 'fr_1', displayName: 'Sam'),
          ],
        }),
      );
      reportsCompleter.complete(
        jsonResponse(200, <String, Object?>{
          'items': <Map<String, Object?>>[
            safetyReportJson(id: 'sr_1', reasonCode: 'spam'),
          ],
        }),
      );
      await pumpEventQueue();

      expect(controller.isReconciling, isFalse);
      expect(controller.blockedState, SafetyHelpListState.ready);
      expect(controller.reportsState, SafetyHelpListState.ready);
      expect(controller.canUnblockOwner, isTrue);
      expect(controller.hasBlockedData, isTrue);
    });
  });

  group('Screen 16 Contact support', () {
    test('invokes the support opener once and reports its outcome', () async {
      final SafetyHelpHarness harness = SafetyHelpHarness();
      addTearDown(harness.dispose);
      await harness.controller.initialize();

      final Completer<void> completer = Completer<void>();
      harness.supportCompleter = completer;
      final Future<void> first = harness.controller.contactSupport();
      await pumpEventQueue();
      final SafetyHelpController controller = harness.controller;
      expect(harness.supportCalls, <String>[safetySupportAddress]);
      expect(controller.isContactingSupport, isTrue);
      expect(controller.canContactSupport, isFalse);

      await controller.contactSupport();
      expect(harness.supportCalls, <String>[safetySupportAddress]);
      expect(controller.takeFeedback(), isNull);

      completer.complete();
      await first;
      expect(controller.isContactingSupport, isFalse);
      expect(controller.canContactSupport, isTrue);
      expect(controller.takeFeedback(), 'Opening support…');
    });

    test(
      'copies the address and shows feedback when no mail handler is '
      'available',
      () async {
        final List<MethodCall> calls = <MethodCall>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (
              MethodCall call,
            ) async {
              calls.add(call);
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });
        final SafetyHelpHarness harness = SafetyHelpHarness();
        addTearDown(harness.dispose);
        await harness.controller.initialize();
        harness.supportError = StateError('No mail app.');

        await harness.controller.contactSupport();

        expect(harness.supportCalls, <String>[safetySupportAddress]);
        final MethodCall call = calls.singleWhere(
          (MethodCall item) => item.method == 'Clipboard.setData',
        );
        expect(
          (call.arguments as Map<Object?, Object?>)['text'],
          safetySupportAddress,
        );
        expect(harness.controller.isContactingSupport, isFalse);
        expect(
          harness.controller.takeFeedback(),
          contains('Support email copied: support@envoy.app'),
        );
      },
    );

    test('copies the static support address when no opener is wired', () async {
      final List<MethodCall> calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (
            MethodCall call,
          ) async {
            calls.add(call);
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });
      final SafetyHelpHarness harness = SafetyHelpHarness(
        useSupportOpener: false,
      );
      addTearDown(harness.dispose);
      await harness.controller.initialize();

      await harness.controller.contactSupport();

      final MethodCall call = calls.singleWhere(
        (MethodCall item) => item.method == 'Clipboard.setData',
      );
      expect(
        (call.arguments as Map<Object?, Object?>)['text'],
        safetySupportAddress,
      );
      expect(
        harness.controller.takeFeedback(),
        contains('Support email copied: support@envoy.app'),
      );
    });

    test(
      'platform opener asks the host for the support mailto composer',
      () async {
        final List<MethodCall> calls = <MethodCall>[];
        const MethodChannel channel = MethodChannel('envoy/safety');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (MethodCall call) async {
              calls.add(call);
              return true;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null);
        });

        await openPlatformMailComposer(safetySupportAddress);

        expect(calls.single.method, 'openMailComposer');
        expect(calls.single.arguments, <String, Object?>{
          'address': safetySupportAddress,
          'url': 'mailto:support@envoy.app',
        });
      },
    );

    test(
      'platform opener reports unavailable when the host has no mail handler',
      () async {
        await expectLater(
          () => openPlatformMailComposer(safetySupportAddress),
          throwsA(isA<SafetySupportUnavailableException>()),
        );
      },
    );

    test(
      'platform opener reports unavailable when the host declines the composer',
      () async {
        const MethodChannel channel = MethodChannel('envoy/safety');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              channel,
              (MethodCall call) async => false,
            );
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null);
        });

        await expectLater(
          () => openPlatformMailComposer(safetySupportAddress),
          throwsA(isA<SafetySupportUnavailableException>()),
        );
      },
    );

    test('platform opener reports host errors as unavailable', () async {
      const MethodChannel channel = MethodChannel('envoy/safety');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
            throw PlatformException(
              code: 'unavailable',
              message: 'No mail app on this device.',
            );
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      await expectLater(
        () => openPlatformMailComposer(safetySupportAddress),
        throwsA(
          isA<SafetySupportUnavailableException>().having(
            (SafetySupportUnavailableException error) => error.message,
            'message',
            'No mail app on this device.',
          ),
        ),
      );
    });

    test(
      'copies the address when the platform reports no mail handler',
      () async {
        const MethodChannel channel = MethodChannel('envoy/safety');
        final List<MethodCall> channelCalls = <MethodCall>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (MethodCall call) async {
              channelCalls.add(call);
              return false;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null);
        });
        final List<MethodCall> clipboardCalls = <MethodCall>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (
              MethodCall call,
            ) async {
              if (call.method == 'Clipboard.setData') {
                clipboardCalls.add(call);
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });
        final SafetyHelpHarness harness = SafetyHelpHarness(
          supportOpener: openPlatformMailComposer,
        );
        addTearDown(harness.dispose);
        await harness.controller.initialize();

        await harness.controller.contactSupport();

        expect(channelCalls.single.method, 'openMailComposer');
        expect(channelCalls.single.arguments, <String, Object?>{
          'address': safetySupportAddress,
          'url': 'mailto:support@envoy.app',
        });
        expect(clipboardCalls.single.method, 'Clipboard.setData');
        expect(
          (clipboardCalls.single.arguments as Map<Object?, Object?>)['text'],
          safetySupportAddress,
        );
        expect(harness.controller.isContactingSupport, isFalse);
        expect(
          harness.controller.takeFeedback(),
          contains('Support email copied: support@envoy.app'),
        );
      },
    );
  });
}
