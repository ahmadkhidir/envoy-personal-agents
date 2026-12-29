import { Hono } from "hono";

import type { AppEnv } from "../../http/context.js";
import { HttpError } from "../../http/errors.js";
import {
  authenticateBearer,
  getRequestCorrelationId,
} from "../auth/http.js";
import { projectPersonalAgent } from "../auth/projections.js";
import type { SessionAuthenticator } from "../auth/types.js";
import type { ProvisioningService } from "./provisioning-service.js";

export interface ProvisioningRouterDependencies {
  readonly provisioningService: ProvisioningService;
  readonly authenticator: SessionAuthenticator;
}

/**
 * HTTP routes for C-010 personal agent provisioning and status, mounted at
 * the frozen `/account/personal-agent` path.
 */
export function createProvisioningRouter(
  dependencies: ProvisioningRouterDependencies,
): Hono<AppEnv> {
  const app = new Hono<AppEnv>();
  const { provisioningService, authenticator } = dependencies;

  app.get("/account/personal-agent", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const agent = await provisioningService.getPersonalAgent(owner.accountId);
    if (agent === null) {
      throw new HttpError(
        404,
        "personal_agent_not_found",
        "Your personal agent has not been provisioned yet.",
      );
    }
    return c.json(projectPersonalAgent(agent), 200);
  });

  app.post("/account/personal-agent", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const correlationId = getRequestCorrelationId(c);
    const result = await provisioningService.provision(owner.accountId, {
      correlationId,
      sessionId: owner.session.id,
      platform: owner.session.platform,
      locale: owner.account.locale,
    });
    return c.json(projectPersonalAgent(result.agent), result.created ? 201 : 200);
  });

  return app;
}
