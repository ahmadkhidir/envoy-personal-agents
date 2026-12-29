import { randomUUID } from "node:crypto";

import type { AnalyticsDispatcher } from "../analytics/index.js";
import type { Logger } from "../http/logger.js";
import type { NotificationView } from "./projections.js";

/** Notification-domain analytics event owned by this area (analytics.md Event Taxonomy). */
export type NotificationEventName = "notification_opened"; // EVT-017

export interface NotificationAnalyticsContext {
  readonly correlationId: string;
  readonly accountId: string;
  readonly sessionId?: string;
  readonly platform?: string;
  readonly locale?: string;
  readonly occurredAt?: Date;
}

const PLATFORM_PATTERN = /^[a-z][a-z0-9_-]{0,31}$/;
const LOCALE_PATTERN = /^[A-Za-z]{2,3}(?:-[A-Za-z0-9]{2,8})*$/;

function normalizePlatform(platform: string | undefined): string {
  const normalized = (platform ?? "server").toLowerCase();
  return PLATFORM_PATTERN.test(normalized) ? normalized : "server";
}

function normalizeLocale(locale: string | undefined): string {
  if (locale !== undefined && locale.length <= 20 && LOCALE_PATTERN.test(locale)) {
    return locale;
  }
  return "und";
}

/**
 * Emit EVT-017 `notification_opened` with IDs and kind only (no summary or
 * PII). Analytics failures never block or roll back marking a notification
 * read (analytics.md § Analytics Data Governance).
 */
export async function emitNotificationAnalyticsEvent(
  analytics: AnalyticsDispatcher,
  logger: Logger,
  context: NotificationAnalyticsContext,
  eventName: NotificationEventName,
  notification: NotificationView,
): Promise<void> {
  const eventId = randomUUID();
  const occurredAt = (context.occurredAt ?? new Date()).toISOString();
  const event = {
    event_name: eventName,
    event_id: eventId,
    occurred_at: occurredAt,
    user_id: context.accountId,
    anonymous_id: "anonymous",
    session_id: context.sessionId ?? eventId,
    platform: normalizePlatform(context.platform),
    app_version: "core-service",
    locale: normalizeLocale(context.locale),
    properties: {
      notificationId: notification.id,
      notificationKind: notification.kind,
    },
  };

  try {
    await analytics.dispatch(event, { correlationId: context.correlationId });
  } catch (error) {
    logger.child(context.correlationId).warn("analytics.event_rejected", {
      eventName,
      errorName: error instanceof Error ? error.name : "UnknownError",
    });
  }
}
