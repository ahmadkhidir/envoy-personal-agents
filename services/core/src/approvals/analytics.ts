import { randomUUID } from "node:crypto";

import type { AnalyticsDispatcher } from "../analytics/index.js";
import type { Logger } from "../http/logger.js";
import type { ApprovalRequestContext } from "./types.js";

export type ApprovalDecisionAnalytics = "approved" | "denied";

export interface ApprovalAnalyticsContext extends ApprovalRequestContext {
  readonly accountId: string;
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
 * Emit EVT-012 approval_decided with the approval request id and categorical
 * decision only; no action summary, counterparty, or other PII enters the
 * event (analytics.md § Analytics Data Governance, FEAT-007). Analytics
 * failures never block or roll back a recorded owner decision.
 */
export async function emitApprovalDecidedEvent(
  analytics: AnalyticsDispatcher,
  logger: Logger,
  context: ApprovalAnalyticsContext,
  approvalRequestId: string,
  decision: ApprovalDecisionAnalytics,
): Promise<void> {
  const eventId = randomUUID();
  const event = {
    event_name: "approval_decided",
    event_id: eventId,
    occurred_at: (context.occurredAt ?? new Date()).toISOString(),
    user_id: context.accountId,
    anonymous_id: "anonymous",
    session_id: context.sessionId ?? eventId,
    platform: normalizePlatform(context.platform),
    app_version: "core-service",
    locale: normalizeLocale(context.locale),
    properties: {
      approvalRequestId,
      decision,
    },
  };

  try {
    await analytics.dispatch(event, { correlationId: context.correlationId });
  } catch (error) {
    logger.child(context.correlationId).warn("analytics.event_rejected", {
      eventName: "approval_decided",
      errorName: error instanceof Error ? error.name : "UnknownError",
    });
  }
}
