import { randomUUID } from "node:crypto";

import { Hono, type Handler } from "hono";

import { HealthResponseSchema } from "./contracts/health.js";
import type { AppEnv } from "./http/context.js";
import { buildErrorResponse, HttpError, mapError } from "./http/errors.js";
import type { HealthCheck } from "./http/health.js";
import { createLogger, type Logger } from "./http/logger.js";
import {
  correlationMiddleware,
  requestLoggerMiddleware,
  requireCorrelationId,
} from "./http/middleware.js";

export interface AppOptions {
  readonly logger?: Logger;
  readonly healthCheck?: HealthCheck;
}

const SERVICE_UNAVAILABLE_MESSAGE = "The service is temporarily unavailable. Try again shortly.";

/**
 * Build the Phase 0 Core Service HTTP baseline. Only the C-055 health
 * interface is exposed; feature endpoints arrive in later phases.
 */
export function createApp(options: AppOptions = {}): Hono<AppEnv> {
  const logger = options.logger ?? createLogger({ level: "info" });
  const healthCheck: HealthCheck = options.healthCheck ?? (() => "ok");
  const app = new Hono<AppEnv>();

  app.use("*", correlationMiddleware());
  app.use("*", requestLoggerMiddleware(logger));
  app.use("*", requireCorrelationId());

  const healthHandler: Handler<AppEnv> = async (c) => {
    let status: Awaited<ReturnType<HealthCheck>>;
    try {
      status = await healthCheck();
    } catch (error) {
      logger.child(c.get("correlationId")).error("health.check_failed", {
        errorName: error instanceof Error ? error.name : "UnknownError",
      });
      throw new HttpError(503, "service_unavailable", SERVICE_UNAVAILABLE_MESSAGE);
    }

    if (status === "unavailable" || (status !== "ok" && status !== "degraded")) {
      logger.child(c.get("correlationId")).warn("health.unavailable", {});
      throw new HttpError(503, "service_unavailable", SERVICE_UNAVAILABLE_MESSAGE);
    }

    const body = HealthResponseSchema.parse({ status });
    return c.json(body, 200);
  };

  // `/healthz` is the Phase 0 boot/readiness probe; `/health` is the exact
  // frozen C-055 path in `.contracts/api/openapi.yaml`.
  app.get("/healthz", healthHandler);
  app.get("/health", healthHandler);

  app.notFound((c) => {
    const valid = (c.get("correlationValid") as boolean | undefined) ?? false;
    const correlationId = valid ? c.get("correlationId") : undefined;
    const body = buildErrorResponse(
      {
        status: 404,
        code: "not_found",
        message: "The requested resource was not found.",
      },
      correlationId,
    );
    return c.json(body, 404);
  });

  app.onError((error, c) => {
    const mapped = mapError(error);
    const valid = (c.get("correlationValid") as boolean | undefined) ?? false;
    const correlationId = valid ? c.get("correlationId") : undefined;
    const logCorrelationId = (c.get("correlationId") as string | undefined) ?? randomUUID();
    const fields = {
      code: mapped.code,
      status: mapped.status,
      errorName: error instanceof Error ? error.name : "UnknownError",
      method: c.req.method,
      path: c.req.path,
    };

    if (mapped.status >= 500) {
      logger.child(logCorrelationId).error("request.error", fields);
    } else {
      logger.child(logCorrelationId).warn("request.error", fields);
    }

    const body = buildErrorResponse(mapped, correlationId);
    return c.json(body, mapped.status);
  });

  return app;
}
