import 'dart:async';
import 'dart:convert';

import 'package:envoy/core/auth/auth.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/providers.dart';
import 'package:envoy/features/auth/recover_access/recover_access.dart';
import 'package:envoy/l10n/l10n.dart';
import 'package:envoy/theme/theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/fake_auth_gateway.dart';
import '../../../core/network/fake_core_transport.dart';

const AuthIdentity defaultRecoverAccessIdentity = AuthIdentity(
  email: 'maya@example.com',
  emailVerified: true,
  displayName: 'Maya',
);

/// Deterministic Authentication Service fake that can hold a reset request
/// open while loading behavior is asserted.
class RecoverAccessControlledAuthGateway extends FakeAuthGateway {
  RecoverAccessControlledAuthGateway({super.identity});

  /// When set, the next password-reset request waits for this gate.
  Completer<void>? resetGate;

  /// Number of password-reset requests attempted, including gated ones.
  int resetAttempts = 0;

  @override
  Future<void> sendPasswordResetMessage(String email) async {
    resetAttempts++;
    passwordResetEmails.add(email);
    final Completer<void>? gate = resetGate;
    if (gate != null) {
      resetGate = null;
      await gate.future;
    }
    final AuthGatewayException? error = passwordResetError;
    if (error != null) {
      throw error;
    }
  }
}

/// Deterministic harness for Screen 17 controller and widget tests.
///
/// No Firebase or live Core Service calls occur; Authentication Service
/// operations use [RecoverAccessControlledAuthGateway] and Core Service
/// operations use [FakeCoreTransport].
class RecoverAccessTestHarness {
  RecoverAccessTestHarness({
    AuthIdentity? identity = defaultRecoverAccessIdentity,
    RecoverAccessControlledAuthGateway? authGateway,
    ConnectionStatus connection = ConnectionStatus.online,
    int resendCooldownSeconds = 30,
    CoreSession? initialSession,
  }) : auth =
           authGateway ??
           RecoverAccessControlledAuthGateway(identity: identity),
       connectivity = ManualConnectivityMonitor(initial: connection),
       sessionManager = CoreSessionManager(initialSession: initialSession) {
    transport = FakeCoreTransport();
    client = CoreServiceClient(
      baseUri: Uri.parse('https://api.test/v1'),
      transport: transport,
      sessionManager: sessionManager,
      correlationIdGenerator: () => 'corr-recover-test',
    );
    controller = RecoverAccessController(
      authGateway: auth,
      coreClient: client,
      connectivityMonitor: connectivity,
      resendCooldownSeconds: resendCooldownSeconds,
    );
  }

  final RecoverAccessControlledAuthGateway auth;
  final ManualConnectivityMonitor connectivity;
  final CoreSessionManager sessionManager;
  late final FakeCoreTransport transport;
  late final CoreServiceClient client;
  late final RecoverAccessController controller;

  Future<void> dispose() async {
    controller.dispose();
    await auth.dispose();
    await connectivity.dispose();
    await sessionManager.dispose();
    await client.close();
  }
}

CoreSession recoveryTestSession() {
  return CoreSession(
    accessToken: 'access-recover',
    refreshToken: 'refresh-recover',
    expiresAt: DateTime.utc(2027),
    accountSession: AccountSession.fromJson(sessionJson()),
  );
}

CoreHttpResponse noContentResponse(int status) {
  return CoreHttpResponse(statusCode: status);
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

Map<String, Object?> coreErrorBody(int status, {int? retryAfterSeconds}) {
  return <String, Object?>{
    'code': 'request_failed',
    'message': 'The request could not be completed.',
    'retryAfterSeconds': ?retryAfterSeconds,
  };
}

/// Wraps a Recover Access widget with Envoy theme tokens and both localization
/// catalogs so feature copy and shared widget copy resolve.
Widget wrapRecoverAccessWidget(
  RecoverAccessTestHarness harness,
  Widget child, {
  ThemeMode themeMode = ThemeMode.light,
  double textScale = 1.0,
  bool disableAnimations = false,
  Locale locale = const Locale('en'),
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
        ...recoverAccessLocalizationsDelegates,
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
      home: child,
    ),
  );
}

/// Sets the test surface size and pumps [widget] with a clean exception check.
Future<void> pumpRecoverAccessSurface(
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
