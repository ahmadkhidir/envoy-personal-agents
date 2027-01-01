import { describe, expect, it } from "vitest";
import {
  LiveGatewayConfigurationError,
  PLACEHOLDER_API_ENDPOINT,
  PLACEHOLDER_API_KEY,
  createEvaluationGateway,
  resolveModelGatewayConfig,
} from "../src/model-gateway.js";
import { parsePinnedConfig } from "../src/config.js";
import { FakeModelTransport, validGatewayEnv } from "./helpers.js";

const pinned = parsePinnedConfig({
  provider: "OpenCode Go",
  model: "Muse Ember 1.1",
  modelVersion: "1.1",
  temperature: 0,
  topP: 1,
  seed: 0,
});

describe("live Model Gateway client wiring (NFR-020 to NFR-022)", () => {
  it("loads and validates the pinned gateway configuration from environment variables", () => {
    const config = resolveModelGatewayConfig(validGatewayEnv, pinned);
    expect(config.provider).toBe(pinned.provider);
    expect(config.model).toBe(pinned.model);
    expect(config.modelVersion).toBe(pinned.modelVersion);
    expect(config.temperature).toBe(pinned.temperature);
    expect(config.topP).toBe(pinned.topP);
    expect(config.seed).toBe(pinned.seed);
    expect(config.apiEndpoint).toBe(validGatewayEnv.MODEL_GATEWAY_API_ENDPOINT);
    expect(config.apiKey).toBe(validGatewayEnv.MODEL_GATEWAY_API_KEY);
  });

  it("fails closed with variable names only when credentials are missing", () => {
    try {
      resolveModelGatewayConfig({}, pinned);
      expect.unreachable("missing gateway config should throw");
    } catch (error) {
      expect(error).toBeInstanceOf(LiveGatewayConfigurationError);
      const message = (error as LiveGatewayConfigurationError).message;
      expect(message).toContain("MODEL_GATEWAY_API_KEY");
      expect(message).toContain("MODEL_GATEWAY_PROVIDER");
      expect(message).not.toContain("ocg_");
    }
  });

  it("rejects placeholder credentials and the example endpoint as missing live configuration", () => {
    expect(() =>
      resolveModelGatewayConfig({ ...validGatewayEnv, MODEL_GATEWAY_API_KEY: PLACEHOLDER_API_KEY }, pinned),
    ).toThrow(/MODEL_GATEWAY_API_KEY: placeholder credential/);

    expect(() =>
      resolveModelGatewayConfig(
        { ...validGatewayEnv, MODEL_GATEWAY_API_ENDPOINT: PLACEHOLDER_API_ENDPOINT },
        pinned,
      ),
    ).toThrow(/MODEL_GATEWAY_API_ENDPOINT: example endpoint/);
  });

  it("refuses configuration whose decoding or model pin differs from the pinned model", () => {
    const secret = validGatewayEnv.MODEL_GATEWAY_API_KEY ?? "";
    try {
      resolveModelGatewayConfig(
        {
          ...validGatewayEnv,
          MODEL_GATEWAY_MODEL_VERSION: "9.9",
          MODEL_GATEWAY_SEED: "42",
        },
        pinned,
      );
      expect.unreachable("mismatched pin should fail");
    } catch (error) {
      const message = (error as Error).message;
      expect(error).toBeInstanceOf(LiveGatewayConfigurationError);
      expect(message).toContain("MODEL_GATEWAY_MODEL_VERSION");
      expect(message).toContain("MODEL_GATEWAY_SEED");
      expect(message).not.toContain("9.9");
      expect(message).not.toContain(secret);
    }
  });

  it("completes through the real Model Gateway with an injected fake transport and captures usage", async () => {
    const config = resolveModelGatewayConfig(validGatewayEnv, pinned);
    const transport = new FakeModelTransport(() => ({
      text: JSON.stringify({ answer: "A grounded answer." }),
      refusal: false,
      inputTokens: 21,
      outputTokens: 9,
      costMinor: 2,
      costCurrency: "USD",
    }));
    const stack = createEvaluationGateway({ config, transport });

    const result = await stack.gateway.complete({
      promptId: "feat003.turnAnswer",
      input: "Synthetic owner request.",
      context: { correlationId: "eval-gateway-test" },
    });

    expect(result.status).toBe("completed");
    expect(transport.requests).toHaveLength(1);
    expect(stack.usageStore.records).toHaveLength(1);
    expect(stack.usageStore.records[0]).toMatchObject({
      featureId: "FEAT-003",
      provider: pinned.provider,
      modelVersion: pinned.modelVersion,
      inputTokens: 21,
      outputTokens: 9,
      costMinor: 2,
      costCurrency: "USD",
    });
    expect(stack.analytics.records).toHaveLength(1);
    expect(stack.analytics.records[0]?.correlationId).toBe("eval-gateway-test");
  });
});
