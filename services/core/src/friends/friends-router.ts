import { Hono, type Context } from "hono";

import {
  authenticateBearer,
  getRequestCorrelationId,
  parseRequest,
  readJsonBody,
} from "../accounts/auth/http.js";
import type {
  AuthenticatedOwner,
  SessionAuthenticator,
} from "../accounts/auth/types.js";
import type { AppEnv } from "../http/context.js";
import { HttpError } from "../http/errors.js";
import {
  CreateFriendGroupRequestSchema,
  InviteFriendRequestSchema,
  ListFriendshipsQuerySchema,
  RespondToFriendshipConsentRequestSchema,
  UpdateFriendGroupRequestSchema,
} from "./contracts.js";
import type { FriendsService } from "./friends-service.js";
import type { FriendsRequestContext } from "./types.js";

export interface FriendsRouterDependencies {
  readonly friendsService: FriendsService;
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
): FriendsRequestContext {
  return {
    correlationId: getRequestCorrelationId(c),
    sessionId: owner.session.id,
    platform: owner.session.platform,
    locale: owner.account.locale,
  };
}

/**
 * HTTP routes for C-019 friendships and invitations, C-020 consent, C-021
 * cancellation/removal, C-022 block/unblock, C-023 friend groups, and C-024
 * group update/deletion, mounted at their exact frozen paths behind owner
 * bearer authentication.
 */
export function createFriendsRouter(
  dependencies: FriendsRouterDependencies,
): Hono<AppEnv> {
  const app = new Hono<AppEnv>();
  const { friendsService, authenticator } = dependencies;

  app.get("/friendships", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const query = parseRequest(ListFriendshipsQuerySchema, readQueryParams(c));
    const items = await friendsService.listFriendships(owner.accountId, query.view ?? "all");
    return c.json({ items }, 200);
  });

  app.post("/friendships", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const input = parseRequest(InviteFriendRequestSchema, await readJsonBody(c));
    const result = await friendsService.inviteFriend(
      owner.accountId,
      input,
      requestContext(c, owner),
    );
    return c.json(result.view, result.created ? 201 : 200);
  });

  app.post("/friendships/:friendshipId/consent", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const input = parseRequest(
      RespondToFriendshipConsentRequestSchema,
      await readJsonBody(c),
    );
    const friendship = await friendsService.respondToFriendshipConsent(
      owner.accountId,
      c.req.param("friendshipId"),
      input,
      requestContext(c, owner),
    );
    return c.json(friendship, 200);
  });

  app.delete("/friendships/:friendshipId", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const friendship = await friendsService.removeFriendship(
      owner.accountId,
      c.req.param("friendshipId"),
      requestContext(c, owner),
    );
    return c.json(friendship, 200);
  });

  app.post("/friendships/:friendshipId/block", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const friendship = await friendsService.blockFriendship(
      owner.accountId,
      c.req.param("friendshipId"),
      requestContext(c, owner),
    );
    return c.json(friendship, 200);
  });

  app.delete("/friendships/:friendshipId/block", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const friendship = await friendsService.unblockFriendship(
      owner.accountId,
      c.req.param("friendshipId"),
      requestContext(c, owner),
    );
    return c.json(friendship, 200);
  });

  app.get("/friend-groups", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const items = await friendsService.listFriendGroups(owner.accountId);
    return c.json({ items }, 200);
  });

  app.post("/friend-groups", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const input = parseRequest(CreateFriendGroupRequestSchema, await readJsonBody(c));
    const group = await friendsService.createFriendGroup(owner.accountId, input);
    return c.json(group, 201);
  });

  app.patch("/friend-groups/:friendGroupId", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const input = parseRequest(UpdateFriendGroupRequestSchema, await readJsonBody(c));
    const group = await friendsService.updateFriendGroup(
      owner.accountId,
      c.req.param("friendGroupId"),
      input,
    );
    return c.json(group, 200);
  });

  app.delete("/friend-groups/:friendGroupId", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    await friendsService.deleteFriendGroup(
      owner.accountId,
      c.req.param("friendGroupId"),
    );
    return c.body(null, 204);
  });

  return app;
}

/** Plural alias matching the domain folder name used by router composition. */
export const createFriendRouter = createFriendsRouter;
export type FriendRouterDependencies = FriendsRouterDependencies;
