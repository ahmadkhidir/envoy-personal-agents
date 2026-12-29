import { createSign } from "node:crypto";

import {
  ConfigError,
  validatePushNotificationConfig,
  type PushNotificationConfig,
} from "../config/index.js";
import type { Logger } from "../http/logger.js";
import { DeliveryError } from "./errors.js";
import { defaultFetch, timeoutSignal, type FetchLike, type FetchResponseLike } from "./http.js";
import {
  buildPushTransportMessage,
  validatePushNotificationMessage,
  type PushDelivery,
  type PushDeliveryReceipt,
  type PushNotificationMessage,
  type PushTransport,
  type PushTransportMessage,
  type PushTransportResult,
} from "./push.js";

const DEFAULT_FCM_BASE_URL = "https://fcm.googleapis.com";
const DEFAULT_GOOGLE_TOKEN_URL = "https://oauth2.googleapis.com/token";
const FCM_SCOPE = "https://www.googleapis.com/auth/firebase.messaging";
const DEFAULT_TIMEOUT_MS = 10_000;

function readStringField(value: unknown, field: string): string | undefined {
  if (value === null || typeof value !== "object") {
    return undefined;
  }
  const candidate = (value as Record<string, unknown>)[field];
  return typeof candidate === "string" && candidate.length > 0 ? candidate : undefined;
}

function readNumberField(value: unknown, field: string): number | undefined {
  if (value === null || typeof value !== "object") {
    return undefined;
  }
  const candidate = (value as Record<string, unknown>)[field];
  return typeof candidate === "number" && Number.isFinite(candidate) ? candidate : undefined;
}

function parseBaseUrl(value: string | undefined, variable: string, fallback: string): string {
  const candidate = (value ?? fallback).trim().replace(/\/+$/, "");
  try {
    const parsed = new URL(candidate);
    if (parsed.protocol !== "https:" && parsed.protocol !== "http:") {
      throw new Error("Unsupported protocol");
    }
  } catch {
    throw new ConfigError([`${variable}: Must be a valid HTTP or HTTPS URL.`]);
  }
  return candidate;
}

function validateTimeoutMs(value: number | undefined): number {
  const timeoutMs = value ?? DEFAULT_TIMEOUT_MS;
  if (!Number.isInteger(timeoutMs) || timeoutMs <= 0) {
    throw new ConfigError(["PUSH_DELIVERY_TIMEOUT_MS: Must be a positive whole number."]);
  }
  return timeoutMs;
}

function encodeJwtSegment(value: unknown): string {
  return Buffer.from(JSON.stringify(value), "utf8").toString("base64url");
}

function requireNonEmpty(value: unknown, variable: string): string {
  if (typeof value !== "string" || value.trim().length === 0) {
    throw new ConfigError([`${variable}: Required environment variable is not set.`]);
  }
  return value;
}

/** Supplies an OAuth2 access token for FCM HTTP v1 requests. */
export interface FcmAccessTokenProvider {
  getAccessToken(): Promise<string>;
}

export interface GoogleServiceAccountAccessTokenProviderOptions {
  readonly clientEmail: string;
  readonly privateKey: string;
  readonly fetch?: FetchLike;
  readonly tokenUrl?: string;
  readonly timeoutMs?: number;
  readonly now?: () => number;
}

/**
 * Exchanges a Firebase service-account assertion for a short-lived FCM OAuth2
 * token (ADR-003). Tokens are cached in memory only until shortly before
 * expiry; credentials and tokens are never logged or placed in error text.
 */
export class GoogleServiceAccountAccessTokenProvider implements FcmAccessTokenProvider {
  private readonly clientEmail: string;
  private readonly privateKey: string;
  private readonly fetch: FetchLike;
  private readonly tokenUrl: string;
  private readonly timeoutMs: number;
  private readonly now: () => number;
  private cached: { readonly token: string; readonly expiresAt: number } | undefined;

  constructor(options: GoogleServiceAccountAccessTokenProviderOptions) {
    this.clientEmail = requireNonEmpty(options.clientEmail, "FIREBASE_CLIENT_EMAIL").trim();
    this.privateKey = requireNonEmpty(options.privateKey, "FIREBASE_PRIVATE_KEY");
    this.fetch = options.fetch ?? defaultFetch();
    this.tokenUrl = parseBaseUrl(options.tokenUrl, "GOOGLE_TOKEN_URL", DEFAULT_GOOGLE_TOKEN_URL);
    this.timeoutMs = validateTimeoutMs(options.timeoutMs);
    this.now = options.now ?? (() => Date.now());
  }

  async getAccessToken(): Promise<string> {
    if (this.cached !== undefined && this.now() < this.cached.expiresAt) {
      return this.cached.token;
    }

    const issuedAt = Math.floor(this.now() / 1_000);
    const header = encodeJwtSegment({ alg: "RS256", typ: "JWT" });
    const claims = encodeJwtSegment({
      iss: this.clientEmail,
      scope: FCM_SCOPE,
      aud: this.tokenUrl,
      iat: issuedAt,
      exp: issuedAt + 3_600,
    });
    const signingInput = `${header}.${claims}`;

    let assertion: string;
    try {
      const signature = createSign("RSA-SHA256")
        .update(signingInput)
        .sign(this.privateKey)
        .toString("base64url");
      assertion = `${signingInput}.${signature}`;
    } catch {
      throw new DeliveryError(
        "push_delivery_unavailable",
        "Push notification delivery is temporarily unavailable. Try again shortly.",
        { provider: "fcm" },
      );
    }

    const body = new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }).toString();

    let response: FetchResponseLike;
    try {
      response = await this.fetch(this.tokenUrl, {
        method: "POST",
        headers: { "Content-Type": "application/x-www-form-urlencoded" },
        body,
        signal: timeoutSignal(this.timeoutMs),
      });
    } catch {
      throw new DeliveryError(
        "push_delivery_unavailable",
        "Push notification delivery is temporarily unavailable. Try again shortly.",
        { provider: "fcm" },
      );
    }

    if (!response.ok) {
      throw new DeliveryError(
        "push_delivery_failed",
        `Push notification authentication failed with status ${response.status}.`,
        { provider: "fcm", status: response.status },
      );
    }

    let payload: unknown;
    try {
      payload = await response.json();
    } catch {
      payload = undefined;
    }
    const accessToken = readStringField(payload, "access_token");
    const expiresIn = readNumberField(payload, "expires_in");
    if (accessToken === undefined || expiresIn === undefined || expiresIn <= 0) {
      throw new DeliveryError(
        "push_delivery_failed",
        "Push notification authentication returned an invalid response.",
        { provider: "fcm" },
      );
    }

    this.cached = {
      token: accessToken,
      expiresAt: this.now() + expiresIn * 1_000 - 60_000,
    };
    return accessToken;
  }
}

export interface FcmHttpTransportOptions {
  readonly projectId: string;
  readonly accessTokenProvider: FcmAccessTokenProvider;
  readonly fetch?: FetchLike;
  readonly baseUrl?: string;
  readonly timeoutMs?: number;
}

/**
 * Firebase Cloud Messaging HTTP v1 transport (ADR-003). Posts one message per
 * call via the injected fetch boundary and keeps tokens out of logs/errors.
 */
export class FcmHttpTransport implements PushTransport {
  private readonly projectId: string;
  private readonly accessTokenProvider: FcmAccessTokenProvider;
  private readonly fetch: FetchLike;
  private readonly baseUrl: string;
  private readonly timeoutMs: number;

  constructor(options: FcmHttpTransportOptions) {
    this.projectId = requireNonEmpty(options.projectId, "FCM_PROJECT_ID").trim();
    this.accessTokenProvider = options.accessTokenProvider;
    this.fetch = options.fetch ?? defaultFetch();
    this.baseUrl = parseBaseUrl(options.baseUrl, "FCM_API_BASE_URL", DEFAULT_FCM_BASE_URL);
    this.timeoutMs = validateTimeoutMs(options.timeoutMs);
  }

  async send(message: PushTransportMessage): Promise<PushTransportResult> {
    let accessToken: string;
    try {
      accessToken = await this.accessTokenProvider.getAccessToken();
    } catch (error) {
      if (error instanceof DeliveryError) {
        throw error;
      }
      throw new DeliveryError(
        "push_delivery_unavailable",
        "Push notification delivery is temporarily unavailable. Try again shortly.",
        { provider: "fcm" },
      );
    }
    if (typeof accessToken !== "string" || accessToken.trim().length === 0) {
      throw new DeliveryError(
        "push_delivery_unavailable",
        "Push notification delivery is temporarily unavailable. Try again shortly.",
        { provider: "fcm" },
      );
    }

    const payload = {
      message: {
        token: message.token,
        notification: {
          title: message.title,
          body: message.body,
        },
        ...(message.data === undefined ? {} : { data: message.data }),
      },
    };

    let response: FetchResponseLike;
    try {
      response = await this.fetch(
        `${this.baseUrl}/v1/projects/${encodeURIComponent(this.projectId)}/messages:send`,
        {
          method: "POST",
          headers: {
            Authorization: `Bearer ${accessToken}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify(payload),
          signal: timeoutSignal(this.timeoutMs),
        },
      );
    } catch {
      throw new DeliveryError(
        "push_delivery_unavailable",
        "Push notification delivery is temporarily unavailable. Try again shortly.",
        { provider: "fcm" },
      );
    }

    if (!response.ok) {
      throw new DeliveryError(
        "push_delivery_failed",
        `Push delivery failed with status ${response.status}.`,
        { provider: "fcm", status: response.status },
      );
    }

    let responsePayload: unknown;
    try {
      responsePayload = await response.json();
    } catch {
      responsePayload = undefined;
    }
    const messageId = readStringField(responsePayload, "name");
    return messageId === undefined ? {} : { messageId };
  }
}

export interface FcmPushDeliveryOptions {
  readonly transport?: PushTransport;
  readonly accessTokenProvider?: FcmAccessTokenProvider;
  readonly fetch?: FetchLike;
  readonly tokenUrl?: string;
  readonly baseUrl?: string;
  readonly timeoutMs?: number;
  readonly logger?: Logger;
}

/**
 * Provider-neutral PushDelivery backed by Firebase Cloud Messaging (ADR-003).
 * Construction validates provider settings and fails closed when Firebase
 * project/service-account configuration is absent.
 */
export class FcmPushDelivery implements PushDelivery {
  readonly provider = "fcm" as const;
  private readonly transport: PushTransport;
  private readonly logger: Logger | undefined;

  constructor(config: PushNotificationConfig, options: FcmPushDeliveryOptions = {}) {
    const validated = validatePushNotificationConfig(config);
    this.logger = options.logger;
    this.transport =
      options.transport ??
      new FcmHttpTransport({
        projectId: validated.projectId,
        accessTokenProvider:
          options.accessTokenProvider ??
          new GoogleServiceAccountAccessTokenProvider({
            clientEmail: validated.clientEmail,
            privateKey: validated.privateKey,
            ...(options.fetch === undefined ? {} : { fetch: options.fetch }),
            ...(options.tokenUrl === undefined ? {} : { tokenUrl: options.tokenUrl }),
            ...(options.timeoutMs === undefined ? {} : { timeoutMs: options.timeoutMs }),
          }),
        ...(options.fetch === undefined ? {} : { fetch: options.fetch }),
        ...(options.baseUrl === undefined ? {} : { baseUrl: options.baseUrl }),
        ...(options.timeoutMs === undefined ? {} : { timeoutMs: options.timeoutMs }),
      });
  }

  async send(input: PushNotificationMessage): Promise<PushDeliveryReceipt> {
    const message = validatePushNotificationMessage(input);
    try {
      const result = await this.transport.send(buildPushTransportMessage(message));
      const receipt: PushDeliveryReceipt =
        result.messageId === undefined
          ? Object.freeze({ provider: this.provider })
          : Object.freeze({ provider: this.provider, messageId: result.messageId });
      this.logger?.info("push.delivery.accepted", {
        provider: this.provider,
        ...(receipt.messageId === undefined ? {} : { messageId: receipt.messageId }),
      });
      return receipt;
    } catch (error) {
      const safeError =
        error instanceof DeliveryError
          ? error
          : new DeliveryError(
              "push_delivery_unavailable",
              "Push notification delivery is temporarily unavailable. Try again shortly.",
              { provider: this.provider },
            );
      this.logger?.warn("push.delivery.failed", {
        provider: this.provider,
        code: safeError.code,
        ...(safeError.status === undefined ? {} : { status: safeError.status }),
      });
      throw safeError;
    }
  }
}

export interface CreatePushDeliveryOptions extends FcmPushDeliveryOptions {
  readonly provider?: "fcm";
}

/** Build the configured provider-neutral PushDelivery adapter. */
export function createPushDelivery(
  config: PushNotificationConfig,
  options: CreatePushDeliveryOptions = {},
): PushDelivery {
  if (
    config !== null &&
    typeof config === "object" &&
    (config as { provider?: unknown }).provider !== undefined &&
    (config as { provider?: unknown }).provider !== "fcm"
  ) {
    throw new ConfigError(["PUSH_NOTIFICATION_PROVIDER: Must be fcm."]);
  }
  return new FcmPushDelivery(config, options);
}
