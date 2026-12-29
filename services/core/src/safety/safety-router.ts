import { Hono, type Context } from "hono";

import {
  authenticateBearer,
  parseRequest,
  readJsonBody,
} from "../accounts/auth/http.js";
import type { SessionAuthenticator } from "../accounts/auth/types.js";
import type { AppEnv } from "../http/context.js";
import { HttpError } from "../http/errors.js";
import { CreateSafetyReportRequestSchema } from "./contracts.js";
import type { SafetyService } from "./safety-service.js";

export interface SafetyRouterDependencies {
  readonly safetyService: SafetyService;
  readonly authenticator: SessionAuthenticator;
}

function rejectUnexpectedQuery(c: Context<AppEnv>): void {
  const params = new URL(c.req.url).searchParams;
  for (const _key of params) {
    throw new HttpError(400, "invalid_request", "Check the request details and try again.");
  }
}

/**
 * HTTP routes for C-054 owner safety report history and filing, mounted at
 * their exact frozen paths behind owner bearer authentication. Every response
 * is scoped to the authenticated reporter.
 */
export function createSafetyRouter(
  dependencies: SafetyRouterDependencies,
): Hono<AppEnv> {
  const app = new Hono<AppEnv>();
  const { safetyService, authenticator } = dependencies;

  app.get("/safety-reports", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    rejectUnexpectedQuery(c);
    const items = await safetyService.listSafetyReports(owner.accountId);
    return c.json({ items }, 200);
  });

  app.post("/safety-reports", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    rejectUnexpectedQuery(c);
    const input = parseRequest(CreateSafetyReportRequestSchema, await readJsonBody(c));
    const report = await safetyService.createSafetyReport(owner.accountId, input);
    return c.json(report, 201);
  });

  return app;
}

/** Plural alias matching the router composition vocabulary. */
export const createSafetyReportsRouter = createSafetyRouter;
export type SafetyReportsRouterDependencies = SafetyRouterDependencies;
