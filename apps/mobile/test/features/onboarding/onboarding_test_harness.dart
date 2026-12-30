import 'dart:convert';

import 'package:envoy/app/app_shell_controller.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/providers.dart';
import 'package:envoy/features/onboarding/onboarding.dart';
import 'package:envoy/l10n/l10n.dart';
import 'package:envoy/theme/theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/fake_core_transport.dart';

/// Records app shell onboarding updates without booting the shell providers.
class RecordingAppShellController extends AppShellController {
  int onboardingCompletedCalls = 0;

  @override
  void markOnboardingCompleted() {
    onboardingCompletedCalls++;
  }
}

/// Deterministic harness for Screen 11 controller and widget tests.
///
/// No live Core Service calls occur; every contract step uses
/// [FakeCoreTransport]. The Core session is authenticated so C-009 requests
/// carry the bearer token.
class OnboardingTestHarness {
  OnboardingTestHarness({
    ConnectionStatus connection = ConnectionStatus.online,
    RecordingAppShellController? shell,
  }) : connectivity = ManualConnectivityMonitor(initial: connection),
       shell = shell ?? RecordingAppShellController(),
       sessionManager = CoreSessionManager(
         initialSession: onboardingSession(),
       ) {
    transport = FakeCoreTransport();
    client = CoreServiceClient(
      baseUri: Uri.parse('https://api.test/v1'),
      transport: transport,
      sessionManager: sessionManager,
      correlationIdGenerator: () => 'corr-onboarding-test',
    );
    controller = OnboardingController(
      coreClient: client,
      connectivityMonitor: connectivity,
    );
  }

  final ManualConnectivityMonitor connectivity;
  final RecordingAppShellController shell;
  final CoreSessionManager sessionManager;
  late final FakeCoreTransport transport;
  late final CoreServiceClient client;
  late final OnboardingController controller;

  Future<void> dispose() async {
    controller.dispose();
    await connectivity.dispose();
    await sessionManager.dispose();
    await client.close();
  }
}

CoreSession onboardingSession() {
  return CoreSession(
    accessToken: 'access-onboarding',
    refreshToken: 'refresh-onboarding',
    expiresAt: DateTime.utc(2027),
    accountSession: AccountSession.fromJson(sessionJson()),
  );
}

const List<String> onboardingStepKeys = <String>[
  'ownerProfile',
  'agentControls',
  'memory',
  'friendConnections',
  'paymentMethods',
];

/// Builds a C-009 OnboardingState body.
///
/// By default all five steps are incomplete. Pass [steps] to override only the
/// named steps; pass [omit] to leave declared steps out of the response to
/// model an unreadable step.
Map<String, Object?> onboardingStateJson({
  Map<String, bool> steps = const <String, bool>{},
  Set<String> omit = const <String>{},
  String? onboardingCompletedAt,
}) {
  return <String, Object?>{
    'onboardingCompletedAt': ?onboardingCompletedAt,
    'steps': <Map<String, Object?>>[
      for (final String step in onboardingStepKeys)
        if (!omit.contains(step))
          <String, Object?>{'step': step, 'complete': steps[step] ?? false},
    ],
  };
}

/// Builds a C-009 OnboardingState with no recorded step state yet.
Map<String, Object?> onboardingEmptyStateJson() {
  return <String, Object?>{'steps': <Map<String, Object?>>[]};
}

Map<String, Object?> onboardingAllCompleteJson() {
  return onboardingStateJson(
    steps: <String, bool>{
      for (final String step in onboardingStepKeys) step: true,
    },
  );
}

Map<String, Object?> onboardingCompletedAccountJson() {
  return accountJson(onboardingCompletedAt: '2026-12-30T10:00:00.000Z');
}

CoreHttpResponse jsonResponse(int status, Object? body) {
  return CoreHttpResponse(
    statusCode: status,
    headers: const <String, String>{'content-type': 'application/json'},
    body: jsonEncode(body),
  );
}

Map<String, Object?> coreErrorBody(int status) {
  return <String, Object?>{'code': 'request_failed', 'message': 'failed'};
}

/// Wraps an Onboarding widget with Envoy theme tokens and both localization
/// catalogs so feature copy and shared widget copy resolve.
Widget wrapOnboardingWidget(
  OnboardingTestHarness harness,
  Widget child, {
  ThemeMode themeMode = ThemeMode.light,
  double textScale = 1.0,
  bool disableAnimations = false,
  Locale locale = const Locale('en'),
}) {
  return ProviderScope(
    overrides: [
      coreServiceClientProvider.overrideWithValue(harness.client),
      connectivityMonitorProvider.overrideWithValue(harness.connectivity),
      offlineCacheProvider.overrideWithValue(null),
      activeAppShellControllerProvider.overrideWithValue(harness.shell),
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
        ...onboardingLocalizationsDelegates,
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
Future<void> pumpOnboardingSurface(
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
