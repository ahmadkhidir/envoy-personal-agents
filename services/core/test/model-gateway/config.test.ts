import { mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";

import { describe, expect, it } from "vitest";

import {
  ConfigError,
  DEFAULT_PINNED_MODEL_PATH,
  loadConfig,
  loadModelGatewayConfig,
  loadPinnedModelConfig,
  validateModelGatewayConfig,
} from "../../src/config/index.js";
import {
  testModelGatewayConfig,
  validModelGatewayEnv,
} from "./helpers.js";

describe("Model Gateway configuration (NFR-015, NFR-020)", () => {
  it("loads the pinned provider, model, decoding, endpoint, and credentials", async () => {
    const config = testModelGatewayConfig();

    const pin = JSON.parse(await readFile(DEFAULT_PINNED_MODEL_PATH, "utf8")) as Record<
      string,
      unknown
    >;
    expect(config.provider).toBe(pin["provider"]);
    expect(config.model).toBe(pin["model"]);
    expect(config.modelVersion).toBe(pin["modelVersion"]);
    expect(config.temperature).toBe(pin["temperature"]);
    expect(config.topP).toBe(pin["topP"]);
    expect(config.seed).toBe(pin["seed"]);
    expect(config.apiEndpoint).toBe(validModelGatewayEnv.MODEL_GATEWAY_API_ENDPOINT);
    expect(config.apiKey).toBe(validModelGatewayEnv.MODEL_GATEWAY_API_KEY);
    expect(config.timeoutMs).toBe(10_000);
    expect(config.maxRetries).toBe(2);
    expect(config.maxContextChars).toBe(32_000);
    expect(Object.isFrozen(config)).toBe(true);
  });

  it("exposes the model binding through loadConfig without requiring other providers", () => {
    const config = loadConfig({
      NODE_ENV: "test",
      HOST: "127.0.0.1",
      PORT: "3000",
      LOG_LEVEL: "info",
      DATABASE_URL: "postgresql://envoy_dev:envoy_dev_password@localhost:5432/envoy_dev",
      ...validModelGatewayEnv,
    });

    expect(config.providers?.modelGateway?.model).toBe("Muse Ember 1.1");
    expect(config.providers?.emailDelivery).toBeUndefined();
  });

  it("fails closed on missing variables with variable names only", () => {
    const secret = "ocg_super_secret_value_should_not_leak";
    try {
      loadModelGatewayConfig({
        ...validModelGatewayEnv,
        MODEL_GATEWAY_API_KEY: secret,
        MODEL_GATEWAY_API_ENDPOINT: "not-a-url",
        MODEL_GATEWAY_MODEL: undefined,
      });
      expect.unreachable("loadModelGatewayConfig should fail");
    } catch (error) {
      expect(error).toBeInstanceOf(ConfigError);
      const configError = error as ConfigError;
      expect(configError.message).toContain("MODEL_GATEWAY_MODEL");
      expect(configError.message).toContain("MODEL_GATEWAY_API_ENDPOINT");
      expect(configError.message).not.toContain(secret);
    }

    expect(() => loadModelGatewayConfig({})).toThrow(/MODEL_GATEWAY_PROVIDER/);
  });

  it.each([
    ["MODEL_GATEWAY_PROVIDER", "Another Provider"],
    ["MODEL_GATEWAY_MODEL", "Another Model"],
    ["MODEL_GATEWAY_MODEL_VERSION", "2.0"],
    ["MODEL_GATEWAY_TEMPERATURE", "0.5"],
    ["MODEL_GATEWAY_TOP_P", "0.9"],
    ["MODEL_GATEWAY_SEED", "7"],
  ])("refuses %s that differs from the pinned model configuration", (variable, value) => {
    const secret = validModelGatewayEnv.MODEL_GATEWAY_API_KEY;
    expect(() => testModelGatewayConfig({ [variable]: value })).toThrow(ConfigError);

    try {
      testModelGatewayConfig({ [variable]: value });
      expect.unreachable("mismatched pin should fail");
    } catch (error) {
      const configError = error as ConfigError;
      expect(configError.message).toContain(variable);
      expect(configError.message).not.toContain(value);
      expect(configError.message).not.toContain(secret);
    }
  });

  it.each([
    ["MODEL_GATEWAY_TEMPERATURE", "hot"],
    ["MODEL_GATEWAY_TOP_P", "0.0"],
    ["MODEL_GATEWAY_SEED", "1.5"],
    ["MODEL_GATEWAY_TIMEOUT_MS", "50"],
    ["MODEL_GATEWAY_MAX_RETRIES", "99"],
    ["MODEL_GATEWAY_MAX_CONTEXT_CHARS", "10"],
  ])("validates malformed %s without echoing the value", (variable, value) => {
    try {
      testModelGatewayConfig({ [variable]: value });
      expect.unreachable("invalid value should fail");
    } catch (error) {
      expect(error).toBeInstanceOf(ConfigError);
      const configError = error as ConfigError;
      expect(configError.message).toContain(variable);
      expect(configError.message).not.toContain(value);
    }
  });

  it("validates programmatic configuration against the pin", () => {
    const config = testModelGatewayConfig();
    expect(validateModelGatewayConfig(config)).toEqual(config);
    expect(() =>
      validateModelGatewayConfig({ ...config, seed: 99 }),
    ).toThrow(/MODEL_GATEWAY_SEED/);
    expect(() =>
      validateModelGatewayConfig({ ...config, apiKey: "line-one\nline-two" }),
    ).toThrow(/MODEL_GATEWAY_API_KEY/);
  });

  it("fails closed when the pinned model file is missing or malformed", async () => {
    const directory = await mkdtemp(join(tmpdir(), "envoy-model-pin-"));
    try {
      const missingPath = join(directory, "missing-pinned-model.json");
      expect(() => loadPinnedModelConfig(missingPath)).toThrow(/PINNED_MODEL_CONFIGURATION/);

      const malformedPath = join(directory, "malformed-pinned-model.json");
      await writeFile(malformedPath, JSON.stringify({ provider: "OpenCode Go" }), "utf8");
      expect(() => loadPinnedModelConfig(malformedPath)).toThrow(/PINNED_MODEL_CONFIGURATION/);
    } finally {
      await rm(directory, { recursive: true, force: true });
    }
  });
});
