import { spawn, spawnSync, type ChildProcessWithoutNullStreams } from "node:child_process";
import { generateKeyPairSync } from "node:crypto";
import { createServer } from "node:net";
import { fileURLToPath } from "node:url";

import { afterAll, beforeAll, describe, expect, it } from "vitest";

import { runMigrations } from "../../src/db/migrate.js";
import {
  createTemporaryDatabase,
  type TemporaryDatabase,
} from "../database-helpers.js";
import { validEnvironment } from "../helpers.js";
import { validModelGatewayEnv } from "../model-gateway/helpers.js";

const coreRoot = fileURLToPath(new URL("../../", import.meta.url));

let database: TemporaryDatabase;

beforeAll(async () => {
  database = await createTemporaryDatabase();
  await runMigrations({ databaseUrl: database.url });
}, 60_000);

afterAll(async () => {
  await database.drop();
});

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

function providerEnvironment(options: { readonly model?: boolean } = {}): Record<string, string> {
  const { privateKey } = generateKeyPairSync("rsa", {
    modulusLength: 2_048,
    privateKeyEncoding: { type: "pkcs8", format: "pem" },
    publicKeyEncoding: { type: "spki", format: "pem" },
  });
  return {
    RESEND_API_KEY: "re_test_secret_key_123456",
    EMAIL_FROM_ADDRESS: "Envoy Security <security@envoy.test>",
    FIREBASE_PROJECT_ID: "envoy-test",
    FIREBASE_CLIENT_EMAIL: "firebase-adminsdk@envoy-test.iam.gserviceaccount.com",
    FIREBASE_PRIVATE_KEY: privateKey.replace(/\n/g, "\\n"),
    ...(options.model === false ? {} : validModelGatewayEnv),
  };
}

function spawnServer(port: number, extraEnv: Record<string, string>): {
  readonly child: ChildProcessWithoutNullStreams;
  readonly logs: Record<string, unknown>[];
  readonly stderr: string[];
} {
  const child = spawn(process.execPath, ["--import", "tsx", "src/server.ts"], {
    cwd: coreRoot,
    env: {
      ...validEnvironment,
      NODE_ENV: "test",
      HOST: "127.0.0.1",
      PORT: String(port),
      DATABASE_URL: database.url,
      ...extraEnv,
    },
    stdio: ["ignore", "pipe", "pipe"],
  });
  const logs: Record<string, unknown>[] = [];
  const stderr: string[] = [];
  let pending = "";
  child.stdout.setEncoding("utf8");
  child.stdout.on("data", (chunk: string) => {
    pending += chunk;
    const lines = pending.split("\n");
    pending = lines.pop() ?? "";
    for (const line of lines) {
      if (line.trim() !== "") {
        logs.push(JSON.parse(line) as Record<string, unknown>);
      }
    }
  });
  child.stderr.setEncoding("utf8");
  child.stderr.on("data", (chunk: string) => {
    stderr.push(chunk);
  });
  return { child, logs, stderr };
}

async function waitForLog(
  context: ReturnType<typeof spawnServer>,
  event: string,
  timeoutMs = 20_000,
): Promise<Record<string, unknown>> {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    const found = context.logs.find((entry) => entry["event"] === event);
    if (found !== undefined) {
      return found;
    }
    if (context.child.exitCode !== null) {
      throw new Error(
        `Server exited before ${event}: logs=${JSON.stringify(context.logs)} stderr=${context.stderr.join("")}`,
      );
    }
    await new Promise((resolve) => setTimeout(resolve, 25));
  }
  throw new Error(
    `Timed out waiting for ${event}: logs=${JSON.stringify(context.logs)} stderr=${context.stderr.join("")}`,
  );
}

function waitForExit(child: ChildProcessWithoutNullStreams): Promise<{
  code: number | null;
  signal: NodeJS.Signals | null;
}> {
  return new Promise((resolve) => {
    child.once("exit", (code, signal) => resolve({ code, signal }));
  });
}

describe("Core Service server composition boot", () => {
  it(
    "boots with full provider configuration and serves health plus composed contract routes",
    async () => {
      const port = await findFreePort();
      const context = spawnServer(port, providerEnvironment());
      const exited = waitForExit(context.child);

      try {
        await waitForLog(context, "server.started");

        const healthResponse = await fetch(`http://127.0.0.1:${port}/health`, {
          headers: { "X-Correlation-Id": "boot-full-health" },
        });
        expect(healthResponse.status).toBe(200);
        expect(await healthResponse.json()).toEqual({ status: "ok" });

        const documentsResponse = await fetch(
          `http://127.0.0.1:${port}/legal-documents`,
          { headers: { "X-Correlation-Id": "boot-full-documents" } },
        );
        expect(documentsResponse.status).toBe(200);
        const documentsBody = (await documentsResponse.json()) as {
          items?: Record<string, unknown>[];
        };
        expect(documentsBody.items).toHaveLength(3);
        expect(documentsBody.items?.map((item) => item["documentType"]).sort()).toEqual([
          "aiDisclosure",
          "privacy",
          "terms",
        ]);

        const unauthenticatedAccount = await fetch(`http://127.0.0.1:${port}/account`, {
          headers: { "X-Correlation-Id": "boot-full-account" },
        });
        expect(unauthenticatedAccount.status).toBe(401);
        expect(await unauthenticatedAccount.json()).toMatchObject({
          code: "unauthorized",
          correlationId: "boot-full-account",
        });

        for (const path of ["/owner-sessions", "/policy-rules", "/memories", "/approvals"]) {
          const response = await fetch(`http://127.0.0.1:${port}${path}`, {
            headers: { "X-Correlation-Id": `boot-full-${path.slice(1)}` },
          });
          expect(response.status, path).toBe(401);
          expect(await response.json(), path).toMatchObject({
            code: "unauthorized",
            correlationId: `boot-full-${path.slice(1)}`,
          });
        }

        expect(context.child.kill("SIGTERM")).toBe(true);
        expect(await exited).toEqual({ code: 0, signal: null });
        expect(context.stderr.join("")).toBe("");

        const serializedLogs = JSON.stringify(context.logs);
        expect(serializedLogs).not.toContain("re_test_secret_key_123456");
        expect(serializedLogs).not.toContain(validModelGatewayEnv.MODEL_GATEWAY_API_KEY);
        expect(serializedLogs).not.toContain("PRIVATE KEY");
        expect(serializedLogs).not.toContain(
          decodeURIComponent(new URL(database.url).password ?? ""),
        );
        expect(context.logs.map((entry) => entry["event"])).toEqual(
          expect.arrayContaining([
            "server.started",
            "request.completed",
            "server.stopping",
            "server.stopped",
          ]),
        );
      } finally {
        if (context.child.exitCode === null) {
          context.child.kill("SIGKILL");
          await exited;
        }
      }
    },
    30_000,
  );

  it("fails fast when required provider configuration is missing outside test baseline", () => {
    const result = spawnSync(process.execPath, ["--import", "tsx", "src/server.ts"], {
      cwd: coreRoot,
      env: {
        ...validEnvironment,
        NODE_ENV: "production",
      },
      encoding: "utf8",
      timeout: 15_000,
    });

    expect(result.error).toBeUndefined();
    expect(result.status).toBe(1);
    expect(result.stdout).toBe("");
    expect(result.stderr).toContain("Invalid Core Service configuration");
    expect(result.stderr).toContain("RESEND_API_KEY");
    expect(result.stderr).toContain("FIREBASE_PROJECT_ID");
    expect(result.stderr).toContain("MODEL_GATEWAY_PROVIDER");
    expect(result.stderr).toContain("MODEL_GATEWAY_API_KEY");
    expect(result.stderr).not.toContain("envoy_dev_password");
  });

  it("fails fast when model credentials are missing without echoing configured secrets", () => {
    const result = spawnSync(process.execPath, ["--import", "tsx", "src/server.ts"], {
      cwd: coreRoot,
      env: {
        ...validEnvironment,
        NODE_ENV: "production",
        ...providerEnvironment({ model: false }),
      },
      encoding: "utf8",
      timeout: 15_000,
    });

    expect(result.error).toBeUndefined();
    expect(result.status).toBe(1);
    expect(result.stdout).toBe("");
    expect(result.stderr).toContain("Invalid Core Service configuration");
    expect(result.stderr).toContain("MODEL_GATEWAY_PROVIDER");
    expect(result.stderr).toContain("MODEL_GATEWAY_MODEL");
    expect(result.stderr).toContain("MODEL_GATEWAY_MODEL_VERSION");
    expect(result.stderr).toContain("MODEL_GATEWAY_TEMPERATURE");
    expect(result.stderr).toContain("MODEL_GATEWAY_TOP_P");
    expect(result.stderr).toContain("MODEL_GATEWAY_SEED");
    expect(result.stderr).toContain("MODEL_GATEWAY_API_ENDPOINT");
    expect(result.stderr).toContain("MODEL_GATEWAY_API_KEY");
    expect(result.stderr).not.toContain("re_test_secret_key_123456");
    expect(result.stderr).not.toContain("envoy_dev_password");
  });

  it("fails fast on partial provider configuration without echoing configured secrets", () => {
    const result = spawnSync(process.execPath, ["--import", "tsx", "src/server.ts"], {
      cwd: coreRoot,
      env: {
        ...validEnvironment,
        NODE_ENV: "test",
        RESEND_API_KEY: "re_partial_secret_value",
        EMAIL_FROM_ADDRESS: "security@envoy.test",
      },
      encoding: "utf8",
      timeout: 15_000,
    });

    expect(result.error).toBeUndefined();
    expect(result.status).toBe(1);
    expect(result.stdout).toBe("");
    expect(result.stderr).toContain("Invalid Core Service configuration");
    expect(result.stderr).toContain("FIREBASE_PROJECT_ID");
    expect(result.stderr).not.toContain("re_partial_secret_value");
    expect(result.stderr).not.toContain("envoy_dev_password");
  });
});
