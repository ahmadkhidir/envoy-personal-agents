import { Hono, type Context } from "hono";

import type { AppEnv } from "../../http/context.js";
import { HttpError } from "../../http/errors.js";
import {
  authenticateBearer,
  getRequestCorrelationId,
  parseRequest,
  readJsonBody,
} from "../auth/http.js";
import type { SessionAuthenticator } from "../auth/types.js";
import {
  ListAccountSessionsQuerySchema,
  StartEmailChangeRequestSchema,
  UpdateAccountRequestSchema,
  UpdateOwnerProfileRequestSchema,
  VerifyEmailChangeRequestSchema,
} from "./contracts.js";
import type { AccountSettingsService } from "./account-settings-service.js";
import type { EmailChangeService } from "./email-change-service.js";
import type { OwnerProfileService } from "./owner-profile-service.js";

export interface SelfServiceRouterDependencies {
  readonly accountSettingsService: AccountSettingsService;
  readonly emailChangeService: EmailChangeService;
  readonly ownerProfileService: OwnerProfileService;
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

/**
 * HTTP routes for owner self-service: C-011 account settings/delete, C-012
 * deactivation, C-013 email change, C-014/C-015 sessions, and C-018 owner
 * profile, mounted at their exact frozen paths behind owner bearer auth.
 */
export function createSelfServiceRouter(
  dependencies: SelfServiceRouterDependencies,
): Hono<AppEnv> {
  const app = new Hono<AppEnv>();
  const {
    accountSettingsService,
    emailChangeService,
    ownerProfileService,
    authenticator,
  } = dependencies;

  app.get("/account", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const account = await accountSettingsService.getAccount(owner);
    return c.json(account, 200);
  });

  app.patch("/account", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const input = parseRequest(UpdateAccountRequestSchema, await readJsonBody(c));
    const account = await accountSettingsService.updateAccount(owner, input, {
      correlationId: getRequestCorrelationId(c),
      sessionId: owner.session.id,
      platform: owner.session.platform,
      locale: owner.account.locale,
    });
    return c.json(account, 200);
  });

  app.delete("/account", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    await accountSettingsService.deleteAccount(owner, {
      correlationId: getRequestCorrelationId(c),
      sessionId: owner.session.id,
      platform: owner.session.platform,
      locale: owner.account.locale,
    });
    return c.body(null, 204);
  });

  app.post("/account/deactivation", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const account = await accountSettingsService.deactivateAccount(owner, {
      correlationId: getRequestCorrelationId(c),
      sessionId: owner.session.id,
      platform: owner.session.platform,
      locale: owner.account.locale,
    });
    return c.json(account, 200);
  });

  app.post("/account/email-change", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const input = parseRequest(StartEmailChangeRequestSchema, await readJsonBody(c));
    const account = await emailChangeService.startOrResendEmailChange(owner, input, {
      correlationId: getRequestCorrelationId(c),
      sessionId: owner.session.id,
      platform: owner.session.platform,
      locale: owner.account.locale,
    });
    return c.json(account, 200);
  });

  app.put("/account/email-change", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const input = parseRequest(VerifyEmailChangeRequestSchema, await readJsonBody(c));
    const account = await emailChangeService.verifyEmailChange(owner, input, {
      correlationId: getRequestCorrelationId(c),
      sessionId: owner.session.id,
      platform: owner.session.platform,
      locale: owner.account.locale,
    });
    return c.json(account, 200);
  });

  app.delete("/account/email-change", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const account = await emailChangeService.cancelEmailChange(owner, {
      correlationId: getRequestCorrelationId(c),
      sessionId: owner.session.id,
      platform: owner.session.platform,
      locale: owner.account.locale,
    });
    return c.json(account, 200);
  });

  app.get("/account/sessions", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const query = parseRequest(ListAccountSessionsQuerySchema, readQueryParams(c));
    const items = await accountSettingsService.listSessions(
      owner.accountId,
      query.status === undefined ? {} : { status: query.status },
    );
    return c.json({ items }, 200);
  });

  app.delete("/account/sessions/:accountSessionId", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const accountSessionId = c.req.param("accountSessionId");
    if (accountSessionId.trim().length === 0) {
      throw new HttpError(404, "session_not_found", "The requested resource was not found.");
    }
    const session = await accountSettingsService.revokeSession(owner, accountSessionId);
    return c.json(session, 200);
  });

  app.get("/account/profile", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const profile = await ownerProfileService.getOwnerProfile(owner.accountId);
    return c.json(profile, 200);
  });

  app.put("/account/profile", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const input = parseRequest(UpdateOwnerProfileRequestSchema, await readJsonBody(c));
    const profile = await ownerProfileService.updateOwnerProfile(owner.accountId, input);
    return c.json(profile, 200);
  });

  return app;
}

/** Plural alias matching the domain folder name used by router composition. */
export const createSelfServiceRoutes = createSelfServiceRouter;
export type SelfServiceRoutesDependencies = SelfServiceRouterDependencies;
