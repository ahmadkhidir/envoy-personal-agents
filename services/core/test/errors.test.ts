import { HTTPException } from "hono/http-exception";
import { describe, expect, it } from "vitest";

import { createApp } from "../src/app.js";
import { ErrorResponseSchema } from "../src/contracts/error.js";
import { HttpError } from "../src/http/errors.js";
import { captureLogs } from "./helpers.js";

const CORRELATION_HEADERS = { "X-Correlation-Id": "error-test-correlation" };

describe("HTTP error mapping (C-055 Error envelope)", () => {
  it("returns the contract Error shape for unknown routes", async () => {
    const logs = captureLogs();
    const app = createApp({ logger: logs.logger });

    const response = await app.request("/no-such-route", { headers: CORRELATION_HEADERS });

    expect(response.status).toBe(404);
    expect(response.headers.get("content-type")).toContain("application/json");
    const body: unknown = await response.json();
    expect(ErrorResponseSchema.parse(body)).toEqual({
      code: "not_found",
      message: "The requested resource was not found.",
      correlationId: "error-test-correlation",
    });
  });

  it("maps unexpected exceptions to a generic 500 without internal details", async () => {
    const logs = captureLogs();
    const app = createApp({ logger: logs.logger });
    app.get("/explode", () => {
      throw new Error("internal secret token=sk_live_123 owner@example.com");
    });

    const response = await app.request("/explode", { headers: CORRELATION_HEADERS });

    expect(response.status).toBe(500);
    const text = await response.text();
    expect(text).not.toContain("sk_live_123");
    expect(text).not.toContain("owner@example.com");
    const body: unknown = JSON.parse(text);
    expect(ErrorResponseSchema.parse(body)).toEqual({
      code: "internal_error",
      message: "Something went wrong. Please try again.",
      correlationId: "error-test-correlation",
    });
    expect(logs.raw.join("")).not.toContain("sk_live_123");
    expect(logs.raw.join("")).not.toContain("owner@example.com");
  });

  it("maps explicit HttpError values including retryAfterSeconds", async () => {
    const logs = captureLogs();
    const app = createApp({ logger: logs.logger });
    app.get("/limited", () => {
      throw new HttpError(429, "rate_limited", "Too many requests. Wait a moment and try again.", {
        retryAfterSeconds: 30,
      });
    });

    const response = await app.request("/limited", { headers: CORRELATION_HEADERS });

    expect(response.status).toBe(429);
    expect(await response.json()).toEqual({
      code: "rate_limited",
      message: "Too many requests. Wait a moment and try again.",
      retryAfterSeconds: 30,
      correlationId: "error-test-correlation",
    });
  });

  it("maps framework HTTPException values with owner-readable copy", async () => {
    const logs = captureLogs();
    const app = createApp({ logger: logs.logger });
    app.get("/forbidden", () => {
      throw new HTTPException(403, { message: "raw framework text" });
    });

    const response = await app.request("/forbidden", { headers: CORRELATION_HEADERS });

    expect(response.status).toBe(403);
    expect(await response.json()).toEqual({
      code: "forbidden",
      message: "You do not have access to this resource.",
      correlationId: "error-test-correlation",
    });
  });
});
