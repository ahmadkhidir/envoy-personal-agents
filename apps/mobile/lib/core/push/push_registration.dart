/// Coordinates push permission, registration token retrieval, and Core
/// Service device registration (`FEAT-013`, C-052, C-053).
///
/// The coordinator keeps the provider token out of product state once C-052
/// returns the DeviceRegistrationView, and an unavailable or denied permission
/// leaves no active registration while the in-app notification list remains
/// complete.
library;

import '../contracts/contracts.dart';
import '../network/network.dart';
import 'push_gateway.dart';

class PushRegistrationResult {
  const PushRegistrationResult({required this.permission, this.registration});

  final PushPermissionStatus permission;
  final DeviceRegistrationView? registration;

  bool get isRegistered => registration != null;
}

class PushRegistrationCoordinator {
  const PushRegistrationCoordinator({
    required this.pushGateway,
    required this.client,
  });

  final PushGateway pushGateway;
  final CoreServiceClient client;

  /// Requests permission and registers the device when allowed and a token
  /// exists. Denied permission or a missing token returns unregistered without
  /// calling C-052; provider/Core failures propagate for inline retry.
  Future<PushRegistrationResult> enableNotifications({
    required Platform platform,
  }) async {
    final PushPermissionStatus permission = await pushGateway
        .requestPermission();
    if (!permission.isAuthorized) {
      return PushRegistrationResult(permission: permission);
    }
    final String? token = await pushGateway.getRegistrationToken();
    if (token == null || token.isEmpty) {
      return PushRegistrationResult(permission: permission);
    }
    final DeviceRegistrationView registration = await client.registerDevice(
      DeviceRegistrationRequest(platform: platform, pushToken: token),
    );
    return PushRegistrationResult(
      permission: permission,
      registration: registration,
    );
  }

  /// Revokes the server registration first (C-053) so no further push is
  /// delivered, then deletes the provider token. A failed server revocation
  /// keeps the token for retry rather than dropping it locally.
  Future<void> disableNotifications(String deviceRegistrationId) async {
    await client.revokeDevice(deviceRegistrationId);
    await pushGateway.deleteToken();
  }
}
