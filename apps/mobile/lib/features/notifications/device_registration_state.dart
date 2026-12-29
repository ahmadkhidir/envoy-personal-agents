/// Shared app-level state for this device's active push registration
/// (`FEAT-013`, `FEAT-014`, `C-052`, `C-053`).
///
/// Screen 12 records the active DeviceRegistration returned by C-052 so Screen
/// 13 sign-out can pass its id to C-006 `DELETE /auth/session` and revoke the
/// device push registration together with the active session.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/contracts/contracts.dart';

final activeDeviceRegistrationProvider =
    NotifierProvider<
      ActiveDeviceRegistrationController,
      DeviceRegistrationView?
    >(ActiveDeviceRegistrationController.new);

/// Holds the active push registration for this device across screens.
class ActiveDeviceRegistrationController
    extends Notifier<DeviceRegistrationView?> {
  @override
  DeviceRegistrationView? build() => null;

  /// The active registration id, or null when no device is registered.
  String? get deviceRegistrationId {
    final DeviceRegistrationView? registration = state;
    if (registration == null ||
        registration.status != DeviceRegistrationStatus.active) {
      return null;
    }
    return registration.id;
  }

  /// Records the C-052 registration, keeping only an active registration.
  void setRegistration(DeviceRegistrationView? registration) {
    final DeviceRegistrationView? next =
        registration != null &&
            registration.status == DeviceRegistrationStatus.active
        ? registration
        : null;
    if (identical(state, next)) {
      return;
    }
    state = next;
  }

  /// Clears the shared registration after sign-out or revocation.
  void clear() => setRegistration(null);
}
