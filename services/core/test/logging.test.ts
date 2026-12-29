import { describe, expect, it } from "vitest";

import { createApp } from "../src/app.js";
import { createLogger } from "../src/http/logger.js";
import { captureLogs } from "./helpers.js";

describe("structured JSON logging (NFR-015, NFR-019)", () => {
  it("writes one JSON object per event with correlation id and timestamp", () => {
    const logs = captureLogs();
    logs.logger.child("corr-log-1").info("request.completed", {
      method: "GET",
      path: "/healthz",
      status: 200,
      latencyMs: 1.25,
    });

    expect(logs.raw).toHaveLength(1);
    expect(logs.raw[0]?.endsWith("\n")).toBe(true);
    expect(logs.entries[0]).toEqual({
      timestamp: "2026-12-29T00:00:00.000Z",
      level: "info",
      event: "request.completed",
      correlationId: "corr-log-1",
      method: "GET",
      path: "/healthz",
      status: 200,
      latencyMs: 1.25,
    });
  });

  it("redacts secret keys, tokens, and unmasked contact data", () => {
    const logs = captureLogs();
    logs.logger.error("auth.failed", {
      password: "hunter2-password",
      token: "tok_live_abc123",
      authorization: "Bearer eyJhbGciOiJIUzI1NiJ9.payload.signature",
      nested: {
        email: "owner@example.com",
        displayName: "Ada Lovelace",
        apiKey: "sk_live_12345",
        safe: "kept",
      },
      note: "failed for owner@example.com with password=hunter2-password token=tok_live_abc123",
      contact: "owner@example.com",
    });

    const serialized = logs.raw.join("");
    for (const secret of [
      "hunter2-password",
      "tok_live_abc123",
      "eyJhbGciOiJIUzI1NiJ9",
      "owner@example.com",
      "Ada Lovelace",
      "sk_live_12345",
    ]) {
      expect(serialized).not.toContain(secret);
    }

    expect(logs.entries[0]).toMatchObject({
      correlationId: "system",
      password: "[REDACTED]",
      token: "[REDACTED]",
      authorization: "[REDACTED]",
      contact: "[REDACTED]",
      nested: {
        email: "[REDACTED]",
        displayName: "[REDACTED]",
        apiKey: "[REDACTED]",
        safe: "kept",
      },
    });
  });

  it("never serializes Error messages or stacks", () => {
    const logs = captureLogs();
    logs.logger.error("server.error", {
      error: new Error("database password hunter2 at owner@example.com"),
    });

    const serialized = logs.raw.join("");
    expect(serialized).not.toContain("hunter2");
    expect(serialized).not.toContain("owner@example.com");
    expect(logs.entries[0]).toMatchObject({
      correlationId: "system",
      error: { name: "Error" },
    });
  });

  it("filters levels below the configured threshold", () => {
    const lines: string[] = [];
    const logger = createLogger({
      level: "warn",
      write: (line) => lines.push(line),
    });

    logger.debug("debug.event");
    logger.info("info.event");
    logger.warn("warn.event");
    logger.error("error.event");

    expect(lines).toHaveLength(2);
    expect(lines.map((line) => (JSON.parse(line) as { event: string }).event)).toEqual([
      "warn.event",
      "error.event",
    ]);
  });

  it("logs request completion with correlation id but never request headers or raw PII paths", async () => {
    const logs = captureLogs();
    const app = createApp({ logger: logs.logger });

    const response = await app.request("/missing/owner@example.com", {
      headers: {
        "X-Correlation-Id": "corr-request-log",
        Authorization: "Bearer super-secret-bearer-token",
        Cookie: "session=another-secret",
      },
    });

    expect(response.status).toBe(404);
    const serialized = logs.raw.join("");
    expect(serialized).not.toContain("super-secret-bearer-token");
    expect(serialized).not.toContain("another-secret");
    expect(serialized).not.toContain("owner@example.com");

    const requestLog = logs.entries.find((entry) => entry["event"] === "request.completed");
    expect(requestLog).toMatchObject({
      correlationId: "corr-request-log",
      method: "GET",
      path: "/missing/[REDACTED]",
      status: 404,
    });
  });
});
