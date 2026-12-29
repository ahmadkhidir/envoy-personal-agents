import type { DeviceRegistration, Notification } from "../db/schema.js";

/**
 * Transport projection of Notification (docs/Envoy/schema.md Notification,
 * C-050, C-051). Absent optional fields are omitted rather than serialized as
 * null; source message bodies and notification dedupe keys never appear.
 */
export interface NotificationView {
  readonly id: string;
  readonly accountId: string;
  readonly kind: Notification["kind"];
  readonly summary: string;
  readonly actingPersonalAgentId?: string;
  readonly friendshipId?: string;
  readonly friendThreadId?: string;
  readonly approvalRequestId?: string;
  readonly connectedActionId?: string;
  readonly safetyReportId?: string;
  readonly readAt?: string;
  readonly createdAt: string;
}

export function projectNotification(notification: Notification): NotificationView {
  const view: {
    id: string;
    accountId: string;
    kind: Notification["kind"];
    summary: string;
    actingPersonalAgentId?: string;
    friendshipId?: string;
    friendThreadId?: string;
    approvalRequestId?: string;
    connectedActionId?: string;
    safetyReportId?: string;
    readAt?: string;
    createdAt: string;
  } = {
    id: notification.id,
    accountId: notification.accountId,
    kind: notification.kind,
    summary: notification.summary,
    createdAt: notification.createdAt.toISOString(),
  };

  if (notification.actingPersonalAgentId !== null) {
    view.actingPersonalAgentId = notification.actingPersonalAgentId;
  }
  if (notification.friendshipId !== null) view.friendshipId = notification.friendshipId;
  if (notification.friendThreadId !== null) view.friendThreadId = notification.friendThreadId;
  if (notification.approvalRequestId !== null) {
    view.approvalRequestId = notification.approvalRequestId;
  }
  if (notification.connectedActionId !== null) {
    view.connectedActionId = notification.connectedActionId;
  }
  if (notification.safetyReportId !== null) {
    view.safetyReportId = notification.safetyReportId;
  }
  if (notification.readAt !== null) view.readAt = notification.readAt.toISOString();
  return view;
}

/** Transport page envelope for GET /notifications (C-050). */
export interface NotificationPageView {
  readonly items: readonly NotificationView[];
  readonly nextCursor?: string;
  readonly unreadCount: number;
}

/**
 * Mobile projection of DeviceRegistration (C-052). Omits the push token so
 * the Push Notification Service registration token never reaches the app.
 */
export interface DeviceRegistrationView {
  readonly id: string;
  readonly accountId: string;
  readonly platform: DeviceRegistration["platform"];
  readonly status: DeviceRegistration["status"];
  readonly createdAt: string;
  readonly updatedAt: string;
}

export function projectDeviceRegistration(
  registration: DeviceRegistration,
): DeviceRegistrationView {
  return {
    id: registration.id,
    accountId: registration.accountId,
    platform: registration.platform,
    status: registration.status,
    createdAt: registration.createdAt.toISOString(),
    updatedAt: registration.updatedAt.toISOString(),
  };
}
