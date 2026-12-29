import { randomUUID } from "node:crypto";

import type { AnalyticsDispatcher } from "../analytics/index.js";
import type { Logger } from "../http/logger.js";
import type { PrivacyRequestType } from "./contracts.js";

/** Privacy-domain analytics event owned by this area (analytics.md Event Taxonomy). */
export type PrivacyEventName = "privacy_request_submitted"; // EVT-019

export interface PrivacyAnalyticsContext {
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
 * Emit EVT-019 `privacy_request_submitted` with the request id and type only
 * (no request detail or free text). Analytics failures never block or roll
 * back creating the PrivacyRequest (analytics.md § Analytics Data Governance).
 */
export async function emitPrivacyRequestSubmittedEvent(
  analytics: AnalyticsDispatcher,
  logger: Logger,
  context: PrivacyAnalyticsContext,
  privacyRequestId: string,
  requestType: PrivacyRequestType,
): Promise<void> {
  const eventId = randomUUID();
  const occurredAt = (context.occurredAt ?? new Date()).toISOString();
  const event = {
    event_name: "privacy_request_submitted",
    event_id: eventId,
    occurred_at: occurredAt,
    user_id: context.accountId,
    anonymous_id: "anonymous",
    session_id: context.sessionId ?? eventId,
    platform: normalizePlatform(context.platform),
    app_version: "core-service",
    locale: normalizeLocale(context.locale),
    properties: {
      privacyRequestId,
      requestType,
    },
  };

  try {
    await analytics.dispatch(event, { correlationId: context.correlationId });
  } catch (error) {
    logger.child(context.correlationId).warn("analytics.event_rejected", {
      eventName: "privacy_request_submitted",
      errorName: error instanceof Error ? error.name : "UnknownError",
    });
  }
}
