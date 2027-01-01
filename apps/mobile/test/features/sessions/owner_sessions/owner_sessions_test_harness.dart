import 'dart:convert';

import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/providers.dart';
import 'package:envoy/features/sessions/owner_sessions/owner_sessions.dart';
import 'package:envoy/l10n/l10n.dart';
import 'package:envoy/theme/theme.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/fake_core_transport.dart';

/// Deterministic harness for Screen 2 `/sessions` controller and widget tests
/// (`FEAT-003`; `C-025`, `C-026`).
///
/// No live Core Service calls occur; every contract step uses
/// [FakeCoreTransport]. The Core session is authenticated as `acc_1`.
class OwnerSessionsTestHarness {
  OwnerSessionsTestHarness({
    ConnectionStatus connection = ConnectionStatus.online,
    bool withOfflineCache = true,
    InMemoryOfflineCacheStore? cacheStore,
  }) : connectivity = ManualConnectivityMonitor(initial: connection),
       sessionManager = CoreSessionManager(
         initialSession: ownerSessionsSession(),
       ),
       offlineStore = cacheStore ?? InMemoryOfflineCacheStore() {
    transport = FakeCoreTransport();
    client = CoreServiceClient(
      baseUri: Uri.parse('https://api.test/v1'),
      transport: transport,
      sessionManager: sessionManager,
      correlationIdGenerator: () => 'corr-sessions-test',
    );
    offlineCache = withOfflineCache ? OfflineCache(store: offlineStore) : null;
    controller = OwnerSessionsController(
      coreClient: client,
      connectivityMonitor: connectivity,
      offlineCache: offlineCache,
    );
  }

  final ManualConnectivityMonitor connectivity;
  final CoreSessionManager sessionManager;
  final InMemoryOfflineCacheStore offlineStore;
  late final FakeCoreTransport transport;
  late final CoreServiceClient client;
  late final OfflineCache? offlineCache;
  late final OwnerSessionsController controller;

  /// Enqueues a C-025 list response and loads it through `initialize`.
  Future<void> loadInitial({
    List<Map<String, Object?>> sessions = const <Map<String, Object?>>[],
  }) async {
    transport.enqueueJson(200, body: <String, Object?>{'items': sessions});
    await controller.initialize();
  }

  Future<void> dispose() async {
    controller.dispose();
    await connectivity.dispose();
    await sessionManager.dispose();
    await client.close();
  }
}

CoreSession ownerSessionsSession() {
  return CoreSession(
    accessToken: 'access-sessions',
    refreshToken: 'refresh-sessions',
    expiresAt: DateTime.utc(2027),
    accountSession: AccountSession.fromJson(sessionJson()),
  );
}

/// Builds a C-025/C-026 OwnerSession fixture with controllable metadata.
Map<String, Object?> ownerSessionFixture({
  String id = 'os_1',
  String title = 'Weekend plans',
  String? previewText = 'Let us plan Saturday.',
  String status = 'active',
  String? deletedAt,
  String updatedAt = '2026-12-30T09:05:00.000Z',
}) {
  final Map<String, Object?> base = ownerSessionJson(
    id: id,
    title: title,
    previewText: previewText,
    status: status,
    deletedAt: deletedAt,
  );
  return <String, Object?>{
    ...base,
    'createdAt': '2026-12-29T09:00:00.000Z',
    'updatedAt': updatedAt,
  };
}

Map<String, Object?> ownerSessionsCoreErrorBody(int status) {
  return errorJson(code: 'request_failed', message: 'failed ($status)');
}

CoreHttpResponse ownerSessionsJsonResponse(int status, Object? body) {
  return CoreHttpResponse(
    statusCode: status,
    headers: const <String, String>{'content-type': 'application/json'},
    body: jsonEncode(body),
  );
}

/// Wraps an Owner Sessions widget with Envoy theme tokens and both
/// localization catalogs so feature and shared copy resolve.
Widget wrapOwnerSessionsWidget(
  OwnerSessionsTestHarness harness,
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
        ...ownerSessionsLocalizationsDelegates,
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
          title: context.ownerSessionsL10n.ownerSessionsTitle,
          selectedRoute: AppRoutes.ownerSessions,
          onNavigate: onNavigate ?? (String _) {},
          scrollable: true,
          child: child,
        ),
      ),
    ),
  );
}

/// Sets the test surface size and pumps [widget] with a clean exception check.
Future<void> pumpOwnerSessionsSurface(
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
