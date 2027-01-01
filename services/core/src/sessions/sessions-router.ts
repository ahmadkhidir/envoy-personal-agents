import { Hono, type Context } from "hono";

import {
  authenticateBearer,
  getRequestCorrelationId,
  parseRequest,
  readJsonBody,
  readOptionalJsonBody,
} from "../accounts/auth/http.js";
import type {
  AuthenticatedOwner,
  SessionAuthenticator,
} from "../accounts/auth/types.js";
import type { AppEnv } from "../http/context.js";
import { HttpError } from "../http/errors.js";
import {
  CreateOwnerSessionRequestSchema,
  ListOwnerSessionMessagesQuerySchema,
  OwnerSessionListResponseSchema,
  OwnerSessionSchema,
  RenameOwnerSessionRequestSchema,
  SessionMessageListResponseSchema,
  SessionTurnResultSchema,
  SubmitOwnerSessionMessageRequestSchema,
} from "./contracts.js";
import type { SessionsService } from "./sessions-service.js";
import type { SessionsRequestContext } from "./types.js";

export interface SessionsRouterDependencies {
  readonly sessionsService: SessionsService;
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

function requestContext(
  c: Context<AppEnv>,
  owner: AuthenticatedOwner,
): SessionsRequestContext {
  return {
    correlationId: getRequestCorrelationId(c),
    sessionId: owner.session.id,
    platform: owner.session.platform,
    locale: owner.account.locale,
  };
}

/**
 * HTTP routes for C-025 owner sessions, C-026 owner session detail, rename,
 * and deletion, and C-027 session message list/search and turn submission.
 * Mounted at the exact frozen paths behind owner bearer authentication.
 */
export function createSessionsRouter(
  dependencies: SessionsRouterDependencies,
): Hono<AppEnv> {
  const app = new Hono<AppEnv>();
  const { sessionsService, authenticator } = dependencies;

  app.get("/owner-sessions", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const items = await sessionsService.listOwnerSessions(owner.accountId);
    const body = OwnerSessionListResponseSchema.parse({ items });
    return c.json(body, 200);
  });

  app.post("/owner-sessions", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const raw = await readOptionalJsonBody(c);
    const input = parseRequest(
      CreateOwnerSessionRequestSchema,
      raw === undefined ? {} : raw,
    );
    const session = await sessionsService.startOwnerSession(
      owner.accountId,
      input,
      requestContext(c, owner),
    );
    return c.json(OwnerSessionSchema.parse(session), 201);
  });

  app.get("/owner-sessions/:ownerSessionId", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const session = await sessionsService.getOwnerSession(
      owner.accountId,
      c.req.param("ownerSessionId"),
    );
    return c.json(OwnerSessionSchema.parse(session), 200);
  });

  app.patch("/owner-sessions/:ownerSessionId", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const input = parseRequest(
      RenameOwnerSessionRequestSchema,
      await readJsonBody(c),
    );
    const session = await sessionsService.renameOwnerSession(
      owner.accountId,
      c.req.param("ownerSessionId"),
      input,
    );
    return c.json(OwnerSessionSchema.parse(session), 200);
  });

  app.delete("/owner-sessions/:ownerSessionId", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const session = await sessionsService.deleteOwnerSession(
      owner.accountId,
      c.req.param("ownerSessionId"),
    );
    return c.json(OwnerSessionSchema.parse(session), 200);
  });

  app.get("/owner-sessions/:ownerSessionId/messages", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const query = parseRequest(
      ListOwnerSessionMessagesQuerySchema,
      readQueryParams(c),
    );
    const page = await sessionsService.listOwnerSessionMessages(
      owner.accountId,
      c.req.param("ownerSessionId"),
      query,
    );
    const body = SessionMessageListResponseSchema.parse({
      items: page.items,
      ...(page.nextCursor === undefined ? {} : { nextCursor: page.nextCursor }),
    });
    return c.json(body, 200);
  });

  app.post("/owner-sessions/:ownerSessionId/messages", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const input = parseRequest(
      SubmitOwnerSessionMessageRequestSchema,
      await readJsonBody(c),
    );
    const result = await sessionsService.submitOwnerSessionMessage(
      owner.accountId,
      c.req.param("ownerSessionId"),
      input,
      requestContext(c, owner),
    );
    return c.json(SessionTurnResultSchema.parse(result), 201);
  });

  return app;
}

/** Singular alias matching the domain folder name used by router composition. */
export const createSessionRouter = createSessionsRouter;
export type SessionRouterDependencies = SessionsRouterDependencies;
