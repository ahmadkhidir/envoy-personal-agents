import { describe, expect, it, vi } from "vitest";

import { createLogger } from "../http/logger.js";
import {
  AnalyticsValidationError,
  createAnalyticsDispatcher,
  type AnalyticsDispatchRecord,
  type AnalyticsSink,
} from "./index.js";

const VALID_EVENT = {
  event_name: "approval_decided",
  event_id: "evt_1",
  occurred_at: "2026-12-29T00:00:00.000Z",
  user_id: "usr_pseudonymous_123",
  anonymous_id: "anon_123",
  session_id: "ses_123",
  platform: "android",
  app_version: "1.2.3",
  locale: "en-US",
  properties: { approvalRequestId: "ar_123", decision: "approved" },
} as const;

function capturingSink() {
  const records: AnalyticsDispatchRecord[] = [];
  const sink: AnalyticsSink = {
    write: (record) => {
      records.push(record);
    },
  };
  return { records, sink };
}

function captureLogs() {
  const lines: string[] = [];
  const logger = createLogger({
    level: "debug",
    now: () => new Date("2026-12-29T00:00:00.000Z"),
    write: (line) => {
      lines.push(line);
    },
  });
  const entries = () => lines.map((line) => JSON.parse(line) as Record<string, unknown>);
  return { logger, lines, entries };
}

describe("server analytics dispatcher (analytics.md, NFR-015)", () => {
  it("validates and delivers an event with the propagated correlation id", async () => {
    const { records, sink } = capturingSink();
    const dispatcher = createAnalyticsDispatcher({ sink });

    const result = await dispatcher.dispatch(VALID_EVENT, { correlationId: "corr-abc-123" });

    expect(result.delivered).toBe(true);
    expect(result.correlationId).toBe("corr-abc-123");
    expect(result.event).toEqual(VALID_EVENT);
    expect(records).toEqual([{ event: VALID_EVENT, correlationId: "corr-abc-123" }]);
  });

  it("awaits an async sink before reporting delivery", async () => {
    let completed = false;
    const sink: AnalyticsSink = {
      write: async () => {
        await Promise.resolve();
        completed = true;
      },
    };
    const dispatcher = createAnalyticsDispatcher({ sink });

    const result = await dispatcher.dispatch(VALID_EVENT, { correlationId: "corr-async" });

    expect(completed).toBe(true);
    expect(result.delivered).toBe(true);
  });

  it.each([undefined, null, "", "   ", "x".repeat(129)])(
    "rejects missing or invalid correlation id %s without calling the sink",
    async (correlationId) => {
      const write = vi.fn();
      const dispatcher = createAnalyticsDispatcher({ sink: { write } });

      const error = await dispatcher
        .dispatch(VALID_EVENT, {
          correlationId: correlationId as unknown as string,
        })
        .then(
          () => null,
          (caught: unknown) => caught,
        );

      expect(error).toBeInstanceOf(AnalyticsValidationError);
      expect((error as AnalyticsValidationError).issues.length).toBeGreaterThan(0);
      expect(
        (error as AnalyticsValidationError).issues.every(
          (issue) => issue.path === "correlationId",
        ),
      ).toBe(true);
      expect(write).not.toHaveBeenCalled();
    },
  );

  it("rejects missing required envelope fields without emitting", async () => {
    const write = vi.fn();
    const dispatcher = createAnalyticsDispatcher({ sink: { write } });
    const missingAll: Record<string, unknown> = { ...VALID_EVENT };
    delete missingAll["event_id"];

    await expect(
      dispatcher.dispatch(missingAll, { correlationId: "corr-1" }),
    ).rejects.toThrowError(AnalyticsValidationError);
    expect(write).not.toHaveBeenCalled();
  });

  it("rejects forbidden content without emitting", async () => {
    const write = vi.fn();
    const dispatcher = createAnalyticsDispatcher({ sink: { write } });

    await expect(
      dispatcher.dispatch(
        {
          ...VALID_EVENT,
          properties: {
            approvalRequestId: "ar_123",
            decision: "approved",
            messageBody: "please approve",
          },
        },
        { correlationId: "corr-1" },
      ),
    ).rejects.toMatchObject({
      issues: [
        expect.objectContaining({
          path: "properties.messageBody",
          message: expect.stringContaining("forbidden content key"),
        }),
      ],
    });
    expect(write).not.toHaveBeenCalled();
  });

  it("propagates the correlation id into model_step_completed and rejects a mismatch", async () => {
    const { records, sink } = capturingSink();
    const dispatcher = createAnalyticsDispatcher({ sink });
    const modelStep = {
      ...VALID_EVENT,
      event_name: "model_step_completed",
      properties: {
        featureId: "FEAT-003",
        modelUsageRecordId: "mur_123",
        correlation_id: "corr-model-1",
        latency_ms: 12.5,
      },
    } as const;

    const result = await dispatcher.dispatch(modelStep, { correlationId: "corr-model-1" });
    expect(result.delivered).toBe(true);
    expect(records).toHaveLength(1);

    await expect(
      dispatcher.dispatch(modelStep, { correlationId: "corr-other" }),
    ).rejects.toMatchObject({
      issues: [expect.objectContaining({ path: "properties.correlation_id" })],
    });
    expect(records).toHaveLength(1);
  });

  it("logs sink failure with correlation id and never throws or rolls back callers", async () => {
    const logs = captureLogs();
    const sink: AnalyticsSink = {
      write: async () => {
        throw new Error("sink offline for owner@example.com");
      },
    };
    const dispatcher = createAnalyticsDispatcher({ sink, logger: logs.logger });

    const result = await dispatcher.dispatch(VALID_EVENT, { correlationId: "corr-fail" });

    expect(result.delivered).toBe(false);
    expect(logs.entries()).toContainEqual(
      expect.objectContaining({
        level: "error",
        event: "analytics.dispatch_failed",
        correlationId: "corr-fail",
        eventName: "approval_decided",
        eventId: "evt_1",
      }),
    );
    expect(logs.lines.join("")).not.toContain("owner@example.com");
  });

  it("uses a deterministic structured logger sink by default", async () => {
    const logs = captureLogs();
    const dispatcher = createAnalyticsDispatcher({ logger: logs.logger });

    const result = await dispatcher.dispatch(VALID_EVENT, { correlationId: "corr-log" });

    expect(result.delivered).toBe(true);
    const entry = logs.entries().find((item) => item["event"] === "analytics.event");
    expect(entry).toMatchObject({
      level: "info",
      correlationId: "corr-log",
      eventName: "approval_decided",
      eventId: "evt_1",
      userId: "usr_pseudonymous_123",
      platform: "android",
      appVersion: "1.2.3",
      locale: "en-US",
      properties: { approvalRequestId: "ar_123", decision: "approved" },
    });
  });
});
