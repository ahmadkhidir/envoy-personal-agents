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
  ListNotificationsQuerySchema,
  RegisterDeviceRequestSchema,
} from "./contracts.js";
import type { NotificationService } from "./notification-service.js";

export interface NotificationRouterDependencies {
  readonly notificationService: NotificationService;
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
 * HTTP routes for C-050 notifications list/mark-all-read, C-051 mark one
 * notification read, C-052 device registration, and C-053 device revocation.
 * Mounted at their exact frozen paths behind owner bearer authentication.
 */
export function createNotificationRouter(
  dependencies: NotificationRouterDependencies,
): Hono<AppEnv> {
  const app = new Hono<AppEnv>();
  const { notificationService, authenticator } = dependencies;

  app.get("/notifications", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const parsed = parseRequest(ListNotificationsQuerySchema, readQueryParams(c));
    const query = {
      ...(parsed.filter === undefined ? {} : { filter: parsed.filter }),
      ...(parsed.cursor === undefined ? {} : { cursor: parsed.cursor }),
      ...(parsed.limit === undefined ? {} : { limit: parsed.limit }),
    };
    const page = await notificationService.listNotifications(owner.accountId, query);
    return c.json(page, 200);
  });

  app.put("/notifications", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    await notificationService.markAllNotificationsRead(owner.accountId);
    return c.body(null, 204);
  });

  app.put("/notifications/:notificationId/read", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const correlationId = getRequestCorrelationId(c);
    const notification = await notificationService.markNotificationRead(
      owner.accountId,
      c.req.param("notificationId"),
      {
        correlationId,
        sessionId: owner.session.id,
        platform: owner.session.platform,
        locale: owner.account.locale,
      },
    );
    return c.json(notification, 200);
  });

  app.post("/devices", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const input = parseRequest(RegisterDeviceRequestSchema, await readJsonBody(c));
    const registration = await notificationService.registerDevice(owner.accountId, input);
    return c.json(registration, 201);
  });

  app.delete("/devices/:deviceRegistrationId", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    await notificationService.revokeDevice(
      owner.accountId,
      c.req.param("deviceRegistrationId"),
    );
    return c.body(null, 204);
  });

  return app;
}

/** Plural alias matching the domain folder name used by router composition. */
export const createNotificationsRouter = createNotificationRouter;
export type NotificationsRouterDependencies = NotificationRouterDependencies;
