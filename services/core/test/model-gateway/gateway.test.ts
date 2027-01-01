import { describe, expect, it } from "vitest";

import type { AnalyticsEvent } from "../../src/analytics/index.js";
import { ConfigError } from "../../src/config/index.js";
import {
  ModelGatewayValidationError,
  ModelTransportError,
} from "../../src/model-gateway/errors.js";
import {
  createModelGateway,
  type ModelGateway,
} from "../../src/model-gateway/gateway.js";
import { PROMPT_IDS, type PromptId } from "../../src/model-gateway/prompts.js";
import { captureLogs, type CapturedLogs } from "../helpers.js";
import {
  createAnalyticsCapture,
  FakeModelTransport,
  FakeModelUsageStore,
  MutableClock,
  successfulCompletion,
  testModelGatewayConfig,
  type AnalyticsCapture,
} from "./helpers.js";

type ModelStepEvent = Extract<AnalyticsEvent, { event_name: "model_step_completed" }>;

interface GatewayStack {
  readonly gateway: ModelGateway;
  readonly transport: FakeModelTransport;
  readonly usageStore: FakeModelUsageStore;
  readonly analytics: AnalyticsCapture;
  readonly logs: CapturedLogs;
  readonly clock: MutableClock;
  readonly sleeps: number[];
}

function createStack(envOverrides: NodeJS.ProcessEnv = {}): GatewayStack {
  const config = testModelGatewayConfig(envOverrides);
  const transport = new FakeModelTransport();
  const usageStore = new FakeModelUsageStore();
  const analytics = createAnalyticsCapture();
  const logs = captureLogs();
  const clock = new MutableClock();
  const sleeps: number[] = [];
  const gateway = createModelGateway({
    config,
    analytics: analytics.dispatcher,
    usageStore,
    transport,
    logger: logs.logger,
    clock: clock.now,
    sleep: async (delayMs) => {
      sleeps.push(delayMs);
      clock.advanceMs(delayMs);
    },
  });
  return { gateway, transport, usageStore, analytics, logs, clock, sleeps };
}

function stepEvent(stack: GatewayStack): ModelStepEvent {
  const record = stack.analytics.records[0];
  expect(record?.event.event_name).toBe("model_step_completed");
  return record?.event as ModelStepEvent;
}

const correlationId = "7d5e4a9e-7a54-4a6f-9e26-000000000001";
const baseContext = {
  correlationId,
  accountId: "11111111-1111-4111-8111-111111111111",
  personalAgentId: "22222222-2222-4222-8222-222222222222",
  ownerSessionId: "33333333-3333-4333-8333-333333333333",
  sessionId: "33333333-3333-4333-8333-333333333333",
  platform: "ios",
  locale: "en-US",
};

const promptFixtures: ReadonlyArray<{
  readonly promptId: PromptId;
  readonly output: unknown;
  readonly text: string;
}> = [
  {
    promptId: "feat003.turnAnswer",
    output: { answer: "Answer from confirmed context." },
    text: JSON.stringify({ answer: "Answer from confirmed context." }),
  },
  {
    promptId: "feat003.currentSessionSearch",
    output: { result: "You mentioned it earlier in this session." },
    text: JSON.stringify({ result: "You mentioned it earlier in this session." }),
  },
  {
    promptId: "feat003.memoryProposal",
    output: { label: "Preferred tea", detailText: "Drinks green tea." },
    text: JSON.stringify({ label: "Preferred tea", detailText: "Drinks green tea." }),
  },
  {
    promptId: "feat003.friendThreadProposal",
    output: { participants: ["account-1"], purpose: "Plan a hike." },
    text: JSON.stringify({ participants: ["account-1"], purpose: "Plan a hike." }),
  },
  {
    promptId: "feat003.addParticipantProposal",
    output: { friendThreadId: "thread-1", accountId: "account-2" },
    text: JSON.stringify({ friendThreadId: "thread-1", accountId: "account-2" }),
  },
];

describe("Model Gateway steps (architecture.md § Component: Model Gateway)", () => {
  it("covers every FEAT-003 prompt with its versioned instruction and structured output schema", async () => {
    for (const fixture of promptFixtures) {
      const stack = createStack();
      stack.transport.enqueue({ ...successfulCompletion, text: fixture.text });

      const result = await stack.gateway.complete({
        promptId: fixture.promptId,
        input: "Owner request with supplied context.",
        context: baseContext,
      });

      expect(result.status).toBe("completed");
      if (result.status === "completed") {
        expect(result.output).toEqual(fixture.output);
        expect(result.metadata.promptId).toBe(fixture.promptId);
        expect(result.metadata.promptVersion).toBe("1.0.0");
      }
      expect(stack.transport.requests[0]?.responseFormat).toBe("json");
      expect(stack.transport.requests[0]?.systemInstruction.length).toBeGreaterThan(20);
    }
    expect(PROMPT_IDS).toHaveLength(promptFixtures.length);
  });

  it("persists ModelUsageRecord and emits EVT-015 without input, output, or credentials", async () => {
    const stack = createStack();
    const ownerMessage = "PRIVATE_OWNER_MESSAGE_should_never_be_logged";
    const modelOutput = "PRIVATE_MODEL_OUTPUT_should_never_be_logged";
    stack.transport.enqueue({
      ...successfulCompletion,
      text: JSON.stringify({ answer: modelOutput }),
    });
    stack.transport.onComplete = () => stack.clock.advanceMs(250);

    const result = await stack.gateway.complete({
      promptId: "feat003.turnAnswer",
      input: ownerMessage,
      context: baseContext,
    });

    expect(result.status).toBe("completed");
    if (result.status === "completed") {
      expect(result.output).toEqual({ answer: modelOutput });
      expect(result.usage).toEqual({
        inputTokens: 42,
        outputTokens: 17,
        costMinor: 3,
        costCurrency: "USD",
      });
      expect(result.metadata.latencyMs).toBe(250);
      expect(result.metadata.promptVersion).toBe("1.0.0");
    }

    expect(stack.usageStore.records).toHaveLength(1);
    const record = stack.usageStore.records[0];
    expect(record).toMatchObject({
      featureId: "FEAT-003",
      accountId: baseContext.accountId,
      personalAgentId: baseContext.personalAgentId,
      ownerSessionId: baseContext.ownerSessionId,
      friendThreadId: null,
      provider: "OpenCode Go",
      modelVersion: "1.1",
      inputTokens: 42,
      outputTokens: 17,
      costMinor: 3,
      costCurrency: "USD",
    });
    expect(record?.createdAt.toISOString()).toBe("2027-01-01T12:00:00.250Z");

    const event = stepEvent(stack);
    expect(event.properties).toEqual({
      featureId: "FEAT-003",
      modelUsageRecordId: record?.id,
      correlation_id: correlationId,
      latency_ms: 250,
    });
    expect(event.user_id).toBe(baseContext.accountId);
    expect(event.session_id).toBe(baseContext.sessionId);

    const serializedEvent = JSON.stringify(stack.analytics.records);
    const serializedLogs = stack.logs.raw.join("\n");
    const apiKey = testModelGatewayConfig().apiKey;
    for (const secret of [ownerMessage, modelOutput, apiKey]) {
      expect(serializedEvent).not.toContain(secret);
      expect(serializedLogs).not.toContain(secret);
    }
    expect(serializedLogs).toContain("model.step.completed");
    expect(serializedLogs).toContain('"promptVersion":"1.0.0"');
  });

  it("retries transient timeouts and rate limits with bounded exponential backoff", async () => {
    const stack = createStack();
    stack.transport.enqueue(
      new ModelTransportError("timeout", "Model provider request timed out."),
      new ModelTransportError("rate_limited", "Model provider rate limited the request.", 429),
      successfulCompletion,
    );

    const result = await stack.gateway.complete({
      promptId: "feat003.turnAnswer",
      input: "Owner request.",
      context: baseContext,
    });

    expect(result.status).toBe("completed");
    expect(stack.transport.requests).toHaveLength(3);
    expect(stack.sleeps).toEqual([100, 200]);
    expect(stack.usageStore.records).toHaveLength(1);
    expect(stack.usageStore.records[0]?.inputTokens).toBe(42);
    expect(stepEvent(stack).properties.modelUsageRecordId).toBe(
      stack.usageStore.records[0]?.id,
    );
  });

  it("returns the FEAT-003 fallback after retries are exhausted", async () => {
    const stack = createStack();
    stack.transport.enqueue(
      new ModelTransportError("rate_limited", "Model provider rate limited the request.", 429),
      new ModelTransportError("rate_limited", "Model provider rate limited the request.", 429),
      new ModelTransportError("rate_limited", "Model provider rate limited the request.", 429),
    );

    const result = await stack.gateway.complete({
      promptId: "feat003.turnAnswer",
      input: "Owner request.",
      context: baseContext,
    });

    expect(result.status).toBe("fallback");
    if (result.status === "fallback") {
      expect(result.reason).toBe("rate_limited");
      expect(result.message).toBe(
        "I couldn't complete that just now. Please try rephrasing or clarifying your request.",
      );
    }
    expect(stack.transport.requests).toHaveLength(3);
    expect(stack.sleeps).toEqual([100, 200]);
    expect(stack.usageStore.records[0]).toMatchObject({
      inputTokens: 0,
      outputTokens: 0,
      costMinor: 0,
      costCurrency: "USD",
      provider: "OpenCode Go",
      modelVersion: "1.1",
    });
    expect(stepEvent(stack).properties.featureId).toBe("FEAT-003");
  });

  it("handles refusals deterministically without retrying", async () => {
    const stack = createStack();
    stack.transport.enqueue({
      ...successfulCompletion,
      refusal: true,
      text: "",
      inputTokens: 9,
      outputTokens: 0,
      costMinor: 1,
    });

    const result = await stack.gateway.complete({
      promptId: "feat003.friendThreadProposal",
      input: "Owner request.",
      context: baseContext,
    });

    expect(result.status).toBe("fallback");
    if (result.status === "fallback") {
      expect(result.reason).toBe("refusal");
    }
    expect(stack.transport.requests).toHaveLength(1);
    expect(stack.sleeps).toEqual([]);
    expect(stack.usageStore.records[0]).toMatchObject({
      inputTokens: 9,
      outputTokens: 0,
      costMinor: 1,
    });
    expect(stack.analytics.records).toHaveLength(1);
  });

  it("handles malformed model output deterministically without retrying", async () => {
    for (const malformedText of [
      "not-json",
      JSON.stringify({ result: "missing the answer field" }),
    ]) {
      const stack = createStack();
      stack.transport.enqueue({ ...successfulCompletion, text: malformedText });

      const result = await stack.gateway.complete({
        promptId: "feat003.turnAnswer",
        input: "Owner request.",
        context: baseContext,
      });

      expect(result.status).toBe("fallback");
      if (result.status === "fallback") {
        expect(result.reason).toBe("malformed_output");
      }
      expect(stack.transport.requests).toHaveLength(1);
      expect(stack.sleeps).toEqual([]);
      expect(stack.usageStore.records[0]).toMatchObject({
        inputTokens: 42,
        outputTokens: 17,
        costMinor: 3,
      });
      expect(stack.analytics.records).toHaveLength(1);
    }
  });

  it("returns the fallback before calling the provider when context exceeds the limit", async () => {
    const stack = createStack({ MODEL_GATEWAY_MAX_CONTEXT_CHARS: "256" });

    const result = await stack.gateway.complete({
      promptId: "feat003.turnAnswer",
      input: "x".repeat(257),
      context: baseContext,
    });

    expect(result.status).toBe("fallback");
    if (result.status === "fallback") {
      expect(result.reason).toBe("context_limit");
    }
    expect(stack.transport.requests).toHaveLength(0);
    expect(stack.usageStore.records[0]).toMatchObject({
      inputTokens: 0,
      outputTokens: 0,
      costMinor: 0,
    });
    expect(stack.analytics.records).toHaveLength(1);
  });

  it("rejects invalid gateway requests before any provider call or usage record", async () => {
    const stack = createStack();

    await expect(
      stack.gateway.complete({
        promptId: "unknown" as PromptId,
        input: "Owner request.",
        context: baseContext,
      }),
    ).rejects.toBeInstanceOf(ModelGatewayValidationError);

    await expect(
      stack.gateway.complete({
        promptId: "feat003.turnAnswer",
        input: "",
        context: baseContext,
      }),
    ).rejects.toBeInstanceOf(ModelGatewayValidationError);

    expect(stack.transport.requests).toHaveLength(0);
    expect(stack.usageStore.records).toHaveLength(0);
    expect(stack.analytics.records).toHaveLength(0);
  });

  it("does not block a completed model step when analytics dispatch fails", async () => {
    const stack = createStack();
    stack.transport.enqueue(successfulCompletion);
    const gateway = createModelGateway({
      config: testModelGatewayConfig(),
      analytics: {
        async dispatch() {
          throw new Error("analytics sink unavailable");
        },
      },
      usageStore: stack.usageStore,
      transport: stack.transport,
      logger: stack.logs.logger,
      clock: stack.clock.now,
      sleep: async () => undefined,
    });

    const result = await gateway.complete({
      promptId: "feat003.turnAnswer",
      input: "Owner request.",
      context: baseContext,
    });

    expect(result.status).toBe("completed");
    expect(stack.usageStore.records).toHaveLength(1);
    expect(stack.logs.raw.join("\n")).toContain("analytics.event_rejected");
  });

  it("refuses gateway construction without persistence or with an unpinned configuration", () => {
    const stack = createStack();
    expect(() =>
      createModelGateway({
        config: testModelGatewayConfig(),
        analytics: stack.analytics.dispatcher,
        transport: stack.transport,
      }),
    ).toThrow(ModelGatewayValidationError);

    expect(() =>
      createModelGateway({
        config: { ...testModelGatewayConfig(), model: "Another Model" },
        analytics: stack.analytics.dispatcher,
        usageStore: stack.usageStore,
        transport: stack.transport,
      }),
    ).toThrow(ConfigError);
  });
});
