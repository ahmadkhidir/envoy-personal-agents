import 'dart:convert';

import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/providers.dart';
import 'package:envoy/features/onboarding/onboarding.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/fake_core_transport.dart';

/// Deterministic harness for Screen 11 onboarding logic and widget tests.
///
/// No live Core Service calls are made; [transport] answers `C-009` and `C-010`
/// routes from mutable response overrides so each test can exercise loading,
/// empty, error, offline, and completion outcomes.
class OnboardingHarness {
  OnboardingHarness({
    ConnectionStatus connection = ConnectionStatus.online,
    List<Map<String, Object?>>? steps,
    String? onboardingCompletedAt,
  }) : connectivity = ManualConnectivityMonitor(initial: connection) {
    checklistBody = onboardingStateJson(
      steps: steps,
      onboardingCompletedAt: onboardingCompletedAt,
    );
    transport = FakeCoreTransport()..handler = _handle;
    client = CoreServiceClient(
      baseUri: Uri.parse('https://api.test/v1'),
      transport: transport,
      sessionManager: sessions,
      correlationIdGenerator: () => 'corr-onboarding-test',
    );
    sessions.establish(
      CoreSession(
        accessToken: 'access-1',
        refreshToken: 'refresh-1',
        expiresAt: DateTime.utc(2027),
        accountSession: AccountSession.fromJson(sessionJson()),
      ),
    );
    container = ProviderContainer(
      overrides: [
        connectivityMonitorProvider.overrideWithValue(connectivity),
        coreSessionManagerProvider.overrideWithValue(sessions),
        coreServiceClientProvider.overrideWithValue(client),
        offlineCacheProvider.overrideWithValue(null),
      ],
    );
    controller = container.read(onboardingControllerProvider.notifier);
  }

  final ManualConnectivityMonitor connectivity;
  final CoreSessionManager sessions = CoreSessionManager();
  late final FakeCoreTransport transport;
  late final CoreServiceClient client;
  late final ProviderContainer container;
  late final OnboardingController controller;

  Map<String, Object?> checklistBody = onboardingStateJson();
  Map<String, Object?> agentBody = personalAgentJson();
  Map<String, Object?> provisionBody = personalAgentJson(status: 'active');
  Map<String, Object?> completeBody = accountJson(
    onboardingCompletedAt: '2026-12-29T10:00:00.000Z',
  );

  CoreHttpResponse? checklistResponse;
  CoreHttpResponse? agentResponse;
  CoreHttpResponse? provisionResponse;
  CoreHttpResponse? completeResponse;

  Future<CoreHttpResponse> Function(CoreHttpRequest request)? checklistHandler;
  Future<CoreHttpResponse> Function(CoreHttpRequest request)? completeHandler;

  bool checklistThrowsTransport = false;
  bool agentThrowsTransport = false;
  bool provisionThrowsTransport = false;
  bool completeThrowsTransport = false;

  Future<void> dispose() async {
    container.dispose();
    await connectivity.dispose();
    await sessions.dispose();
    await client.close();
  }

  Future<CoreHttpResponse> _handle(CoreHttpRequest request, int index) async {
    final String path = request.uri.path;
    if (path.endsWith('/account/onboarding')) {
      if (request.method == CoreHttpMethod.get) {
        if (checklistThrowsTransport) {
          throw const CoreTransportException(message: 'No connection.');
        }
        final Future<CoreHttpResponse> Function(CoreHttpRequest)? handler =
            checklistHandler;
        if (handler != null) {
          return handler(request);
        }
        final CoreHttpResponse? override = checklistResponse;
        if (override != null) {
          return override;
        }
        return jsonResponse(200, checklistBody);
      }
      if (request.method == CoreHttpMethod.post) {
        if (completeThrowsTransport) {
          throw const CoreTransportException(message: 'No connection.');
        }
        final Future<CoreHttpResponse> Function(CoreHttpRequest)? handler =
            completeHandler;
        if (handler != null) {
          return handler(request);
        }
        final CoreHttpResponse? override = completeResponse;
        if (override != null) {
          return override;
        }
        return jsonResponse(200, completeBody);
      }
    }
    if (path.endsWith('/account/personal-agent')) {
      if (request.method == CoreHttpMethod.get) {
        if (agentThrowsTransport) {
          throw const CoreTransportException(message: 'No connection.');
        }
        final CoreHttpResponse? override = agentResponse;
        if (override != null) {
          return override;
        }
        return jsonResponse(200, agentBody);
      }
      if (request.method == CoreHttpMethod.post) {
        if (provisionThrowsTransport) {
          throw const CoreTransportException(message: 'No connection.');
        }
        final CoreHttpResponse? override = provisionResponse;
        if (override != null) {
          return override;
        }
        return jsonResponse(201, provisionBody);
      }
    }
    if (path.endsWith('/auth/session')) {
      return errorResponse(401);
    }
    return errorResponse(404);
  }

  Iterable<CoreHttpRequest> requestsFor(
    CoreHttpMethod method,
    String pathSuffix,
  ) {
    return transport.requests.where(
      (CoreHttpRequest request) =>
          request.method == method && request.uri.path.endsWith(pathSuffix),
    );
  }
}

List<Map<String, Object?>> onboardingStepsJson({
  bool ownerProfile = false,
  bool agentControls = false,
  bool memory = false,
  bool friendConnections = false,
  bool paymentMethods = false,
}) {
  return <Map<String, Object?>>[
    <String, Object?>{'step': 'ownerProfile', 'complete': ownerProfile},
    <String, Object?>{'step': 'agentControls', 'complete': agentControls},
    <String, Object?>{'step': 'memory', 'complete': memory},
    <String, Object?>{
      'step': 'friendConnections',
      'complete': friendConnections,
    },
    <String, Object?>{'step': 'paymentMethods', 'complete': paymentMethods},
  ];
}

List<Map<String, Object?>> onboardingAllCompleteStepsJson() {
  return onboardingStepsJson(
    ownerProfile: true,
    agentControls: true,
    memory: true,
    friendConnections: true,
    paymentMethods: true,
  );
}

Map<String, Object?> onboardingStateJson({
  List<Map<String, Object?>>? steps,
  String? onboardingCompletedAt,
}) {
  return <String, Object?>{
    'onboardingCompletedAt': ?onboardingCompletedAt,
    'steps': steps ?? onboardingStepsJson(),
  };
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
  int? retryAfterSeconds,
}) {
  return jsonResponse(
    statusCode,
    errorJson(
      code: code,
      message: message,
      retryAfterSeconds: retryAfterSeconds,
      correlationId: 'corr-onboarding-test',
    ),
  );
}
