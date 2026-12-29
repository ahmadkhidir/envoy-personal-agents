import { Hono } from "hono";

import {
  authenticateBearer,
  getRequestCorrelationId,
  parseRequest,
  readJsonBody,
} from "../accounts/auth/http.js";
import type { SessionAuthenticator } from "../accounts/auth/types.js";
import type { AppEnv } from "../http/context.js";
import { CreatePrivacyRequestRequestSchema } from "./contracts.js";
import type { PrivacyService } from "./privacy-service.js";

export interface PrivacyRouterDependencies {
  readonly privacyService: PrivacyService;
  readonly authenticator: SessionAuthenticator;
}

/**
 * HTTP routes for C-016 privacy requests and C-017 completed export download,
 * mounted at their exact frozen paths behind owner bearer authentication.
 */
export function createPrivacyRouter(
  dependencies: PrivacyRouterDependencies,
): Hono<AppEnv> {
  const app = new Hono<AppEnv>();
  const { privacyService, authenticator } = dependencies;

  app.get("/account/privacy-requests", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const items = await privacyService.listPrivacyRequests(owner.accountId);
    return c.json({ items }, 200);
  });

  app.post("/account/privacy-requests", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const input = parseRequest(
      CreatePrivacyRequestRequestSchema,
      await readJsonBody(c),
    );
    const correlationId = getRequestCorrelationId(c);
    const result = await privacyService.createPrivacyRequest(owner.accountId, input, {
      correlationId,
      sessionId: owner.session.id,
      platform: owner.session.platform,
      locale: owner.account.locale,
    });
    return c.json(result.request, result.created ? 201 : 200);
  });

  app.get("/account/privacy-requests/:privacyRequestId/export", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const privacyRequestId = c.req.param("privacyRequestId");
    const download = await privacyService.downloadPrivacyExport(
      owner.accountId,
      privacyRequestId,
      {
        correlationId: getRequestCorrelationId(c),
        sessionId: owner.session.id,
        platform: owner.session.platform,
        locale: owner.account.locale,
      },
    );
    return c.body(JSON.stringify(download.payload), 200, {
      "Content-Type": "application/json; charset=utf-8",
      "Content-Disposition": `attachment; filename="${download.fileName}"`,
    });
  });

  return app;
}

/** Alias matching the domain folder name used by router composition. */
export const createPrivacyRequestsRouter = createPrivacyRouter;
export type PrivacyRequestsRouterDependencies = PrivacyRouterDependencies;
