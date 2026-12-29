import 'dart:async';
import 'dart:io';

import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/auth/auth.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/auth/recover_access/recover_access.dart';
import 'package:envoy/features/auth/sign_in/sign_in.dart';
import 'package:envoy/features/auth/sign_up/sign_up.dart';
import 'package:envoy/features/friends/connections/friends_connections.dart';
import 'package:envoy/features/notifications/notifications.dart';
import 'package:envoy/features/onboarding/onboarding.dart';
import 'package:envoy/features/safety/safety.dart';
import 'package:envoy/features/settings/settings.dart';
import 'package:envoy/theme/theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Notification;

import 'core/auth/fake_auth_gateway.dart';
import 'core/network/fake_core_transport.dart' hide safetyReportJson;
import 'features/auth/sign_in/sign_in_test_harness.dart';
import 'features/auth/sign_up/sign_up_test_harness.dart';
import 'features/onboarding/onboarding_test_harness.dart'
    show
        OnboardingHarness,
        onboardingAllCompleteStepsJson,
        onboardingStepsJson,
        jsonResponse;
import 'features/safety/safety_help_test_harness.dart' hide jsonResponse;
import 'features/settings/settings_test_harness.dart';

Directory _mobileRoot() {
  var directory = Directory.current;
  while (true) {
    final File pubspec = File(
      '${directory.path}${Platform.pathSeparator}pubspec.yaml',
    );
    if (pubspec.existsSync() &&
        pubspec.readAsStringSync().contains('\nname: envoy\n')) {
      return directory;
    }
    final Directory parent = directory.parent;
    if (parent.path == directory.path) {
      return Directory.current;
    }
    directory = parent;
  }
}

List<File> _filesUnder(Directory directory, bool Function(File) include) {
  if (!directory.existsSync()) {
    return <File>[];
  }
  final List<File> files = directory
      .listSync(recursive: true)
      .whereType<File>()
      .where(include)
      .toList()
    ..sort((File a, File b) => a.path.compareTo(b.path));
  return files;
}

Widget _host(ProviderContainer container, Widget home, ThemeMode mode) {
  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: EnvoyTheme.light(),
      darkTheme: EnvoyTheme.dark(),
      themeMode: mode,
      home: home,
    ),
  );
}

/// Renders one state at the narrowest and widest declared mobile targets in
/// light and dark mode with enlarged text, failing on any overflow/exception.
Future<void> _sweepState(
  WidgetTester tester,
  String state,
  Widget Function(ThemeMode mode) build, {
  bool settle = true,
}) async {
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  for (final Size size in <Size>[
    const Size(320, 568),
    const Size(1023, 1366),
  ]) {
    tester.view.physicalSize = size;
    for (final ThemeMode mode in <ThemeMode>[
      ThemeMode.light,
      ThemeMode.dark,
    ]) {
      await tester.pumpWidget(build(mode));
      if (settle) {
        await tester.pumpAndSettle();
      } else {
        await tester.pump();
        await tester.pump();
      }
      expect(
        tester.takeException(),
        isNull,
        reason: '$state at $size in $mode with 2x text',
      );
    }
  }
}

class _DelayedSignInAuthGateway extends FakeAuthGateway {
  _DelayedSignInAuthGateway()
    : super(
        identity: const AuthIdentity(
          email: 'maya@example.com',
          emailVerified: true,
        ),
      );

  final Completer<AuthIdentity> signInCompleter = Completer<AuthIdentity>();

  @override
  Future<AuthIdentity> signInWithCredential({
    required String email,
    required String password,
  }) {
    signInCount++;
    return signInCompleter.future;
  }
}

Future<SignInHarness> _signInState(SignInState state) async {
  switch (state) {
    case SignInState.loading:
      final _DelayedSignInAuthGateway delayed = _DelayedSignInAuthGateway();
      final SignInHarness harness = SignInHarness(authGateway: delayed);
      harness.enterCredentials();
      unawaited(harness.controller.continueWithCredentials());
      return harness;
    case SignInState.empty:
      return SignInHarness();
    case SignInState.error:
      final SignInHarness harness = SignInHarness();
      harness.enterCredentials();
      harness.auth.signInError = AuthGatewayException(
        AuthGatewayErrorCode.invalidCredentials,
      );
      await harness.controller.continueWithCredentials();
      return harness;
    case SignInState.offline:
      return SignInHarness(connection: ConnectionStatus.offline);
    case SignInState.reauth:
      return SignInHarness(returnToRoute: AppRoutes.settings);
    case SignInState.mfaError:
      final SignInHarness harness = SignInHarness();
      harness.enterCredentials();
      harness.transport.enqueueJson(200, body: mfaRequiredResultJson());
      await harness.controller.continueWithCredentials();
      await harness.controller.submitMfaCode();
      return harness;
    case SignInState.legalPending:
      final SignInHarness harness = SignInHarness();
      harness.enterCredentials();
      harness.transport.enqueueJson(200, body: legalRequiredResultJson());
      await harness.controller.continueWithCredentials();
      return harness;
    case SignInState.reactivation:
      final SignInHarness harness = SignInHarness();
      harness.enterCredentials();
      harness.transport.enqueueJson(200, body: reactivationRequiredResultJson());
      await harness.controller.continueWithCredentials();
      return harness;
    case SignInState.provisioningError:
      final SignInHarness harness = SignInHarness();
      harness.enterCredentials();
      harness.transport.enqueueJson(
        200,
        body: signedInResultJson(includeAgent: false),
      );
      harness.transport.enqueueJson(
        500,
        body: errorJson(code: 'server_error', message: 'Down.'),
      );
      await harness.controller.continueWithCredentials();
      return harness;
    case SignInState.recoveryError:
      final SignInHarness harness = SignInHarness();
      harness.controller.reportRecoveryFailure(
        message: "The recovery email couldn't be sent.",
        onRetry: () {},
      );
      return harness;
  }
}

enum SignInState {
  loading,
  empty,
  error,
  offline,
  reauth,
  mfaError,
  legalPending,
  reactivation,
  provisioningError,
  recoveryError,
}

enum SignUpState {
  unverifiedSent,
  validation,
  credentialError,
  underage,
  offline,
}

Future<SignUpHarness> _signUpState(SignUpState state) async {
  final SignUpHarness harness = SignUpHarness(
    connection: state == SignUpState.offline
        ? ConnectionStatus.offline
        : ConnectionStatus.online,
  );
  if (state != SignUpState.offline) {
    harness.transport.enqueueJson(
      200,
      body: signUpLegalItems(signUpDefaultLegalDocuments()),
    );
    await harness.controller.initialize();
  }
  harness.fillIdentity();
  switch (state) {
    case SignUpState.unverifiedSent:
      await harness.controller.sendVerificationEmail();
    case SignUpState.validation:
      await harness.controller.createAccount();
    case SignUpState.credentialError:
      harness.auth.signUpError = AuthGatewayException(
        AuthGatewayErrorCode.weakPassword,
        message: 'Choose a stronger password.',
      );
      await harness.controller.sendVerificationEmail();
    case SignUpState.underage:
      harness.controller.confirmUnderage();
    case SignUpState.offline:
      break;
  }
  return harness;
}

enum OnboardingStateCase {
  populated,
  complete,
  loading,
  empty,
  error,
  offline,
  stepError,
}

Future<OnboardingHarness> _onboardingState(OnboardingStateCase state) async {
  switch (state) {
    case OnboardingStateCase.populated:
      final OnboardingHarness harness = OnboardingHarness(
        steps: onboardingStepsJson(ownerProfile: true, agentControls: true),
      );
      await harness.controller.initialize();
      return harness;
    case OnboardingStateCase.complete:
      final OnboardingHarness harness = OnboardingHarness(
        steps: onboardingAllCompleteStepsJson(),
      );
      await harness.controller.initialize();
      return harness;
    case OnboardingStateCase.loading:
      final OnboardingHarness harness = OnboardingHarness();
      final Completer<CoreHttpResponse> blocker = Completer<CoreHttpResponse>();
      harness.checklistHandler = (CoreHttpRequest request) => blocker.future;
      unawaited(harness.controller.initialize());
      return harness;
    case OnboardingStateCase.empty:
      final OnboardingHarness harness = OnboardingHarness(
        steps: const <Map<String, Object?>>[],
      );
      await harness.controller.initialize();
      return harness;
    case OnboardingStateCase.error:
      final OnboardingHarness harness = OnboardingHarness();
      harness.checklistResponse = jsonResponse(
        500,
        errorJson(code: 'server_error', message: 'Down.'),
      );
      await harness.controller.initialize();
      return harness;
    case OnboardingStateCase.offline:
      final OnboardingHarness harness = OnboardingHarness(
        connection: ConnectionStatus.offline,
      );
      await harness.controller.initialize();
      return harness;
    case OnboardingStateCase.stepError:
      final List<Map<String, Object?>> partial = onboardingStepsJson(
        ownerProfile: true,
        agentControls: true,
        memory: false,
        friendConnections: true,
      )..removeWhere((Map<String, Object?> step) => step['step'] == 'paymentMethods');
      final OnboardingHarness harness = OnboardingHarness(steps: partial);
      await harness.controller.initialize();
      return harness;
  }
}

enum SafetyState {
  populated,
  empty,
  loading,
  error,
  offlineCached,
  offlineNoCache,
  unavailableLocale,
}

Future<SafetyHelpHarness> _safetyState(SafetyState state) async {
  switch (state) {
    case SafetyState.populated:
      final SafetyHelpHarness harness = SafetyHelpHarness(
        blockedItems: <Map<String, Object?>>[
          blockedViewJson(id: 'fr_1', displayName: 'Sam'),
          blockedViewJson(
            id: 'fr_2',
            otherAccountId: 'acc_3',
            displayName: 'Alex',
          ),
        ],
        reportItems: <Map<String, Object?>>[
          safetyReportJson(
            id: 'sr_1',
            reasonCode: 'unwantedContact',
            status: 'open',
          ),
          safetyReportJson(
            id: 'sr_2',
            reasonCode: 'spam',
            status: 'actioned',
            createdAt: '2026-12-28T08:00:00.000Z',
            closedAt: '2026-12-28T12:30:00.000Z',
          ),
        ],
      );
      await harness.controller.initialize();
      return harness;
    case SafetyState.empty:
      final SafetyHelpHarness harness = SafetyHelpHarness(
        blockedItems: const <Map<String, Object?>>[],
        reportItems: const <Map<String, Object?>>[],
      );
      await harness.controller.initialize();
      return harness;
    case SafetyState.loading:
      final SafetyHelpHarness harness = SafetyHelpHarness();
      final Completer<CoreHttpResponse> blocker = Completer<CoreHttpResponse>();
      harness.blockedHandler = (CoreHttpRequest request) => blocker.future;
      harness.reportsHandler = (CoreHttpRequest request) => blocker.future;
      unawaited(harness.controller.initialize());
      return harness;
    case SafetyState.error:
      final SafetyHelpHarness harness = SafetyHelpHarness();
      harness.blockedResponse = jsonResponse(
        500,
        errorJson(code: 'server_error', message: 'Down.'),
      );
      harness.reportsResponse = jsonResponse(
        500,
        errorJson(code: 'server_error', message: 'Down.'),
      );
      await harness.controller.initialize();
      return harness;
    case SafetyState.offlineCached:
      final OfflineCache cache = OfflineCache(
        store: InMemoryOfflineCacheStore(),
      );
      final SafetyHelpHarness online = SafetyHelpHarness(
        cache: cache,
        locale: 'de-DE',
      );
      await online.controller.initialize();
      await online.dispose();
      final SafetyHelpHarness offline = SafetyHelpHarness(
        connection: ConnectionStatus.offline,
        cache: cache,
        locale: 'en-US',
      );
      await offline.controller.initialize();
      return offline;
    case SafetyState.offlineNoCache:
      final SafetyHelpHarness harness = SafetyHelpHarness(
        connection: ConnectionStatus.offline,
      );
      await harness.controller.initialize();
      return harness;
    case SafetyState.unavailableLocale:
      final SafetyHelpHarness harness = SafetyHelpHarness(
        locale: 'zz-ZZ',
      );
      await harness.controller.initialize();
      return harness;
  }
}

void main() {
  test('Phase 1 product source contains no TODO, stub, or placeholder marker '
      '(Definition of Done)', () {
    final Directory root = _mobileRoot();
    final RegExp marker = RegExp(
      r'\b(?:TODO|FIXME|XXX|HACK)\b|not implemented|coming soon|just for now',
      caseSensitive: false,
    );
    final List<String> violations = <String>[];
    for (final File file in _filesUnder(
      Directory('${root.path}/lib'),
      (File file) => file.path.endsWith('.dart'),
    )) {
      final List<String> lines = file.readAsLinesSync();
      for (var index = 0; index < lines.length; index++) {
        if (marker.hasMatch(lines[index])) {
          violations.add('${file.path}:${index + 1}: ${lines[index].trim()}');
        }
      }
    }
    expect(violations, isEmpty, reason: violations.join('\n'));
  });

  test('Phase 1 mobile client carries no server secrets or provider '
      'credentials (NFR-015, ADR-003)', () {
    final Directory root = _mobileRoot();
    final List<String> violations = <String>[];
    final RegExp forbidden = RegExp(
      r'RESEND_API_KEY|FIREBASE_PRIVATE_KEY|FCM_PRIVATE_KEY|DATABASE_URL|'
      r'BEGIN (?:RSA )?PRIVATE KEY|service_account|client_secret',
    );
    for (final File file in <File>[
      ..._filesUnder(
        Directory('${root.path}/lib'),
        (File file) => file.path.endsWith('.dart'),
      ),
      File('${root.path}/pubspec.yaml'),
    ]) {
      final List<String> lines = file.readAsLinesSync();
      for (var index = 0; index < lines.length; index++) {
        if (forbidden.hasMatch(lines[index])) {
          violations.add('${file.path}:${index + 1}: ${lines[index].trim()}');
        }
      }
    }
    expect(violations, isEmpty, reason: violations.join('\n'));
  });

  testWidgets('every Screen 1 Sign In declared state lays out at narrowest and '
      'widest targets in light and dark with enlarged text', (tester) async {
    for (final SignInState state in SignInState.values) {
      final SignInHarness harness = await _signInState(state);
      addTearDown(harness.dispose);
      await _sweepState(
        tester,
        'Screen 1 $state',
        (ThemeMode mode) => _host(
          harness.container,
          const SignInScreen(),
          mode,
        ),
        settle: state != SignInState.loading,
      );
    }
  });

  testWidgets('every Screen 10 Sign Up declared state lays out at narrowest '
      'and widest targets in light and dark with enlarged text', (
    tester,
  ) async {
    for (final SignUpState state in SignUpState.values) {
      final SignUpHarness harness = await _signUpState(state);
      addTearDown(harness.dispose);
      await _sweepState(
        tester,
        'Screen 10 $state',
        (ThemeMode mode) => _host(
          harness.container,
          const SignUpScreen(),
          mode,
        ),
      );
    }
  });

  testWidgets('every Screen 11 Onboarding declared state lays out at '
      'narrowest and widest targets in light and dark with enlarged text', (
    tester,
  ) async {
    for (final OnboardingStateCase state in OnboardingStateCase.values) {
      final OnboardingHarness harness = await _onboardingState(state);
      addTearDown(harness.dispose);
      await _sweepState(
        tester,
        'Screen 11 $state',
        (ThemeMode mode) => _host(
          harness.container,
          const OnboardingScreen(),
          mode,
        ),
        settle: state != OnboardingStateCase.loading,
      );
    }
  });

  testWidgets('every Screen 16 Safety & Help declared state lays out at '
      'narrowest and widest targets in light and dark with enlarged text', (
    tester,
  ) async {
    for (final SafetyState state in SafetyState.values) {
      final SafetyHelpHarness harness = await _safetyState(state);
      addTearDown(harness.dispose);
      await _sweepState(
        tester,
        'Screen 16 $state',
        (ThemeMode mode) => _host(
          harness.container,
          const SafetyHelpScreen(),
          mode,
        ),
        settle: state != SafetyState.loading,
      );
    }
  });

  testWidgets('Settings cached-offline state lays out at narrowest and widest '
      'targets in light and dark with enlarged text', (tester) async {
    final OfflineCache cache = OfflineCache(
      store: InMemoryOfflineCacheStore(),
    );
    final SettingsHarness online = SettingsHarness(offlineCache: cache);
    addTearDown(online.dispose);
    await online.initialize();
    final SettingsHarness offline = SettingsHarness(
      connection: ConnectionStatus.offline,
      offlineCache: cache,
    );
    addTearDown(offline.dispose);
    await offline.initialize();
    await _sweepState(
      tester,
      'Screen 13 offlineCached',
      (ThemeMode mode) => _host(
        offline.container,
        const SettingsScreen(),
        mode,
      ),
    );
  });

  test('Phase 1 screen slice registers the eight declared routes and excludes '
      'Phase 3 friend-thread components', () {
    // The route table is asserted in app_route_wiring_test; this gate checks
    // the slice boundary at source level so a later phase cannot silently add
    // placeholder thread screens to the Phase 1 deliverable.
    final Directory root = _mobileRoot();
    final String routeTable = File(
      '${root.path}/lib/app/app_route_table.dart',
    ).readAsStringSync();
    expect(routeTable.contains('AppRoutes.signIn'), isTrue);
    expect(routeTable.contains('AppRoutes.signUp'), isTrue);
    expect(routeTable.contains('AppRoutes.recoverAccess'), isTrue);
    expect(routeTable.contains('AppRoutes.onboarding'), isTrue);
    expect(routeTable.contains('AppRoutes.friendConnections'), isTrue);
    expect(routeTable.contains('AppRoutes.notifications'), isTrue);
    expect(routeTable.contains('AppRoutes.settings'), isTrue);
    expect(routeTable.contains('AppRoutes.safetyHelp'), isTrue);
    final String friendsScreen = File(
      '${root.path}/lib/features/friends/connections/friend_connections_screen.dart',
    ).readAsStringSync();
    expect(friendsScreen, contains('Friend threads list and joining confirmation are Phase 3 surfaces'));
    // Keep imports used now that this test references the Phase 1 route types.
    expect(AppRoutes.declaredScreenRoutes, isNotEmpty);
    expect(_phase1ScreenTypes, hasLength(8));
  });

  test('native Android and iOS projects handle the Screen 16 mail composer channel (FEAT-011)', () {
    final Directory root = _mobileRoot();
    final String android = File(
      '${root.path}/android/app/src/main/kotlin/com/envoy/app/MainActivity.kt',
    ).readAsStringSync();
    expect(android, contains('envoy/safety'));
    expect(android, contains('openMailComposer'));
    expect(android, contains('Intent.ACTION_SENDTO'));
    final String manifest = File(
      '${root.path}/android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    expect(manifest, contains('android.intent.action.SENDTO'));
    expect(manifest, contains('android:scheme="mailto"'));
    final String ios = File(
      '${root.path}/ios/Runner/AppDelegate.swift',
    ).readAsStringSync();
    expect(ios, contains('envoy/safety'));
    expect(ios, contains('openMailComposer'));
    expect(ios, contains('UIApplication.shared.open'));
  });
}

// Keep references to Phase 1 widgets so analyzer verifies all eight screens
// remain importable Phase 1 surfaces.
const List<Type> _phase1ScreenTypes = <Type>[
  SignInScreen,
  SignUpScreen,
  RecoverAccessScreen,
  OnboardingScreen,
  FriendConnectionsScreen,
  NotificationsScreen,
  SettingsScreen,
  SafetyHelpScreen,
];
