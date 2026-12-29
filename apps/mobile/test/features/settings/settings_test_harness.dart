import 'dart:convert';

import 'package:envoy/app/app_shell_controller.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/providers.dart';
import 'package:envoy/features/settings/settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/fake_auth_gateway.dart';
import '../../core/network/fake_core_transport.dart';

/// Deterministic device-settings launcher fake for Screen 13 tests.
class FakeNotificationSettingsLauncher implements NotificationSettingsLauncher {
  int openCount = 0;
  SettingsPlatformException? error;

  @override
  Future<void> open() async {
    openCount++;
    final SettingsPlatformException? failure = error;
    if (failure != null) {
      throw failure;
    }
  }
}

/// Captures the export file written by the download flow.
class FakeExportFileSaver implements ExportFileSaver {
  String? fileName;
  String? jsonContent;
  int saveCount = 0;
  Object? error;

  @override
  Future<SavedExportFile> save({
    required String fileName,
    required String jsonContent,
  }) async {
    saveCount++;
    final Object? failure = error;
    if (failure != null) {
      throw failure;
    }
    this.fileName = fileName;
    this.jsonContent = jsonContent;
    return SavedExportFile(fileName: fileName, path: '/tmp/$fileName');
  }
}

Map<String, Object?> legalStatusJson({
  required String documentType,
  String? acceptedVersion,
  String currentVersion = '1.0',
  bool? requiresAcceptance,
  String? title,
}) {
  final String titleText =
      title ??
      switch (documentType) {
        'terms' => 'Terms of Service',
        'privacy' => 'Privacy Policy',
        'aiDisclosure' => 'AI Disclosure',
        _ => 'Legal Document',
      };
  final Map<String, Object?> document = legalDocumentJson(
    id: 'doc_$documentType',
    documentType: documentType,
    version: currentVersion,
  )..['title'] = titleText;
  final bool needs =
      requiresAcceptance ??
      (acceptedVersion == null || acceptedVersion != currentVersion);
  return <String, Object?>{
    'currentDocument': document,
    if (acceptedVersion != null)
      'accepted': legalAcceptanceJson(
        id: 'la_$documentType',
        documentType: documentType,
        documentVersion: acceptedVersion,
      ),
    'requiresAcceptance': needs,
  };
}

Map<String, Object?> privacyRequestJson({
  required String id,
  String requestType = 'export',
  String status = 'open',
  String? completedAt,
}) {
  return <String, Object?>{
    'id': id,
    'accountId': 'acc_1',
    'requestType': requestType,
    'status': status,
    'requestedAt': '2026-12-29T09:00:00.000Z',
    'completedAt': ?completedAt,
    'updatedAt': '2026-12-29T09:00:00.000Z',
  };
}

Map<String, Object?> privacyExportJson() {
  return <String, Object?>{
    'exportedAt': '2026-12-29T09:00:00.000Z',
    'account': <String, Object?>{'id': 'acc_1', 'email': 'maya@example.com'},
    'personalAgent': <String, Object?>{'id': 'pa_1'},
    'ownerProfile': <String, Object?>{'id': 'op_1'},
    'responseDesign': <String, Object?>{'id': 'rd_1'},
    'legalAcceptances': <Object?>[],
    'friendships': <Object?>[],
    'friendGroups': <Object?>[],
    'friendGroupMembers': <Object?>[],
    'ownerSessions': <Object?>[],
    'sessionMessages': <Object?>[],
    'friendThreads': <Object?>[],
    'threadParticipants': <Object?>[],
    'threadMessages': <Object?>[],
    'confirmedMemories': <Object?>[],
    'policyRules': <Object?>[],
    'approvals': <Object?>[],
    'connectedAccounts': <Object?>[],
    'connectedActions': <Object?>[],
    'actionLogEntries': <Object?>[],
    'notifications': <Object?>[],
    'safetyReports': <Object?>[],
    'privacyRequests': <Object?>[],
    'paymentMethods': <Object?>[],
    'modelUsageRecords': <Object?>[],
  };
}

/// In-memory Core Service contract backend for Screen 13 tests.
class SettingsBackend {
  SettingsBackend({
    Map<String, Object?>? account,
    List<Map<String, Object?>>? legalStatuses,
    List<Map<String, Object?>>? sessions,
    List<Map<String, Object?>>? privacyRequests,
    List<Map<String, Object?>>? legalDocuments,
    this.exportPayload,
  }) : account = account ?? accountJson(mfaEnabled: false),
       legalStatuses =
           legalStatuses ??
           <Map<String, Object?>>[
             legalStatusJson(documentType: 'terms', acceptedVersion: '1.0'),
             legalStatusJson(documentType: 'privacy', acceptedVersion: '1.0'),
             legalStatusJson(
               documentType: 'aiDisclosure',
               acceptedVersion: '1.0',
             ),
           ],
       sessions = sessions ?? <Map<String, Object?>>[sessionJson()],
       privacyRequests = privacyRequests ?? <Map<String, Object?>>[],
       legalDocuments =
           legalDocuments ??
           <Map<String, Object?>>[
             legalDocumentJson(id: 'doc_terms', documentType: 'terms'),
             legalDocumentJson(id: 'doc_privacy', documentType: 'privacy')
               ..['title'] = 'Privacy Policy',
             legalDocumentJson(
               id: 'doc_aiDisclosure',
               documentType: 'aiDisclosure',
             )..['title'] = 'AI Disclosure',
           ];

  Map<String, Object?> account;
  List<Map<String, Object?>> legalStatuses;
  List<Map<String, Object?>> sessions;
  List<Map<String, Object?>> privacyRequests;
  List<Map<String, Object?>> legalDocuments;
  Map<String, Object?>? exportPayload;
  String currentSessionId = 'ses_1';
  int counter = 0;

  /// Keyed by `'<METHOD> <path>'`; returned once until removed.
  final Map<String, CoreHttpResponse> failures = <String, CoreHttpResponse>{};

  void setPendingLegal(
    String documentType, {
    required String currentVersion,
    String? acceptedVersion,
    String? title,
  }) {
    final Map<String, Object?> updated = legalStatusJson(
      documentType: documentType,
      acceptedVersion: acceptedVersion,
      currentVersion: currentVersion,
      requiresAcceptance: true,
      title: title,
    );
    final int index = legalStatuses.indexWhere(
      (Map<String, Object?> status) =>
          (status['currentDocument']!
              as Map<String, Object?>)['documentType'] ==
          documentType,
    );
    if (index >= 0) {
      legalStatuses[index] = updated;
    } else {
      legalStatuses.add(updated);
    }
    final Map<String, Object?> document = Map<String, Object?>.from(
      updated['currentDocument']! as Map<String, Object?>,
    );
    final int docIndex = legalDocuments.indexWhere(
      (Map<String, Object?> candidate) =>
          candidate['documentType'] == documentType,
    );
    if (docIndex >= 0) {
      legalDocuments[docIndex] = document;
    } else {
      legalDocuments.add(document);
    }
  }

  CoreHttpResponse handle(CoreHttpRequest request) {
    final String key = '${request.method.wire} ${request.uri.path}';
    final CoreHttpResponse? failure = failures[key];
    if (failure != null) {
      return failure;
    }
    final String path = request.uri.path;
    final CoreHttpMethod method = request.method;

    if (method == CoreHttpMethod.get && path == '/v1/account') {
      return _json(200, account);
    }
    if (method == CoreHttpMethod.get && path == '/v1/account/personal-agent') {
      return _json(200, personalAgentJson());
    }
    if (method == CoreHttpMethod.get && path == '/v1/notifications') {
      return _json(200, <String, Object?>{
        'items': <Object?>[],
        'unreadCount': 0,
      });
    }
    if (method == CoreHttpMethod.patch && path == '/v1/account') {
      final Map<String, Object?> body = jsonBodyOf(request);
      if (body.containsKey('displayName')) {
        account['displayName'] = body['displayName'];
      }
      if (body.containsKey('locale')) {
        account['locale'] = body['locale'];
      }
      if (body.containsKey('mfaEnabled')) {
        account['mfaEnabled'] = body['mfaEnabled'];
      }
      if (body.containsKey('newCredential')) {
        account['credentialUpdatedAt'] = '2026-12-29T12:00:00.000Z';
        for (final Map<String, Object?> session in sessions) {
          if (session['id'] != currentSessionId &&
              session['status'] == 'active') {
            session['status'] = 'revoked';
            session['revokedAt'] = '2026-12-29T12:00:00.000Z';
            session['updatedAt'] = '2026-12-29T12:00:00.000Z';
          }
        }
      }
      return _json(200, account);
    }
    if (method == CoreHttpMethod.delete && path == '/v1/account') {
      return CoreHttpResponse(statusCode: 204);
    }
    if (method == CoreHttpMethod.post && path == '/v1/account/deactivation') {
      account['status'] = 'deactivated';
      return _json(200, account);
    }
    if (path == '/v1/account/email-change') {
      if (method == CoreHttpMethod.post) {
        final Map<String, Object?> body = jsonBodyOf(request);
        account['pendingEmail'] = body['email'];
        return _json(200, account);
      }
      if (method == CoreHttpMethod.put) {
        final String? pending = account['pendingEmail'] as String?;
        if (pending == null) {
          return _json(
            409,
            errorJson(
              code: 'conflict',
              message: 'There is no pending email change.',
            ),
          );
        }
        final Map<String, Object?> body = jsonBodyOf(request);
        if (body['verificationCode'] != '123456') {
          return _json(
            409,
            errorJson(
              code: 'conflict',
              message: 'The verification code is wrong or expired.',
            ),
          );
        }
        account['email'] = pending;
        account.remove('pendingEmail');
        account['emailVerifiedAt'] = '2026-12-29T12:00:00.000Z';
        return _json(200, account);
      }
      if (method == CoreHttpMethod.delete) {
        account.remove('pendingEmail');
        return _json(200, account);
      }
    }
    if (method == CoreHttpMethod.get && path == '/v1/account/sessions') {
      return _json(200, <String, Object?>{'items': sessions});
    }
    if (method == CoreHttpMethod.delete &&
        path.startsWith('/v1/account/sessions/')) {
      final String id = path.substring('/v1/account/sessions/'.length);
      for (final Map<String, Object?> session in sessions) {
        if (session['id'] == id) {
          session['status'] = 'revoked';
          session['revokedAt'] = '2026-12-29T12:00:00.000Z';
          session['updatedAt'] = '2026-12-29T12:00:00.000Z';
          return _json(200, session);
        }
      }
      return _json(
        404,
        errorJson(code: 'not_found', message: 'Session not found.'),
      );
    }
    if (method == CoreHttpMethod.get &&
        path == '/v1/account/privacy-requests') {
      return _json(200, <String, Object?>{'items': privacyRequests});
    }
    if (method == CoreHttpMethod.post &&
        path == '/v1/account/privacy-requests') {
      final Map<String, Object?> body = jsonBodyOf(request);
      final String requestType = body['requestType']! as String;
      for (final Map<String, Object?> request in privacyRequests) {
        if (request['requestType'] == requestType &&
            request['status'] == 'open') {
          return _json(200, request);
        }
      }
      final Map<String, Object?> created = privacyRequestJson(
        id: 'pr_${++counter}',
        requestType: requestType,
      );
      privacyRequests.insert(0, created);
      return _json(201, created);
    }
    if (method == CoreHttpMethod.get &&
        path.startsWith('/v1/account/privacy-requests/') &&
        path.endsWith('/export')) {
      final String id = path
          .substring('/v1/account/privacy-requests/'.length)
          .replaceAll('/export', '');
      Map<String, Object?>? request;
      for (final Map<String, Object?> candidate in privacyRequests) {
        if (candidate['id'] == id) {
          request = candidate;
          break;
        }
      }
      if (request == null) {
        return _json(
          404,
          errorJson(code: 'not_found', message: 'Export not found.'),
        );
      }
      if (request['requestType'] != 'export' ||
          request['status'] != 'completed') {
        return _json(
          409,
          errorJson(code: 'conflict', message: 'The export is not available.'),
        );
      }
      return _json(
        200,
        exportPayload ?? privacyExportJson(),
        headers: <String, String>{
          'content-disposition': 'attachment; filename="envoy-export-$id.json"',
        },
      );
    }
    if (method == CoreHttpMethod.get &&
        path == '/v1/account/legal-acceptances') {
      return _json(200, <String, Object?>{'items': legalStatuses});
    }
    if (method == CoreHttpMethod.post &&
        path == '/v1/account/legal-acceptances') {
      final Map<String, Object?> body = jsonBodyOf(request);
      final String documentType = body['documentType']! as String;
      final String documentVersion = body['documentVersion']! as String;
      final Map<String, Object?> acceptance = legalAcceptanceJson(
        id: 'la_${++counter}',
        documentType: documentType,
        documentVersion: documentVersion,
      );
      for (final Map<String, Object?> status in legalStatuses) {
        final Map<String, Object?> document =
            status['currentDocument']! as Map<String, Object?>;
        if (document['documentType'] == documentType) {
          if (document['version'] != documentVersion) {
            return _json(
              409,
              errorJson(
                code: 'conflict',
                message: 'Document version is not current.',
              ),
            );
          }
          status['accepted'] = acceptance;
          status['requiresAcceptance'] = false;
        }
      }
      return _json(201, acceptance);
    }
    if (method == CoreHttpMethod.get && path == '/v1/legal-documents') {
      final String? filter = request.uri.queryParameters['documentType'];
      final List<Map<String, Object?>> items = <Map<String, Object?>>[
        for (final Map<String, Object?> document in legalDocuments)
          if (filter == null || document['documentType'] == filter) document,
      ];
      return _json(200, <String, Object?>{'items': items});
    }
    if (method == CoreHttpMethod.delete && path == '/v1/auth/session') {
      return CoreHttpResponse(statusCode: 204);
    }
    throw StateError('Unhandled fake request $key');
  }

  CoreHttpResponse _json(
    int statusCode,
    Object? body, {
    Map<String, String> headers = const <String, String>{},
  }) {
    return CoreHttpResponse(
      statusCode: statusCode,
      headers: <String, String>{'content-type': 'application/json', ...headers},
      body: body == null ? '' : jsonEncode(body),
    );
  }
}

/// Deterministic harness for Screen 13 logic and widget tests.
class SettingsHarness {
  SettingsHarness({
    ConnectionStatus connection = ConnectionStatus.online,
    SettingsBackend? backend,
    OfflineCache? offlineCache,
    FakeNotificationSettingsLauncher? notificationSettingsLauncher,
    FakeExportFileSaver? exportFileSaver,
    String? deviceRegistrationId,
    Future<String?> Function()? deviceRegistrationIdProvider,
    bool withActiveShell = false,
  }) : backend = backend ?? SettingsBackend(),
       auth = FakeAuthGateway(),
       connectivity = ManualConnectivityMonitor(initial: connection),
       launcher =
           notificationSettingsLauncher ?? FakeNotificationSettingsLauncher(),
       saver = exportFileSaver ?? FakeExportFileSaver() {
    transport = FakeCoreTransport()
      ..handler = (request, _) async => this.backend.handle(request);
    client = CoreServiceClient(
      baseUri: Uri.parse('https://api.test/v1'),
      transport: transport,
      sessionManager: sessions,
      correlationIdGenerator: () => 'corr-settings-test',
    );
    container = ProviderContainer(
      overrides: [
        authGatewayProvider.overrideWithValue(auth),
        connectivityMonitorProvider.overrideWithValue(connectivity),
        coreSessionManagerProvider.overrideWithValue(sessions),
        coreServiceClientProvider.overrideWithValue(client),
        offlineCacheProvider.overrideWithValue(offlineCache),
        if (withActiveShell)
          activeAppShellControllerProvider.overrideWith(
            (Ref ref) => ref.watch(appShellControllerProvider.notifier),
          ),
        settingsControllerConfigProvider.overrideWithValue((
          notificationSettingsLauncher: launcher,
          exportFileSaver: saver,
          deviceRegistrationId: deviceRegistrationId,
          deviceRegistrationIdProvider: deviceRegistrationIdProvider,
          now: null,
        )),
      ],
    );
    controller = container.read(settingsControllerProvider.notifier);
  }

  final SettingsBackend backend;
  final FakeAuthGateway auth;
  final ManualConnectivityMonitor connectivity;
  final FakeNotificationSettingsLauncher launcher;
  final FakeExportFileSaver saver;
  final CoreSessionManager sessions = CoreSessionManager(
    initialSession: CoreSession(
      accessToken: 'access-1',
      refreshToken: 'refresh-1',
      expiresAt: DateTime.utc(2027, 1, 1),
      accountSession: AccountSession(
        id: 'ses_1',
        accountId: 'acc_1',
        deviceLabel: 'Maya iPhone',
        platform: Platform.ios,
        lastActiveAt: DateTime.utc(2026, 12, 29, 9),
        status: AccountSessionStatus.active,
        createdAt: DateTime.utc(2026, 12, 29, 9),
        updatedAt: DateTime.utc(2026, 12, 29, 9),
      ),
    ),
  );
  late final FakeCoreTransport transport;
  late final CoreServiceClient client;
  late final ProviderContainer container;
  late final SettingsController controller;

  Future<void> initialize() => controller.initialize();

  Future<void> dispose() async {
    container.dispose();
    await auth.dispose();
    await connectivity.dispose();
    await sessions.dispose();
    await client.close();
  }
}

CoreHttpResponse settingsErrorResponse(
  int statusCode, {
  String code = 'server_error',
  String message = 'The service is having trouble right now.',
}) {
  return CoreHttpResponse(
    statusCode: statusCode,
    headers: const <String, String>{'content-type': 'application/json'},
    body: jsonEncode(errorJson(code: code, message: message)),
  );
}
