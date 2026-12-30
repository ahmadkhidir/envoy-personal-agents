import 'dart:async';
import 'dart:convert';

import 'package:envoy/core/auth/auth.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/providers.dart';
import 'package:envoy/features/auth/sign_up/sign_up.dart';
import 'package:envoy/l10n/l10n.dart';
import 'package:envoy/theme/theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/fake_core_transport.dart';

/// Deterministic Authentication Service fake with no provider calls.
class FakeSignUpAuthGateway implements AuthGateway {
  FakeSignUpAuthGateway({this.assertionPrefix = 'assertion'});

  final String assertionPrefix;
  AuthIdentity? _identity;
  final StreamController<AuthIdentity?> _identityChanges =
      StreamController<AuthIdentity?>.broadcast(sync: true);

  int signUpCount = 0;
  int signInCount = 0;
  int sendVerificationCount = 0;
  int resendVerificationCount = 0;
  int currentIdentityCount = 0;
  int signOutCount = 0;
  final List<AuthContinuationStage> assertionStages = <AuthContinuationStage>[];
  final List<bool> assertionForceRefresh = <bool>[];

  AuthGatewayException? signUpError;
  AuthGatewayException? sendVerificationError;
  AuthGatewayException? resendVerificationError;
  AuthGatewayException? currentIdentityError;
  AuthGatewayException? assertionError;

  @override
  Future<AuthIdentity?> currentIdentity({bool refresh = false}) async {
    currentIdentityCount++;
    final AuthGatewayException? error = currentIdentityError;
    if (error != null) {
      throw error;
    }
    return _identity;
  }

  @override
  Stream<AuthIdentity?> get identityChanges => _identityChanges.stream;

  /// Test control: marks the pending email verified through the provider.
  void markEmailVerified() {
    final AuthIdentity? current = _identity;
    if (current == null) {
      return;
    }
    _identity = AuthIdentity(
      email: current.email,
      emailVerified: true,
      displayName: current.displayName,
    );
    _identityChanges.add(_identity);
  }

  /// Test control: replaces the current provider identity.
  void setIdentity(AuthIdentity? identity) {
    _identity = identity;
    _identityChanges.add(identity);
  }

  @override
  Future<AuthIdentity> signUpWithCredential({
    required String email,
    required String password,
  }) async {
    signUpCount++;
    final AuthGatewayException? error = signUpError;
    if (error != null) {
      throw error;
    }
    _identity = AuthIdentity(email: email, emailVerified: false);
    _identityChanges.add(_identity);
    return _identity!;
  }

  @override
  Future<AuthIdentity> signInWithCredential({
    required String email,
    required String password,
  }) async {
    signInCount++;
    final AuthIdentity identity =
        _identity ?? AuthIdentity(email: email, emailVerified: true);
    _identity = identity;
    _identityChanges.add(identity);
    return identity;
  }

  @override
  Future<void> sendEmailVerificationMessage() async {
    sendVerificationCount++;
    final AuthGatewayException? error = sendVerificationError;
    if (error != null) {
      throw error;
    }
    if (_identity == null) {
      throw AuthGatewayException(AuthGatewayErrorCode.noCurrentIdentity);
    }
  }

  @override
  Future<void> resendEmailVerificationMessage() async {
    resendVerificationCount++;
    final AuthGatewayException? error = resendVerificationError;
    if (error != null) {
      throw error;
    }
    if (_identity == null) {
      throw AuthGatewayException(AuthGatewayErrorCode.noCurrentIdentity);
    }
  }

  @override
  Future<void> sendPasswordResetMessage(String email) async {}

  @override
  Future<String> retrieveIdentityAssertion({
    bool forceRefresh = true,
    AuthContinuationStage stage = AuthContinuationStage.signIn,
  }) async {
    final AuthGatewayException? error = assertionError;
    if (error != null) {
      throw error;
    }
    if (_identity == null) {
      throw AuthGatewayException(AuthGatewayErrorCode.noCurrentIdentity);
    }
    assertionStages.add(stage);
    assertionForceRefresh.add(forceRefresh);
    return '$assertionPrefix:${stage.name}:${assertionStages.length}';
  }

  @override
  Future<void> signOut() async {
    signOutCount++;
    _identity = null;
    _identityChanges.add(null);
  }

  Future<void> dispose() => _identityChanges.close();
}

/// Deterministic harness for Screen 10 controller and widget tests.
///
/// No Firebase or live Core Service calls occur; every contract step uses
/// [FakeSignUpAuthGateway] and [FakeCoreTransport].
class SignUpTestHarness {
  SignUpTestHarness({
    FakeSignUpAuthGateway? authGateway,
    ConnectionStatus connection = ConnectionStatus.online,
    int resendCooldownSeconds = 30,
    Duration? cooldownTick,
  }) : auth = authGateway ?? FakeSignUpAuthGateway(),
       connectivity = ManualConnectivityMonitor(initial: connection) {
    transport = FakeCoreTransport();
    client = CoreServiceClient(
      baseUri: Uri.parse('https://api.test/v1'),
      transport: transport,
      sessionManager: sessionManager,
      correlationIdGenerator: () => 'corr-sign-up-test',
    );
    controller = SignUpController(
      authGateway: auth,
      coreClient: client,
      connectivityMonitor: connectivity,
      deviceInfo: const SignUpDeviceInfo(
        deviceLabel: 'Maya Test Phone',
        platform: Platform.ios,
      ),
      resendCooldownSeconds: resendCooldownSeconds,
      cooldownTick: cooldownTick,
    );
  }

  final FakeSignUpAuthGateway auth;
  final ManualConnectivityMonitor connectivity;
  final CoreSessionManager sessionManager = CoreSessionManager();
  late final FakeCoreTransport transport;
  late final CoreServiceClient client;
  late final SignUpController controller;

  Future<void> dispose() async {
    controller.dispose();
    await auth.dispose();
    await connectivity.dispose();
    await sessionManager.dispose();
    await client.close();
  }
}

/// Valid sign-up form values for flow tests.
SignUpFormValues signUpValues({
  String email = 'maya@example.com',
  String credential = 'correct horse battery staple',
  String displayName = 'Maya',
  String locale = 'en-US',
}) {
  return SignUpFormValues(
    email: email,
    credential: credential,
    displayName: displayName,
    locale: locale,
  );
}

Map<String, Object?> signUpLegalDocumentJson(
  String documentType, {
  String version = '1.0',
}) {
  final String title = switch (documentType) {
    'terms' => 'Terms of Service',
    'privacy' => 'Privacy Policy',
    'aiDisclosure' => 'AI Disclosure',
    _ => 'Legal document',
  };
  return <String, Object?>{
    'id': 'doc_$documentType',
    'documentType': documentType,
    'version': version,
    'title': title,
    'bodyText': '$title full text for version $version.',
    'effectiveAt': '2026-12-01T00:00:00.000Z',
    'createdAt': '2026-12-01T00:00:00.000Z',
    'updatedAt': '2026-12-01T00:00:00.000Z',
  };
}

Map<String, Object?> signUpLegalDocumentsBody({String version = '1.0'}) {
  return <String, Object?>{
    'items': <Map<String, Object?>>[
      for (final String type in <String>['terms', 'privacy', 'aiDisclosure'])
        signUpLegalDocumentJson(type, version: version),
    ],
  };
}

Map<String, Object?> signUpResultBody({bool includeAgent = true}) {
  return signUpResultJson(includeAgent: includeAgent);
}

CoreHttpResponse jsonResponse(int status, {required Object? body}) {
  return CoreHttpResponse(
    statusCode: status,
    headers: const <String, String>{'content-type': 'application/json'},
    body: body == null ? '' : jsonEncode(body),
  );
}

Map<String, Object?> coreErrorBody(int status, {int? retryAfterSeconds}) {
  return errorJson(retryAfterSeconds: retryAfterSeconds);
}

CoreHttpResponse coreError(
  int status, {
  String code = 'request_failed',
  String message = 'The request could not be completed.',
  int? retryAfterSeconds,
}) {
  return jsonResponse(
    status,
    body: <String, Object?>{
      'code': code,
      'message': message,
      'retryAfterSeconds': ?retryAfterSeconds,
    },
  );
}

/// Wraps a Sign Up widget with Envoy theme tokens and localization catalogs.
Widget wrapSignUpWidget(
  SignUpTestHarness harness,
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
        ...signUpLocalizationsDelegates,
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
Future<void> pumpSignUpSurface(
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

/// Fills every form field, selects the adult option, and accepts all three
/// legal documents through the visible controls.
Future<void> fillValidSignUpForm(
  WidgetTester tester, {
  String email = 'maya@example.com',
  String credential = 'correct horse battery staple',
  String displayName = 'Maya',
  String locale = 'en-US',
}) async {
  await tester.enterText(find.byType(TextField).at(0), email);
  await tester.enterText(find.byType(TextField).at(1), credential);
  await tester.enterText(find.byType(TextField).at(2), displayName);
  await tester.enterText(find.byType(TextField).at(3), locale);
  await tester.pump();
  await tester.ensureVisible(find.text('I am 18 or older'));
  await tester.tap(find.text('I am 18 or older'));
  await tester.pump();
  for (final String title in <String>[
    'Terms of Service',
    'Privacy Policy',
    'AI Disclosure',
  ]) {
    await tester.ensureVisible(find.text(title));
    await tester.tap(find.text(title));
    await tester.pump();
  }
}
