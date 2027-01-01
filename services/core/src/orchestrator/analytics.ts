import { randomUUID } from "node:crypto";

import type { AnalyticsDispatcher } from "../analytics/index.js";
import type { Logger } from "../http/logger.js";

export interface FriendThreadProposedContext {
  readonly correlationId: string;
  readonly accountId: string;
  readonly ownerSessionId: string;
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
 * Emit EVT-006 `friend_thread_proposed` when a friend-thread proposal is
 * presented to its owner (analytics.md Event Taxonomy; FEAT-003, FEAT-004).
 * Only the stable friendThreadId and ownerSessionId identifiers enter the
 * event: thread purpose, participants, message bodies, and memory text never
 * do (analytics.md § Analytics Data Governance).
 */
export async function emitFriendThreadProposedEvent(
  analytics: AnalyticsDispatcher,
  logger: Logger,
  context: FriendThreadProposedContext,
  friendThreadId: string,
): Promise<void> {
  const eventId = randomUUID();
  const occurredAt = (context.occurredAt ?? new Date()).toISOString();
  const event = {
    event_name: "friend_thread_proposed",
    event_id: eventId,
    occurred_at: occurredAt,
    user_id: context.accountId,
    anonymous_id: "anonymous",
    session_id: context.sessionId ?? eventId,
    platform: normalizePlatform(context.platform),
    app_version: "core-service",
    locale: normalizeLocale(context.locale),
    properties: {
      friendThreadId,
      ownerSessionId: context.ownerSessionId,
    },
  };

  try {
    await analytics.dispatch(event, { correlationId: context.correlationId });
  } catch (error) {
    logger.child(context.correlationId).warn("analytics.event_rejected", {
      eventName: "friend_thread_proposed",
      errorName: error instanceof Error ? error.name : "UnknownError",
    });
  }
}
