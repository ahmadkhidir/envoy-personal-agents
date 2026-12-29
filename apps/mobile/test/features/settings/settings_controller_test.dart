import 'dart:convert';
import 'dart:io';

import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/settings/settings.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/network/fake_core_transport.dart';
import 'settings_test_harness.dart';

void main() {
  group('SettingsController initialization and offline cache', () {
    test('loads account, legal, sessions, and privacy reads', () async {
      final SettingsHarness harness = SettingsHarness();
      addTearDown(harness.dispose);
      await harness.initialize();

      final SettingsController controller = harness.controller;
      expect(controller.account?.id, 'acc_1');
      expect(controller.currentEmail, 'maya@example.com');
      expect(controller.displayName, 'Maya');
      expect(controller.locale, 'en-US');
      expect(controller.legalStatuses, hasLength(3));
      expect(controller.sessions, hasLength(1));
      expect(controller.privacyRequests, isEmpty);
      expect(controller.isInitialLoading, isFalse);
      expect(
        harness.transport.requests.map((CoreHttpRequest r) => r.uri.path),
        containsAll(<String>[
          '/v1/account',
          '/v1/account/legal-acceptances',
          '/v1/account/sessions',
          '/v1/account/privacy-requests',
        ]),
      );
    });

    test('shows cached settings offline, disables mutations, and refreshes '
        'reads on reconnect without retrying a mutation', () async {
      final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
      final OfflineCache cache = OfflineCache(store: store);
      final SettingsHarness online = SettingsHarness(offlineCache: cache);
      addTearDown(online.dispose);
      await online.initialize();
      online.backend.privacyRequests.add(
        privacyRequestJson(id: 'pr_1', requestType: 'export'),
      );
      await online.controller.loadPrivacyRequests();

      final SettingsHarness offline = SettingsHarness(
        connection: ConnectionStatus.offline,
        offlineCache: cache,
      );
      addTearDown(offline.dispose);
      await offline.initialize();

      final SettingsController controller = offline.controller;
      expect(controller.isOffline, isTrue);
      expect(controller.account?.id, 'acc_1');
      expect(controller.legalStatuses, hasLength(3));
      expect(controller.sessions, hasLength(1));
      expect(controller.privacyRequests, hasLength(1));
      expect(offline.transport.requests, isEmpty);

      controller.updateDisplayName('Maya K');
      expect(controller.canSaveProfile, isFalse);
      expect(controller.canChangeEmail, isFalse);
      expect(controller.canSignOut, isFalse);
      await controller.saveProfile();
      await controller.changeEmail();
      await controller.signOut();
      expect(offline.transport.requests, isEmpty);

      offline.connectivity.setStatus(ConnectionStatus.online);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(controller.isOffline, isFalse);
      expect(controller.canSaveProfile, isTrue);
      expect(
        offline.transport.requests.any(
          (CoreHttpRequest r) =>
              r.method == CoreHttpMethod.patch && r.uri.path == '/v1/account',
        ),
        isFalse,
      );
      expect(
        offline.transport.requests.map((CoreHttpRequest r) => r.uri.path),
        contains('/v1/account'),
      );
    });
  });

  group('SettingsController profile, email, and security', () {
    test(
      'validates profile fields and saves display name and locale',
      () async {
        final SettingsHarness harness = SettingsHarness();
        addTearDown(harness.dispose);
        await harness.initialize();
        final SettingsController controller = harness.controller;

        controller.updateDisplayName('   ');
        controller.updateLocale('');
        await controller.saveProfile();
        expect(controller.displayNameError, 'Enter a display name.');
        expect(controller.localeError, 'Enter a locale.');
        expect(controller.account?.displayName, 'Maya');

        controller.updateDisplayName('Maya K');
        controller.updateLocale('fr-FR');
        await controller.saveProfile();
        final CoreHttpRequest patch = harness.transport.requests.lastWhere(
          (CoreHttpRequest r) => r.method == CoreHttpMethod.patch,
        );
        expect(jsonBodyOf(patch), <String, Object?>{
          'displayName': 'Maya K',
          'locale': 'fr-FR',
        });
        expect(controller.account?.displayName, 'Maya K');
        expect(controller.account?.locale, 'fr-FR');
        expect(controller.displayName, 'Maya K');
        expect(controller.locale, 'fr-FR');
        expect(controller.takeFeedback(), 'Profile saved.');
      },
    );

    test(
      'keeps previous profile values on save failure and retries inline',
      () async {
        final SettingsHarness harness = SettingsHarness();
        addTearDown(harness.dispose);
        await harness.initialize();
        final SettingsController controller = harness.controller;
        controller.updateDisplayName('Maya K');
        harness.backend.failures['PATCH /v1/account'] = settingsErrorResponse(
          500,
          message: 'Down.',
        );
        await controller.saveProfile();

        expect(controller.profileSaveError, contains('having trouble'));
        expect(controller.account?.displayName, 'Maya');
        expect(controller.canSaveProfile, isTrue);

        harness.backend.failures.remove('PATCH /v1/account');
        await controller.saveProfile();
        expect(controller.profileSaveError, isNull);
        expect(controller.account?.displayName, 'Maya K');
      },
    );

    test(
      'starts a pending email change, resends, cancels, and verifies',
      () async {
        final SettingsHarness harness = SettingsHarness();
        addTearDown(harness.dispose);
        await harness.initialize();
        final SettingsController controller = harness.controller;

        controller.updateNewEmail('not-an-email');
        await controller.changeEmail();
        expect(controller.emailInputError, 'Enter a valid email address.');
        expect(controller.pendingEmail, isNull);

        controller.updateNewEmail('new@example.com');
        await controller.changeEmail();
        expect(controller.pendingEmail, 'new@example.com');
        expect(controller.currentEmail, 'maya@example.com');
        expect(controller.newEmail, isEmpty);
        expect(controller.takeFeedback(), contains('new@example.com'));

        controller.updateVerificationCode('111111');
        await controller.resendVerificationCode();
        expect(controller.verificationCode, isEmpty);
        expect(
          controller.takeFeedback(),
          contains('Earlier codes no longer work'),
        );

        controller.updateVerificationCode('999999');
        await controller.verifyNewEmail();
        expect(controller.emailVerifyError, contains('wrong or expired'));
        expect(controller.currentEmail, 'maya@example.com');
        expect(controller.pendingEmail, 'new@example.com');

        controller.updateVerificationCode('123456');
        await controller.verifyNewEmail();
        expect(controller.emailVerifyError, isNull);
        expect(controller.currentEmail, 'new@example.com');
        expect(controller.pendingEmail, isNull);
        expect(controller.verificationCode, isEmpty);

        controller.updateNewEmail('third@example.com');
        await controller.changeEmail();
        await controller.cancelPendingEmailChange();
        expect(controller.pendingEmail, isNull);
        expect(controller.currentEmail, 'new@example.com');
      },
    );

    test('keeps the pending email on resend and cancel failures', () async {
      final SettingsHarness harness = SettingsHarness();
      addTearDown(harness.dispose);
      await harness.initialize();
      final SettingsController controller = harness.controller;
      controller.updateNewEmail('new@example.com');
      await controller.changeEmail();

      harness.backend.failures['POST /v1/account/email-change'] =
          settingsErrorResponse(500);
      await controller.resendVerificationCode();
      expect(controller.emailResendError, isNotNull);
      expect(controller.pendingEmail, 'new@example.com');
      harness.backend.failures.remove('POST /v1/account/email-change');
      await controller.retryResendVerificationCode();
      expect(controller.emailResendError, isNull);

      harness.backend.failures['DELETE /v1/account/email-change'] =
          settingsErrorResponse(500);
      await controller.cancelPendingEmailChange();
      expect(controller.emailCancelError, isNotNull);
      expect(controller.pendingEmail, 'new@example.com');
      harness.backend.failures.remove('DELETE /v1/account/email-change');
      await controller.retryCancelPendingEmailChange();
      expect(controller.emailCancelError, isNull);
      expect(controller.pendingEmail, isNull);
    });

    test('saves MFA draft and keeps the previous setting on failure', () async {
      final SettingsHarness harness = SettingsHarness();
      addTearDown(harness.dispose);
      await harness.initialize();
      final SettingsController controller = harness.controller;
      expect(controller.mfaDraft, isFalse);
      expect(controller.canSaveMfa, isFalse);

      controller.updateMfaDraft(true);
      expect(controller.canSaveMfa, isTrue);
      harness.backend.failures['PATCH /v1/account'] = settingsErrorResponse(
        500,
      );
      await controller.saveMfaSetting();
      expect(controller.mfaSaveError, isNotNull);
      expect(controller.account?.mfaEnabled, isFalse);
      expect(controller.mfaDraft, isTrue);

      harness.backend.failures.remove('PATCH /v1/account');
      await controller.saveMfaSetting();
      expect(controller.mfaSaveError, isNull);
      expect(controller.account?.mfaEnabled, isTrue);
      expect(controller.mfaDraft, isTrue);
    });

    test(
      'changes the credential, clears the draft, and refreshes sessions',
      () async {
        final SettingsHarness harness = SettingsHarness(
          backend: SettingsBackend(
            sessions: <Map<String, Object?>>[
              sessionJson(),
              sessionJson(id: 'ses_2', deviceLabel: 'Maya iPad'),
            ],
          ),
        );
        addTearDown(harness.dispose);
        await harness.initialize();
        final SettingsController controller = harness.controller;

        await controller.changeSignInCredential();
        expect(
          controller.credentialFieldError,
          'Enter a new sign-in credential.',
        );

        controller.updateNewCredential('new-secret-credential');
        await controller.changeSignInCredential();
        final CoreHttpRequest patch = harness.transport.requests.lastWhere(
          (CoreHttpRequest r) => r.method == CoreHttpMethod.patch,
        );
        expect(jsonBodyOf(patch), <String, Object?>{
          'newCredential': 'new-secret-credential',
        });
        expect(controller.newCredential, isEmpty);
        expect(controller.credentialFieldError, isNull);
        expect(controller.takeFeedback(), contains('Other active sessions'));
        expect(
          controller.sessions
              .firstWhere((AccountSession s) => s.id == 'ses_2')
              .status,
          AccountSessionStatus.revoked,
        );
      },
    );

    test('revokes a session and retries after failure', () async {
      final SettingsHarness harness = SettingsHarness(
        backend: SettingsBackend(
          sessions: <Map<String, Object?>>[
            sessionJson(),
            sessionJson(id: 'ses_2', deviceLabel: 'Maya iPad'),
          ],
        ),
      );
      addTearDown(harness.dispose);
      await harness.initialize();
      final SettingsController controller = harness.controller;

      harness.backend.failures['DELETE /v1/account/sessions/ses_2'] =
          settingsErrorResponse(500);
      await controller.revokeSession('ses_2');
      expect(controller.revokeSessionError, isNotNull);
      expect(controller.failedRevokeSessionId, 'ses_2');
      expect(
        controller.sessions
            .firstWhere((AccountSession s) => s.id == 'ses_2')
            .status,
        AccountSessionStatus.active,
      );

      harness.backend.failures.remove('DELETE /v1/account/sessions/ses_2');
      await controller.retryRevokeSession();
      expect(controller.revokeSessionError, isNull);
      expect(
        controller.sessions
            .firstWhere((AccountSession s) => s.id == 'ses_2')
            .status,
        AccountSessionStatus.revoked,
      );
    });
  });

  group('SettingsController legal documents', () {
    test('requires viewing an updated document before acceptance', () async {
      final SettingsBackend backend = SettingsBackend();
      backend.setPendingLegal(
        'terms',
        currentVersion: '2.0',
        acceptedVersion: '1.0',
        title: 'Terms of Service',
      );
      final SettingsHarness harness = SettingsHarness(backend: backend);
      addTearDown(harness.dispose);
      await harness.initialize();
      final SettingsController controller = harness.controller;

      expect(controller.pendingLegalStatuses, hasLength(1));
      expect(controller.requiresLegalReacceptance, isTrue);
      expect(controller.canSaveProfile, isFalse);
      expect(
        controller.canAcceptLegalDocument(LegalDocumentType.terms),
        isFalse,
      );

      await controller.acceptLegalDocument(LegalDocumentType.terms);
      expect(controller.legalAcceptError, contains('Open the updated'));
      expect(controller.pendingLegalStatuses, hasLength(1));

      await controller.loadLegalDocument(LegalDocumentType.terms);
      expect(controller.legalDocument?.version, '2.0');
      expect(
        controller.hasViewedLegalDocument(LegalDocumentType.terms),
        isTrue,
      );
      expect(
        controller.canAcceptLegalDocument(LegalDocumentType.terms),
        isTrue,
      );

      await controller.acceptLegalDocument(LegalDocumentType.terms);
      expect(controller.legalAcceptError, isNull);
      expect(controller.pendingLegalStatuses, isEmpty);
      expect(controller.requiresLegalReacceptance, isFalse);
      final CoreHttpRequest accept = harness.transport.requests.lastWhere(
        (CoreHttpRequest r) =>
            r.method == CoreHttpMethod.post &&
            r.uri.path == '/v1/account/legal-acceptances',
      );
      expect(jsonBodyOf(accept), <String, Object?>{
        'documentType': 'terms',
        'documentVersion': '2.0',
      });
    });

    test(
      'keeps the pending notice on acceptance failure and retries',
      () async {
        final SettingsBackend backend = SettingsBackend();
        backend.setPendingLegal(
          'privacy',
          currentVersion: '2.0',
          acceptedVersion: '1.0',
          title: 'Privacy Policy',
        );
        final SettingsHarness harness = SettingsHarness(backend: backend);
        addTearDown(harness.dispose);
        await harness.initialize();
        final SettingsController controller = harness.controller;
        await controller.loadLegalDocument(LegalDocumentType.privacy);

        harness.backend.failures['POST /v1/account/legal-acceptances'] =
            settingsErrorResponse(500);
        await controller.acceptLegalDocument(LegalDocumentType.privacy);
        expect(controller.legalAcceptError, isNotNull);
        expect(controller.legalAcceptErrorType, LegalDocumentType.privacy);
        expect(controller.pendingLegalStatuses, hasLength(1));

        harness.backend.failures.remove('POST /v1/account/legal-acceptances');
        await controller.retryAcceptLegalDocument();
        expect(controller.legalAcceptError, isNull);
        expect(controller.pendingLegalStatuses, isEmpty);
      },
    );

    test('reports legal document modal load failure and retries', () async {
      final SettingsHarness harness = SettingsHarness();
      addTearDown(harness.dispose);
      await harness.initialize();
      final SettingsController controller = harness.controller;

      harness.backend.failures['GET /v1/legal-documents'] =
          settingsErrorResponse(500);
      await controller.loadLegalDocument(LegalDocumentType.terms);
      expect(controller.legalDocumentError, isNotNull);
      expect(controller.legalDocument, isNull);

      harness.backend.failures.remove('GET /v1/legal-documents');
      await controller.retryLegalDocument();
      expect(controller.legalDocumentError, isNull);
      expect(controller.legalDocument?.title, 'Terms of Service');
    });

    test('reports legal list load failure and retries', () async {
      final SettingsHarness harness = SettingsHarness();
      addTearDown(harness.dispose);
      harness.backend.failures['GET /v1/account/legal-acceptances'] =
          settingsErrorResponse(500);
      await harness.initialize();
      final SettingsController controller = harness.controller;
      expect(controller.account, isNotNull);
      expect(controller.legalLoadError, isNotNull);
      expect(controller.legalStatuses, isEmpty);

      harness.backend.failures.remove('GET /v1/account/legal-acceptances');
      await controller.loadLegalAcceptances();
      expect(controller.legalLoadError, isNull);
      expect(controller.legalStatuses, hasLength(3));
    });
  });

  group('SettingsController privacy requests and export', () {
    test('submits requests once, deduplicates an open request, and downloads '
        'the single JSON export file', () async {
      final SettingsHarness harness = SettingsHarness();
      addTearDown(harness.dispose);
      await harness.initialize();
      final SettingsController controller = harness.controller;

      await controller.requestDataExport();
      expect(controller.privacyRequests, hasLength(1));
      expect(
        controller.privacyRequests.single.requestType,
        PrivacyRequestType.export,
      );
      expect(
        controller.privacyRequests.single.status,
        PrivacyRequestStatus.open,
      );
      expect(controller.takeFeedback(), contains('Export request submitted'));

      await controller.requestDataExport();
      expect(controller.privacyRequests, hasLength(1));
      expect(controller.takeFeedback(), contains('already have an open'));

      await controller.requestDataCorrection();
      await controller.requestDataErasure();
      expect(controller.privacyRequests, hasLength(3));

      harness.backend.privacyRequests.insert(
        0,
        privacyRequestJson(
          id: 'pr_done',
          requestType: 'export',
          status: 'completed',
          completedAt: '2026-12-29T10:00:00.000Z',
        ),
      );
      await controller.loadPrivacyRequests();
      await controller.downloadPrivacyExport('pr_done');
      expect(harness.saver.fileName, 'envoy-export-pr_done.json');
      expect(harness.saver.saveCount, 1);
      final Map<String, Object?> saved =
          jsonDecode(harness.saver.jsonContent!) as Map<String, Object?>;
      expect(saved['exportedAt'], '2026-12-29T09:00:00.000Z');
      expect(saved['account'], isA<Map<String, Object?>>());
      expect(controller.takeFeedback(), 'Saved envoy-export-pr_done.json.');
    });

    test(
      'keeps request status and retries when download is unavailable',
      () async {
        final SettingsHarness harness = SettingsHarness(
          backend: SettingsBackend(
            privacyRequests: <Map<String, Object?>>[
              privacyRequestJson(
                id: 'pr_done',
                requestType: 'export',
                status: 'completed',
                completedAt: '2026-12-29T10:00:00.000Z',
              ),
            ],
          ),
        );
        addTearDown(harness.dispose);
        await harness.initialize();
        final SettingsController controller = harness.controller;

        harness
                .backend
                .failures['GET /v1/account/privacy-requests/pr_done/export'] =
            settingsErrorResponse(409, message: 'Export unavailable.');
        await controller.downloadPrivacyExport('pr_done');
        expect(controller.downloadError, isNotNull);
        expect(controller.failedDownloadRequestId, 'pr_done');
        expect(
          controller.privacyRequests.single.status,
          PrivacyRequestStatus.completed,
        );
        expect(harness.saver.saveCount, 0);

        harness.backend.failures.remove(
          'GET /v1/account/privacy-requests/pr_done/export',
        );
        await controller.retryDownloadExport();
        expect(controller.downloadError, isNull);
        expect(harness.saver.saveCount, 1);
      },
    );

    test(
      'refuses download for a request that is not a completed export',
      () async {
        final SettingsHarness harness = SettingsHarness(
          backend: SettingsBackend(
            privacyRequests: <Map<String, Object?>>[
              privacyRequestJson(id: 'pr_open', requestType: 'export'),
            ],
          ),
        );
        addTearDown(harness.dispose);
        await harness.initialize();
        final SettingsController controller = harness.controller;

        final int before = harness.transport.requests.length;
        await controller.downloadPrivacyExport('pr_open');
        expect(controller.downloadError, contains('No completed export'));
        expect(harness.transport.requests.length, before);
        expect(harness.saver.saveCount, 0);
      },
    );

    test('reports privacy load and create failures with retry', () async {
      final SettingsHarness harness = SettingsHarness();
      addTearDown(harness.dispose);
      harness.backend.failures['GET /v1/account/privacy-requests'] =
          settingsErrorResponse(500);
      await harness.initialize();
      final SettingsController controller = harness.controller;
      expect(controller.privacyLoadError, isNotNull);
      harness.backend.failures.remove('GET /v1/account/privacy-requests');
      await controller.loadPrivacyRequests();
      expect(controller.privacyLoadError, isNull);

      harness.backend.failures['POST /v1/account/privacy-requests'] =
          settingsErrorResponse(500);
      await controller.requestDataErasure();
      expect(controller.privacyCreateError, isNotNull);
      expect(controller.failedPrivacyRequestType, PrivacyRequestType.erasure);
      harness.backend.failures.remove('POST /v1/account/privacy-requests');
      await controller.retryPrivacyRequest();
      expect(controller.privacyCreateError, isNull);
      expect(controller.privacyRequests, hasLength(1));
    });

    test('LocalExportFileSaver writes UTF-8 JSON bytes', () async {
      final Directory directory = await Directory.systemTemp.createTemp(
        'envoy-settings-export-test',
      );
      addTearDown(() => directory.delete(recursive: true));
      final LocalExportFileSaver saver = LocalExportFileSaver(
        directory: directory,
      );
      final SavedExportFile saved = await saver.save(
        fileName: 'envoy-export-pr_1.json',
        jsonContent: '{"name":"Maya","note":"café"}',
      );
      expect(saved.fileName, 'envoy-export-pr_1.json');
      final File file = File(saved.path);
      expect(await file.exists(), isTrue);
      final String decoded = utf8.decode(await file.readAsBytes());
      expect(decoded, contains('café'));
      await expectLater(
        () => saver.save(fileName: '../escape.json', jsonContent: '{}'),
        throwsArgumentError,
      );
    });
  });

  group('SettingsController notification link and lifecycle', () {
    test('opens notification settings and retries on failure', () async {
      final SettingsHarness harness = SettingsHarness();
      addTearDown(harness.dispose);
      await harness.initialize();
      final SettingsController controller = harness.controller;

      await controller.openNotificationSettings();
      expect(harness.launcher.openCount, 1);
      expect(controller.notificationSettingsError, isNull);

      harness.launcher.error = const SettingsPlatformException('Blocked.');
      await controller.openNotificationSettings();
      expect(controller.notificationSettingsError, 'Blocked.');
      harness.launcher.error = null;
      await controller.openNotificationSettings();
      expect(controller.notificationSettingsError, isNull);
      expect(harness.launcher.openCount, 3);
    });

    test(
      'signs out with the device registration id and clears the session',
      () async {
        final OfflineCache cache = OfflineCache(
          store: InMemoryOfflineCacheStore(),
        );
        final SettingsHarness harness = SettingsHarness(
          offlineCache: cache,
          deviceRegistrationId: 'dev_1',
        );
        addTearDown(harness.dispose);
        await harness.initialize();

        await harness.controller.signOut();
        final CoreHttpRequest signOutRequest = harness.transport.requests
            .lastWhere(
              (CoreHttpRequest r) =>
                  r.method == CoreHttpMethod.delete &&
                  r.uri.path == '/v1/auth/session',
            );
        expect(jsonBodyOf(signOutRequest), <String, Object?>{
          'deviceRegistrationId': 'dev_1',
        });
        expect(harness.sessions.isAuthenticated, isFalse);
        expect(harness.auth.signOutCount, 1);
        expect(harness.controller.exitRoute, '/sign-in');
        expect(await cache.readReadView('settings.account'), isNull);
      },
    );

    test(
      'omits deviceRegistrationId on sign-out when no device is registered',
      () async {
        final SettingsHarness harness = SettingsHarness();
        addTearDown(harness.dispose);
        await harness.initialize();

        await harness.controller.signOut();

        final CoreHttpRequest signOutRequest = harness.transport.requests
            .lastWhere(
              (CoreHttpRequest r) =>
                  r.method == CoreHttpMethod.delete &&
                  r.uri.path == '/v1/auth/session',
            );
        expect(signOutRequest.body, isNull);
        expect(harness.sessions.isAuthenticated, isFalse);
        expect(harness.auth.signOutCount, 1);
      },
    );

    test('keeps the session and retries when sign-out fails', () async {
      final SettingsHarness harness = SettingsHarness();
      addTearDown(harness.dispose);
      await harness.initialize();
      final SettingsController controller = harness.controller;

      harness.backend.failures['DELETE /v1/auth/session'] =
          settingsErrorResponse(500);
      await controller.signOut();
      expect(controller.signOutError, isNotNull);
      expect(harness.sessions.isAuthenticated, isTrue);
      expect(controller.exitRoute, isNull);

      harness.backend.failures.remove('DELETE /v1/auth/session');
      await controller.retrySignOut();
      expect(controller.signOutError, isNull);
      expect(harness.sessions.isAuthenticated, isFalse);
      expect(controller.exitRoute, '/sign-in');
    });

    test(
      'deactivates and deletes the account, and surfaces lifecycle failures',
      () async {
        final SettingsHarness harness = SettingsHarness();
        addTearDown(harness.dispose);
        await harness.initialize();
        final SettingsController controller = harness.controller;

        harness.backend.failures['POST /v1/account/deactivation'] =
            settingsErrorResponse(500);
        await expectLater(
          controller.deactivateAccount(),
          throwsA(
            isA<SettingsActionException>().having(
              (SettingsActionException e) => e.message,
              'message',
              contains('having trouble'),
            ),
          ),
        );
        expect(controller.exitRoute, isNull);
        expect(harness.sessions.isAuthenticated, isTrue);

        harness.backend.failures.remove('POST /v1/account/deactivation');
        await controller.deactivateAccount();
        expect(controller.exitRoute, '/sign-in');
        expect(harness.sessions.isAuthenticated, isFalse);
        expect(harness.backend.account['status'], 'deactivated');
      },
    );

    test('deletes the account and signs out', () async {
      final SettingsHarness harness = SettingsHarness();
      addTearDown(harness.dispose);
      await harness.initialize();
      final SettingsController controller = harness.controller;

      harness.backend.failures['DELETE /v1/account'] = settingsErrorResponse(
        500,
      );
      await expectLater(
        controller.deleteAccount(),
        throwsA(isA<SettingsActionException>()),
      );
      expect(controller.exitRoute, isNull);

      harness.backend.failures.remove('DELETE /v1/account');
      await controller.deleteAccount();
      expect(controller.exitRoute, '/sign-in');
      expect(harness.sessions.isAuthenticated, isFalse);
      expect(harness.auth.signOutCount, 1);
    });

    test('blocks lifecycle mutations offline and while legal acceptance is pending', () async {
      final SettingsBackend backend = SettingsBackend();
      backend.setPendingLegal(
        'terms',
        currentVersion: '2.0',
        acceptedVersion: '1.0',
      );
      final SettingsHarness harness = SettingsHarness(backend: backend);
      addTearDown(harness.dispose);
      await harness.initialize();
      final SettingsController controller = harness.controller;

      expect(controller.canDeactivate, isFalse);
      expect(controller.canDelete, isFalse);
      await expectLater(
        controller.deactivateAccount(),
        throwsA(isA<SettingsActionException>()),
      );

      harness.connectivity.setStatus(ConnectionStatus.offline);
      await expectLater(
        controller.deleteAccount(),
        throwsA(
          isA<SettingsActionException>().having(
            (SettingsActionException e) => e.message,
            'message',
            contains("You're offline"),
          ),
        ),
      );
    });
  });
}
