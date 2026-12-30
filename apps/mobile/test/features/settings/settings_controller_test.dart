import 'dart:async';
import 'dart:convert';

import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/platform/platform.dart';
import 'package:envoy/features/settings/settings.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/network/fake_core_transport.dart';
import '../../core/platform/fake_export_file_gateway.dart';
import '../../core/platform/fake_notification_settings_gateway.dart';
import 'settings_test_harness.dart';

void main() {
  group('Screen 13 Settings controller (FEAT-014, C-006–C-018, C-053)', () {
    test('loads account, active sessions, legal statuses, and privacy '
        'requests with bearer token and correlation id', () async {
      final SettingsTestHarness harness = SettingsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        account: settingsAccountJson(
          mfaEnabled: true,
          credentialUpdatedAt: '2026-12-29T12:00:00.000Z',
        ),
        sessions: <Map<String, Object?>>[
          settingsSessionJson(id: 'ses_current', deviceLabel: 'Maya iPhone'),
          settingsSessionJson(id: 'ses_other', deviceLabel: 'Maya Pixel'),
        ],
        legalStatuses: <Map<String, Object?>>[
          settingsLegalStatusJson(documentType: 'aiDisclosure'),
          settingsLegalStatusJson(documentType: 'terms'),
          settingsLegalStatusJson(documentType: 'privacy'),
        ],
        privacyRequests: <Map<String, Object?>>[
          settingsPrivacyRequestJson(id: 'pr_1', requestType: 'export'),
        ],
      );

      expect(harness.controller.hasLoaded, isTrue);
      expect(harness.controller.isLoading, isFalse);
      expect(harness.controller.account?.email, 'maya@example.com');
      expect(harness.controller.account?.mfaEnabled, isTrue);
      expect(harness.controller.displayNameDraft, 'Maya');
      expect(harness.controller.localeDraft, 'en-US');
      expect(harness.controller.sessions.map((AccountSession s) => s.id), <String>[
        'ses_current',
        'ses_other',
      ]);
      expect(
        harness.controller.legalStatuses.map(
          (LegalAcceptanceStatus s) => s.currentDocument.documentType,
        ),
        <LegalDocumentType>[
          LegalDocumentType.terms,
          LegalDocumentType.privacy,
          LegalDocumentType.aiDisclosure,
        ],
      );
      expect(harness.controller.privacyRequests.single.id, 'pr_1');
      expect(harness.controller.loadIssue, isNull);
      expect(harness.controller.canSaveProfile, isTrue);

      expect(
        harness.transport.requests.map((CoreHttpRequest r) => r.uri.path),
        <String>[
          '/v1/account',
          '/v1/account/sessions',
          '/v1/account/legal-acceptances',
          '/v1/account/privacy-requests',
        ],
      );
      for (final CoreHttpRequest request in harness.transport.requests) {
        expect(request.headers['Authorization'], 'Bearer access-settings');
        expect(request.headers['X-Correlation-Id'], 'corr-settings-test');
        expect(request.method, CoreHttpMethod.get);
      }
    });

    test('profile validation refuses empty values with no request; save '
        'updates account and failure keeps previous values with retry', () async {
      final SettingsTestHarness harness = SettingsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial();

      harness.controller.setDisplayNameDraft('   ');
      final SettingsActionResult invalid = await harness.controller.saveProfile();
      expect(invalid.isSuccess, isFalse);
      expect(invalid.issue?.kind, SettingsIssueKind.displayNameRequired);
      expect(harness.controller.profileIssue?.kind, SettingsIssueKind.displayNameRequired);
      expect(harness.transport.requests, hasLength(4));

      harness.controller.setDisplayNameDraft('Maya Chen');
      harness.controller.setLocaleDraft('fr-FR');
      harness.transport.enqueueJson(500, body: errorJson());
      final SettingsActionResult failed = await harness.controller.saveProfile();
      expect(failed.isSuccess, isFalse);
      expect(failed.issue?.kind, SettingsIssueKind.serviceUnavailable);
      expect(harness.controller.account?.displayName, 'Maya');
      expect(harness.controller.profileIssue, isNotNull);
      expect(harness.controller.canSaveProfile, isTrue);

      harness.transport.enqueueJson(
        200,
        body: settingsAccountJson(displayName: 'Maya Chen', locale: 'fr-FR'),
      );
      final SettingsActionResult retried = await harness.controller
          .retryProfileSave();
      expect(retried.isSuccess, isTrue);
      expect(harness.controller.account?.displayName, 'Maya Chen');
      expect(harness.controller.account?.locale, 'fr-FR');
      expect(harness.controller.profileIssue, isNull);
      final CoreHttpRequest patch = harness.transport.requests.last;
      expect(patch.method, CoreHttpMethod.patch);
      expect(patch.uri.path, '/v1/account');
      expect(jsonBodyOf(patch), <String, Object?>{
        'displayName': 'Maya Chen',
        'locale': 'fr-FR',
      });
    });

    test('email change starts C-013 with pending email, resends, cancels, and '
        'verifies the code while keeping old email on errors', () async {
      final SettingsTestHarness harness = SettingsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial();

      harness.controller.setNewEmailDraft('not-an-email');
      final SettingsActionResult invalid = await harness.controller
          .startEmailChange();
      expect(invalid.issue?.kind, SettingsIssueKind.emailInvalid);
      expect(harness.transport.requests, hasLength(4));

      harness.controller.setNewEmailDraft('new@example.com');
      harness.transport.enqueueJson(
        500,
        body: errorJson(),
      );
      final SettingsActionResult startFailed = await harness.controller
          .startEmailChange();
      expect(startFailed.isSuccess, isFalse);
      expect(harness.controller.emailIssue, isNotNull);
      expect(harness.controller.account?.email, 'maya@example.com');

      harness.transport.enqueueJson(
        200,
        body: settingsAccountJson(pendingEmail: 'new@example.com'),
      );
      final SettingsActionResult started = await harness.controller
          .retryEmailChange();
      expect(started.isSuccess, isTrue);
      expect(harness.controller.pendingEmail, 'new@example.com');
      expect(harness.controller.account?.email, 'maya@example.com');
      expect(harness.controller.newEmailDraft, isEmpty);

      harness.controller.setVerificationCodeDraft('123456');
      harness.transport.enqueueJson(409, body: errorJson());
      final SettingsActionResult wrongCode = await harness.controller
          .verifyPendingEmail();
      expect(wrongCode.isSuccess, isFalse);
      expect(wrongCode.issue?.kind, SettingsIssueKind.conflict);
      expect(harness.controller.account?.email, 'maya@example.com');
      expect(harness.controller.pendingEmail, 'new@example.com');
      expect(harness.controller.codeIssue, isNotNull);

      harness.transport.enqueueJson(
        200,
        body: settingsAccountJson(pendingEmail: 'new@example.com'),
      );
      final SettingsActionResult resent = await harness.controller
          .resendPendingEmail();
      expect(resent.isSuccess, isTrue);
      expect(harness.controller.verificationCodeDraft, isEmpty);
      expect(
        jsonBodyOf(harness.transport.requests.last),
        <String, Object?>{'email': 'new@example.com'},
      );

      harness.controller.setVerificationCodeDraft('654321');
      harness.transport.enqueueJson(
        200,
        body: settingsAccountJson(email: 'new@example.com'),
      );
      final SettingsActionResult verified = await harness.controller
          .verifyPendingEmail();
      expect(verified.isSuccess, isTrue);
      expect(harness.controller.account?.email, 'new@example.com');
      expect(harness.controller.pendingEmail, isNull);
      expect(
        jsonBodyOf(harness.transport.requests.last),
        <String, Object?>{'verificationCode': '654321'},
      );

      final int beforeCancel = harness.transport.requests.length;
      final SettingsActionResult noPending = await harness.controller
          .cancelPendingEmail();
      expect(noPending.isSuccess, isTrue);
      expect(harness.transport.requests.length, beforeCancel);
    });

    test('cancel failure keeps pending email visible and retry clears it', () async {
      final SettingsTestHarness harness = SettingsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        account: settingsAccountJson(pendingEmail: 'new@example.com'),
      );

      harness.transport.enqueueJson(500, body: errorJson());
      final SettingsActionResult failed = await harness.controller
          .cancelPendingEmail();
      expect(failed.isSuccess, isFalse);
      expect(harness.controller.cancelIssue, isNotNull);
      expect(harness.controller.pendingEmail, 'new@example.com');

      harness.transport.enqueueJson(
        200,
        body: settingsAccountJson(email: 'maya@example.com'),
      );
      final SettingsActionResult cancelled = await harness.controller
          .retryCancelEmail();
      expect(cancelled.isSuccess, isTrue);
      expect(harness.controller.pendingEmail, isNull);
      expect(harness.controller.account?.email, 'maya@example.com');
      expect(harness.transport.requests.last.method, CoreHttpMethod.delete);
    });

    test('MFA save updates Core setting; failure keeps previous value and '
        'retry applies the requested target', () async {
      final SettingsTestHarness harness = SettingsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(account: settingsAccountJson(mfaEnabled: false));

      harness.transport.enqueueJson(500, body: errorJson());
      final SettingsActionResult failed = await harness.controller
          .setMfaEnabled(true);
      expect(failed.isSuccess, isFalse);
      expect(harness.controller.isMfaEnabled, isFalse);
      expect(harness.controller.mfaIssue, isNotNull);

      harness.transport.enqueueJson(
        200,
        body: settingsAccountJson(mfaEnabled: true),
      );
      final SettingsActionResult retried = await harness.controller.retryMfa();
      expect(retried.isSuccess, isTrue);
      expect(harness.controller.isMfaEnabled, isTrue);
      expect(jsonBodyOf(harness.transport.requests.last), <String, Object?>{
        'mfaEnabled': true,
      });
      expect(
        jsonBodyOf(harness.transport.requests[harness.transport.requests.length - 2]),
        <String, Object?>{'mfaEnabled': true},
      );
    });

    test('credential change sends write-only newCredential, clears the draft, '
        'records change time, and marks other active sessions revoked', () async {
      final SettingsTestHarness harness = SettingsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        sessions: <Map<String, Object?>>[
          settingsSessionJson(id: 'ses_current'),
          settingsSessionJson(id: 'ses_other'),
        ],
      );

      final SettingsActionResult empty = await harness.controller
          .changeCredential();
      expect(empty.issue?.kind, SettingsIssueKind.credentialRequired);
      expect(harness.transport.requests, hasLength(4));

      harness.controller.setNewCredentialDraft('new-secret-1');
      harness.transport.enqueueJson(400, body: errorJson());
      final SettingsActionResult failed = await harness.controller
          .changeCredential();
      expect(failed.isSuccess, isFalse);
      expect(harness.controller.credentialIssue, isNotNull);
      expect(harness.controller.newCredentialDraft, 'new-secret-1');
      expect(
        harness.controller.sessions.every(
          (AccountSession session) =>
              session.status == AccountSessionStatus.active,
        ),
        isTrue,
      );

      harness.transport.enqueueJson(
        200,
        body: settingsAccountJson(
          credentialUpdatedAt: '2026-12-30T11:00:00.000Z',
        ),
      );
      final SettingsActionResult updated = await harness.controller
          .retryCredentialChange();
      expect(updated.isSuccess, isTrue);
      expect(harness.controller.newCredentialDraft, isEmpty);
      expect(
        harness.controller.account?.credentialUpdatedAt,
        DateTime.utc(2026, 12, 30, 11),
      );
      expect(
        jsonBodyOf(harness.transport.requests.last),
        <String, Object?>{'newCredential': 'new-secret-1'},
      );
      final AccountSession current = harness.controller.sessions.firstWhere(
        (AccountSession session) => session.id == 'ses_current',
      );
      final AccountSession other = harness.controller.sessions.firstWhere(
        (AccountSession session) => session.id == 'ses_other',
      );
      expect(current.status, AccountSessionStatus.active);
      expect(other.status, AccountSessionStatus.revoked);
      expect(other.revokedAt, isNotNull);
    });

    test('sessions load error stays isolated with retry; revoke failure keeps '
        'the session active and retry revokes it through C-015', () async {
      final SettingsTestHarness harness = SettingsTestHarness();
      addTearDown(harness.dispose);
      harness.transport.enqueueJson(200, body: settingsAccountJson());
      harness.transport.enqueueJson(500, body: errorJson());
      harness.transport.enqueueJson(
        200,
        body: <String, Object?>{
          'items': settingsCurrentLegalStatuses(),
        },
      );
      harness.transport.enqueueJson(
        200,
        body: <String, Object?>{'items': <Object?>[]},
      );
      await harness.controller.initialize();

      expect(harness.controller.account, isNotNull);
      expect(harness.controller.sessionsLoadIssue, isNotNull);
      expect(harness.controller.sessions, isEmpty);
      expect(harness.controller.loadIssue, isNull);
      expect(harness.controller.canSaveProfile, isTrue);

      harness.transport.enqueueJson(
        200,
        body: <String, Object?>{
          'items': <Map<String, Object?>>[
            settingsSessionJson(id: 'ses_other'),
          ],
        },
      );
      await harness.controller.retrySessionsLoad();
      expect(harness.controller.sessionsLoadIssue, isNull);
      expect(harness.controller.sessions.single.id, 'ses_other');
      expect(harness.controller.canSaveProfile, isTrue);

      harness.transport.enqueueJson(500, body: errorJson());
      final SettingsActionResult revokeFailed = await harness.controller
          .revokeSession('ses_other');
      expect(revokeFailed.isSuccess, isFalse);
      expect(harness.controller.revokeIssue, isNotNull);
      expect(harness.controller.revokeErrorSessionId, 'ses_other');
      expect(
        harness.controller.sessions.single.status,
        AccountSessionStatus.active,
      );

      harness.transport.enqueueJson(
        200,
        body: settingsSessionJson(
          id: 'ses_other',
          status: 'revoked',
          revokedAt: '2026-12-30T12:00:00.000Z',
        ),
      );
      final SettingsActionResult revoked = await harness.controller
          .retryRevokeSession();
      expect(revoked.isSuccess, isTrue);
      expect(
        harness.controller.sessions.single.status,
        AccountSessionStatus.revoked,
      );
      final CoreHttpRequest request = harness.transport.requests.last;
      expect(request.method, CoreHttpMethod.delete);
      expect(request.uri.path, '/v1/account/sessions/ses_other');
    });

    test('pending legal documents block account actions; accept failure keeps '
        'the pending notice and retry accepts the current version through C-008',
        () async {
      final SettingsTestHarness harness = SettingsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        legalStatuses: <Map<String, Object?>>[
          settingsLegalStatusJson(
            documentType: 'terms',
            currentVersion: '2.0',
            acceptedVersion: '1.0',
            requiresAcceptance: true,
          ),
          settingsLegalStatusJson(documentType: 'privacy'),
          settingsLegalStatusJson(documentType: 'aiDisclosure'),
        ],
      );

      expect(harness.controller.legalReacceptanceRequired, isTrue);
      expect(harness.controller.pendingLegalDocuments, hasLength(1));
      expect(harness.controller.canSaveProfile, isFalse);
      expect(harness.controller.canAcceptLegal, isTrue);

      final SettingsActionResult blocked = await harness.controller.saveProfile();
      expect(blocked.issue?.kind, SettingsIssueKind.legalGate);
      expect(harness.transport.requests, hasLength(4));

      harness.transport.enqueueJson(500, body: errorJson());
      final SettingsActionResult failed = await harness.controller
          .acceptLegalDocument(LegalDocumentType.terms);
      expect(failed.isSuccess, isFalse);
      expect(harness.controller.acceptIssue, isNotNull);
      expect(harness.controller.legalReacceptanceRequired, isTrue);

      harness.transport.enqueueJson(
        201,
        body: settingsLegalAcceptanceJson(
          id: 'la_terms_2',
          documentType: 'terms',
          documentVersion: '2.0',
        ),
      );
      final SettingsActionResult accepted = await harness.controller
          .retryAcceptLegalDocument();
      expect(accepted.isSuccess, isTrue);
      expect(harness.controller.legalReacceptanceRequired, isFalse);
      expect(harness.controller.canSaveProfile, isTrue);
      final CoreHttpRequest request = harness.transport.requests.last;
      expect(request.method, CoreHttpMethod.post);
      expect(request.uri.path, '/v1/account/legal-acceptances');
      expect(jsonBodyOf(request), <String, Object?>{
        'documentType': 'terms',
        'documentVersion': '2.0',
      });
      expect(
        harness.controller
            .legalStatusFor(LegalDocumentType.terms)
            ?.accepted
            ?.documentVersion,
        '2.0',
      );
    });

    test('privacy requests submit access/export/correction/erasure, return '
        'existing open request without duplicate, and show list', () async {
      final SettingsTestHarness harness = SettingsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial();

      for (final PrivacyRequestType type in PrivacyRequestType.values) {
        harness.transport.enqueueJson(
          201,
          body: settingsPrivacyRequestJson(
            id: 'pr_${type.wire}',
            requestType: type.wire,
          ),
        );
        final SettingsActionResult result = await harness.controller
            .submitPrivacyRequest(type);
        expect(result.isSuccess, isTrue);
        expect(
          jsonBodyOf(harness.transport.requests.last),
          <String, Object?>{'requestType': type.wire},
        );
      }
      expect(harness.controller.privacyRequests, hasLength(4));

      final Map<String, Object?> existing = settingsPrivacyRequestJson(
        id: 'pr_export',
        requestType: 'export',
      );
      harness.transport.enqueueJson(200, body: existing);
      final SettingsActionResult duplicate = await harness.controller
          .submitPrivacyRequest(PrivacyRequestType.export);
      expect(duplicate.isSuccess, isTrue);
      expect(harness.controller.lastSubmissionReturnedExisting, isTrue);
      expect(harness.controller.privacyRequests, hasLength(4));
      expect(
        harness.controller.privacyRequests
            .where((PrivacyRequest request) => request.id == 'pr_export')
            .length,
        1,
      );
    });

    test('completed export downloads C-017 JSON through ExportFileGateway as '
        'UTF-8 envoy-export-<id>.json and failures keep request status', () async {
      final SettingsTestHarness harness = SettingsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        privacyRequests: <Map<String, Object?>>[
          settingsPrivacyRequestJson(
            id: 'pr_done',
            requestType: 'export',
            status: 'completed',
            completedAt: '2026-12-30T10:00:00.000Z',
          ),
        ],
      );

      harness.transport.enqueueJson(409, body: errorJson());
      final SettingsActionResult unavailable = await harness.controller
          .downloadExport('pr_done');
      expect(unavailable.isSuccess, isFalse);
      expect(unavailable.issue?.kind, SettingsIssueKind.downloadUnavailable);
      expect(harness.controller.downloadIssue, isNotNull);
      expect(
        harness.controller.privacyRequests.single.status,
        PrivacyRequestStatus.completed,
      );
      expect(harness.exportGateway.deliveries, isEmpty);

      harness.exportGateway.result = ExportDeliveryResult.failed;
      harness.transport.enqueue(
        settingsExportResponse('pr_done', settingsPrivacyExportJson()),
      );
      final SettingsActionResult deliveryFailed = await harness.controller
          .retryDownloadExport();
      expect(deliveryFailed.isSuccess, isFalse);
      expect(deliveryFailed.issue?.kind, SettingsIssueKind.exportDeliveryFailed);
      expect(harness.exportGateway.deliveries, hasLength(1));

      harness.exportGateway.result = ExportDeliveryResult.delivered;
      harness.transport.enqueue(
        settingsExportResponse('pr_done', settingsPrivacyExportJson()),
      );
      final SettingsActionResult delivered = await harness.controller
          .retryDownloadExport();
      expect(delivered.isSuccess, isTrue);
      expect(harness.controller.downloadIssue, isNull);
      final FakeExportDelivery delivery = harness.exportGateway.deliveries.last;
      expect(delivery.privacyRequestId, 'pr_done');
      final Object? decoded = jsonDecode(utf8.decode(delivery.jsonBytes));
      expect(decoded, settingsPrivacyExportJson());
      expect(
        harness.transport.requests.last.uri.path,
        '/v1/account/privacy-requests/pr_done/export',
      );

      harness.transport.enqueueJson(409, body: errorJson());
      await harness.controller.downloadExport('pr_missing');
      expect(harness.controller.downloadIssue, isNotNull);
    });

    test('offline start reads cached settings read-only, blocks every mutation, '
        'and reconnecting refreshes before enabling writes', () async {
      final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
      final SettingsTestHarness online = SettingsTestHarness(cacheStore: store);
      await online.loadInitial(
        sessions: <Map<String, Object?>>[settingsSessionJson(id: 'ses_other')],
        legalStatuses: settingsCurrentLegalStatuses(),
        privacyRequests: <Map<String, Object?>>[
          settingsPrivacyRequestJson(id: 'pr_1'),
        ],
      );
      await online.dispose();

      final SettingsTestHarness offline = SettingsTestHarness(
        connection: ConnectionStatus.offline,
        cacheStore: store,
      );
      addTearDown(offline.dispose);
      await offline.controller.initialize();
      expect(offline.controller.isOffline, isTrue);
      expect(offline.controller.account?.displayName, 'Maya');
      expect(offline.controller.sessions.single.id, 'ses_other');
      expect(offline.controller.legalStatuses, hasLength(3));
      expect(offline.controller.privacyRequests.single.id, 'pr_1');
      expect(offline.transport.requests, isEmpty);
      expect(offline.controller.canSaveProfile, isFalse);

      final SettingsActionResult blocked = await offline.controller.saveProfile();
      expect(blocked.issue?.kind, SettingsIssueKind.offline);
      expect(offline.transport.requests, isEmpty);

      offline.transport.enqueueJson(200, body: settingsAccountJson());
      offline.transport.enqueueJson(
        200,
        body: <String, Object?>{'items': <Object?>[]},
      );
      offline.transport.enqueueJson(
        200,
        body: <String, Object?>{
          'items': settingsCurrentLegalStatuses(),
        },
      );
      offline.transport.enqueueJson(
        200,
        body: <String, Object?>{'items': <Object?>[]},
      );
      offline.connectivity.setStatus(ConnectionStatus.online);
      await offline.controller.refresh();
      expect(offline.controller.isOffline, isFalse);
      expect(offline.controller.canSaveProfile, isTrue);
      expect(offline.transport.requests, hasLength(4));
    });

    test('sign-out revokes device registration through C-053 then signs out '
        'through C-006, clears local state and cache, and signs the provider out',
        () async {
      final SettingsTestHarness harness = SettingsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        privacyRequests: <Map<String, Object?>>[
          settingsPrivacyRequestJson(id: 'pr_1'),
        ],
      );
      expect(await harness.offlineCache!.readReadView('settings.account.v1'), isNotNull);

      harness.transport.enqueue(settingsNoContent());
      harness.transport.enqueue(settingsNoContent());
      final SettingsActionResult signedOut = await harness.controller.signOut();
      expect(signedOut.isSuccess, isTrue);
      expect(harness.controller.account, isNull);
      expect(harness.controller.sessions, isEmpty);
      expect(harness.controller.legalStatuses, isEmpty);
      expect(harness.controller.privacyRequests, isEmpty);
      expect(harness.controller.hasLoaded, isFalse);
      expect(harness.auth?.signOutCount, 1);
      expect(await harness.offlineCache!.readReadView('settings.account.v1'), isNull);
      final List<CoreHttpRequest> signOutRequests = harness.transport.requests
          .sublist(harness.transport.requests.length - 2);
      expect(signOutRequests[0].method, CoreHttpMethod.delete);
      expect(signOutRequests[0].uri.path, '/v1/devices/dev_1');
      expect(signOutRequests[1].method, CoreHttpMethod.delete);
      expect(signOutRequests[1].uri.path, '/v1/auth/session');
    });

    test('sign-out failure keeps local account state and exposes retry', () async {
      final SettingsTestHarness harness = SettingsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial();

      harness.transport.enqueue(settingsNoContent());
      harness.transport.enqueueJson(500, body: errorJson());
      final SettingsActionResult failed = await harness.controller.signOut();
      expect(failed.isSuccess, isFalse);
      expect(harness.controller.signOutIssue, isNotNull);
      expect(harness.controller.account, isNotNull);
      expect(harness.auth?.signOutCount, 0);
    });

    test('deactivate and delete confirmations fail with account active and '
        'retry; success clears state and signs provider out', () async {
      final SettingsTestHarness harness = SettingsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial();

      harness.transport.enqueueJson(500, body: errorJson());
      final SettingsActionResult deactivateFailed = await harness.controller
          .deactivateAccount();
      expect(deactivateFailed.isSuccess, isFalse);
      expect(harness.controller.deactivateIssue, isNotNull);
      expect(harness.controller.account?.status, AccountStatus.active);

      harness.transport.enqueueJson(
        200,
        body: settingsAccountJson(status: 'deactivated'),
      );
      final SettingsActionResult deactivated = await harness.controller
          .retryDeactivateAccount();
      expect(deactivated.isSuccess, isTrue);
      expect(harness.controller.account, isNull);
      expect(harness.auth?.signOutCount, 1);

      final SettingsTestHarness deleteHarness = SettingsTestHarness();
      addTearDown(deleteHarness.dispose);
      await deleteHarness.loadInitial();
      deleteHarness.transport.enqueueJson(500, body: errorJson());
      final SettingsActionResult deleteFailed = await deleteHarness.controller
          .deleteAccount();
      expect(deleteFailed.isSuccess, isFalse);
      expect(deleteHarness.controller.deleteIssue, isNotNull);
      expect(deleteHarness.controller.account, isNotNull);

      deleteHarness.transport.enqueue(settingsNoContent());
      final SettingsActionResult deleted = await deleteHarness.controller
          .retryDeleteAccount();
      expect(deleted.isSuccess, isTrue);
      expect(deleteHarness.controller.account, isNull);
      expect(deleteHarness.auth?.signOutCount, 1);
    });

    test('device notification settings uses NotificationSettingsGateway, '
        'returns inline failure, and retries', () async {
      final FakeNotificationSettingsGateway gateway =
          FakeNotificationSettingsGateway();
      final SettingsTestHarness harness = SettingsTestHarness(
        notificationSettingsGateway: gateway,
      );
      addTearDown(harness.dispose);
      await harness.loadInitial();

      gateway.result = NotificationSettingsResult.failed;
      final SettingsActionResult failed = await harness.controller
          .openDeviceNotificationSettings();
      expect(failed.isSuccess, isFalse);
      expect(failed.issue?.kind, SettingsIssueKind.settingsUnavailable);
      expect(harness.controller.deviceNotificationSettingsIssue, isNotNull);

      gateway.result = NotificationSettingsResult.opened;
      final SettingsActionResult opened = await harness.controller
          .retryOpenDeviceNotificationSettings();
      expect(opened.isSuccess, isTrue);
      expect(harness.controller.deviceNotificationSettingsIssue, isNull);
      expect(gateway.callCount, 2);
    });

    test('in-flight submits disable duplicate actions and return busy', () async {
      final SettingsTestHarness harness = SettingsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial();
      final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
      harness.transport.handler = (CoreHttpRequest request, int _) =>
          gate.future;

      harness.controller.setDisplayNameDraft('Maya Updated');
      final Future<SettingsActionResult> first = harness.controller.saveProfile();
      expect(harness.controller.isSavingProfile, isTrue);
      expect(harness.controller.isSubmitting, isTrue);
      final SettingsActionResult duplicate = await harness.controller.saveProfile();
      expect(duplicate.isSuccess, isFalse);
      expect(duplicate.issue?.kind, SettingsIssueKind.busy);
      expect(harness.controller.isSavingProfile, isTrue);

      gate.complete(settingsJsonResponse(200, settingsAccountJson(displayName: 'Maya Updated')));
      final SettingsActionResult completed = await first;
      expect(completed.isSuccess, isTrue);
      expect(harness.controller.isSubmitting, isFalse);
      expect(harness.transport.requests.where((CoreHttpRequest r) => r.method == CoreHttpMethod.patch), hasLength(1));
    });

    test('declared Settings navigation targets map to AppRoutes', () {
      final SettingsTestHarness harness = SettingsTestHarness();
      addTearDown(harness.dispose);
      expect(
        harness.controller.destinationRoute(SettingsDestination.agentControls),
        AppRoutes.agentControls,
      );
      expect(
        harness.controller.destinationRoute(SettingsDestination.memory),
        AppRoutes.memory,
      );
      expect(
        harness.controller.destinationRoute(SettingsDestination.onboarding),
        AppRoutes.onboarding,
      );
      expect(
        harness.controller.destinationRoute(SettingsDestination.ownerProfile),
        AppRoutes.ownerProfile,
      );
      expect(
        harness.controller.destinationRoute(SettingsDestination.paymentMethods),
        AppRoutes.paymentMethods,
      );
      expect(
        harness.controller.destinationRoute(SettingsDestination.safetyHelp),
        AppRoutes.safetyHelp,
      );
      expect(
        harness.controller.destinationRoute(SettingsDestination.notifications),
        AppRoutes.notifications,
      );
      expect(
        harness.controller.destinationRoute(SettingsDestination.ownerSessions),
        AppRoutes.ownerSessions,
      );
      expect(
        harness.controller.destinationRoute(
          SettingsDestination.friendConnections,
        ),
        AppRoutes.friendConnections,
      );
      expect(
        harness.controller.destinationRoute(SettingsDestination.approvals),
        AppRoutes.approvals,
      );
      expect(
        harness.controller.destinationRoute(SettingsDestination.actionLog),
        AppRoutes.actionLog,
      );
    });
  });
}
