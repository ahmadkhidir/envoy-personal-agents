import 'dart:async';
import 'dart:convert';

import 'package:envoy/app/app_shell_controller.dart';
import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/providers.dart';
import 'package:envoy/features/approvals/approvals.dart';
import 'package:envoy/l10n/l10n.dart';
import 'package:envoy/theme/theme.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/fake_core_transport.dart';

/// Records pending-approval badge updates without booting the app shell.
class RecordingAppShellController extends AppShellController {
  int _pendingCount = 0;
  int pendingUpdateCalls = 0;

  @override
  int get pendingApprovalsCount => _pendingCount;

  @override
  void updatePendingApprovalsCount(int count) {
    _pendingCount = count;
    pendingUpdateCalls++;
  }
}

/// Deterministic harness for Screen 8 controller and widget tests.
///
/// No live Core Service calls occur; every contract step uses
/// [FakeCoreTransport]. The Core session is authenticated as `acc_1`.
class ApprovalsTestHarness {
  ApprovalsTestHarness({
    ConnectionStatus connection = ConnectionStatus.online,
    bool withOfflineCache = true,
    InMemoryOfflineCacheStore? cacheStore,
    RecordingAppShellController? shell,
  }) : connectivity = ManualConnectivityMonitor(initial: connection),
       shell = shell ?? RecordingAppShellController(),
       sessionManager = CoreSessionManager(initialSession: approvalsSession()),
       offlineStore = cacheStore ?? InMemoryOfflineCacheStore() {
    transport = FakeCoreTransport();
    client = CoreServiceClient(
      baseUri: Uri.parse('https://api.test/v1'),
      transport: transport,
      sessionManager: sessionManager,
      correlationIdGenerator: () => 'corr-approvals-test',
    );
    offlineCache = withOfflineCache ? OfflineCache(store: offlineStore) : null;
    controller = ApprovalsController(
      coreClient: client,
      connectivityMonitor: connectivity,
      offlineCache: offlineCache,
    );
  }

  final ManualConnectivityMonitor connectivity;
  final RecordingAppShellController shell;
  final CoreSessionManager sessionManager;
  final InMemoryOfflineCacheStore offlineStore;
  late final FakeCoreTransport transport;
  late final CoreServiceClient client;
  late final OfflineCache? offlineCache;
  late final ApprovalsController controller;

  /// Enqueues C-045 and loads the approval request list.
  Future<void> loadInitial({
    List<Map<String, Object?>> items = const <Map<String, Object?>>[],
    int? pendingCount,
  }) async {
    transport.enqueueJson(
      200,
      body: approvalPageJson(
        items: items,
        pendingCount:
            pendingCount ??
            items
                .where(
                  (Map<String, Object?> item) =>
                      (item['approvalRequest']
                              as Map<String, Object?>?)?['status'] ==
                          null ||
                      (item['approvalRequest']
                              as Map<String, Object?>?)?['status'] ==
                          'pending',
                )
                .length,
      ),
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

CoreSession approvalsSession() {
  return CoreSession(
    accessToken: 'access-approvals',
    refreshToken: 'refresh-approvals',
    expiresAt: DateTime.utc(2027),
    accountSession: AccountSession.fromJson(sessionJson()),
  );
}

/// A pending approval request view fixture with the owner session source.
Map<String, Object?> pendingApprovalView({
  String id = 'ar_1',
  String summary = 'Buy two concert tickets.',
  String counterparty = 'Ticket seller',
  int? amountMinor = 12000,
  String? amountCurrency = 'USD',
  String? approvalReason = 'overSpendLimit',
  String? ownerSessionId = 'os_1',
  String? friendThreadId,
  bool sourceAvailable = true,
  String status = 'pending',
  String? decidedAt,
  Map<String, Object?>? connectedAction,
  String requesterName = 'Maya',
}) {
  return approvalRequestViewJson(
    approvalRequest: approvalRequestJson(
      id: id,
      actionSummary: summary,
      counterpartyLabel: counterparty,
      amountMinor: amountMinor,
      amountCurrency: amountMinor == null ? null : amountCurrency,
      approvalReason: approvalReason,
      status: status,
      decidedAt: decidedAt,
      ownerSessionId: ownerSessionId,
      friendThreadId: friendThreadId,
    ),
    requester: personalAgentActorJson(
      personalAgentId: 'pa_1',
      accountId: 'acc_1',
      ownerDisplayName: requesterName,
    ),
    sourceAvailable: sourceAvailable,
    connectedAction: connectedAction,
  );
}

/// Decision result fixture confirming approve or deny.
Map<String, Object?> decisionResultFor({
  required String decision,
  String id = 'ar_1',
  String summary = 'Buy two concert tickets.',
  String counterparty = 'Ticket seller',
  String? ownerSessionId = 'os_1',
  String? friendThreadId,
  Map<String, Object?>? connectedAction,
}) {
  final bool approved = decision == 'approve';
  return <String, Object?>{
    'approvalRequest': approvalRequestJson(
      id: id,
      actionSummary: summary,
      counterpartyLabel: counterparty,
      ownerSessionId: ownerSessionId,
      friendThreadId: friendThreadId,
      status: approved ? 'approved' : 'denied',
      decidedAt: '2026-12-29T09:10:00.000Z',
    ),
    'connectedAction': ?connectedAction,
  };
}

CoreHttpResponse approvalsJsonResponse(int status, Object? body) {
  return CoreHttpResponse(
    statusCode: status,
    headers: const <String, String>{'content-type': 'application/json'},
    body: jsonEncode(body),
  );
}

/// Wraps an Approvals widget with Envoy theme tokens and localization
/// catalogs so feature copy and shared widget copy resolve.
Widget wrapApprovalsWidget(
  ApprovalsTestHarness harness,
  Widget child, {
  Key? appKey,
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
      activeAppShellControllerProvider.overrideWithValue(harness.shell),
    ],
    child: MaterialApp(
      key: appKey,
      debugShowCheckedModeBanner: false,
      theme: EnvoyTheme.light(),
      darkTheme: EnvoyTheme.dark(),
      themeMode: themeMode,
      locale: locale,
      supportedLocales: envoySupportedLocales,
      localizationsDelegates: <LocalizationsDelegate<dynamic>>[
        ...envoyLocalizationsDelegates,
        ...approvalsLocalizationsDelegates,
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
          title: context.approvalsL10n.approvalsTitle,
          selectedRoute: AppRoutes.approvals,
          onNavigate: onNavigate ?? (String _) {},
          scrollable: true,
          child: child,
        ),
      ),
    ),
  );
}

/// Sets the test surface size and pumps [widget] with a clean exception check.
Future<void> pumpApprovalsSurface(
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

/// Completes no future; used to hold a loading response in widget tests.
Future<CoreHttpResponse> hangResponse(CoreHttpRequest request, int index) {
  return Completer<CoreHttpResponse>().future;
}
