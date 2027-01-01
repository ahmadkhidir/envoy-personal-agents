import 'dart:convert';

import 'package:envoy/app/app_shell_controller.dart';
import 'package:envoy/core/auth/auth.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/auth/fake_auth_gateway.dart';
import '../core/network/fake_core_transport.dart';
import '../core/push/fake_push_gateway.dart';

/// Deterministic harness for app shell gate, status, and widget tests.
///
/// No live provider or Core Service calls are made; [transport] answers the
/// exact `C-008`, `C-010`, and `C-050` routes from in-memory fixtures.
class ShellHarness {
  ShellHarness({
    AuthIdentity? identity = const AuthIdentity(
      email: 'maya@example.com',
      emailVerified: true,
      displayName: 'Maya',
    ),
    FakeAuthGateway? authGateway,
    FakePushGateway? pushGateway,
    ConnectionStatus connection = ConnectionStatus.online,
  }) : auth = authGateway ?? FakeAuthGateway(identity: identity),
       push = pushGateway ?? FakePushGateway(),
       connectivity = ManualConnectivityMonitor(initial: connection) {
    transport = FakeCoreTransport()..handler = _handle;
    client = CoreServiceClient(
      baseUri: Uri.parse('https://core.example.test'),
      transport: transport,
      sessionManager: sessionManager,
      correlationIdGenerator: () => 'corr-shell-test',
    );
    container = ProviderContainer(
      overrides: [
        authGatewayProvider.overrideWithValue(auth),
        pushGatewayProvider.overrideWithValue(push),
        connectivityMonitorProvider.overrideWithValue(connectivity),
        coreServiceClientProvider.overrideWithValue(client),
        offlineCacheProvider.overrideWithValue(null),
        activeAppShellControllerProvider.overrideWith(
          (Ref ref) => ref.watch(appShellControllerProvider.notifier),
        ),
      ],
    );
    controller = container.read(appShellControllerProvider.notifier);
  }

  final FakeAuthGateway auth;
  final FakePushGateway push;
  final ManualConnectivityMonitor connectivity;
  final CoreSessionManager sessionManager = CoreSessionManager();
  late final FakeCoreTransport transport;
  late final CoreServiceClient client;
  late final ProviderContainer container;
  late final AppShellController controller;

  String agentStatus = 'active';
  bool agentNotFound = false;
  int legalStatus = 200;
  int agentStatusCode = 200;
  int notificationsStatus = 200;
  int approvalsStatus = 200;
  int unreadCount = 0;
  int notificationItems = 0;
  int pendingApprovalsCount = 0;
  List<Map<String, Object?>> approvalItems = const <Map<String, Object?>>[];
  List<Map<String, Object?>>? notificationItemsOverride;
  String? onboardingCompletedAt = '2026-12-29T09:00:00.000Z';
  List<Map<String, Object?>>? legalStatuses;
  CoreHttpResponse? overrideNotificationsResponse;
  CoreHttpResponse? overrideAgentResponse;
  CoreHttpResponse? overrideLegalResponse;
  Future<CoreHttpResponse?> Function(CoreHttpRequest request, int index)?
  extraHandler;
  int requestCount = 0;

  int get approvalsRequests => transport.requests
      .where(
        (CoreHttpRequest request) =>
            request.method == CoreHttpMethod.get &&
            request.uri.path.endsWith('/approvals'),
      )
      .length;

  CoreSession testSession() {
    return CoreSession(
      accessToken: 'access-1',
      refreshToken: 'refresh-1',
      expiresAt: DateTime.utc(2027, 1, 1),
      accountSession: AccountSession.fromJson(sessionJson()),
    );
  }

  Future<void> initialize() => controller.initialize();

  Future<void> authenticate() async {
    sessionManager.establish(testSession());
    await controller.refreshStatus();
  }

  Future<void> dispose() async {
    container.dispose();
    await auth.dispose();
    await push.dispose();
    await connectivity.dispose();
    await sessionManager.dispose();
    await client.close();
  }

  Future<CoreHttpResponse> _handle(CoreHttpRequest request, int index) async {
    requestCount++;
    final String path = request.uri.path;
    final Future<CoreHttpResponse?>? extra = extraHandler?.call(request, index);
    if (extra != null) {
      final CoreHttpResponse? response = await extra;
      if (response != null) {
        return response;
      }
    }
    if (path.endsWith('/account/legal-acceptances')) {
      final CoreHttpResponse? override = overrideLegalResponse;
      if (override != null) {
        return override;
      }
      if (legalStatus != 200) {
        return errorResponse(legalStatus);
      }
      return jsonResponse(200, <String, Object?>{
        'items': legalStatuses ?? defaultLegalStatuses,
      });
    }
    if (path.endsWith('/account/personal-agent')) {
      final CoreHttpResponse? override = overrideAgentResponse;
      if (override != null) {
        return override;
      }
      if (agentNotFound) {
        return errorResponse(404);
      }
      if (agentStatusCode != 200) {
        return errorResponse(agentStatusCode);
      }
      return jsonResponse(200, personalAgentJson(status: agentStatus));
    }
    if (path.endsWith('/account/onboarding')) {
      return jsonResponse(200, <String, Object?>{
        'steps': <Map<String, Object?>>[
          <String, Object?>{'step': 'ownerProfile', 'complete': true},
          <String, Object?>{'step': 'agentControls', 'complete': true},
          <String, Object?>{'step': 'memory', 'complete': true},
          <String, Object?>{'step': 'friendConnections', 'complete': true},
          <String, Object?>{'step': 'paymentMethods', 'complete': true},
        ],
        'onboardingCompletedAt': ?onboardingCompletedAt,
      });
    }
    if (path.endsWith('/notifications')) {
      final CoreHttpResponse? override = overrideNotificationsResponse;
      if (override != null) {
        return override;
      }
      if (notificationsStatus != 200) {
        return errorResponse(notificationsStatus);
      }
      return jsonResponse(200, <String, Object?>{
        'items':
            notificationItemsOverride ??
            <Map<String, Object?>>[
              for (var index = 0; index < notificationItems; index++)
                notificationJson(id: 'n_$index'),
            ],
        'unreadCount': unreadCount,
      });
    }
    if (request.method == CoreHttpMethod.get && path.endsWith('/approvals')) {
      if (approvalsStatus != 200) {
        return errorResponse(approvalsStatus);
      }
      return jsonResponse(
        200,
        approvalPageJson(
          items: approvalItems,
          pendingCount: pendingApprovalsCount,
        ),
      );
    }
    if (request.method == CoreHttpMethod.get &&
        path.endsWith('/owner-sessions')) {
      return jsonResponse(200, <String, Object?>{'items': <Object?>[]});
    }
    if (path.endsWith('/auth/session')) {
      return errorResponse(401);
    }
    return errorResponse(404);
  }

  static List<Map<String, Object?>> get defaultLegalStatuses =>
      <Map<String, Object?>>[
        legalStatusJson(documentType: 'terms'),
        legalStatusJson(documentType: 'privacy'),
        legalStatusJson(documentType: 'aiDisclosure'),
      ];
}

CoreHttpResponse jsonResponse(int statusCode, Object? body) {
  return CoreHttpResponse(
    statusCode: statusCode,
    headers: const <String, String>{'content-type': 'application/json'},
    body: jsonEncode(body),
  );
}

CoreHttpResponse errorResponse(
  int statusCode, {
  String code = 'request_failed',
  String message = 'The request could not be completed.',
}) {
  return jsonResponse(statusCode, errorJson(code: code, message: message));
}

Map<String, Object?> legalStatusJson({
  required String documentType,
  bool requiresAcceptance = false,
  String acceptedVersion = '1.0',
  String currentVersion = '2.0',
}) {
  return <String, Object?>{
    'currentDocument': legalDocumentJson(
      id: 'doc_$documentType',
      documentType: documentType,
      version: currentVersion,
    ),
    if (requiresAcceptance)
      'accepted': legalAcceptanceJson(
        id: 'la_$documentType',
        documentType: documentType,
        documentVersion: acceptedVersion,
      ),
    'requiresAcceptance': requiresAcceptance,
  };
}
