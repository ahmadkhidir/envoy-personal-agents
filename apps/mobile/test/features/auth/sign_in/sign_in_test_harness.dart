import 'dart:convert';

import 'package:envoy/core/auth/auth.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/providers.dart';
import 'package:envoy/l10n/l10n.dart';
import 'package:envoy/features/auth/sign_in/sign_in.dart';
import 'package:envoy/theme/theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/fake_auth_gateway.dart';
import '../../../core/network/fake_core_transport.dart';

const AuthIdentity defaultTestIdentity = AuthIdentity(
  email: 'maya@example.com',
  emailVerified: true,
  displayName: 'Maya',
);

/// Deterministic harness for Screen 1 controller and widget tests.
///
/// No Firebase or live Core Service calls occur; every contract step uses
/// [FakeAuthGateway] and [FakeCoreTransport].
class SignInTestHarness {
  SignInTestHarness({
    AuthIdentity? identity = defaultTestIdentity,
    FakeAuthGateway? authGateway,
    ConnectionStatus connection = ConnectionStatus.online,
  }) : auth = authGateway ?? FakeAuthGateway(identity: identity),
       connectivity = ManualConnectivityMonitor(initial: connection) {
    transport = FakeCoreTransport();
    client = CoreServiceClient(
      baseUri: Uri.parse('https://api.test/v1'),
      transport: transport,
      sessionManager: sessionManager,
      correlationIdGenerator: () => 'corr-sign-in-test',
    );
    controller = SignInController(
      authGateway: auth,
      coreClient: client,
      connectivityMonitor: connectivity,
      deviceInfo: const SignInDeviceInfo(
        deviceLabel: 'Maya Test Phone',
        platform: Platform.ios,
      ),
    );
  }

  final FakeAuthGateway auth;
  final ManualConnectivityMonitor connectivity;
  final CoreSessionManager sessionManager = CoreSessionManager();
  late final FakeCoreTransport transport;
  late final CoreServiceClient client;
  late final SignInController controller;

  Future<void> dispose() async {
    controller.dispose();
    await auth.dispose();
    await connectivity.dispose();
    await sessionManager.dispose();
    await client.close();
  }
}

Map<String, Object?> signedInBody({bool includeAgent = true}) {
  return <String, Object?>{
    'status': 'signedIn',
    'accessToken': 'access-sign-in',
    'refreshToken': 'refresh-sign-in',
    'expiresAt': '2027-01-01T00:00:00.000Z',
    'session': sessionJson(),
    'account': accountJson(),
    if (includeAgent) 'personalAgent': personalAgentJson(),
  };
}

Map<String, Object?> legalDocumentBody({
  required String documentType,
  required String version,
  String? title,
  String id = 'doc',
}) {
  return <String, Object?>{
    'id': '${id}_$documentType',
    'documentType': documentType,
    'version': version,
    'title':
        title ??
        switch (documentType) {
          'terms' => 'Terms of Service',
          'privacy' => 'Privacy Policy',
          'aiDisclosure' => 'AI Disclosure',
          _ => 'Legal document',
        },
    'bodyText': 'Updated $documentType body for version $version.',
    'effectiveAt': '2026-12-01T00:00:00.000Z',
    'createdAt': '2026-12-01T00:00:00.000Z',
    'updatedAt': '2026-12-01T00:00:00.000Z',
  };
}

Map<String, Object?> legalReacceptanceBody({
  required String token,
  List<Map<String, Object?>> documents = const <Map<String, Object?>>[],
}) {
  return <String, Object?>{
    'status': 'legalReacceptanceRequired',
    'reacceptanceToken': token,
    'pendingLegalDocuments': documents,
  };
}

Map<String, Object?> mfaRequiredBody({String challengeId = 'mfa_1'}) {
  return <String, Object?>{
    'status': 'mfaRequired',
    'mfaChallengeId': challengeId,
  };
}

Map<String, Object?> reactivationRequiredBody({
  String token = 'reactivate_1',
}) {
  return <String, Object?>{
    'status': 'reactivationRequired',
    'reactivationToken': token,
  };
}

CoreHttpResponse jsonResponse(int status, Object? body) {
  return CoreHttpResponse(
    statusCode: status,
    headers: const <String, String>{'content-type': 'application/json'},
    body: jsonEncode(body),
  );
}

CoreHttpResponse coreError(
  int status, {
  String code = 'request_failed',
  String message = 'The request could not be completed.',
  int? retryAfterSeconds,
}) {
  return jsonResponse(status, <String, Object?>{
    'code': code,
    'message': message,
    'retryAfterSeconds': ?retryAfterSeconds,
  });
}

CoreHttpResponse noContentResponse(int status) {
  return CoreHttpResponse(statusCode: status);
}

Map<String, Object?> coreErrorBody(int status, {int? retryAfterSeconds}) {
  return <String, Object?>{
    'code': 'request_failed',
    'message': 'The request could not be completed.',
    'retryAfterSeconds': ?retryAfterSeconds,
  };
}

/// Wraps a Sign In widget with Envoy theme tokens and both localization
/// catalogs so feature copy and shared widget copy resolve.
Widget wrapSignInWidget(
  SignInTestHarness harness,
  Widget child, {
  ThemeMode themeMode = ThemeMode.light,
  double textScale = 1.0,
  bool disableAnimations = false,
  Locale locale = const Locale('en'),
  bool withScaffold = false,
}) {
  return ProviderScope(
    overrides: [
      authGatewayProvider.overrideWithValue(harness.auth),
      coreServiceClientProvider.overrideWithValue(harness.client),
      connectivityMonitorProvider.overrideWithValue(harness.connectivity),
      offlineCacheProvider.overrideWithValue(null),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: EnvoyTheme.light(),
      darkTheme: EnvoyTheme.dark(),
      themeMode: themeMode,
      locale: locale,
      supportedLocales: envoySupportedLocales,
      localizationsDelegates: <LocalizationsDelegate<dynamic>>[
        ...envoyLocalizationsDelegates,
        ...signInLocalizationsDelegates,
      ],
      builder: (BuildContext context, Widget? inner) {
        final MediaQueryData data = MediaQuery.of(context);
        return MediaQuery(
          data: data.copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: disableAnimations,
          ),
          child: inner ?? const SizedBox.shrink(),
        );
      },
      home: withScaffold ? Scaffold(body: child) : child,
    ),
  );
}

/// Sets the test surface size and pumps [widget] with a clean exception check.
Future<void> pumpSignInSurface(
  WidgetTester tester,
  Widget widget, {
  required Size size,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  await tester.pumpWidget(widget);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 450));
}

/// Fills the credential fields and taps Continue.
Future<void> enterCredentialsAndContinue(
  WidgetTester tester, {
  String email = 'maya@example.com',
  String password = 'correct horse battery staple',
}) async {
  await tester.enterText(find.byType(TextField).at(0), email);
  await tester.enterText(find.byType(TextField).at(1), password);
  await tester.ensureVisible(find.text('Continue'));
  await tester.tap(find.text('Continue'));
  await tester.pump();
}
