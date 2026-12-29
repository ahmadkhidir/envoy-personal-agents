/// Resolves a Notification's related record ids to its declared source screen
/// (`docs/Envoy/screens/12-notifications.md`, `docs/Envoy/user-flow.md` Flow
/// 5, `docs/Envoy/features/FEAT-013.md`; C-050, C-051).
///
/// The Core Service clears a related id when its source record is deleted, so
/// an otherwise valid notification with no id for its kind opens the list with
/// the source-unavailable message instead of a broken destination. A system
/// notification has no source record and always opens Settings.
library;

import '../../../app/app_routes.dart';
import '../../../core/contracts/contracts.dart';

/// Destinations a notification row can open (`docs/Envoy/screens.md`
/// § Navigation Map: Screen 12 exit points).
enum NotificationSourceKind {
  friendConnections,
  friendThread,
  approvals,
  actionLog,
  safetyHelp,
  settings,
}

/// A resolved source screen and its concrete route.
class NotificationDestination {
  const NotificationDestination({
    required this.kind,
    required this.route,
    this.recordId,
  });

  final NotificationSourceKind kind;
  final String route;
  final String? recordId;
}

/// Whether a notification still has an available source destination.
class NotificationSourceResolution {
  const NotificationSourceResolution._(this.destination);

  const NotificationSourceResolution.available(
    NotificationDestination destination,
  ) : this._(destination);

  const NotificationSourceResolution.unavailable() : this._(null);

  final NotificationDestination? destination;

  bool get isAvailable => destination != null;
}

/// Resolves the source destination for [notification] from its kind and
/// related record identifiers.
NotificationSourceResolution resolveNotificationDestination(
  Notification notification,
) {
  switch (notification.kind) {
    case NotificationKind.system:
      return const NotificationSourceResolution.available(
        NotificationDestination(
          kind: NotificationSourceKind.settings,
          route: AppRoutes.settings,
        ),
      );
    case NotificationKind.friendInvitation:
    case NotificationKind.joinRequest:
      final String? friendshipId = notification.friendshipId;
      if (friendshipId == null || friendshipId.isEmpty) {
        return const NotificationSourceResolution.unavailable();
      }
      return NotificationSourceResolution.available(
        NotificationDestination(
          kind: NotificationSourceKind.friendConnections,
          route: AppRoutes.friendConnections,
          recordId: friendshipId,
        ),
      );
    case NotificationKind.negotiationOutcome:
      final String? friendThreadId = notification.friendThreadId;
      if (friendThreadId == null || friendThreadId.isEmpty) {
        return const NotificationSourceResolution.unavailable();
      }
      return NotificationSourceResolution.available(
        NotificationDestination(
          kind: NotificationSourceKind.friendThread,
          route: AppRoutes.friendThread(friendThreadId),
          recordId: friendThreadId,
        ),
      );
    case NotificationKind.approvalRequest:
      final String? approvalRequestId = notification.approvalRequestId;
      if (approvalRequestId == null || approvalRequestId.isEmpty) {
        return const NotificationSourceResolution.unavailable();
      }
      return NotificationSourceResolution.available(
        NotificationDestination(
          kind: NotificationSourceKind.approvals,
          route: AppRoutes.approvals,
          recordId: approvalRequestId,
        ),
      );
    case NotificationKind.actionResult:
      final String? connectedActionId = notification.connectedActionId;
      if (connectedActionId == null || connectedActionId.isEmpty) {
        return const NotificationSourceResolution.unavailable();
      }
      return NotificationSourceResolution.available(
        NotificationDestination(
          kind: NotificationSourceKind.actionLog,
          route: AppRoutes.actionLog,
          recordId: connectedActionId,
        ),
      );
    case NotificationKind.safety:
      final String? safetyReportId = notification.safetyReportId;
      if (safetyReportId != null && safetyReportId.isNotEmpty) {
        return NotificationSourceResolution.available(
          NotificationDestination(
            kind: NotificationSourceKind.safetyHelp,
            route: AppRoutes.safetyHelp,
            recordId: safetyReportId,
          ),
        );
      }
      final String? friendshipId = notification.friendshipId;
      if (friendshipId != null && friendshipId.isNotEmpty) {
        return NotificationSourceResolution.available(
          NotificationDestination(
            kind: NotificationSourceKind.friendConnections,
            route: AppRoutes.friendConnections,
            recordId: friendshipId,
          ),
        );
      }
      return const NotificationSourceResolution.unavailable();
  }
}
