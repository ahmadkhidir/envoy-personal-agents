import 'dart:convert';

import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/providers.dart';
import 'package:envoy/features/agent_controls/agent_controls.dart';
import 'package:envoy/l10n/l10n.dart';
import 'package:envoy/theme/theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/fake_core_transport.dart';

/// Deterministic harness for Screen 6 Agent Controls controller and widget
/// tests (`FEAT-006`, `C-035`–`C-038`, `C-011`, `C-019`, `C-023`).
///
/// No live Core Service calls occur; every contract step uses
/// [FakeCoreTransport]. The Core session is authenticated as `acc_1` so all
/// requests carry the bearer token and correlation id.
class AgentControlsTestHarness {
  AgentControlsTestHarness({
    ConnectionStatus connection = ConnectionStatus.online,
    bool withOfflineCache = true,
    InMemoryOfflineCacheStore? cacheStore,
  }) : connectivity = ManualConnectivityMonitor(initial: connection),
       sessionManager = CoreSessionManager(
         initialSession: agentControlsSession(),
       ),
       offlineStore = cacheStore ?? InMemoryOfflineCacheStore() {
    transport = FakeCoreTransport();
    client = CoreServiceClient(
      baseUri: Uri.parse('https://api.test/v1'),
      transport: transport,
      sessionManager: sessionManager,
      correlationIdGenerator: () => 'corr-agent-controls-test',
    );
    offlineCache = withOfflineCache ? OfflineCache(store: offlineStore) : null;
    controller = AgentControlsController(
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
  late final AgentControlsController controller;

  /// Enqueues C-035, C-038, C-011, C-019, and C-023 responses in controller
  /// read order and loads them through `initialize`.
  Future<void> loadInitial({
    List<Map<String, Object?>> rules = const <Map<String, Object?>>[],
    Map<String, Object?>? responseDesign,
    Map<String, Object?>? account,
    List<Map<String, Object?>> friendships = const <Map<String, Object?>>[],
    List<Map<String, Object?>> groups = const <Map<String, Object?>>[],
  }) async {
    enqueueInitial(
      rules: rules,
      responseDesign: responseDesign,
      account: account,
      friendships: friendships,
      groups: groups,
    );
    await controller.initialize();
  }

  /// Enqueues the five read responses for a fresh or retried load.
  void enqueueInitial({
    List<Map<String, Object?>> rules = const <Map<String, Object?>>[],
    Map<String, Object?>? responseDesign,
    Map<String, Object?>? account,
    List<Map<String, Object?>> friendships = const <Map<String, Object?>>[],
    List<Map<String, Object?>> groups = const <Map<String, Object?>>[],
  }) {
    transport.enqueueJson(200, body: <String, Object?>{'items': rules});
    transport.enqueueJson(
      200,
      body: responseDesign ?? responseDesignJson(instructionText: ''),
    );
    transport.enqueueJson(200, body: account ?? accountJson());
    transport.enqueueJson(200, body: <String, Object?>{'items': friendships});
    transport.enqueueJson(200, body: <String, Object?>{'items': groups});
  }

  Future<void> dispose() async {
    controller.dispose();
    await connectivity.dispose();
    await sessionManager.dispose();
    await client.close();
  }
}

CoreSession agentControlsSession() {
  return CoreSession(
    accessToken: 'access-agent-controls',
    refreshToken: 'refresh-agent-controls',
    expiresAt: DateTime.utc(2027),
    accountSession: AccountSession.fromJson(sessionJson()),
  );
}

/// Builds a C-019 FriendshipView fixture used to populate friend scope
/// pickers (`C-019` existing friend read).
Map<String, Object?> agentControlsFriendViewFixture({
  String id = 'fr_active',
  String displayName = 'Zoe',
  String otherId = 'acc_2',
  String direction = 'sent',
  String status = 'active',
  String accountAId = 'acc_1',
  String accountBId = 'acc_2',
  String aConsent = 'consented',
  String bConsent = 'consented',
}) {
  return <String, Object?>{
    'friendship': <String, Object?>{
      'id': id,
      'accountAId': accountAId,
      'accountBId': accountBId,
      'accountAConsentStatus': aConsent,
      'accountBConsentStatus': bConsent,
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

/// Builds a C-023 FriendGroupView fixture used by scope pickers and rule
/// naming (`C-023`).
Map<String, Object?> agentControlsFriendGroupFixture({
  String id = 'fg_1',
  String name = 'Weekend crew',
  String ownerAccountId = 'acc_1',
  List<({String id, String displayName})> members =
      const <({String id, String displayName})>[
        (id: 'acc_2', displayName: 'Zoe'),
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

/// Builds a C-036 conflict pair between one broader and one narrower rule.
Map<String, Object?> agentControlsConflictFixture({
  String broaderId = 'pr_broader',
  String narrowerId = 'pr_narrower',
  String actionCategory = 'messaging',
  String broaderScopeType = 'allFriends',
  String narrowerScopeType = 'friendGroup',
  String? narrowerScopeFriendGroupId = 'fg_1',
  String broaderEffect = 'allow',
  String narrowerEffect = 'deny',
}) {
  return <String, Object?>{
    'broaderRule': policyRuleJson(
      id: broaderId,
      actionCategory: actionCategory,
      scopeType: broaderScopeType,
      effect: broaderEffect,
    ),
    'narrowerRule': policyRuleJson(
      id: narrowerId,
      actionCategory: actionCategory,
      scopeType: narrowerScopeType,
      scopeFriendGroupId: narrowerScopeFriendGroupId,
      effect: narrowerEffect,
    ),
  };
}

CoreHttpResponse agentControlsNoContent() {
  return CoreHttpResponse(
    statusCode: 204,
    headers: <String, String>{},
    body: '',
  );
}

CoreHttpResponse agentControlsJsonResponse(int status, Object? body) {
  return CoreHttpResponse(
    statusCode: status,
    headers: const <String, String>{'content-type': 'application/json'},
    body: jsonEncode(body),
  );
}

/// Wraps an Agent Controls widget with Envoy theme tokens and both shared and
/// feature localization catalogs.
Widget wrapAgentControlsWidget(
  AgentControlsTestHarness harness,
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
        ...agentControlsLocalizationsDelegates,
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
Future<void> pumpAgentControlsSurface(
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
