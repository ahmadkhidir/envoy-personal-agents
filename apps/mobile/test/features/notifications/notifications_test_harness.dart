import 'dart:convert';

import 'package:envoy/app/app_shell_controller.dart';
import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/providers.dart';
import 'package:envoy/core/push/push.dart';
import 'package:envoy/features/notifications/notifications.dart';
import 'package:envoy/l10n/l10n.dart';
import 'package:envoy/theme/theme.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/fake_core_transport.dart';
import '../../core/platform/fake_notification_settings_gateway.dart';
import '../../core/push/fake_push_gateway.dart';

/// Records unread badge updates without booting the app shell providers.
class RecordingAppShellController extends AppShellController {
  int _unreadCount = 0;
  int unreadUpdateCalls = 0;

  @override
  int get unreadNotificationsCount => _unreadCount;

  @override
  void updateUnreadNotificationsCount(int count) {
    _unreadCount = count;
    unreadUpdateCalls++;
  }
}

/// Deterministic harness for Screen 12 controller and widget tests.
///
/// No live Core Service or Push Notification Service calls occur; every
/// contract step uses [FakeCoreTransport], [FakePushGateway], and
/// [FakeNotificationSettingsGateway]. The Core session is authenticated as
/// `acc_1`.
class NotificationsTestHarness {
  NotificationsTestHarness({
    ConnectionStatus connection = ConnectionStatus.online,
    PushPermissionStatus initialPermission = PushPermissionStatus.notDetermined,
    PushPermissionStatus requestedPermission = PushPermissionStatus.authorized,
    String? pushToken = 'fcm-token-1',
    FakeNotificationSettingsGateway? settingsGateway,
    bool withOfflineCache = true,
    InMemoryOfflineCacheStore? cacheStore,
    Platform devicePlatform = Platform.ios,
    DateTime Function()? clock,
    RecordingAppShellController? shell,
  }) : connectivity = ManualConnectivityMonitor(initial: connection),
       settings = settingsGateway ?? FakeNotificationSettingsGateway(),
       shell = shell ?? RecordingAppShellController(),
       sessionManager = CoreSessionManager(
         initialSession: notificationsSession(),
       ),
       offlineStore = cacheStore ?? InMemoryOfflineCacheStore() {
    push = FakePushGateway(
      permission: initialPermission,
      requestedPermission: requestedPermission,
      token: pushToken,
    );
    transport = FakeCoreTransport();
    client = CoreServiceClient(
      baseUri: Uri.parse('https://api.test/v1'),
      transport: transport,
      sessionManager: sessionManager,
      correlationIdGenerator: () => 'corr-notifications-test',
    );
    offlineCache = withOfflineCache ? OfflineCache(store: offlineStore) : null;
    controller = NotificationsController(
      coreClient: client,
      pushGateway: push,
      settingsGateway: settings,
      connectivityMonitor: connectivity,
      offlineCache: offlineCache,
      devicePlatform: devicePlatform,
      clock: clock,
    );
  }

  final ManualConnectivityMonitor connectivity;
  final FakeNotificationSettingsGateway settings;
  final RecordingAppShellController shell;
  final CoreSessionManager sessionManager;
  final InMemoryOfflineCacheStore offlineStore;
  late final FakePushGateway push;
  late final FakeCoreTransport transport;
  late final CoreServiceClient client;
  late final OfflineCache? offlineCache;
  late final NotificationsController controller;

  /// Enqueues C-050 and loads the first all-notifications page.
  Future<void> loadInitial({
    List<Map<String, Object?>> items = const <Map<String, Object?>>[],
    int? unreadCount,
    String? nextCursor,
  }) async {
    transport.enqueueJson(
      200,
      body: notificationPageJson(
        items: items,
        unreadCount:
            unreadCount ??
            items
                .where((Map<String, Object?> item) => item['readAt'] == null)
                .length,
        nextCursor: nextCursor,
      ),
    );
    await controller.initialize();
  }

  Future<void> dispose() async {
    controller.dispose();
    await connectivity.dispose();
    await push.dispose();
    await sessionManager.dispose();
    await client.close();
  }
}

CoreSession notificationsSession() {
  return CoreSession(
    accessToken: 'access-notifications',
    refreshToken: 'refresh-notifications',
    expiresAt: DateTime.utc(2027),
    accountSession: AccountSession.fromJson(sessionJson()),
  );
}

/// Builds a C-050 Notification fixture with optional source references.
Map<String, Object?> notificationFixture({
  String id = 'n_1',
  String kind = 'approvalRequest',
  String summary = 'Your personal agent needs approval.',
  bool read = false,
  String? actingPersonalAgentId = 'pa_1',
  String createdAt = '2026-12-30T10:00:00.000Z',
  String? friendshipId,
  String? friendThreadId,
  String? approvalRequestId = 'ar_1',
  String? connectedActionId,
  String? safetyReportId,
}) {
  return <String, Object?>{
    'id': id,
    'accountId': 'acc_1',
    'kind': kind,
    'summary': summary,
    'createdAt': createdAt,
    'actingPersonalAgentId': ?actingPersonalAgentId,
    'friendshipId': ?friendshipId,
    'friendThreadId': ?friendThreadId,
    'approvalRequestId': ?approvalRequestId,
    'connectedActionId': ?connectedActionId,
    'safetyReportId': ?safetyReportId,
    if (read) 'readAt': '2026-12-30T10:05:00.000Z',
  };
}

Map<String, Object?> notificationPageJson({
  required List<Map<String, Object?>> items,
  int unreadCount = 0,
  String? nextCursor,
}) {
  return <String, Object?>{
    'items': items,
    'unreadCount': unreadCount,
    'nextCursor': ?nextCursor,
  };
}

Map<String, Object?> deviceRegistrationFixture({
  String id = 'dev_1',
  String platform = 'ios',
  String status = 'active',
}) {
  return <String, Object?>{
    'id': id,
    'accountId': 'acc_1',
    'platform': platform,
    'status': status,
    'createdAt': '2026-12-30T10:00:00.000Z',
    'updatedAt': '2026-12-30T10:00:00.000Z',
  };
}

Map<String, Object?> notificationCoreErrorBody(int status, {String? message}) {
  return <String, Object?>{
    'code': 'request_failed',
    'message': message ?? 'failed',
  };
}

CoreHttpResponse notificationsJsonResponse(int status, Object? body) {
  return CoreHttpResponse(
    statusCode: status,
    headers: const <String, String>{'content-type': 'application/json'},
    body: jsonEncode(body),
  );
}

CoreHttpResponse notificationsNoContent() {
  return CoreHttpResponse(
    statusCode: 204,
    headers: const <String, String>{},
    body: '',
  );
}

/// Wraps a Notifications widget with Envoy theme tokens and both localization
/// catalogs so feature copy and shared widget copy resolve.
Widget wrapNotificationsWidget(
  NotificationsTestHarness harness,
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
      pushGatewayProvider.overrideWithValue(harness.push),
      connectivityMonitorProvider.overrideWithValue(harness.connectivity),
      offlineCacheProvider.overrideWithValue(harness.offlineCache),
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
        ...notificationsLocalizationsDelegates,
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
          title: context.notificationsL10n.notificationsTitle,
          selectedRoute: AppRoutes.notifications,
          onNavigate: onNavigate ?? (String _) {},
          scrollable: true,
          child: child,
        ),
      ),
    ),
  );
}

/// Sets the test surface size and pumps [widget] with a clean exception check.
Future<void> pumpNotificationsSurface(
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
