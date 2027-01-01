import 'dart:convert';

import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/providers.dart';
import 'package:envoy/features/friends/friends.dart';
import 'package:envoy/l10n/l10n.dart';
import 'package:envoy/theme/theme.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/fake_core_transport.dart';

/// Deterministic harness for Screen 4 controller and widget tests.
///
/// No live Core Service calls occur; every contract step uses
/// [FakeCoreTransport]. The Core session is authenticated as `acc_1` so
/// C-019 through C-024 and C-054 requests carry the bearer token.
class FriendsTestHarness {
  FriendsTestHarness({
    ConnectionStatus connection = ConnectionStatus.online,
    bool withOfflineCache = true,
    InMemoryOfflineCacheStore? cacheStore,
  }) : connectivity = ManualConnectivityMonitor(initial: connection),
       sessionManager = CoreSessionManager(initialSession: friendsSession()),
       offlineStore = cacheStore ?? InMemoryOfflineCacheStore() {
    transport = FakeCoreTransport();
    client = CoreServiceClient(
      baseUri: Uri.parse('https://api.test/v1'),
      transport: transport,
      sessionManager: sessionManager,
      correlationIdGenerator: () => 'corr-friends-test',
    );
    offlineCache = withOfflineCache ? OfflineCache(store: offlineStore) : null;
    controller = FriendConnectionsController(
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
  late final FriendConnectionsController controller;

  /// Enqueues C-019 and C-023 responses and loads them through `initialize`.
  Future<void> loadInitial({
    List<Map<String, Object?>> friendships = const <Map<String, Object?>>[],
    List<Map<String, Object?>> groups = const <Map<String, Object?>>[],
  }) async {
    transport.enqueueJson(200, body: <String, Object?>{'items': friendships});
    transport.enqueueJson(200, body: <String, Object?>{'items': groups});
    await controller.initialize();
  }

  Future<void> dispose() async {
    controller.dispose();
    await connectivity.dispose();
    await sessionManager.dispose();
    await client.close();
  }
}

CoreSession friendsSession() {
  return CoreSession(
    accessToken: 'access-friends',
    refreshToken: 'refresh-friends',
    expiresAt: DateTime.utc(2027),
    accountSession: AccountSession.fromJson(sessionJson()),
  );
}

/// Builds a C-019 FriendshipView fixture with realistic per-side consent.
///
/// The harness session is `acc_1` (`accountAId` when sent or active).
Map<String, Object?> friendshipViewFixture({
  String id = 'fr_active',
  String displayName = 'Sam',
  String otherId = 'acc_2',
  String direction = 'sent',
  String status = 'active',
  String accountAId = 'acc_1',
  String accountBId = 'acc_2',
  String aConsent = 'consented',
  String bConsent = 'consented',
  String? blockedBy,
}) {
  return <String, Object?>{
    'friendship': <String, Object?>{
      'id': id,
      'accountAId': accountAId,
      'accountBId': accountBId,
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
    'direction': direction,
  };
}

Map<String, Object?> sentPendingFixture({
  String id = 'fr_sent',
  String displayName = 'Sam',
  String otherId = 'acc_2',
}) {
  return friendshipViewFixture(
    id: id,
    displayName: displayName,
    otherId: otherId,
    direction: 'sent',
    status: 'pending',
    aConsent: 'consented',
    bConsent: 'pending',
  );
}

Map<String, Object?> receivedPendingFixture({
  String id = 'fr_received',
  String displayName = 'Riley',
  String otherId = 'acc_2',
}) {
  return friendshipViewFixture(
    id: id,
    displayName: displayName,
    otherId: otherId,
    direction: 'received',
    status: 'pending',
    accountAId: otherId,
    accountBId: 'acc_1',
    aConsent: 'consented',
    bConsent: 'pending',
  );
}

Map<String, Object?> blockedByMeFixture({
  String id = 'fr_blocked',
  String displayName = 'Morgan',
  String otherId = 'acc_3',
}) {
  return friendshipViewFixture(
    id: id,
    displayName: displayName,
    otherId: otherId,
    accountAId: 'acc_1',
    accountBId: otherId,
    direction: 'sent',
    status: 'blocked',
    aConsent: 'withdrawn',
    bConsent: 'consented',
    blockedBy: 'acc_1',
  );
}

Map<String, Object?> blockedByOtherFixture({
  String id = 'fr_blocked_other',
  String displayName = 'Casey',
  String otherId = 'acc_4',
}) {
  return friendshipViewFixture(
    id: id,
    displayName: displayName,
    otherId: otherId,
    accountAId: 'acc_1',
    accountBId: otherId,
    direction: 'sent',
    status: 'blocked',
    aConsent: 'consented',
    bConsent: 'withdrawn',
    blockedBy: otherId,
  );
}

/// Builds a C-023/C-024 FriendGroupView fixture.
Map<String, Object?> friendGroupViewFixture({
  String id = 'fg_1',
  String name = 'Weekend crew',
  String ownerAccountId = 'acc_1',
  List<({String id, String displayName})> members =
      const <({String id, String displayName})>[
        (id: 'acc_2', displayName: 'Sam'),
      ],
}) {
  return <String, Object?>{
    'friendGroup': <String, Object?>{
      'id': id,
      'ownerAccountId': ownerAccountId,
      'name': name,
      'createdAt': '2026-12-29T09:00:00.000Z',
      'updatedAt': '2026-12-29T09:00:00.000Z',
    },
    'members': <Map<String, Object?>>[
      for (var index = 0; index < members.length; index++)
        <String, Object?>{
          'membership': <String, Object?>{
            'id': 'fgm_${id}_$index',
            'friendGroupId': id,
            'memberAccountId': members[index].id,
            'createdAt': '2026-12-29T09:00:00.000Z',
          },
          'member': <String, Object?>{
            'id': members[index].id,
            'displayName': members[index].displayName,
          },
        },
    ],
  };
}

CoreHttpResponse friendshipsJsonResponse(int status, Object? body) {
  return CoreHttpResponse(
    statusCode: status,
    headers: const <String, String>{'content-type': 'application/json'},
    body: jsonEncode(body),
  );
}

Map<String, Object?> friendsCoreErrorBody(int status, {String? message}) {
  return <String, Object?>{
    'code': 'request_failed',
    'message': message ?? 'failed',
  };
}

/// Wraps a Friends widget with Envoy theme tokens and both localization
/// catalogs so feature copy and shared widget copy resolve.
Widget wrapFriendsWidget(
  FriendsTestHarness harness,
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
        ...friendsLocalizationsDelegates,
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
          title: context.friendsL10n.friendsTitle,
          selectedRoute: AppRoutes.friendConnections,
          onNavigate: onNavigate ?? (String _) {},
          scrollable: true,
          child: child,
        ),
      ),
    ),
  );
}

/// Sets the test surface size and pumps [widget] with a clean exception check.
Future<void> pumpFriendsSurface(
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
