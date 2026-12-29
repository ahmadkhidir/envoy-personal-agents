import 'dart:async';
import 'dart:convert';

import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/providers.dart';
import 'package:envoy/features/friends/connections/friends_connections.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/fake_core_transport.dart';

export '../../../core/network/fake_core_transport.dart' show errorJson;

/// Deterministic harness for Screen 4 friend connection logic and widgets.
///
/// Every Core Service exchange is answered by [transport]; no live network or
/// provider is used. The session carries `acc_1` so acting-side consent and
/// block ownership are derived from server state.
class FriendConnectionsHarness {
  FriendConnectionsHarness({
    ConnectionStatus connection = ConnectionStatus.online,
    OfflineCache? offlineCache,
    ScopedPolicyRuleLoader? scopedPolicyLoader,
    bool startSession = true,
    DateTime? now,
  }) : connectivity = ManualConnectivityMonitor(initial: connection),
       offlineCache = offlineCache {
    if (startSession) {
      sessions.establish(
        CoreSession(
          accessToken: 'access-friends',
          refreshToken: 'refresh-friends',
          expiresAt: (now ?? DateTime.utc(2026, 12, 29)).add(
            const Duration(hours: 1),
          ),
          accountSession: AccountSession(
            id: 'ses_friends',
            accountId: 'acc_1',
            deviceLabel: 'Maya iPhone',
            platform: Platform.ios,
            lastActiveAt: _sessionTime,
            status: AccountSessionStatus.active,
            createdAt: _sessionTime,
            updatedAt: _sessionTime,
          ),
        ),
      );
    }
    client = CoreServiceClient(
      baseUri: Uri.parse('https://api.test/v1'),
      transport: transport,
      sessionManager: sessions,
      correlationIdGenerator: () => 'corr-friends-test',
    );
    container = ProviderContainer(
      overrides: [
        coreSessionManagerProvider.overrideWithValue(sessions),
        coreServiceClientProvider.overrideWithValue(client),
        connectivityMonitorProvider.overrideWithValue(connectivity),
        offlineCacheProvider.overrideWithValue(offlineCache),
        friendConnectionsControllerConfigProvider.overrideWithValue((
          scopedPolicyLoader: scopedPolicyLoader,
        )),
      ],
    );
    controller = container.read(friendConnectionsControllerProvider.notifier);
  }

  static final DateTime _sessionTime = DateTime.utc(2026, 12, 29);

  final ManualConnectivityMonitor connectivity;
  final OfflineCache? offlineCache;
  final FakeCoreTransport transport = FakeCoreTransport();
  final CoreSessionManager sessions = CoreSessionManager();
  late final CoreServiceClient client;
  late final ProviderContainer container;
  late final FriendConnectionsController controller;

  /// Queues the two reads Screen 4 performs during initial load.
  void queueInitialLoad({
    List<Map<String, Object?>> friendships = const <Map<String, Object?>>[],
    List<Map<String, Object?>> friendGroups = const <Map<String, Object?>>[],
  }) {
    transport.enqueueJson(200, body: <String, Object?>{'items': friendships});
    transport.enqueueJson(200, body: <String, Object?>{'items': friendGroups});
  }

  /// Queues the two reads and initializes the controller.
  Future<void> load({
    List<Map<String, Object?>> friendships = const <Map<String, Object?>>[],
    List<Map<String, Object?>> friendGroups = const <Map<String, Object?>>[],
  }) async {
    queueInitialLoad(friendships: friendships, friendGroups: friendGroups);
    await controller.initialize();
  }

  Future<void> dispose() async {
    container.dispose();
    await connectivity.dispose();
    await sessions.dispose();
    await client.close();
  }
}

/// Handles requests dynamically when a test needs a persistent transport.
class DynamicCoreHandler {
  DynamicCoreHandler(this.onRequest);

  final Future<CoreHttpResponse> Function(CoreHttpRequest request) onRequest;

  void install(FakeCoreTransport transport) {
    transport.handler = (CoreHttpRequest request, int index) =>
        onRequest(request);
  }
}

Map<String, Object?> friendFriendshipViewJson({
  String id = 'fr_1',
  String status = 'active',
  String direction = 'sent',
  String otherAccountId = 'acc_2',
  String otherDisplayName = 'Sam',
  String accountAConsent = 'consented',
  String accountBConsent = 'consented',
  String? blockedByAccountId,
}) {
  return <String, Object?>{
    'friendship': <String, Object?>{
      'id': id,
      'accountAId': 'acc_1',
      'accountBId': otherAccountId,
      'accountAConsentStatus': accountAConsent,
      'accountBConsentStatus': accountBConsent,
      'blockedByAccountId': ?blockedByAccountId,
      'status': status,
      'createdAt': '2026-12-29T09:00:00.000Z',
      'updatedAt': '2026-12-29T09:30:00.000Z',
    },
    'otherAccount': <String, Object?>{
      'id': otherAccountId,
      'displayName': otherDisplayName,
    },
    'direction': direction,
  };
}

Map<String, Object?> receivedPendingView({
  String id = 'fr_received',
  String name = 'Sam',
  String accountId = 'acc_2',
}) {
  return friendFriendshipViewJson(
    id: id,
    status: 'pending',
    direction: 'received',
    otherAccountId: accountId,
    otherDisplayName: name,
    accountAConsent: 'pending',
    accountBConsent: 'consented',
  );
}

Map<String, Object?> sentPendingView({
  String id = 'fr_sent',
  String name = 'Jordan',
  String accountId = 'acc_3',
}) {
  return friendFriendshipViewJson(
    id: id,
    status: 'pending',
    direction: 'sent',
    otherAccountId: accountId,
    otherDisplayName: name,
    accountAConsent: 'consented',
    accountBConsent: 'pending',
  );
}

Map<String, Object?> activeFriendView({
  String id = 'fr_active',
  String name = 'Alex',
  String accountId = 'acc_4',
}) {
  return friendFriendshipViewJson(
    id: id,
    status: 'active',
    direction: 'sent',
    otherAccountId: accountId,
    otherDisplayName: name,
  );
}

Map<String, Object?> blockedView({
  String id = 'fr_blocked',
  String name = 'Riley',
  String accountId = 'acc_5',
  String blockedBy = 'acc_1',
}) {
  return friendFriendshipViewJson(
    id: id,
    status: 'blocked',
    direction: 'sent',
    otherAccountId: accountId,
    otherDisplayName: name,
    blockedByAccountId: blockedBy,
  );
}

Map<String, Object?> withdrawnView({
  String id = 'fr_withdrawn',
  String name = 'Taylor',
  String accountId = 'acc_6',
}) {
  return friendFriendshipViewJson(
    id: id,
    status: 'withdrawn',
    direction: 'sent',
    otherAccountId: accountId,
    otherDisplayName: name,
    accountAConsent: 'withdrawn',
    accountBConsent: 'consented',
  );
}

Map<String, Object?> friendGroupViewJson({
  String id = 'fg_1',
  String name = 'Weekend crew',
  List<({String accountId, String displayName})> members =
      const <({String accountId, String displayName})>[],
}) {
  return <String, Object?>{
    'friendGroup': <String, Object?>{
      'id': id,
      'ownerAccountId': 'acc_1',
      'name': name,
      'createdAt': '2026-12-29T09:00:00.000Z',
      'updatedAt': '2026-12-29T09:00:00.000Z',
    },
    'members': <Object?>[
      for (var index = 0; index < members.length; index++)
        <String, Object?>{
          'membership': <String, Object?>{
            'id': 'fgm_${id}_$index',
            'friendGroupId': id,
            'memberAccountId': members[index].accountId,
            'createdAt': '2026-12-29T09:00:00.000Z',
          },
          'member': <String, Object?>{
            'id': members[index].accountId,
            'displayName': members[index].displayName,
          },
        },
    ],
  };
}

Map<String, Object?> safetyReportResponseJson({
  String id = 'sr_1',
  String? reasonCode = 'spam',
}) {
  return <String, Object?>{
    'id': id,
    'reporterAccountId': 'acc_1',
    'reportedAccountId': 'acc_2',
    'reportedFriendshipId': 'fr_1',
    'reasonCode': ?reasonCode,
    'status': 'open',
    'createdAt': '2026-12-29T10:00:00.000Z',
  };
}

Map<String, Object?> requestBodyJson(CoreHttpRequest request) {
  return Map<String, Object?>.from(jsonDecode(request.body!) as Map);
}

CoreHttpResponse jsonResponse(
  int statusCode,
  Object? body, {
  Map<String, String> headers = const <String, String>{},
}) {
  return CoreHttpResponse(
    statusCode: statusCode,
    headers: headers,
    body: body == null ? '' : jsonEncode(body),
  );
}

CoreHttpResponse apiErrorResponse(int statusCode, String message) {
  return jsonResponse(statusCode, errorJson(message: message));
}
