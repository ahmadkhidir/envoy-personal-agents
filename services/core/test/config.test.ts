import { describe, expect, it } from "vitest";

import {
  ConfigError,
  loadAuthenticationServiceConfig,
  loadConfig,
  loadEmailDeliveryConfig,
  loadProviderConfig,
  loadPushNotificationConfig,
} from "../src/config/index.js";
import { validEnvironment } from "./helpers.js";

describe("loadConfig", () => {
  it("parses the complete runtime environment into a frozen config", () => {
    const config = loadConfig({ ...validEnvironment, EXTRA_VALUE: "ignored" });

    expect(config).toEqual({
      nodeEnv: "test",
      host: "127.0.0.1",
      port: 3000,
      logLevel: "info",
      databaseUrl: validEnvironment["DATABASE_URL"],
    });
    expect(Object.isFrozen(config)).toBe(true);
  });

  it("fails fast when required variables are absent", () => {
    expect(() => loadConfig({})).toThrow(ConfigError);

    try {
      loadConfig({});
      expect.unreachable("loadConfig should fail");
    } catch (error) {
      expect(error).toBeInstanceOf(ConfigError);
      const configError = error as ConfigError;
      expect(configError.message).toContain("Invalid Core Service configuration");
      for (const variable of ["NODE_ENV", "HOST", "PORT", "LOG_LEVEL", "DATABASE_URL"]) {
        expect(configError.message).toContain(variable);
      }
    }
  });

  it.each([["0"], ["65536"], ["abc"], ["3000.5"], [""]])(
    "rejects invalid PORT value %j",
    (port) => {
      expect(() => loadConfig({ ...validEnvironment, PORT: port })).toThrow(/PORT/);
    },
  );

  it.each([
    ["http://localhost:5432/envoy"],
    ["not-a-url"],
    ["postgresql:///missing-host"],
  ])("rejects invalid DATABASE_URL %j", (databaseUrl) => {
    expect(() => loadConfig({ ...validEnvironment, DATABASE_URL: databaseUrl })).toThrow(
      /DATABASE_URL/,
    );
  });

  it("rejects invalid enum values without echoing secret values", () => {
    try {
      loadConfig({
        ...validEnvironment,
        LOG_LEVEL: "verbose",
        DATABASE_URL: "mysql://owner:super-secret-password@localhost/envoy",
      });
      expect.unreachable("loadConfig should fail");
    } catch (error) {
      expect(error).toBeInstanceOf(ConfigError);
      const configError = error as ConfigError;
      expect(configError.message).toContain("LOG_LEVEL");
      expect(configError.message).toContain("DATABASE_URL");
      expect(configError.message).not.toContain("super-secret-password");
    }
  });
});

describe("provider settings (ADR-003, NFR-015)", () => {
  const providerEnvironment = {
    ...validEnvironment,
    RESEND_API_KEY: "re_test_secret_key_123456",
    EMAIL_FROM_ADDRESS: "Envoy Security <security@envoy.test>",
    FIREBASE_PROJECT_ID: "envoy-test",
    FIREBASE_CLIENT_EMAIL: "firebase-adminsdk@envoy-test.iam.gserviceaccount.com",
    FIREBASE_PRIVATE_KEY: "line-one\\nline-two",
  } as const satisfies NodeJS.ProcessEnv;

  it("keeps Phase 0 config unchanged when no provider settings are supplied", () => {
    const config = loadConfig(validEnvironment);

    expect("providers" in config).toBe(false);
    expect(Object.keys(config).sort()).toEqual(
      ["databaseUrl", "host", "logLevel", "nodeEnv", "port"].sort(),
    );
  });

  it("loads and freezes validated Email Delivery, Authentication, and Push settings", () => {
    const config = loadConfig(providerEnvironment);

    expect(config.nodeEnv).toBe("test");
    expect(config.providers).toEqual({
      emailDelivery: {
        provider: "resend",
        apiKey: "re_test_secret_key_123456",
        fromAddress: "Envoy Security <security@envoy.test>",
      },
      authenticationService: {
        provider: "firebase",
        projectId: "envoy-test",
        clientEmail: "firebase-adminsdk@envoy-test.iam.gserviceaccount.com",
        privateKey: "line-one\nline-two",
      },
      pushNotification: {
        provider: "fcm",
        projectId: "envoy-test",
        clientEmail: "firebase-adminsdk@envoy-test.iam.gserviceaccount.com",
        privateKey: "line-one\nline-two",
      },
    });
    expect(Object.isFrozen(config)).toBe(true);
    expect(Object.isFrozen(config.providers)).toBe(true);
    expect(Object.isFrozen(config.providers?.emailDelivery)).toBe(true);
    expect(Object.isFrozen(config.providers?.authenticationService)).toBe(true);
    expect(Object.isFrozen(config.providers?.pushNotification)).toBe(true);
  });

  it("supports EMAIL_FROM fallback and explicit FCM overrides", () => {
    const email = loadEmailDeliveryConfig({
      RESEND_API_KEY: "re_key",
      EMAIL_FROM: "security@envoy.test",
    });
    expect(email.fromAddress).toBe("security@envoy.test");

    const preferred = loadEmailDeliveryConfig({
      RESEND_API_KEY: "re_key",
      EMAIL_FROM_ADDRESS: "security@envoy.test",
      EMAIL_FROM: "fallback@envoy.test",
    });
    expect(preferred.fromAddress).toBe("security@envoy.test");

    const push = loadPushNotificationConfig({
      ...providerEnvironment,
      FCM_PROJECT_ID: "envoy-push",
      FCM_CLIENT_EMAIL: "push@envoy-push.iam.gserviceaccount.com",
      FCM_PRIVATE_KEY: "push-key-line-one\\npush-key-line-two",
    });
    expect(push).toEqual({
      provider: "fcm",
      projectId: "envoy-push",
      clientEmail: "push@envoy-push.iam.gserviceaccount.com",
      privateKey: "push-key-line-one\npush-key-line-two",
    });
  });

  it("fails closed on partial or malformed provider settings without echoing secrets", () => {
    const apiKey = "re_super_secret_provider_key";
    const privateKey = "super-secret-private-key-material";
    try {
      loadConfig({
        ...validEnvironment,
        RESEND_API_KEY: apiKey,
        EMAIL_FROM_ADDRESS: "not-an-email",
        FIREBASE_PROJECT_ID: "envoy-test",
        FIREBASE_CLIENT_EMAIL: "not-an-email",
        FIREBASE_PRIVATE_KEY: privateKey,
      });
      expect.unreachable("loadConfig should fail");
    } catch (error) {
      expect(error).toBeInstanceOf(ConfigError);
      const configError = error as ConfigError;
      expect(configError.message).toContain("EMAIL_FROM_ADDRESS");
      expect(configError.message).toContain("FIREBASE_CLIENT_EMAIL");
      expect(configError.message).not.toContain(apiKey);
      expect(configError.message).not.toContain(privateKey);
      expect(configError.message).not.toContain("super-secret-password");
    }

    expect(() =>
      loadEmailDeliveryConfig({ RESEND_API_KEY: apiKey }),
    ).toThrow(ConfigError);
    expect(() => loadAuthenticationServiceConfig({})).toThrow(ConfigError);
    expect(() => loadPushNotificationConfig({})).toThrow(ConfigError);

    try {
      loadProviderConfig({});
      expect.unreachable("loadProviderConfig should fail");
    } catch (error) {
      expect(error).toBeInstanceOf(ConfigError);
      const configError = error as ConfigError;
      for (const variable of [
        "RESEND_API_KEY",
        "EMAIL_FROM_ADDRESS",
        "FIREBASE_PROJECT_ID",
        "FIREBASE_CLIENT_EMAIL",
        "FIREBASE_PRIVATE_KEY",
        "FCM_PROJECT_ID",
      ]) {
        expect(configError.message).toContain(variable);
      }
    }
  });

  it("loads all provider settings together when complete", () => {
    const providers = loadProviderConfig(providerEnvironment);

    expect(providers.emailDelivery.apiKey).toBe("re_test_secret_key_123456");
    expect(providers.authenticationService.projectId).toBe("envoy-test");
    expect(providers.pushNotification.projectId).toBe("envoy-test");
    expect(Object.isFrozen(providers)).toBe(true);
  });
});
