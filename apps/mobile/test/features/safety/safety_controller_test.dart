import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/platform/platform.dart';
import 'package:envoy/features/safety/safety.dart';
import 'package:flutter_test/flutter_test.dart';

import 'safety_test_harness.dart';

void main() {
  group('Screen 16 Safety & Help controller (FEAT-011, C-011, C-022, C-054)', () {
    test(
      'loads C-011 account locale, C-019 blocked accounts, and C-054 reports '
      'with correlation id and bearer token',
      () async {
        final SafetyTestHarness harness = SafetyTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          accountLocale: 'en-US',
          blockedAccounts: <Map<String, Object?>>[
            safetyBlockedByMeFixture(),
            safetyBlockedByOtherFixture(),
          ],
          reports: <Map<String, Object?>>[
            safetyReportFixture(),
            safetyReportFixture(
              id: 'sr_2',
              reasonCode: null,
              status: 'actioned',
              closedAt: '2026-12-30T16:30:00.000Z',
            ),
          ],
        );

        expect(harness.controller.hasLoaded, isTrue);
        expect(harness.controller.isInitialLoading, isFalse);
        expect(harness.controller.activityIssue, isNull);
        expect(harness.controller.accountLocale, 'en-US');
        expect(harness.controller.crisisUnavailable, isFalse);
        expect(
          harness.controller.crisisResources.map(
            (CrisisResource resource) => resource.id,
          ),
          <CrisisResourceId>[
            CrisisResourceId.us988Lifeline,
            CrisisResourceId.usCrisisTextLine,
          ],
        );
        expect(
          harness.controller.blockedAccounts.map(
            (FriendshipView view) => view.otherAccount.displayName,
          ),
          <String>['Morgan', 'Casey'],
        );
        expect(harness.controller.reports, hasLength(2));
        expect(harness.controller.reports[1].reasonCode, isNull);
        expect(harness.controller.reports[1].closedAt, isNotNull);

        expect(harness.transport.requests, hasLength(3));
        final CoreHttpRequest accountRequest = harness.transport.requests[0];
        expect(accountRequest.method, CoreHttpMethod.get);
        expect(accountRequest.uri.path, '/v1/account');
        expect(accountRequest.headers['X-Correlation-Id'], 'corr-safety-test');
        expect(accountRequest.headers['Authorization'], 'Bearer access-safety');

        final CoreHttpRequest blockedRequest = harness.transport.requests[1];
        expect(blockedRequest.method, CoreHttpMethod.get);
        expect(blockedRequest.uri.path, '/v1/friendships');
        expect(blockedRequest.uri.queryParameters['view'], 'blocked');
        expect(blockedRequest.headers['X-Correlation-Id'], 'corr-safety-test');

        final CoreHttpRequest reportsRequest = harness.transport.requests[2];
        expect(reportsRequest.method, CoreHttpMethod.get);
        expect(reportsRequest.uri.path, '/v1/safety-reports');
        expect(reportsRequest.headers['X-Correlation-Id'], 'corr-safety-test');
      },
    );

    test(
      'resolves crisis regions from the account locale and defaults to United '
      'States and European Union resources when no region matches',
      () {
        expect(resolveCrisisRegions('en-US'), <CrisisRegion>{
          CrisisRegion.unitedStates,
        });
        expect(resolveCrisisRegions('en_US'), <CrisisRegion>{
          CrisisRegion.unitedStates,
        });
        expect(resolveCrisisRegions('de-DE'), <CrisisRegion>{
          CrisisRegion.europeanUnion,
        });
        expect(resolveCrisisRegions('fr-FR'), <CrisisRegion>{
          CrisisRegion.europeanUnion,
        });
        expect(resolveCrisisRegions('en-EU'), <CrisisRegion>{
          CrisisRegion.europeanUnion,
        });
        expect(resolveCrisisRegions('en-GB'), <CrisisRegion>{
          CrisisRegion.unitedStates,
          CrisisRegion.europeanUnion,
        });
        expect(resolveCrisisRegions('ja-JP'), <CrisisRegion>{
          CrisisRegion.unitedStates,
          CrisisRegion.europeanUnion,
        });
        expect(resolveCrisisRegions('en'), <CrisisRegion>{
          CrisisRegion.unitedStates,
          CrisisRegion.europeanUnion,
        });
        expect(resolveCrisisRegions(null), <CrisisRegion>{
          CrisisRegion.unitedStates,
          CrisisRegion.europeanUnion,
        });

        expect(isCrisisLocaleSupported('en-US'), isTrue);
        expect(isCrisisLocaleSupported('de-DE'), isTrue);
        expect(isCrisisLocaleSupported('en-GB'), isFalse);
        expect(isCrisisLocaleSupported(''), isFalse);
        expect(isCrisisLocaleSupported(null), isFalse);

        expect(
          crisisResourcesForLocale('en-US')
              .map((CrisisResource resource) => resource.id),
          <CrisisResourceId>[
            CrisisResourceId.us988Lifeline,
            CrisisResourceId.usCrisisTextLine,
          ],
        );
        expect(
          crisisResourcesForLocale('de-DE')
              .map((CrisisResource resource) => resource.id),
          <CrisisResourceId>[
            CrisisResourceId.euEmergency112,
            CrisisResourceId.euEmotionalSupport116123,
          ],
        );
        expect(crisisResourcesForLocale('ja-JP'), defaultCrisisResources);
      },
    );

    test('load failures map to issues, fall back to default crisis resources, '
        'and refresh recovers', () async {
      final SafetyTestHarness harness = SafetyTestHarness();
      addTearDown(harness.dispose);
      harness.transport.handler = (CoreHttpRequest request, int _) async =>
          safetyJsonResponse(500, safetyCoreErrorBody(500));
      await harness.controller.initialize();

      expect(harness.controller.hasLoaded, isFalse);
      expect(
        harness.controller.activityIssue?.kind,
        SafetyIssueKind.serviceUnavailable,
      );
      expect(harness.controller.accountLocale, isNull);
      expect(harness.controller.crisisUnavailable, isTrue);
      expect(harness.controller.crisisResources, defaultCrisisResources);

      harness.transport.handler = null;
      harness.enqueueLoad(
        accountLocale: 'en-US',
        blockedAccounts: <Map<String, Object?>>[safetyBlockedByMeFixture()],
        reports: <Map<String, Object?>>[safetyReportFixture()],
      );
      await harness.controller.refresh();
      expect(harness.controller.hasLoaded, isTrue);
      expect(harness.controller.activityIssue, isNull);
      expect(harness.controller.accountLocale, 'en-US');
      expect(harness.controller.crisisUnavailable, isFalse);
      expect(harness.controller.blockedAccounts, hasLength(1));
      expect(harness.controller.reports, hasLength(1));
    });

    test(
      'maps transport, protocol, unauthorized, permission, and throttled load '
      'failures',
      () async {
        final List<
          ({
            String label,
            Future<CoreHttpResponse> Function(CoreHttpRequest request) handler,
            SafetyIssueKind expected,
            int? retryAfterSeconds,
            bool requiresReauth,
          })
        >
        scenarios =
            <
              ({
                String label,
                Future<CoreHttpResponse> Function(CoreHttpRequest request)
                handler,
                SafetyIssueKind expected,
                int? retryAfterSeconds,
                bool requiresReauth,
              })
            >[
              (
                label: 'transport',
                handler: (CoreHttpRequest request) async =>
                    throw const CoreTransportException(message: 'down'),
                expected: SafetyIssueKind.network,
                retryAfterSeconds: null,
                requiresReauth: false,
              ),
              (
                label: 'protocol',
                handler: (CoreHttpRequest request) async => CoreHttpResponse(
                  statusCode: 200,
                  headers: const <String, String>{},
                  body: 'not-json',
                ),
                expected: SafetyIssueKind.unexpectedResponse,
                retryAfterSeconds: null,
                requiresReauth: false,
              ),
              (
                label: 'unauthorized',
                handler: (CoreHttpRequest request) async =>
                    safetyJsonResponse(401, safetyCoreErrorBody(401)),
                expected: SafetyIssueKind.unauthorized,
                retryAfterSeconds: null,
                requiresReauth: true,
              ),
              (
                label: 'permission',
                handler: (CoreHttpRequest request) async =>
                    safetyJsonResponse(403, safetyCoreErrorBody(403)),
                expected: SafetyIssueKind.permissionDenied,
                retryAfterSeconds: null,
                requiresReauth: false,
              ),
              (
                label: 'throttled',
                handler: (CoreHttpRequest request) async =>
                    safetyJsonResponse(429, <String, Object?>{
                      'code': 'throttled',
                      'message': 'slow down',
                      'retryAfterSeconds': 7,
                    }),
                expected: SafetyIssueKind.throttled,
                retryAfterSeconds: 7,
                requiresReauth: false,
              ),
            ];

        for (final scenario in scenarios) {
          final SafetyTestHarness harness = SafetyTestHarness();
          addTearDown(harness.dispose);
          harness.transport.handler = (CoreHttpRequest request, int _) =>
              scenario.handler(request);
          await harness.controller.initialize();

          expect(
            harness.controller.activityIssue?.kind,
            scenario.expected,
            reason: scenario.label,
          );
          expect(
            harness.controller.activityIssue?.retryAfterSeconds,
            scenario.retryAfterSeconds,
            reason: scenario.label,
          );
          expect(
            harness.controller.requiresReauth,
            scenario.requiresReauth,
            reason: scenario.label,
          );
          expect(harness.controller.hasLoaded, isFalse, reason: scenario.label);
        }
      },
    );

    test('unblock clears the block through C-022, removes the row, and queues '
        'confirmation feedback', () async {
      final SafetyTestHarness harness = SafetyTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        blockedAccounts: <Map<String, Object?>>[safetyBlockedByMeFixture()],
      );
      harness.transport.enqueueJson(
        200,
        body: safetyBlockedViewFixture(
          id: 'fr_blocked',
          displayName: 'Morgan',
          otherId: 'acc_3',
          blockedBy: null,
          status: 'pending',
          aConsent: 'pending',
          bConsent: 'pending',
        ),
      );

      final SafetyActionResult result = await harness.controller.unblock(
        'fr_blocked',
      );
      expect(result.isSuccess, isTrue);
      expect(harness.controller.blockedAccounts, isEmpty);
      final SafetyFeedback? feedback = harness.controller.takeFeedback();
      expect(feedback?.kind, SafetyFeedbackKind.unblocked);
      expect(feedback?.name, 'Morgan');
      expect(harness.controller.takeFeedback(), isNull);

      final CoreHttpRequest unblockRequest = harness.transport.requests.last;
      expect(unblockRequest.method, CoreHttpMethod.delete);
      expect(unblockRequest.uri.path, '/v1/friendships/fr_blocked/block');
      expect(unblockRequest.headers['X-Correlation-Id'], 'corr-safety-test');
      expect(unblockRequest.headers['Authorization'], 'Bearer access-safety');
    });

    test(
      'failed unblock keeps the owner blocked, shows inline issue, and retry '
      'clears it after the server confirms',
      () async {
        final SafetyTestHarness harness = SafetyTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          blockedAccounts: <Map<String, Object?>>[safetyBlockedByMeFixture()],
        );
        harness.transport.enqueueJson(500, body: safetyCoreErrorBody(500));

        final SafetyActionResult failed = await harness.controller.unblock(
          'fr_blocked',
        );
        expect(failed.isSuccess, isFalse);
        expect(failed.issue?.kind, SafetyIssueKind.serviceUnavailable);
        expect(harness.controller.blockedAccounts, hasLength(1));
        expect(
          harness.controller.blockedAccounts.first.otherAccount.displayName,
          'Morgan',
        );
        expect(
          harness.controller.unblockIssue?.kind,
          SafetyIssueKind.serviceUnavailable,
        );
        expect(harness.controller.unblockErrorFriendshipId, 'fr_blocked');
        expect(harness.controller.unblockErrorName, 'Morgan');
        expect(harness.controller.canRetryUnblock, isTrue);

        harness.transport.enqueueJson(
          200,
          body: safetyBlockedViewFixture(
            id: 'fr_blocked',
            displayName: 'Morgan',
            otherId: 'acc_3',
            blockedBy: null,
            status: 'pending',
            aConsent: 'pending',
            bConsent: 'pending',
          ),
        );
        final SafetyActionResult retried = await harness.controller
            .retryUnblock();
        expect(retried.isSuccess, isTrue);
        expect(harness.controller.blockedAccounts, isEmpty);
        expect(harness.controller.unblockIssue, isNull);
        expect(harness.controller.canRetryUnblock, isFalse);
        expect(harness.controller.takeFeedback()?.name, 'Morgan');
      },
    );

    test('blocks owned by another owner cannot be unblocked, and offline '
        'disables unblock while Contact support still opens', () async {
      final SafetyTestHarness harness = SafetyTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        blockedAccounts: <Map<String, Object?>>[
          safetyBlockedByMeFixture(),
          safetyBlockedByOtherFixture(),
        ],
      );
      expect(
        harness.controller.canUnblock(harness.controller.blockedAccounts.first),
        isTrue,
      );
      expect(
        harness.controller.canUnblock(harness.controller.blockedAccounts.last),
        isFalse,
      );
      final SafetyActionResult blockedByOther = await harness.controller
          .unblock('fr_blocked_other');
      expect(blockedByOther.isSuccess, isFalse);
      expect(blockedByOther.issue?.kind, SafetyIssueKind.permissionDenied);
      expect(harness.transport.requests, hasLength(3));

      harness.connectivity.setStatus(ConnectionStatus.offline);
      expect(harness.controller.isOffline, isTrue);
      expect(
        harness.controller.canUnblock(harness.controller.blockedAccounts.first),
        isFalse,
      );
      expect(
        harness.controller
            .writeDecision(OfflineActionKind.safetyMutation)
            .blockReason,
        OfflineBlockReason.offline,
      );
      final SafetyActionResult offlineUnblock = await harness.controller
          .unblock('fr_blocked');
      expect(offlineUnblock.isSuccess, isFalse);
      expect(offlineUnblock.issue?.kind, SafetyIssueKind.offline);
      expect(harness.controller.blockedAccounts, hasLength(2));
      expect(harness.transport.requests, hasLength(3));

      final ContactSupportOutcome contact = await harness.controller
          .contactSupport();
      expect(contact, ContactSupportOutcome.mailComposerOpened);
      expect(harness.mailComposer.addresses, <String>[supportEmailAddress]);
    });

    test(
      'offline loads cached blocked accounts, reports, and locale; reconnect '
      'refreshes and re-enables unblock',
      () async {
        final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
        final SafetyTestHarness online = SafetyTestHarness(cacheStore: store);
        await online.loadInitial(
          accountLocale: 'de-DE',
          blockedAccounts: <Map<String, Object?>>[safetyBlockedByMeFixture()],
          reports: <Map<String, Object?>>[safetyReportFixture()],
        );
        await online.dispose();

        final SafetyTestHarness offline = SafetyTestHarness(
          connection: ConnectionStatus.offline,
          cacheStore: store,
        );
        addTearDown(offline.dispose);
        await offline.controller.initialize();

        expect(offline.controller.isOffline, isTrue);
        expect(offline.controller.hasLoaded, isTrue);
        expect(offline.controller.activityIssue, isNull);
        expect(offline.controller.accountLocale, 'de-DE');
        expect(offline.controller.crisisUnavailable, isFalse);
        expect(
          offline.controller.crisisResources.map(
            (CrisisResource resource) => resource.id,
          ),
          <CrisisResourceId>[
            CrisisResourceId.euEmergency112,
            CrisisResourceId.euEmotionalSupport116123,
          ],
        );
        expect(offline.controller.blockedAccounts, hasLength(1));
        expect(offline.controller.reports, hasLength(1));
        expect(
          offline.controller.canUnblock(
            offline.controller.blockedAccounts.first,
          ),
          isFalse,
        );
        expect(offline.transport.requests, isEmpty);

        final ContactSupportOutcome contact = await offline.controller
            .contactSupport();
        expect(contact, ContactSupportOutcome.mailComposerOpened);
        expect(offline.copiedAddresses, isEmpty);

        offline.enqueueLoad(
          accountLocale: 'en-US',
          blockedAccounts: <Map<String, Object?>>[
            safetyBlockedByMeFixture(id: 'fr_new', displayName: 'Riley'),
          ],
          reports: <Map<String, Object?>>[safetyReportFixture(id: 'sr_new')],
        );
        offline.connectivity.setStatus(ConnectionStatus.online);
        await pumpEventQueue();

        expect(offline.transport.requests, hasLength(3));
        expect(offline.controller.hasLoaded, isTrue);
        expect(offline.controller.isOffline, isFalse);
        expect(offline.controller.accountLocale, 'en-US');
        expect(
          offline.controller.blockedAccounts.first.otherAccount.displayName,
          'Riley',
        );
        expect(offline.controller.reports.first.id, 'sr_new');
        expect(
          offline.controller.canUnblock(
            offline.controller.blockedAccounts.first,
          ),
          isTrue,
        );
      },
    );

    test('offline with no cache reports not loaded, keeps default crisis '
        'resources, and Contact support works', () async {
      final SafetyTestHarness harness = SafetyTestHarness(
        connection: ConnectionStatus.offline,
      );
      addTearDown(harness.dispose);
      await harness.controller.initialize();

      expect(harness.controller.isOffline, isTrue);
      expect(harness.controller.hasLoaded, isFalse);
      expect(harness.controller.activityIssue, isNull);
      expect(harness.controller.accountLocale, isNull);
      expect(harness.controller.crisisUnavailable, isTrue);
      expect(harness.controller.crisisResources, defaultCrisisResources);
      expect(harness.controller.blockedAccounts, isEmpty);
      expect(harness.controller.reports, isEmpty);
      expect(harness.transport.requests, isEmpty);

      final ContactSupportOutcome contact = await harness.controller
          .contactSupport();
      expect(contact, ContactSupportOutcome.mailComposerOpened);
      expect(harness.mailComposer.addresses, <String>[supportEmailAddress]);
    });

    test('Contact support opens the mail composer or copies support@envoy.app '
        'with handlerUnavailable feedback, and maps failures', () async {
      final SafetyTestHarness opened = SafetyTestHarness();
      addTearDown(opened.dispose);
      await opened.loadInitial();
      expect(
        await opened.controller.contactSupport(),
        ContactSupportOutcome.mailComposerOpened,
      );
      expect(opened.mailComposer.addresses, <String>[supportEmailAddress]);
      expect(opened.copiedAddresses, isEmpty);
      expect(opened.controller.handlerUnavailable, isFalse);
      expect(opened.controller.contactSupportIssue, isNull);

      final SafetyTestHarness copied = SafetyTestHarness(
        mailResult: MailComposerResult.unavailable,
      );
      addTearDown(copied.dispose);
      await copied.loadInitial();
      expect(
        await copied.controller.contactSupport(),
        ContactSupportOutcome.addressCopied,
      );
      expect(copied.mailComposer.addresses, <String>[supportEmailAddress]);
      expect(copied.copiedAddresses, <String>[supportEmailAddress]);
      expect(copied.controller.handlerUnavailable, isTrue);
      expect(copied.controller.contactSupportIssue, isNull);
      expect(copied.controller.canContactSupport, isTrue);

      final SafetyTestHarness copyFailed = SafetyTestHarness(
        mailResult: MailComposerResult.unavailable,
        copyToClipboard: (String address) async {
          throw StateError('clipboard unavailable');
        },
      );
      addTearDown(copyFailed.dispose);
      await copyFailed.loadInitial();
      expect(
        await copyFailed.controller.contactSupport(),
        ContactSupportOutcome.failed,
      );
      expect(copyFailed.controller.handlerUnavailable, isFalse);
      expect(
        copyFailed.controller.contactSupportIssue?.kind,
        SafetyIssueKind.clipboardUnavailable,
      );

      final SafetyTestHarness handlerThrew = SafetyTestHarness(
        mailResult: MailComposerResult.unavailable,
        mailError: StateError('handler failed'),
      );
      addTearDown(handlerThrew.dispose);
      await handlerThrew.loadInitial();
      expect(
        await handlerThrew.controller.contactSupport(),
        ContactSupportOutcome.addressCopied,
      );
      expect(handlerThrew.copiedAddresses, <String>[supportEmailAddress]);
      expect(handlerThrew.controller.handlerUnavailable, isTrue);
    });
  });
}
