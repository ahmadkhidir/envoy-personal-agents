import 'dart:async';

import 'package:envoy/core/push/push.dart';

/// Deterministic Push Notification Service fake with no provider calls.
class FakePushGateway implements PushGateway {
  FakePushGateway({
    this.permission = PushPermissionStatus.notDetermined,
    this.requestedPermission = PushPermissionStatus.authorized,
    this.token = 'fcm-token-1',
  });

  PushPermissionStatus permission;
  PushPermissionStatus requestedPermission;
  String? token;
  int requestPermissionCount = 0;
  int getPermissionCount = 0;
  int getTokenCount = 0;
  int deleteTokenCount = 0;
  PushGatewayException? error;
  final StreamController<String> _tokenRefreshes =
      StreamController<String>.broadcast(sync: true);

  @override
  Future<PushPermissionStatus> getPermissionStatus() async {
    getPermissionCount++;
    final PushGatewayException? failure = error;
    if (failure != null) {
      throw failure;
    }
    return permission;
  }

  @override
  Future<PushPermissionStatus> requestPermission() async {
    requestPermissionCount++;
    final PushGatewayException? failure = error;
    if (failure != null) {
      throw failure;
    }
    permission = requestedPermission;
    return permission;
  }

  @override
  Future<String?> getRegistrationToken() async {
    getTokenCount++;
    final PushGatewayException? failure = error;
    if (failure != null) {
      throw failure;
    }
    return token;
  }

  @override
  Stream<String> get tokenRefreshes => _tokenRefreshes.stream;

  @override
  Future<void> deleteToken() async {
    deleteTokenCount++;
    token = null;
  }

  /// Test control: simulates a provider token refresh.
  void emitTokenRefresh(String nextToken) {
    token = nextToken;
    _tokenRefreshes.add(nextToken);
  }

  Future<void> dispose() => _tokenRefreshes.close();
}
