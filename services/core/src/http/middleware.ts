import { randomUUID } from "node:crypto";
import { performance } from "node:perf_hooks";

import type { MiddlewareHandler } from "hono";

import { CORRELATION_ID_HEADER, CorrelationIdSchema } from "../contracts/health.js";
import type { AppEnv } from "./context.js";
import { HttpError } from "./errors.js";
import type { Logger } from "./logger.js";

/**
 * Resolve the client correlation id. Missing or malformed values get an
 * internal UUID for safe logging, while the request is rejected by the next
 * middleware with the contract Error shape (C-055).
 */
export function correlationMiddleware(): MiddlewareHandler<AppEnv> {
  return async (c, next) => {
    const parsed = CorrelationIdSchema.safeParse(c.req.header(CORRELATION_ID_HEADER));
    if (parsed.success) {
      c.set("correlationId", parsed.data);
      c.set("correlationValid", true);
    } else {
      c.set("correlationId", randomUUID());
      c.set("correlationValid", false);
    }
    await next();
  };
}

export function requireCorrelationId(): MiddlewareHandler<AppEnv> {
  return async (c, next) => {
    if (!c.get("correlationValid")) {
      throw new HttpError(
        400,
        "invalid_correlation_id",
        "X-Correlation-Id must be 1 to 128 non-blank characters. Include it on every request.",
      );
    }
    await next();
  };
}

/**
 * Emit one structured completion log per HTTP request with the correlation id,
 * route path (no query string), status, and latency.
 */
export function requestLoggerMiddleware(logger: Logger): MiddlewareHandler<AppEnv> {
  return async (c, next) => {
    const startedAt = performance.now();
    try {
      await next();
    } catch (error) {
      const requestLog = logger.child(c.get("correlationId"));
      requestLog.error("request.failed", {
        method: c.req.method,
        path: c.req.path,
        errorName: error instanceof Error ? error.name : "UnknownError",
      });
      throw error;
    }

    const latencyMs = Math.round((performance.now() - startedAt) * 1000) / 1000;
    const fields = {
      method: c.req.method,
      path: c.req.path,
      status: c.res.status,
      latencyMs,
    };
    const requestLog = logger.child(c.get("correlationId"));
    if (c.res.status >= 500) {
      requestLog.error("request.completed", fields);
    } else if (c.res.status >= 400) {
      requestLog.warn("request.completed", fields);
    } else {
      requestLog.info("request.completed", fields);
    }
  };
}
