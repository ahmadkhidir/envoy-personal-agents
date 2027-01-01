import { Hono, type Context } from "hono";

import {
  authenticateBearer,
  parseRequest,
  readJsonBody,
} from "../accounts/auth/http.js";
import type { SessionAuthenticator } from "../accounts/auth/types.js";
import type { AppEnv } from "../http/context.js";
import { HttpError } from "../http/errors.js";
import {
  CreatePolicyRuleRequestSchema,
  UpdatePolicyRuleRequestSchema,
  ValidatePolicyRuleRequestSchema,
} from "./contracts.js";
import type { ControlsService } from "./controls-service.js";

export interface ControlsRouterDependencies {
  readonly controlsService: ControlsService;
  readonly authenticator: SessionAuthenticator;
}

function rejectUnexpectedQuery(c: Context<AppEnv>): void {
  const params = new URL(c.req.url).searchParams;
  for (const _key of params) {
    throw new HttpError(400, "invalid_request", "Check the request details and try again.");
  }
}

/** C-038 lists no 400 response; malformed or missing bodies map to 422 validation. */
async function readResponseDesignBody(c: Context<AppEnv>): Promise<unknown> {
  try {
    return await readJsonBody(c);
  } catch (error) {
    if (error instanceof HttpError && error.status === 400) {
      throw new HttpError(422, "validation_error", "Check the response design and try again.");
    }
    throw error;
  }
}

/**
 * HTTP routes for C-035 policy rules, C-036 conflict validation, C-037 rule
 * edit/delete, and C-038 response design, mounted at their exact frozen paths
 * behind owner bearer authentication.
 */
export function createControlsRouter(
  dependencies: ControlsRouterDependencies,
): Hono<AppEnv> {
  const app = new Hono<AppEnv>();
  const { controlsService, authenticator } = dependencies;

  app.get("/policy-rules", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    rejectUnexpectedQuery(c);
    const body = await controlsService.listPolicyRules(owner.accountId);
    return c.json(body, 200);
  });

  app.post("/policy-rules", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    rejectUnexpectedQuery(c);
    const input = parseRequest(CreatePolicyRuleRequestSchema, await readJsonBody(c));
    const rule = await controlsService.createPolicyRule(owner, input);
    return c.json(rule, 201);
  });

  app.post("/policy-rules/validation", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    rejectUnexpectedQuery(c);
    const input = parseRequest(
      ValidatePolicyRuleRequestSchema,
      await readJsonBody(c),
    );
    const result = await controlsService.validatePolicyRule(owner, input);
    return c.json(result, 200);
  });

  app.patch("/policy-rules/:policyRuleId", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    rejectUnexpectedQuery(c);
    const input = parseRequest(
      UpdatePolicyRuleRequestSchema,
      await readJsonBody(c),
    );
    const rule = await controlsService.updatePolicyRule(
      owner,
      c.req.param("policyRuleId"),
      input,
    );
    return c.json(rule, 200);
  });

  app.delete("/policy-rules/:policyRuleId", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    rejectUnexpectedQuery(c);
    await controlsService.deletePolicyRule(owner.accountId, c.req.param("policyRuleId"));
    return c.body(null, 204);
  });

  app.get("/response-design", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    rejectUnexpectedQuery(c);
    const design = await controlsService.getResponseDesign(owner);
    return c.json(design, 200);
  });

  app.put("/response-design", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    rejectUnexpectedQuery(c);
    const design = await controlsService.updateResponseDesign(
      owner,
      await readResponseDesignBody(c),
    );
    return c.json(design, 200);
  });

  return app;
}

/** Alias matching singular domain router naming used by some compositions. */
export const createControlRouter = createControlsRouter;
export type ControlRouterDependencies = ControlsRouterDependencies;
