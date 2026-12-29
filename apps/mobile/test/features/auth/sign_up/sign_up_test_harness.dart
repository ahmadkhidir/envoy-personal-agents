import 'dart:async';
import 'dart:convert';

import 'package:envoy/core/auth/auth.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/providers.dart';
import 'package:envoy/features/auth/sign_up/sign_up.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/fake_auth_gateway.dart';
import '../../../core/network/fake_core_transport.dart';

/// Deterministic Authentication Service fake with verification failure and
/// refresh controls for Screen 10 tests.
class SignUpFakeAuthGateway extends FakeAuthGateway {
  SignUpFakeAuthGateway({super.identity});

  AuthGatewayException? sendVerificationError;
  AuthGatewayException? resendVerificationError;
  AuthIdentity? refreshedIdentityOverride;
  int currentIdentityRefreshCount = 0;

  @override
  Future<AuthIdentity?> currentIdentity({bool refresh = false}) async {
    if (refresh) {
      currentIdentityRefreshCount++;
      final AuthIdentity? override = refreshedIdentityOverride;
      if (override != null) {
        return override;
      }
    }
    return super.currentIdentity(refresh: refresh);
  }

  @override
  Future<void> sendEmailVerificationMessage() async {
    final AuthGatewayException? error = sendVerificationError;
    if (error != null) {
      if (await super.currentIdentity() == null) {
        throw AuthGatewayException(AuthGatewayErrorCode.noCurrentIdentity);
      }
      sendVerificationCount++;
      throw error;
    }
    await super.sendEmailVerificationMessage();
  }

  @override
  Future<void> resendEmailVerificationMessage() async {
    final AuthGatewayException? error = resendVerificationError;
    if (error != null) {
      if (await super.currentIdentity() == null) {
        throw AuthGatewayException(AuthGatewayErrorCode.noCurrentIdentity);
      }
      resendVerificationCount++;
      throw error;
    }
    await super.resendEmailVerificationMessage();
  }
}

/// Deterministic harness for Screen 10 sign-up logic and widget tests.
///
/// No live provider or Core Service calls are made; [transport] answers the
/// queued `C-002`, `C-007`, and `C-010` responses for each test.
class SignUpHarness {
  SignUpHarness({
    ConnectionStatus connection = ConnectionStatus.online,
    DateTime Function()? now,
    String deviceLabel = 'Maya iPhone',
    String initialLocale = 'en-US',
  }) : auth = SignUpFakeAuthGateway(),
       connectivity = ManualConnectivityMonitor(initial: connection) {
    transport = FakeCoreTransport();
    client = CoreServiceClient(
      baseUri: Uri.parse('https://api.test/v1'),
      transport: transport,
      sessionManager: sessions,
      correlationIdGenerator: () => 'corr-sign-up-test',
    );
    container = ProviderContainer(
      overrides: [
        authGatewayProvider.overrideWithValue(auth),
        connectivityMonitorProvider.overrideWithValue(connectivity),
        coreSessionManagerProvider.overrideWithValue(sessions),
        coreServiceClientProvider.overrideWithValue(client),
        offlineCacheProvider.overrideWithValue(null),
        signUpControllerConfigProvider.overrideWithValue((
          deviceLabel: deviceLabel,
          platform: Platform.ios,
          initialLocale: initialLocale,
          now: now,
        )),
      ],
    );
    controller = container.read(signUpControllerProvider.notifier);
  }

  final SignUpFakeAuthGateway auth;
  final ManualConnectivityMonitor connectivity;
  final CoreSessionManager sessions = CoreSessionManager();
  late final FakeCoreTransport transport;
  late final CoreServiceClient client;
  late final ProviderContainer container;
  late final SignUpController controller;

  Future<void> dispose() async {
    container.dispose();
    await auth.dispose();
    await connectivity.dispose();
    await sessions.dispose();
    await client.close();
  }

  void fillIdentity({
    String email = 'maya@example.com',
    String password = 'correct horse battery staple',
  }) {
    controller
      ..updateEmail(email)
      ..updatePassword(password);
  }

  void fillProfile({String displayName = 'Maya', String locale = 'en-US'}) {
    controller
      ..updateDisplayName(displayName)
      ..updateLocale(locale);
  }

  void acceptAllLegal() {
    controller
      ..setTermsAccepted(true)
      ..setPrivacyAccepted(true)
      ..setAiDisclosureAccepted(true);
  }

  /// Queues the current legal documents and runs controller initialization.
  Future<void> initializeWithLegalDocuments({
    List<Map<String, Object?>>? documents,
  }) async {
    transport.enqueueJson(
      200,
      body: signUpLegalItems(documents ?? signUpDefaultLegalDocuments()),
    );
    await controller.initialize();
  }

  /// Completes the provider sign-up and marks the identity verified through
  /// the gateway's identity stream.
  Future<void> verifyEmail({
    String email = 'maya@example.com',
    String password = 'correct horse battery staple',
  }) async {
    controller
      ..updateEmail(email)
      ..updatePassword(password);
    await controller.sendVerificationEmail();
    auth.markEmailVerified();
  }

  /// Brings the controller to the ready-to-create state with legal documents.
  Future<void> prepareForAccountCreation({
    String email = 'maya@example.com',
    String displayName = 'Maya',
    String locale = 'en-US',
    bool ageConfirmed = true,
    bool acceptLegal = true,
  }) async {
    if (!controller.hasLegalDocuments) {
      await initializeWithLegalDocuments();
    }
    await verifyEmail(email: email);
    fillProfile(displayName: displayName, locale: locale);
    controller.setAgeConfirmed(ageConfirmed);
    if (acceptLegal) {
      acceptAllLegal();
    }
  }
}

Map<String, Object?> signUpLegalDocument({
  required String documentType,
  String version = '1.0',
  String? title,
  String? bodyText,
}) {
  final String resolvedTitle =
      title ??
      switch (documentType) {
        'terms' => 'Terms of Service',
        'privacy' => 'Privacy Policy',
        'aiDisclosure' => 'AI Disclosure',
        _ => documentType,
      };
  return <String, Object?>{
    'id': 'doc_$documentType',
    'documentType': documentType,
    'version': version,
    'title': resolvedTitle,
    'bodyText': bodyText ?? '$resolvedTitle body',
    'effectiveAt': '2026-12-01T00:00:00.000Z',
    'createdAt': '2026-12-01T00:00:00.000Z',
    'updatedAt': '2026-12-01T00:00:00.000Z',
  };
}

List<Map<String, Object?>> signUpDefaultLegalDocuments({
  String termsVersion = '1.0',
  String privacyVersion = '1.0',
  String aiVersion = '1.0',
}) {
  return <Map<String, Object?>>[
    signUpLegalDocument(documentType: 'terms', version: termsVersion),
    signUpLegalDocument(documentType: 'privacy', version: privacyVersion),
    signUpLegalDocument(documentType: 'aiDisclosure', version: aiVersion),
  ];
}

Map<String, Object?> signUpLegalItems(List<Map<String, Object?>> items) {
  return <String, Object?>{'items': items};
}

Map<String, Object?> signUpSuccessJson({
  bool includeAgent = true,
  String agentId = 'pa_1',
  String displayName = 'Maya',
  String locale = 'en-US',
  String email = 'maya@example.com',
}) {
  return <String, Object?>{
    'account': accountJson(
      displayName: displayName,
      locale: locale,
      email: email,
    ),
    if (includeAgent) 'personalAgent': personalAgentJson(id: agentId),
    'legalAcceptances': <Map<String, Object?>>[
      legalAcceptanceJson(documentType: 'terms'),
      legalAcceptanceJson(id: 'la_2', documentType: 'privacy'),
      legalAcceptanceJson(id: 'la_3', documentType: 'aiDisclosure'),
    ],
    'accessToken': 'access-1',
    'refreshToken': 'refresh-1',
    'expiresAt': '2026-12-30T09:00:00.000Z',
    'session': sessionJson(),
  };
}

CoreHttpResponse signUpJsonResponse(int statusCode, Object? body) {
  return CoreHttpResponse(
    statusCode: statusCode,
    headers: const <String, String>{'content-type': 'application/json'},
    body: jsonEncode(body),
  );
}
