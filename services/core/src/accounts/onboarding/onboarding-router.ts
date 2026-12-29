import { Hono } from "hono";

import type { AppEnv } from "../../http/context.js";
import {
  authenticateBearer,
  getRequestCorrelationId,
} from "../auth/http.js";
import type { SessionAuthenticator } from "../auth/types.js";
import type { OnboardingService } from "./onboarding-service.js";

export interface OnboardingRouterDependencies {
  readonly onboardingService: OnboardingService;
  readonly authenticator: SessionAuthenticator;
}

/**
 * HTTP routes for C-009 onboarding state and completion, mounted at the
 * frozen `/account/onboarding` path.
 */
export function createOnboardingRouter(
  dependencies: OnboardingRouterDependencies,
): Hono<AppEnv> {
  const app = new Hono<AppEnv>();
  const { onboardingService, authenticator } = dependencies;

  app.get("/account/onboarding", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const state = await onboardingService.getOnboardingState(owner.accountId);
    return c.json(state, 200);
  });

  app.post("/account/onboarding", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const correlationId = getRequestCorrelationId(c);
    const account = await onboardingService.completeOnboarding(owner.accountId, {
      correlationId,
      sessionId: owner.session.id,
      platform: owner.session.platform,
      locale: owner.account.locale,
    });
    return c.json(account, 200);
  });

  return app;
}
