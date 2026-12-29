import { CorrelationIdSchema } from "../contracts/health.js";
import { createLogger, type Logger } from "../http/logger.js";
import { findForbiddenContent } from "./content.js";
import { AnalyticsValidationError } from "./errors.js";
import { AnalyticsEventSchema, type AnalyticsEvent } from "./events.js";

/** Validated event plus the request correlation id that caused it. */
export interface AnalyticsDispatchRecord {
  readonly event: AnalyticsEvent;
  readonly correlationId: string;
}

/** Destination for validated analytics events. */
export interface AnalyticsSink {
  write(record: AnalyticsDispatchRecord): void | Promise<void>;
}

export interface DispatchOptions {
  readonly correlationId: string;
}

export interface DispatchResult {
  readonly event: AnalyticsEvent;
  readonly correlationId: string;
  /** False when the sink failed; analytics failures never block domain writes. */
  readonly delivered: boolean;
}

export interface AnalyticsDispatcher {
  dispatch(input: unknown, options: DispatchOptions): Promise<DispatchResult>;
}

export interface CreateAnalyticsDispatcherOptions {
  readonly sink?: AnalyticsSink;
  readonly logger?: Logger;
}

/**
 * Validate a raw analytics event against the common envelope required by
 * `docs/Envoy/analytics.md` § Event Taxonomy, the EVT-001..EVT-023 payload
 * taxonomy, and the content-exclusion rules in § Analytics Data Governance.
 */
export function validateAnalyticsEvent(input: unknown): AnalyticsEvent {
  const contentIssues = findForbiddenContent(input);
  if (contentIssues.length > 0) {
    throw new AnalyticsValidationError(contentIssues);
  }

  const parsed = AnalyticsEventSchema.safeParse(input);
  if (!parsed.success) {
    throw new AnalyticsValidationError(
      parsed.error.issues.map((issue) => ({
        path: issue.path.length > 0 ? issue.path.join(".") : "(event)",
        message: issue.message,
      })),
    );
  }
  return parsed.data;
}

function resolveCorrelationId(options: DispatchOptions | undefined): string {
  const raw =
    options !== null && typeof options === "object"
      ? (options as { correlationId?: unknown }).correlationId
      : undefined;

  if (raw === undefined || raw === null) {
    throw new AnalyticsValidationError([
      { path: "correlationId", message: "Correlation id is required to dispatch an event." },
    ]);
  }

  const parsed = CorrelationIdSchema.safeParse(raw);
  if (!parsed.success) {
    throw new AnalyticsValidationError(
      parsed.error.issues.map((issue) => ({
        path: "correlationId",
        message: issue.message,
      })),
    );
  }
  return parsed.data;
}

/**
 * Default sink: one structured JSON log line per event carrying the
 * correlation id through `Logger.child` (NFR-015, analytics.md correlation_id).
 */
export function createLoggerAnalyticsSink(logger: Logger): AnalyticsSink {
  return {
    write(record) {
      const { event, correlationId } = record;
      logger.child(correlationId).info("analytics.event", {
        eventName: event.event_name,
        eventId: event.event_id,
        occurredAt: event.occurred_at,
        userId: event.user_id,
        anonymousId: event.anonymous_id,
        sessionId: event.session_id,
        platform: event.platform,
        appVersion: event.app_version,
        locale: event.locale,
        properties: event.properties,
      });
    },
  };
}

/**
 * Build the server analytics dispatcher. Validation failures throw
 * `AnalyticsValidationError`; sink failures are logged and reported via
 * `delivered: false` so analytics never blocks or rolls back a domain write
 * (`services/core/AGENTS.md`, Notification and analytics guarantees).
 */
export function createAnalyticsDispatcher(
  options: CreateAnalyticsDispatcherOptions = {},
): AnalyticsDispatcher {
  const logger = options.logger ?? createLogger({ level: "info" });
  const sink = options.sink ?? createLoggerAnalyticsSink(logger);

  return {
    async dispatch(input: unknown, dispatchOptions: DispatchOptions): Promise<DispatchResult> {
      const correlationId = resolveCorrelationId(dispatchOptions);
      const event = validateAnalyticsEvent(input);

      if (
        event.event_name === "model_step_completed" &&
        event.properties.correlation_id !== correlationId
      ) {
        throw new AnalyticsValidationError([
          {
            path: "properties.correlation_id",
            message: "Must match the dispatch correlation id for model_step_completed (EVT-015).",
          },
        ]);
      }

      const record: AnalyticsDispatchRecord = Object.freeze({ event, correlationId });
      try {
        await sink.write(record);
        return { event, correlationId, delivered: true };
      } catch (error) {
        logger.child(correlationId).error("analytics.dispatch_failed", {
          eventName: event.event_name,
          eventId: event.event_id,
          errorName: error instanceof Error ? error.name : "UnknownError",
        });
        return { event, correlationId, delivered: false };
      }
    },
  };
}
