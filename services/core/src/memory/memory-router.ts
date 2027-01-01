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
  CreateMemoryRequestSchema,
  ListMemoriesQuerySchema,
  MemoryIdSchema,
  UpdateMemoryRequestSchema,
} from "./contracts.js";
import type { MemoryService } from "./memory-service.js";

export interface MemoryRouterDependencies {
  readonly memoryService: MemoryService;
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
 * HTTP routes for C-043 confirmed memory list/create and C-044 correction and
 * deletion, mounted at their exact frozen paths behind owner bearer
 * authentication. Every operation is scoped to the authenticated owner.
 */
export function createMemoryRouter(
  dependencies: MemoryRouterDependencies,
): Hono<AppEnv> {
  const app = new Hono<AppEnv>();
  const { memoryService, authenticator } = dependencies;

  app.get("/memories", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const query = parseRequest(ListMemoriesQuerySchema, readQueryParams(c));
    const items = await memoryService.listMemories(owner.accountId, query.status ?? "active");
    return c.json({ items }, 200);
  });

  app.post("/memories", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const input = parseRequest(CreateMemoryRequestSchema, await readJsonBody(c));
    const memory = await memoryService.createMemory(owner.accountId, input);
    return c.json(memory, 201);
  });

  app.patch("/memories/:memoryId", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const memoryId = parseRequest(MemoryIdSchema, c.req.param("memoryId"));
    const input = parseRequest(UpdateMemoryRequestSchema, await readJsonBody(c));
    const memory = await memoryService.updateMemory(owner.accountId, memoryId, input);
    return c.json(memory, 200);
  });

  app.delete("/memories/:memoryId", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const memoryId = parseRequest(MemoryIdSchema, c.req.param("memoryId"));
    const memory = await memoryService.deleteMemory(owner.accountId, memoryId);
    return c.json(memory, 200);
  });

  return app;
}

/** Alias matching the router composition vocabulary. */
export const createMemoriesRouter = createMemoryRouter;
export type MemoriesRouterDependencies = MemoryRouterDependencies;
