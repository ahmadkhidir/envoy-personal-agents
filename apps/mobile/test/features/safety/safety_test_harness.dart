import 'dart:convert';

import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/platform/platform.dart';
import 'package:envoy/core/providers.dart';
import 'package:envoy/features/safety/safety.dart';
import 'package:envoy/l10n/l10n.dart';
import 'package:envoy/theme/theme.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/fake_core_transport.dart';

/// Deterministic device mail-composer fake recording every requested address.
class RecordingMailComposerGateway implements MailComposerGateway {
  RecordingMailComposerGateway({
    this.result = MailComposerResult.opened,
    this.error,
  });

  MailComposerResult result;
  Object? error;
  final List<String> addresses = <String>[];

  @override
  Future<MailComposerResult> openMailComposer({
    String address = supportEmailAddress,
  }) async {
    addresses.add(address);
    final Object? failure = error;
    if (failure != null) {
      throw failure;
    }
    return result;
  }
}

/// Deterministic harness for Screen 16 controller and widget tests.
///
/// No live Core Service or device mail handler is called; every contract step
/// uses [FakeCoreTransport] and [RecordingMailComposerGateway]. The Core
/// session is authenticated as `acc_1`, and clipboard writes are captured in
/// memory.
class SafetyTestHarness {
  SafetyTestHarness({
    ConnectionStatus connection = ConnectionStatus.online,
    MailComposerResult mailResult = MailComposerResult.opened,
    Object? mailError,
    bool withOfflineCache = true,
    InMemoryOfflineCacheStore? cacheStore,
    Future<void> Function(String address)? copyToClipboard,
  }) : connectivity = ManualConnectivityMonitor(initial: connection),
       mailComposer = RecordingMailComposerGateway(
         result: mailResult,
         error: mailError,
       ),
       offlineStore = cacheStore ?? InMemoryOfflineCacheStore() {
    sessionManager = CoreSessionManager(initialSession: safetySession());
    transport = FakeCoreTransport();
    client = CoreServiceClient(
      baseUri: Uri.parse('https://api.test/v1'),
      transport: transport,
      sessionManager: sessionManager,
      correlationIdGenerator: () => 'corr-safety-test',
    );
    offlineCache = withOfflineCache ? OfflineCache(store: offlineStore) : null;
    final Future<void> Function(String address) copier =
        copyToClipboard ??
        (String address) async {
          copiedAddresses.add(address);
        };
    controller = SafetyController(
      coreClient: client,
      mailComposerGateway: mailComposer,
      connectivityMonitor: connectivity,
      offlineCache: offlineCache,
      copyToClipboard: copier,
    );
  }

  final ManualConnectivityMonitor connectivity;
  final RecordingMailComposerGateway mailComposer;
  final InMemoryOfflineCacheStore offlineStore;
  final List<String> copiedAddresses = <String>[];
  late final CoreSessionManager sessionManager;
  late final FakeCoreTransport transport;
  late final CoreServiceClient client;
  late final OfflineCache? offlineCache;
  late final SafetyController controller;

  /// Enqueues the three Screen 16 reads in controller call order.
  void enqueueLoad({
    String accountLocale = 'en-US',
    Map<String, Object?>? account,
    List<Map<String, Object?>> blockedAccounts = const <Map<String, Object?>>[],
    List<Map<String, Object?>> reports = const <Map<String, Object?>>[],
  }) {
    transport.enqueueJson(
      200,
      body: account ?? accountJson(locale: accountLocale),
    );
    transport.enqueueJson(
      200,
      body: <String, Object?>{'items': blockedAccounts},
    );
    transport.enqueueJson(200, body: <String, Object?>{'items': reports});
  }

  /// Enqueues the three reads and runs `initialize`.
  Future<void> loadInitial({
    String accountLocale = 'en-US',
    Map<String, Object?>? account,
    List<Map<String, Object?>> blockedAccounts = const <Map<String, Object?>>[],
    List<Map<String, Object?>> reports = const <Map<String, Object?>>[],
  }) async {
    enqueueLoad(
      accountLocale: accountLocale,
      account: account,
      blockedAccounts: blockedAccounts,
      reports: reports,
    );
    await controller.initialize();
  }

  Future<void> dispose() async {
    controller.dispose();
    await connectivity.dispose();
    await sessionManager.dispose();
    await client.close();
  }
}

CoreSession safetySession() {
  return CoreSession(
    accessToken: 'access-safety',
    refreshToken: 'refresh-safety',
    expiresAt: DateTime.utc(2027),
    accountSession: AccountSession.fromJson(sessionJson()),
  );
}

/// Builds a C-019/C-022 blocked FriendshipView fixture.
Map<String, Object?> safetyBlockedViewFixture({
  String id = 'fr_blocked',
  String displayName = 'Morgan',
  String otherId = 'acc_3',
  String? blockedBy = 'acc_1',
  String status = 'blocked',
  String aConsent = 'withdrawn',
  String bConsent = 'consented',
}) {
  return <String, Object?>{
    'friendship': <String, Object?>{
      'id': id,
      'accountAId': 'acc_1',
      'accountBId': otherId,
      'accountAConsentStatus': aConsent,
      'accountBConsentStatus': bConsent,
      'blockedByAccountId': ?blockedBy,
      'status': status,
      'createdAt': '2026-12-29T09:00:00.000Z',
      'updatedAt': '2026-12-29T09:00:00.000Z',
    },
    'otherAccount': <String, Object?>{
      'id': otherId,
      'displayName': displayName,
    },
    'direction': 'sent',
  };
}

Map<String, Object?> safetyBlockedByMeFixture({
  String id = 'fr_blocked',
  String displayName = 'Morgan',
  String otherId = 'acc_3',
}) {
  return safetyBlockedViewFixture(
    id: id,
    displayName: displayName,
    otherId: otherId,
    blockedBy: 'acc_1',
  );
}

Map<String, Object?> safetyBlockedByOtherFixture({
  String id = 'fr_blocked_other',
  String displayName = 'Casey',
  String otherId = 'acc_4',
}) {
  return safetyBlockedViewFixture(
    id: id,
    displayName: displayName,
    otherId: otherId,
    blockedBy: otherId,
  );
}

/// Builds a C-054 SafetyReport fixture.
Map<String, Object?> safetyReportFixture({
  String id = 'sr_1',
  String? reasonCode = 'spam',
  String status = 'open',
  String createdAt = '2026-12-29T09:00:00.000Z',
  String? closedAt,
}) {
  return <String, Object?>{
    'id': id,
    'reporterAccountId': 'acc_1',
    'reasonCode': ?reasonCode,
    'status': status,
    'createdAt': createdAt,
    'closedAt': ?closedAt,
  };
}

CoreHttpResponse safetyJsonResponse(int status, Object? body) {
  return CoreHttpResponse(
    statusCode: status,
    headers: const <String, String>{'content-type': 'application/json'},
    body: jsonEncode(body),
  );
}

Map<String, Object?> safetyCoreErrorBody(int status, {String? message}) {
  return <String, Object?>{
    'code': 'request_failed',
    'message': message ?? 'failed',
  };
}

/// Wraps a Safety widget with Envoy theme tokens and both localization
/// catalogs so feature copy and shared widget copy resolve.
Widget wrapSafetyWidget(
  SafetyTestHarness harness,
  Widget child, {
  ThemeMode themeMode = ThemeMode.light,
  double textScale = 1.0,
  bool disableAnimations = false,
  Locale locale = const Locale('en'),
  ValueChanged<String>? onNavigate,
}) {
  return ProviderScope(
    overrides: [
      coreServiceClientProvider.overrideWithValue(harness.client),
      connectivityMonitorProvider.overrideWithValue(harness.connectivity),
      offlineCacheProvider.overrideWithValue(harness.offlineCache),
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
        ...safetyLocalizationsDelegates,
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
      home: Builder(
        builder: (BuildContext context) => EnvoyNavigationShell(
          title: context.safetyL10n.safetyTitle,
          selectedRoute: AppRoutes.safetyHelp,
          onNavigate: onNavigate ?? (String _) {},
          scrollable: true,
          child: child,
        ),
      ),
    ),
  );
}

/// Sets the test surface size and pumps [widget] with a clean exception check.
Future<void> pumpSafetySurface(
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
