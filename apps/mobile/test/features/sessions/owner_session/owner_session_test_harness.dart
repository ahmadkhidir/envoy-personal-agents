import 'dart:convert';

import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/providers.dart';
import 'package:envoy/features/sessions/owner_session/owner_session.dart';
import 'package:envoy/l10n/l10n.dart';
import 'package:envoy/theme/theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/fake_core_transport.dart';

/// Deterministic harness for Screen 3 `/sessions/:id` controller and widget
/// tests (`FEAT-003`, `FEAT-010`, `C-026`, `C-027`, `C-043`).
///
/// No live Core Service calls occur; every contract step uses
/// [FakeCoreTransport]. The Core session is authenticated as `acc_1` so
/// C-026, C-027, and C-043 requests carry the bearer token.
class OwnerSessionTestHarness {
  OwnerSessionTestHarness({
    ConnectionStatus connection = ConnectionStatus.online,
    InMemoryOfflineCacheStore? cacheStore,
    this.sessionId = 'os_1',
    bool withOfflineCache = true,
  }) : connectivity = ManualConnectivityMonitor(initial: connection),
       sessionManager = CoreSessionManager(
         initialSession: ownerSessionTestSession(),
       ),
       offlineStore = cacheStore ?? InMemoryOfflineCacheStore() {
    transport = FakeCoreTransport();
    client = CoreServiceClient(
      baseUri: Uri.parse('https://api.test/v1'),
      transport: transport,
      sessionManager: sessionManager,
      correlationIdGenerator: () => 'corr-owner-session-test',
    );
    offlineCache = withOfflineCache ? OfflineCache(store: offlineStore) : null;
    controller = OwnerSessionController(
      coreClient: client,
      sessionId: sessionId,
      connectivityMonitor: connectivity,
      offlineCache: offlineCache,
    );
  }

  final String sessionId;
  final ManualConnectivityMonitor connectivity;
  final CoreSessionManager sessionManager;
  final InMemoryOfflineCacheStore offlineStore;
  late final FakeCoreTransport transport;
  late final CoreServiceClient client;
  late final OfflineCache? offlineCache;
  late final OwnerSessionController controller;

  /// Enqueues C-026 and C-027 responses and loads them through `initialize`.
  Future<void> loadInitial({
    Map<String, Object?>? session,
    List<Map<String, Object?>> messages = const <Map<String, Object?>>[],
  }) async {
    transport.enqueueJson(
      200,
      body: session ?? ownerSessionJson(id: sessionId),
    );
    transport.enqueueJson(200, body: <String, Object?>{'items': messages});
    await controller.initialize();
  }

  /// Submits a turn that returns a remembered-detail proposal via C-027.
  Future<void> showMemoryProposal({
    String label = 'Dinner preference',
    String detailText = 'Prefers vegetarian restaurants.',
    String turnBody = 'Remember this',
  }) async {
    controller.updateComposerDraft(turnBody);
    transport.enqueueJson(
      201,
      body: sessionTurnResultJson(
        ownerSessionId: sessionId,
        ownerMessage: sessionMessageJson(
          id: 'sm_turn_owner',
          ownerSessionId: sessionId,
          body: turnBody,
        ),
        agentMessage: sessionMessageJson(
          id: 'sm_turn_agent',
          ownerSessionId: sessionId,
          senderKind: 'personalAgent',
          senderAccountId: 'acc_1',
          senderPersonalAgentId: 'pa_1',
          body: 'I will remember that if you confirm it.',
        ),
        memoryProposal: memoryProposalJson(
          label: label,
          detailText: detailText,
        ),
      ),
    );
    // C-026 refresh issued after the completed C-027 turn.
    transport.enqueueJson(200, body: ownerSessionJson(id: sessionId));
    await controller.submitTurn();
  }

  Future<void> dispose() async {
    controller.dispose();
    await connectivity.dispose();
    await sessionManager.dispose();
    await client.close();
  }
}

CoreSession ownerSessionTestSession() {
  return CoreSession(
    accessToken: 'access-owner-session',
    refreshToken: 'refresh-owner-session',
    expiresAt: DateTime.utc(2027),
    accountSession: AccountSession.fromJson(sessionJson()),
  );
}

CoreHttpResponse ownerSessionJsonResponse(int status, Object? body) {
  return CoreHttpResponse(
    statusCode: status,
    headers: const <String, String>{'content-type': 'application/json'},
    body: jsonEncode(body),
  );
}

/// Wraps an Owner Session widget with Envoy theme tokens and both localization
/// catalogs so feature copy and shared widget copy resolve.
Widget wrapOwnerSessionWidget(
  OwnerSessionTestHarness harness,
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
        ...ownerSessionLocalizationsDelegates,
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

/// Sets the test surface size and pumps [widget] with frames settled enough
/// for async loads without waiting on looping progress indicators.
Future<void> pumpOwnerSessionSurface(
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
