import 'dart:convert';

import 'package:envoy/core/auth/auth.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/providers.dart';
import 'package:envoy/features/auth/sign_in/sign_in.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/fake_auth_gateway.dart';
import '../../../core/network/fake_core_transport.dart';

/// Deterministic harness for Screen 1 sign-in logic and widget tests.
///
/// No live provider or Core Service calls are made; [transport] answers the
/// queued `C-003`, `C-004`, `C-007`, and `C-010` responses for each test.
class SignInHarness {
  SignInHarness({
    AuthIdentity? identity = const AuthIdentity(
      email: 'maya@example.com',
      emailVerified: true,
      displayName: 'Maya',
    ),
    FakeAuthGateway? authGateway,
    ConnectionStatus connection = ConnectionStatus.online,
    String? returnToRoute,
  }) : auth = authGateway ?? FakeAuthGateway(identity: identity),
       connectivity = ManualConnectivityMonitor(initial: connection) {
    transport = FakeCoreTransport();
    client = CoreServiceClient(
      baseUri: Uri.parse('https://api.test/v1'),
      transport: transport,
      sessionManager: sessions,
      correlationIdGenerator: () => 'corr-sign-in-test',
    );
    container = ProviderContainer(
      overrides: [
        authGatewayProvider.overrideWithValue(auth),
        connectivityMonitorProvider.overrideWithValue(connectivity),
        coreSessionManagerProvider.overrideWithValue(sessions),
        coreServiceClientProvider.overrideWithValue(client),
        offlineCacheProvider.overrideWithValue(null),
        signInControllerConfigProvider.overrideWithValue((
          deviceLabel: 'Maya iPhone',
          platform: Platform.ios,
          returnToRoute: returnToRoute,
        )),
      ],
    );
    controller = container.read(signInControllerProvider.notifier);
  }

  final FakeAuthGateway auth;
  final ManualConnectivityMonitor connectivity;
  final CoreSessionManager sessions = CoreSessionManager();
  late final FakeCoreTransport transport;
  late final CoreServiceClient client;
  late final ProviderContainer container;
  late final SignInController controller;

  Future<void> dispose() async {
    container.dispose();
    await auth.dispose();
    await connectivity.dispose();
    await sessions.dispose();
    await client.close();
  }

  void enterCredentials({
    String email = 'maya@example.com',
    String password = 'correct horse battery staple',
  }) {
    controller.updateEmail(email);
    controller.updatePassword(password);
  }
}

CoreHttpResponse signInJsonResponse(int statusCode, Object? body) {
  return CoreHttpResponse(
    statusCode: statusCode,
    headers: const <String, String>{'content-type': 'application/json'},
    body: jsonEncode(body),
  );
}

Map<String, Object?> signedInResultJson({
  bool includeAgent = true,
  String? agentId = 'pa_1',
  Map<String, Object?>? account,
}) {
  return <String, Object?>{
    'status': 'signedIn',
    'accessToken': 'access-1',
    'refreshToken': 'refresh-1',
    'expiresAt': '2026-12-30T09:00:00.000Z',
    'session': sessionJson(),
    'account': account ?? accountJson(),
    if (includeAgent) 'personalAgent': personalAgentJson(id: agentId!),
  };
}

Map<String, Object?> mfaRequiredResultJson({String challengeId = 'mfa_1'}) {
  return <String, Object?>{
    'status': 'mfaRequired',
    'mfaChallengeId': challengeId,
  };
}

Map<String, Object?> legalRequiredResultJson({
  String token = 're_1',
  List<Map<String, Object?>>? documents,
}) {
  return <String, Object?>{
    'status': 'legalReacceptanceRequired',
    'reacceptanceToken': token,
    'pendingLegalDocuments':
        documents ??
        <Map<String, Object?>>[
          legalDocumentJson(
            id: 'doc_terms_2',
            documentType: 'terms',
            version: '2.0',
          ),
        ],
  };
}

Map<String, Object?> reactivationRequiredResultJson({
  String token = 'react_1',
}) {
  return <String, Object?>{
    'status': 'reactivationRequired',
    'reactivationToken': token,
  };
}

Map<String, Object?> legalItemsJson(List<Map<String, Object?>> items) {
  return <String, Object?>{'items': items};
}
