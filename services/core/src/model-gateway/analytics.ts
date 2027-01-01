import { randomUUID } from "node:crypto";

import type { AnalyticsDispatcher } from "../analytics/index.js";
import type { Logger } from "../http/logger.js";
import type { ModelBackedFeatureId } from "./prompts.js";

export interface ModelStepAnalyticsContext {
  readonly correlationId: string;
  readonly accountId?: string;
  readonly sessionId?: string;
  readonly platform?: string;
  readonly locale?: string;
  readonly occurredAt?: Date;
}

export interface ModelStepCompletedProperties {
  readonly featureId: ModelBackedFeatureId;
  readonly modelUsageRecordId: string;
  readonly latencyMs: number;
}

const PLATFORM_PATTERN = /^[a-z][a-z0-9_-]{0,31}$/;
const LOCALE_PATTERN = /^[A-Za-z]{2,3}(?:-[A-Za-z0-9]{2,8})*$/;
const IDENTIFIER_PATTERN = /^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$/;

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

function identifierOrFallback(value: string | undefined, fallback: string): string {
  return value !== undefined && IDENTIFIER_PATTERN.test(value) ? value : fallback;
}

/**
 * Emit EVT-015 (`model_step_completed`) through `src/analytics` with only the
 * declared record identifiers, correlation id, and latency. Message text,
 * model output, credentials, and PII never enter the event (analytics.md
 * § Event Taxonomy, § Analytics Data Governance; NFR-015, NFR-020).
 */
export async function emitModelStepCompletedEvent(
  analytics: AnalyticsDispatcher,
  logger: Logger,
  context: ModelStepAnalyticsContext,
  properties: ModelStepCompletedProperties,
): Promise<void> {
  const eventId = randomUUID();
  const occurredAt = (context.occurredAt ?? new Date()).toISOString();
  const event = {
    event_name: "model_step_completed",
    event_id: eventId,
    occurred_at: occurredAt,
    user_id: identifierOrFallback(context.accountId, "system"),
    anonymous_id: "anonymous",
    session_id: identifierOrFallback(context.sessionId, eventId),
    platform: normalizePlatform(context.platform),
    app_version: "core-service",
    locale: normalizeLocale(context.locale),
    properties: {
      featureId: properties.featureId,
      modelUsageRecordId: properties.modelUsageRecordId,
      correlation_id: context.correlationId,
      latency_ms: Math.max(0, Math.round(properties.latencyMs)),
    },
  };

  try {
    await analytics.dispatch(event, { correlationId: context.correlationId });
  } catch (error) {
    logger.child(context.correlationId).warn("analytics.event_rejected", {
      eventName: "model_step_completed",
      errorName: error instanceof Error ? error.name : "UnknownError",
    });
  }
}
