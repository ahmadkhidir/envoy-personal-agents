import 'dart:convert';

import 'package:envoy/core/contracts/contracts.dart' show Platform;
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/providers.dart';
import 'package:envoy/features/notifications/notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/fake_core_transport.dart';
import '../../core/push/fake_push_gateway.dart';

/// Deterministic notification fixture validating against
/// `docs/Envoy/schema.md` Notification and C-050/C-051.
Map<String, Object?> notificationFixtureJson({
  String id = 'n_1',
  String kind = 'approvalRequest',
  String summary = 'Your personal agent needs approval.',
  String? actingPersonalAgentId = 'pa_1',
  String? friendshipId,
  String? friendThreadId,
  String? approvalRequestId = 'ar_1',
  String? connectedActionId,
  String? safetyReportId,
  bool read = false,
  String? readAt,
  String createdAt = '2026-12-29T09:30:00.000Z',
}) {
  return <String, Object?>{
    'id': id,
    'accountId': 'acc_1',
    'kind': kind,
    'summary': summary,
    'actingPersonalAgentId': ?actingPersonalAgentId,
    'friendshipId': ?friendshipId,
    'friendThreadId': ?friendThreadId,
    'approvalRequestId': ?approvalRequestId,
    'connectedActionId': ?connectedActionId,
    'safetyReportId': ?safetyReportId,
    if (read) 'readAt': readAt ?? '2026-12-29T10:00:00.000Z',
    'createdAt': createdAt,
  };
}

Map<String, Object?> notificationPageJson({
  required List<Map<String, Object?>> items,
  required int unreadCount,
  String? nextCursor,
}) {
  return <String, Object?>{
    'items': items,
    'unreadCount': unreadCount,
    'nextCursor': ?nextCursor,
  };
}

Map<String, Object?> deviceRegistrationJson({
  String id = 'dr_1',
  String platform = 'ios',
  String status = 'active',
}) {
  return <String, Object?>{
    'id': id,
    'accountId': 'acc_1',
    'platform': platform,
    'status': status,
    'createdAt': '2026-12-29T09:00:00.000Z',
    'updatedAt': '2026-12-29T09:00:00.000Z',
  };
}

CoreHttpResponse jsonResponse(int statusCode, Object body) {
  return CoreHttpResponse(
    statusCode: statusCode,
    headers: const <String, String>{'content-type': 'application/json'},
    body: jsonEncode(body),
  );
}

CoreHttpResponse notificationPageResponse({
  required List<Map<String, Object?>> items,
  required int unreadCount,
  String? nextCursor,
}) {
  return jsonResponse(
    200,
    notificationPageJson(
      items: items,
      unreadCount: unreadCount,
      nextCursor: nextCursor,
    ),
  );
}

CoreHttpResponse noContentResponse() {
  return CoreHttpResponse(statusCode: 204);
}

/// Deterministic harness for Screen 12 controller and widget tests.
///
/// No live provider or Core Service calls are made; [transport] answers queued
/// C-050, C-051, C-052, and C-053 responses and [push] answers the Push
/// Notification Service boundary with no provider token leaving the app.
class NotificationsHarness {
  NotificationsHarness({
    ConnectionStatus connection = ConnectionStatus.online,
    FakePushGateway? push,
    OfflineCache? cache,
    int pageSize = 20,
    DateTime? clock,
  }) : push = push ?? FakePushGateway(),
       connectivity = ManualConnectivityMonitor(initial: connection),
       cache = cache,
       now = clock ?? DateTime.utc(2026, 12, 29, 12) {
    transport = FakeCoreTransport();
    sessions.establish(
      CoreSession(
        accessToken: 'access-1',
        refreshToken: 'refresh-1',
        expiresAt: now.add(const Duration(hours: 1)),
      ),
    );
    client = CoreServiceClient(
      baseUri: Uri.parse('https://api.test/v1'),
      transport: transport,
      sessionManager: sessions,
      correlationIdGenerator: () => 'corr-notifications-test',
    );
    container = ProviderContainer(
      overrides: [
        pushGatewayProvider.overrideWithValue(this.push),
        connectivityMonitorProvider.overrideWithValue(connectivity),
        coreSessionManagerProvider.overrideWithValue(sessions),
        coreServiceClientProvider.overrideWithValue(client),
        offlineCacheProvider.overrideWithValue(cache),
        notificationsControllerConfigProvider.overrideWithValue((
          platform: Platform.ios,
          onUnreadCountChanged: (int count) => unreadCounts.add(count),
          pageSize: pageSize,
          now: () => now,
        )),
      ],
    );
    controller = container.read(notificationsControllerProvider.notifier);
  }

  final FakePushGateway push;
  final ManualConnectivityMonitor connectivity;
  final OfflineCache? cache;
  final CoreSessionManager sessions = CoreSessionManager();
  final List<int> unreadCounts = <int>[];
  DateTime now;
  late final FakeCoreTransport transport;
  late final CoreServiceClient client;
  late final ProviderContainer container;
  late final NotificationsController controller;

  Future<void> settle() async {
    for (var index = 0; index < 8; index++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<void> dispose() async {
    container.dispose();
    await push.dispose();
    await connectivity.dispose();
    await sessions.dispose();
    await client.close();
  }
}
