import type { Context } from "hono";
import type { ZodType } from "zod";

import type { AppEnv } from "../../http/context.js";
import { HttpError } from "../../http/errors.js";
import type { AuthenticatedOwner, SessionAuthenticator } from "./types.js";

/** Read the required X-Correlation-Id resolved by the global middleware. */
export function getRequestCorrelationId(c: Context<AppEnv>): string {
  const correlationId = c.get("correlationId");
  if (typeof correlationId !== "string" || correlationId.length === 0) {
    throw new HttpError(
      400,
      "invalid_correlation_id",
      "X-Correlation-Id must be 1 to 128 non-blank characters. Include it on every request.",
    );
  }
  return correlationId;
}

/** Parse a required JSON request body into an unknown value. */
export async function readJsonBody(c: Context<AppEnv>): Promise<unknown> {
  let text: string;
  try {
    text = await c.req.text();
  } catch {
    throw new HttpError(400, "invalid_request", "The request body could not be read.");
  }
  if (text.trim().length === 0) {
    throw new HttpError(400, "invalid_request", "A JSON request body is required.");
  }
  try {
    return JSON.parse(text) as unknown;
  } catch {
    throw new HttpError(400, "invalid_request", "The request body must be valid JSON.");
  }
}

/** Parse an optional JSON request body; an empty body is treated as absent. */
export async function readOptionalJsonBody(c: Context<AppEnv>): Promise<unknown> {
  let text: string;
  try {
    text = await c.req.text();
  } catch {
    throw new HttpError(400, "invalid_request", "The request body could not be read.");
  }
  if (text.trim().length === 0) {
    return undefined;
  }
  try {
    return JSON.parse(text) as unknown;
  } catch {
    throw new HttpError(400, "invalid_request", "The request body must be valid JSON.");
  }
}

/** Validate a request payload against a contract-derived schema with a 400 Error. */
export function parseRequest<T>(schema: ZodType<T>, input: unknown): T {
  const parsed = schema.safeParse(input);
  if (!parsed.success) {
    throw new HttpError(400, "invalid_request", "Check the request details and try again.");
  }
  return parsed.data;
}

export function extractBearerToken(header: string | undefined): string | null {
  if (typeof header !== "string") {
    return null;
  }
  const match = /^Bearer\s+(\S+)$/i.exec(header.trim());
  return match?.[1] ?? null;
}

/**
 * Resolve the owner session from the Authorization bearer credential. Missing,
 * malformed, expired, or revoked credentials always return the same 401 Error
 * shape (C-006, NFR-017).
 */
export async function authenticateBearer(
  c: Context<AppEnv>,
  authenticator: SessionAuthenticator,
): Promise<AuthenticatedOwner> {
  const token = extractBearerToken(c.req.header("Authorization"));
  if (token === null) {
    throw new HttpError(401, "unauthorized", "Sign in and try again.");
  }
  try {
    return await authenticator.authenticate(token);
  } catch {
    throw new HttpError(401, "unauthorized", "Sign in and try again.");
  }
}

/**
 * Read a required identity assertion before full request validation so a
 * missing or empty assertion maps to the contract's 401 response rather than
 * a generic 400 (C-002, C-003, C-005).
 */
export function requireAssertionField(raw: unknown): string {
  if (raw === null || typeof raw !== "object" || Array.isArray(raw)) {
    throw new HttpError(401, "invalid_identity_assertion", "Sign in again and retry.");
  }
  const value = (raw as { readonly identityAssertion?: unknown }).identityAssertion;
  if (typeof value !== "string" || value.trim().length === 0) {
    throw new HttpError(401, "invalid_identity_assertion", "Sign in again and retry.");
  }
  return value;
}
