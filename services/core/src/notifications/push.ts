import type { PushNotificationMessage } from "../delivery/index.js";
import type { NotificationView } from "./projections.js";

/** Short, static push titles carry no owner data; the summary is the body. */
const PUSH_TITLES: Readonly<Record<NotificationView["kind"], string>> = {
  friendInvitation: "New friend invitation",
  joinRequest: "Friend thread invitation",
  negotiationOutcome: "Friend thread update",
  approvalRequest: "Approval needed",
  actionResult: "Action update",
  safety: "Safety update",
  system: "Envoy update",
};

/**
 * Build the Push Notification Service payload for one registered device
 * (FEAT-013, NFR-037). The payload carries the Notification id, kind, and
 * stable source record ids only — never source message bodies or PII.
 */
export function buildNotificationPushMessage(
  notification: NotificationView,
  token: string,
): PushNotificationMessage {
  const data: Record<string, string> = {
    notificationId: notification.id,
    notificationKind: notification.kind,
  };
  if (notification.friendshipId !== undefined) {
    data["friendshipId"] = notification.friendshipId;
  }
  if (notification.friendThreadId !== undefined) {
    data["friendThreadId"] = notification.friendThreadId;
  }
  if (notification.approvalRequestId !== undefined) {
    data["approvalRequestId"] = notification.approvalRequestId;
  }
  if (notification.connectedActionId !== undefined) {
    data["connectedActionId"] = notification.connectedActionId;
  }
  if (notification.safetyReportId !== undefined) {
    data["safetyReportId"] = notification.safetyReportId;
  }

  return {
    token,
    title: PUSH_TITLES[notification.kind],
    body: notification.summary,
    data,
  };
}
