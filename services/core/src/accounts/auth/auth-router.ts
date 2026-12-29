import { Hono } from "hono";

import type { AppEnv } from "../../http/context.js";
import {
  RotateSessionRequestSchema,
  RecoveryCompleteRequestSchema,
  SignInContinuationRequestSchema,
  SignInRequestSchema,
  SignOutRequestSchema,
  SignUpRequestSchema,
} from "./contracts.js";
import {
  authenticateBearer,
  getRequestCorrelationId,
  parseRequest,
  readJsonBody,
  readOptionalJsonBody,
  requireAssertionField,
} from "./http.js";
import type { AuthService } from "./auth-service.js";

export interface AuthRouterDependencies {
  readonly authService: AuthService;
}

/**
 * HTTP routes for C-002 sign-up, C-003 sign-in, C-004 continuation, C-005
 * recovery completion, and C-006 session rotation/sign-out, mounted at their
 * exact frozen paths.
 */
export function createAuthRouter(dependencies: AuthRouterDependencies): Hono<AppEnv> {
  const app = new Hono<AppEnv>();
  const { authService } = dependencies;

  app.post("/auth/sign-up", async (c) => {
    const correlationId = getRequestCorrelationId(c);
    const raw = await readJsonBody(c);
    requireAssertionField(raw);
    const input = parseRequest(SignUpRequestSchema, raw);
    const result = await authService.signUp(input, {
      correlationId,
      platform: input.platform,
      locale: input.locale,
    });
    return c.json(result, 201);
  });

  app.post("/auth/sign-in", async (c) => {
    const correlationId = getRequestCorrelationId(c);
    const raw = await readJsonBody(c);
    requireAssertionField(raw);
    const input = parseRequest(SignInRequestSchema, raw);
    const result = await authService.signIn(input, { correlationId });
    return c.json(result, 200);
  });

  app.post("/auth/sign-in/continuation", async (c) => {
    const correlationId = getRequestCorrelationId(c);
    const input = parseRequest(SignInContinuationRequestSchema, await readJsonBody(c));
    const result = await authService.continueSignIn(input, { correlationId });
    return c.json(result, 200);
  });

  app.post("/auth/recovery/complete", async (c) => {
    const correlationId = getRequestCorrelationId(c);
    const raw = await readJsonBody(c);
    requireAssertionField(raw);
    const input = parseRequest(RecoveryCompleteRequestSchema, raw);
    await authService.completeRecovery(input, { correlationId });
    return c.body(null, 204);
  });

  app.post("/auth/session", async (c) => {
    const correlationId = getRequestCorrelationId(c);
    const input = parseRequest(RotateSessionRequestSchema, await readJsonBody(c));
    const result = await authService.rotateSession(input, { correlationId });
    return c.json(result, 200);
  });

  app.delete("/auth/session", async (c) => {
    const owner = await authenticateBearer(c, authService);
    const raw = await readOptionalJsonBody(c);
    const parsed = raw === undefined ? {} : parseRequest(SignOutRequestSchema, raw);
    const input =
      parsed.deviceRegistrationId === undefined
        ? {}
        : { deviceRegistrationId: parsed.deviceRegistrationId };
    await authService.signOut(owner, input);
    return c.body(null, 204);
  });

  return app;
}
