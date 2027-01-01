import { readFileSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

import { describe, expect, it } from "vitest";

import type { AccountsDatabase } from "../../src/accounts/auth/types.js";
import { createApp, createCoreServices } from "../../src/app.js";
import { createAnalyticsDispatcher } from "../../src/analytics/index.js";
import { captureLogs } from "../helpers.js";
import {
  FakeAccountEmailDelivery,
  FakeIdentityVerifier,
} from "../accounts/helpers.js";
import { FakeAuthenticationServiceAccountManager } from "../accounts/self-service/helpers.js";
import { RecordingPushDelivery } from "../friends/helpers.js";
import { testModelGatewayConfig } from "../model-gateway/helpers.js";

const REPO_ROOT = fileURLToPath(new URL("../../../../", import.meta.url));
const CONTRACTS_API = join(REPO_ROOT, ".contracts", "api");

const EXPOSED_CONTRACT_ID =
  /^C-(?:00[2-9]|01\d|02[0-4]|025|026|027|035|036|037|038|043|044|045|046|05[0-5])-/;

interface ExpectedRoute {
  readonly method: string;
  readonly path: string;
}

function normalizeOpenApiPath(path: string): string {
  return path.replace(/\{([^}]+)\}/g, ":$1");
}

/** Read the frozen contract path files to derive the exposed Phase 1 + 2 surface. */
function readExposedContractRoutes(): ExpectedRoute[] {
  const openapi = readFileSync(join(CONTRACTS_API, "openapi.yaml"), "utf8");
  const lines = openapi.split(/\r?\n/);
  const routes: ExpectedRoute[] = [];

  for (let index = 0; index < lines.length; index += 1) {
    const pathMatch = /^  (\/[^:]+):$/.exec(lines[index] ?? "");
    if (pathMatch === null) {
      continue;
    }
    const path = pathMatch[1] ?? "";
    const refLine = lines[index + 1] ?? "";
    const refMatch = /\$ref: '\.\/paths\/(C-[^']+)'/.exec(refLine);
    if (refMatch === null || !EXPOSED_CONTRACT_ID.test(refMatch[1] ?? "")) {
      continue;
    }
    const pathFile = join(CONTRACTS_API, "paths", refMatch[1] ?? "");
    const pathYaml = readFileSync(pathFile, "utf8");
    for (const methodMatch of pathYaml.matchAll(/^(get|post|put|patch|delete):\s*$/gm)) {
      routes.push({
        method: (methodMatch[1] ?? "").toUpperCase(),
        path: normalizeOpenApiPath(path),
      });
    }
  }
  return routes;
}

function createSurfaceApp() {
  const logs = captureLogs();
  const services = createCoreServices({
    db: {} as AccountsDatabase,
    identityVerifier: new FakeIdentityVerifier(),
    emailDelivery: new FakeAccountEmailDelivery(),
    pushDelivery: new RecordingPushDelivery(),
    authAccountManager: new FakeAuthenticationServiceAccountManager(),
    analytics: createAnalyticsDispatcher({ sink: { write() {} } }),
    logger: logs.logger,
    modelGatewayConfig: testModelGatewayConfig(),
  });
  return createApp({ logger: logs.logger, services });
}

describe("Phase 1 and Phase 2 HTTP contract surface (C-002–C-027, C-035–C-038, C-043–C-046, C-050–C-055)", () => {
  it("exposes every frozen Phase 1 and Phase 2 path and method exactly once and mounts no retired C-001 or later-phase route", () => {
    const app = createSurfaceApp();
    const actualRoutes = app.routes
      .filter((route) => route.method !== "ALL")
      .map((route) => `${route.method} ${route.path}`);

    const expectedRoutes = readExposedContractRoutes()
      .map((route) => `${route.method} ${route.path}`)
      .sort();

    // `/healthz` is the Phase 0 readiness alias kept alongside the frozen
    // C-055 `/health` contract path.
    expect(expectedRoutes.length).toBeGreaterThan(40);
    expect([...actualRoutes].sort()).toEqual([...expectedRoutes, "GET /healthz"].sort());

    const counts = new Map<string, number>();
    for (const route of actualRoutes) {
      counts.set(route, (counts.get(route) ?? 0) + 1);
    }
    expect([...counts.entries()].filter(([, count]) => count !== 1)).toEqual([]);
    expect(actualRoutes.some((route) => route.includes("verification-code"))).toBe(false);
  });

  it("rejects every protected contract route without an owner session", async () => {
    const app = createSurfaceApp();
    const protectedRoutes: readonly [string, string][] = [
      ["DELETE", "/auth/session"],
      ["GET", "/account/legal-acceptances"],
      ["POST", "/account/legal-acceptances"],
      ["GET", "/account/onboarding"],
      ["POST", "/account/onboarding"],
      ["GET", "/account/personal-agent"],
      ["POST", "/account/personal-agent"],
      ["GET", "/account"],
      ["PATCH", "/account"],
      ["DELETE", "/account"],
      ["POST", "/account/deactivation"],
      ["POST", "/account/email-change"],
      ["PUT", "/account/email-change"],
      ["DELETE", "/account/email-change"],
      ["GET", "/account/sessions"],
      ["DELETE", "/account/sessions/missing-session"],
      ["GET", "/account/privacy-requests"],
      ["POST", "/account/privacy-requests"],
      ["GET", "/account/privacy-requests/missing-request/export"],
      ["GET", "/account/profile"],
      ["PUT", "/account/profile"],
      ["GET", "/friendships"],
      ["POST", "/friendships"],
      ["POST", "/friendships/missing-friendship/consent"],
      ["DELETE", "/friendships/missing-friendship"],
      ["POST", "/friendships/missing-friendship/block"],
      ["DELETE", "/friendships/missing-friendship/block"],
      ["GET", "/friend-groups"],
      ["POST", "/friend-groups"],
      ["PATCH", "/friend-groups/missing-group"],
      ["DELETE", "/friend-groups/missing-group"],
      ["GET", "/notifications"],
      ["PUT", "/notifications"],
      ["PUT", "/notifications/missing-notification/read"],
      ["POST", "/devices"],
      ["DELETE", "/devices/missing-device"],
      ["GET", "/safety-reports"],
      ["POST", "/safety-reports"],
      ["GET", "/policy-rules"],
      ["POST", "/policy-rules"],
      ["POST", "/policy-rules/validation"],
      ["PATCH", "/policy-rules/missing-rule"],
      ["DELETE", "/policy-rules/missing-rule"],
      ["GET", "/response-design"],
      ["PUT", "/response-design"],
      ["GET", "/memories"],
      ["POST", "/memories"],
      ["PATCH", "/memories/missing-memory"],
      ["DELETE", "/memories/missing-memory"],
      ["GET", "/approvals"],
      ["GET", "/approvals/missing-approval"],
      ["PATCH", "/approvals/missing-approval"],
      ["GET", "/owner-sessions"],
      ["POST", "/owner-sessions"],
      ["GET", "/owner-sessions/missing-session"],
      ["PATCH", "/owner-sessions/missing-session"],
      ["DELETE", "/owner-sessions/missing-session"],
      ["GET", "/owner-sessions/missing-session/messages"],
      ["POST", "/owner-sessions/missing-session/messages"],
    ];

    for (const [method, path] of protectedRoutes) {
      const response = await app.request(path, {
        method,
        headers: { "X-Correlation-Id": `auth-check-${method}-${path}` },
      });
      expect(response.status, `${method} ${path}`).toBe(401);
      const body = (await response.json()) as { code?: string; correlationId?: string };
      expect(body.code, `${method} ${path}`).toBe("unauthorized");
      expect(typeof body.correlationId, `${method} ${path}`).toBe("string");
    }
  });
});
