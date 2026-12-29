import { spawnSync } from "node:child_process";
import { createServer } from "node:net";
import { fileURLToPath } from "node:url";

import { describe, expect, it } from "vitest";

import { loadConfig } from "../src/config/index.js";
import { startServer } from "../src/server.js";
import { captureLogs, validEnvironment } from "./helpers.js";

async function findFreePort(): Promise<number> {
  return new Promise((resolve, reject) => {
    const probe = createServer();
    probe.once("error", reject);
    probe.listen(0, "127.0.0.1", () => {
      const address = probe.address();
      if (address === null || typeof address === "string") {
        probe.close();
        reject(new Error("Could not allocate a local TCP port."));
        return;
      }
      const { port } = address;
      probe.close((error) => {
        if (error) {
          reject(error);
          return;
        }
        resolve(port);
      });
    });
  });
}

async function waitForListening(server: ReturnType<typeof startServer>["server"]): Promise<void> {
  if (server.listening) {
    return;
  }
  await new Promise<void>((resolve, reject) => {
    server.once("listening", () => resolve());
    server.once("error", reject);
  });
}

describe("Core Service boot (C-055)", () => {
  it("boots from validated config and serves the health contract", async () => {
    const port = await findFreePort();
    const config = loadConfig({
      ...validEnvironment,
      NODE_ENV: "test",
      HOST: "127.0.0.1",
      PORT: String(port),
    });
    const logs = captureLogs();
    const running = startServer(config, { logger: logs.logger });

    try {
      await waitForListening(running.server);
      const response = await fetch(`http://127.0.0.1:${port}/healthz`, {
        headers: { "X-Correlation-Id": "boot-test-correlation" },
      });

      expect(response.status).toBe(200);
      expect(await response.json()).toEqual({ status: "ok" });
      expect(logs.entries.find((entry) => entry["event"] === "server.started")).toMatchObject({
        nodeEnv: "test",
        correlationId: "system",
        port,
      });
    } finally {
      await running.close();
    }
  });

  it("fails fast with a clear stderr message when required config is missing", () => {
    const coreRoot = fileURLToPath(new URL("../", import.meta.url));
    const result = spawnSync(process.execPath, ["--import", "tsx", "src/server.ts"], {
      cwd: coreRoot,
      env: {},
      encoding: "utf8",
      timeout: 15_000,
    });

    expect(result.error).toBeUndefined();
    expect(result.status).toBe(1);
    expect(result.stdout).toBe("");
    expect(result.stderr).toContain("Invalid Core Service configuration");
    expect(result.stderr).toContain("DATABASE_URL");
    expect(result.stderr).toContain("PORT");
  });

  it("does not echo a malformed secret connection string during boot failure", () => {
    const coreRoot = fileURLToPath(new URL("../", import.meta.url));
    const result = spawnSync(process.execPath, ["--import", "tsx", "src/server.ts"], {
      cwd: coreRoot,
      env: {
        NODE_ENV: "test",
        HOST: "127.0.0.1",
        PORT: "3000",
        LOG_LEVEL: "info",
        DATABASE_URL: "mysql://owner:super-secret-password@localhost/envoy",
      },
      encoding: "utf8",
      timeout: 15_000,
    });

    expect(result.status).toBe(1);
    expect(result.stderr).toContain("DATABASE_URL");
    expect(result.stderr).not.toContain("super-secret-password");
  });
});
