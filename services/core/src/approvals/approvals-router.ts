import { Hono, type Context } from "hono";

import {
  authenticateBearer,
  getRequestCorrelationId,
  parseRequest,
  readJsonBody,
} from "../accounts/auth/http.js";
import type { SessionAuthenticator } from "../accounts/auth/types.js";
import type { AppEnv } from "../http/context.js";
import { HttpError } from "../http/errors.js";
import {
  DecideApprovalRequestSchema,
  ListApprovalsQuerySchema,
} from "./contracts.js";
import type { ApprovalsService } from "./approvals-service.js";

export interface ApprovalsRouterDependencies {
  readonly approvalsService: ApprovalsService;
  readonly authenticator: SessionAuthenticator;
}

function readQueryParams(c: Context<AppEnv>): Record<string, string> {
  const params = new URL(c.req.url).searchParams;
  const raw: Record<string, string> = {};
  for (const [key, value] of params) {
    if (Object.prototype.hasOwnProperty.call(raw, key)) {
      throw new HttpError(400, "invalid_request", "Check the request details and try again.");
    }
    raw[key] = value;
  }
  return raw;
}

function rejectUnexpectedQuery(c: Context<AppEnv>): void {
  const params = new URL(c.req.url).searchParams;
  for (const _key of params) {
    throw new HttpError(400, "invalid_request", "Check the request details and try again.");
  }
}

/**
 * HTTP routes for C-045 approval list with pending count and C-046 approval
 * detail plus decision, mounted at their exact frozen paths behind owner
 * bearer authentication (FEAT-007).
 */
export function createApprovalsRouter(
  dependencies: ApprovalsRouterDependencies,
): Hono<AppEnv> {
  const app = new Hono<AppEnv>();
  const { approvalsService, authenticator } = dependencies;

  app.get("/approvals", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const query = parseRequest(ListApprovalsQuerySchema, readQueryParams(c));
    const response = await approvalsService.listApprovals(
      owner.accountId,
      query.status,
    );
    return c.json(response, 200);
  });

  app.get("/approvals/:approvalRequestId", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    rejectUnexpectedQuery(c);
    const view = await approvalsService.getApproval(
      owner.accountId,
      c.req.param("approvalRequestId"),
    );
    return c.json(view, 200);
  });

  app.patch("/approvals/:approvalRequestId", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    rejectUnexpectedQuery(c);
    const input = parseRequest(
      DecideApprovalRequestSchema,
      await readJsonBody(c),
    );
    const result = await approvalsService.decideApproval(
      owner.accountId,
      c.req.param("approvalRequestId"),
      input,
      {
        correlationId: getRequestCorrelationId(c),
        sessionId: owner.session.id,
        platform: owner.session.platform,
        locale: owner.account.locale,
      },
    );
    return c.json(result, 200);
  });

  return app;
}

/** Singular alias matching the approval request route vocabulary. */
export const createApprovalRouter = createApprovalsRouter;
export type ApprovalRouterDependencies = ApprovalsRouterDependencies;
