/// Display helpers for Screen 12 `/notifications`
/// (`docs/Envoy/screens/12-notifications.md`; `FEAT-013`).
library;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart' hide Notification;

import '../../../core/contracts/contracts.dart';

/// Human-readable kind label and icon for a Notification row.
extension NotificationKindPresentation on NotificationKind {
  String get label => switch (this) {
    NotificationKind.friendInvitation => 'Friend invitation',
    NotificationKind.joinRequest => 'Joining request',
    NotificationKind.negotiationOutcome => 'Negotiation update',
    NotificationKind.approvalRequest => 'Approval request',
    NotificationKind.actionResult => 'Action update',
    NotificationKind.safety => 'Safety update',
    NotificationKind.system => 'Envoy update',
  };

  IconData get icon => switch (this) {
    NotificationKind.friendInvitation => LucideIcons.userPlus,
    NotificationKind.joinRequest => LucideIcons.userPlus,
    NotificationKind.negotiationOutcome => LucideIcons.messagesSquare,
    NotificationKind.approvalRequest => LucideIcons.clipboardCheck,
    NotificationKind.actionResult => LucideIcons.circleCheckBig,
    NotificationKind.safety => LucideIcons.shield,
    NotificationKind.system => LucideIcons.info,
  };
}

/// Names the acting personal agent and its AI marker for a Notification row.
///
/// [resolve] may supply a display name such as `"Maya's personal agent (AI)"`;
/// when absent or blank, the notification's acting personal agent id is shown
/// with the AI marker so the acting agent is never anonymous (`FEAT-013`,
/// `apps/mobile/AGENTS.md` agent disclosure).
String? notificationActingAgentLabel(
  Notification notification, {
  String Function(String personalAgentId)? resolve,
}) {
  final String? personalAgentId = notification.actingPersonalAgentId;
  if (personalAgentId == null || personalAgentId.isEmpty) {
    return null;
  }
  final String? resolved = resolve?.call(personalAgentId).trim();
  if (resolved != null && resolved.isNotEmpty) {
    return resolved;
  }
  return 'Personal agent (AI) · $personalAgentId';
}

/// Formats a notification time through the platform locale APIs.
String formatNotificationTimestamp(BuildContext context, DateTime createdAt) {
  final MaterialLocalizations localizations = MaterialLocalizations.of(context);
  final DateTime local = createdAt.toLocal();
  final String date = localizations.formatMediumDate(local);
  final String time = localizations.formatTimeOfDay(
    TimeOfDay.fromDateTime(local),
  );
  return '$date, $time';
}
