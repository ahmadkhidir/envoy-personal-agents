import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/providers.dart';
import 'package:envoy/features/profile/profile.dart';
import 'package:envoy/l10n/l10n.dart';
import 'package:envoy/theme/theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/fake_core_transport.dart';

/// Deterministic harness for Screen 14 controller and widget tests.
///
/// No live Core Service occurs. The Core session is authenticated as `acc_1`
/// with session id `ses_current`.
class ProfileTestHarness {
  ProfileTestHarness({
    ConnectionStatus connection = ConnectionStatus.online,
    InMemoryOfflineCacheStore? cacheStore,
    bool withOfflineCache = true,
  }) : connectivity = ManualConnectivityMonitor(initial: connection),
       sessionManager = CoreSessionManager(initialSession: profileSession()),
       offlineStore = cacheStore ?? InMemoryOfflineCacheStore() {
    transport = FakeCoreTransport();
    client = CoreServiceClient(
      baseUri: Uri.parse('https://api.test/v1'),
      transport: transport,
      sessionManager: sessionManager,
      correlationIdGenerator: () => 'corr-profile-test',
    );
    offlineCache = withOfflineCache ? OfflineCache(store: offlineStore) : null;
    controller = ProfileController(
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
  late final ProfileController controller;

  /// Enqueues one C-018 profile read and loads it.
  Future<void> loadInitial({Map<String, Object?>? profile}) async {
    transport.enqueueJson(200, body: profile ?? ownerProfileJson());
    await controller.initialize();
  }

  Future<void> dispose() async {
    controller.dispose();
    await connectivity.dispose();
    await sessionManager.dispose();
    await client.close();
  }
}

CoreSession profileSession() {
  return CoreSession(
    accessToken: 'access-profile',
    refreshToken: 'refresh-profile',
    expiresAt: DateTime.utc(2027),
    accountSession: AccountSession.fromJson(sessionJson(id: 'ses_current')),
  );
}

Map<String, Object?> ownerProfileJson({
  String id = 'op_1',
  String accountId = 'acc_1',
  String availabilityText = 'Weeknights after 6pm and weekend mornings.',
  String preferencesText = 'Keep plans short and confirm by message first.',
  String boundariesText = 'Never share my home address without asking me.',
  String createdAt = '2026-12-29T09:00:00.000Z',
  String updatedAt = '2026-12-29T09:00:00.000Z',
}) {
  return <String, Object?>{
    'id': id,
    'accountId': accountId,
    'availabilityText': availabilityText,
    'preferencesText': preferencesText,
    'boundariesText': boundariesText,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
  };
}

Map<String, Object?> emptyOwnerProfileJson() {
  return ownerProfileJson(
    availabilityText: '',
    preferencesText: '',
    boundariesText: '',
  );
}

Widget wrapProfileWidget(
  ProfileTestHarness harness,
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
        ...profileLocalizationsDelegates,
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
Future<void> pumpProfileSurface(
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
