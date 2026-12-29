import { describe, expect, it } from "vitest";

import { ConfigError, loadConfig } from "../src/config/index.js";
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
