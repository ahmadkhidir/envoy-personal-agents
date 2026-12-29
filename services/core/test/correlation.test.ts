import { describe, expect, it } from "vitest";

import { createApp } from "../src/app.js";
import { ErrorResponseSchema } from "../src/contracts/error.js";
import { captureLogs } from "./helpers.js";

describe("X-Correlation-Id handling (C-055, analytics.md)", () => {
  it("echoes a valid correlation id on error responses and request logs", async () => {
    const logs = captureLogs();
    const app = createApp({ logger: logs.logger, healthCheck: () => "unavailable" });

    const response = await app.request("/healthz", {
      headers: { "X-Correlation-Id": "corr-abc-123" },
    });

    expect(response.status).toBe(503);
    const body: unknown = await response.json();
    expect(ErrorResponseSchema.parse(body)).toMatchObject({ correlationId: "corr-abc-123" });

    const requestLog = logs.entries.find((entry) => entry["event"] === "request.completed");
    expect(requestLog).toMatchObject({
      correlationId: "corr-abc-123",
      method: "GET",
      path: "/healthz",
      status: 503,
    });
    expect(typeof requestLog?.["latencyMs"]).toBe("number");
  });

  it("accepts a correlation id at the 128-character contract boundary", async () => {
    const logs = captureLogs();
    const app = createApp({ logger: logs.logger });
    const correlationId = "a".repeat(128);

    const response = await app.request("/healthz", {
      headers: { "X-Correlation-Id": correlationId },
    });

    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({ status: "ok" });
    expect(logs.entries.at(-1)?.["correlationId"]).toBe(correlationId);
  });

  it("rejects a missing correlation id with the contract Error shape", async () => {
    const logs = captureLogs();
    const app = createApp({ logger: logs.logger });

    const response = await app.request("/healthz");

    expect(response.status).toBe(400);
    const body: unknown = await response.json();
    expect(ErrorResponseSchema.parse(body)).toEqual({
      code: "invalid_correlation_id",
      message:
        "X-Correlation-Id must be 1 to 128 non-blank characters. Include it on every request.",
    });
    expect(body).not.toHaveProperty("correlationId");
    const requestLog = logs.entries.find((entry) => entry["event"] === "request.completed");
    expect(requestLog?.["status"]).toBe(400);
    expect(requestLog?.["correlationId"]).toMatch(
      /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i,
    );
  });

  it.each([
    ["", "empty"],
    ["   ", "blank"],
    ["x".repeat(129), "oversized"],
  ])("rejects %s correlation id", async (value) => {
    const logs = captureLogs();
    const app = createApp({ logger: logs.logger });

    const response = await app.request("/healthz", {
      headers: { "X-Correlation-Id": value },
    });

    expect(response.status).toBe(400);
    const body: unknown = await response.json();
    expect(ErrorResponseSchema.parse(body)).toEqual({
      code: "invalid_correlation_id",
      message:
        "X-Correlation-Id must be 1 to 128 non-blank characters. Include it on every request.",
    });
    expect(logs.raw.join("")).not.toContain(value === "" ? "unused" : value);
  });

  it("enforces the correlation header on unknown routes before returning 404", async () => {
    const logs = captureLogs();
    const app = createApp({ logger: logs.logger });

    const missing = await app.request("/unknown");
    expect(missing.status).toBe(400);
    expect(ErrorResponseSchema.parse(await missing.json())).toMatchObject({
      code: "invalid_correlation_id",
    });

    const present = await app.request("/unknown", {
      headers: { "X-Correlation-Id": "corr-unknown" },
    });
    expect(present.status).toBe(404);
    expect(ErrorResponseSchema.parse(await present.json())).toMatchObject({
      code: "not_found",
      correlationId: "corr-unknown",
    });
  });
});
