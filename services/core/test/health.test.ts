import { describe, expect, it } from "vitest";

import { createApp } from "../src/app.js";
import { ErrorResponseSchema } from "../src/contracts/error.js";
import { HealthResponseSchema } from "../src/contracts/health.js";
import { captureLogs } from "./helpers.js";

const CORRELATION_HEADERS = { "X-Correlation-Id": "health-test-correlation" };

describe("GET /healthz (C-055, NFR-008)", () => {
  it("returns the ok health record at the root readiness path", async () => {
    const logs = captureLogs();
    const app = createApp({ logger: logs.logger, healthCheck: () => "ok" });

    const response = await app.request("/healthz", { headers: CORRELATION_HEADERS });

    expect(response.status).toBe(200);
    expect(response.headers.get("content-type")).toContain("application/json");
    const body: unknown = await response.json();
    expect(HealthResponseSchema.parse(body)).toEqual({ status: "ok" });
    expect(body).toEqual({ status: "ok" });
  });

  it("serves the frozen C-055 /health path with degraded state", async () => {
    const logs = captureLogs();
    const app = createApp({ logger: logs.logger, healthCheck: async () => "degraded" as const });

    const response = await app.request("/health", { headers: CORRELATION_HEADERS });

    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({ status: "degraded" });
  });

  it("returns a contract Error with 503 when the service is unavailable", async () => {
    const logs = captureLogs();
    const app = createApp({ logger: logs.logger, healthCheck: () => "unavailable" });

    const response = await app.request("/healthz", { headers: CORRELATION_HEADERS });

    expect(response.status).toBe(503);
    const body: unknown = await response.json();
    expect(ErrorResponseSchema.parse(body)).toEqual({
      code: "service_unavailable",
      message: "The service is temporarily unavailable. Try again shortly.",
      correlationId: "health-test-correlation",
    });
  });

  it("turns a throwing readiness check into 503 without leaking error text", async () => {
    const logs = captureLogs();
    const app = createApp({
      logger: logs.logger,
      healthCheck: () => {
        throw new Error("postgres password hunter2 leaked");
      },
    });

    const response = await app.request("/healthz", { headers: CORRELATION_HEADERS });

    expect(response.status).toBe(503);
    const text = await response.text();
    expect(text).not.toContain("hunter2");
    expect(ErrorResponseSchema.parse(JSON.parse(text))).toMatchObject({
      code: "service_unavailable",
      correlationId: "health-test-correlation",
    });
    expect(logs.raw.join("")).not.toContain("hunter2");
  });
});
