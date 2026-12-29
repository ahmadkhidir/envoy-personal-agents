import {
  ConfigError,
  validateEmailDeliveryConfig,
  type EmailDeliveryConfig,
} from "../config/index.js";
import type { Logger } from "../http/logger.js";
import {
  buildEmailChangeVerificationCodeEmail,
  buildMfaCodeEmail,
  createEmailDeliveryReceipt,
  type EmailChangeVerificationCodeEmailInput,
  type EmailDelivery,
  type EmailDeliveryReceipt,
  type EmailTransport,
  type EmailTransportMessage,
  type EmailTransportResult,
  type MfaCodeEmailInput,
} from "./email.js";
import { DeliveryError } from "./errors.js";
import { defaultFetch, timeoutSignal, type FetchLike } from "./http.js";

const DEFAULT_RESEND_BASE_URL = "https://api.resend.com";
const DEFAULT_TIMEOUT_MS = 10_000;

export interface ResendEmailTransportOptions {
  readonly apiKey: string;
  readonly fetch?: FetchLike;
  readonly baseUrl?: string;
  readonly timeoutMs?: number;
}

function extractMessageId(body: unknown): string | undefined {
  if (body === null || typeof body !== "object") {
    return undefined;
  }
  const id = (body as { id?: unknown }).id;
  return typeof id === "string" && id.length > 0 ? id : undefined;
}

function parseBaseUrl(value: string | undefined): string {
  const candidate = (value ?? DEFAULT_RESEND_BASE_URL).trim().replace(/\/+$/, "");
  try {
    const parsed = new URL(candidate);
    if (parsed.protocol !== "https:" && parsed.protocol !== "http:") {
      throw new Error("Unsupported protocol");
    }
  } catch {
    throw new ConfigError(["RESEND_API_BASE_URL: Must be a valid HTTP or HTTPS URL."]);
  }
  return candidate;
}

function validateTimeoutMs(value: number | undefined): number {
  const timeoutMs = value ?? DEFAULT_TIMEOUT_MS;
  if (!Number.isInteger(timeoutMs) || timeoutMs <= 0) {
    throw new ConfigError(["EMAIL_DELIVERY_TIMEOUT_MS: Must be a positive whole number."]);
  }
  return timeoutMs;
}

/**
 * Resend Free HTTP transport (ADR-003). Uses the injected fetch boundary and
 * never logs or returns the API key, recipient, message body, or provider
 * response body.
 */
export class ResendEmailTransport implements EmailTransport {
  private readonly apiKey: string;
  private readonly fetch: FetchLike;
  private readonly baseUrl: string;
  private readonly timeoutMs: number;

  constructor(options: ResendEmailTransportOptions) {
    if (typeof options.apiKey !== "string" || options.apiKey.trim().length === 0) {
      throw new ConfigError(["RESEND_API_KEY: Required environment variable is not set."]);
    }
    if (/[\r\n\0]/.test(options.apiKey)) {
      throw new ConfigError([
        "RESEND_API_KEY: Must be a single-line value without control characters.",
      ]);
    }
    this.apiKey = options.apiKey.trim();
    this.fetch = options.fetch ?? defaultFetch();
    this.baseUrl = parseBaseUrl(options.baseUrl);
    this.timeoutMs = validateTimeoutMs(options.timeoutMs);
  }

  async send(message: EmailTransportMessage): Promise<EmailTransportResult> {
    const headers: Record<string, string> = {
      Authorization: `Bearer ${this.apiKey}`,
      "Content-Type": "application/json",
    };
    const body = JSON.stringify({
      from: message.from,
      to: [message.to],
      subject: message.subject,
      text: message.text,
      html: message.html,
    });

    let response;
    try {
      response = await this.fetch(`${this.baseUrl}/emails`, {
        method: "POST",
        headers,
        body,
        signal: timeoutSignal(this.timeoutMs),
      });
    } catch {
      throw new DeliveryError(
        "email_delivery_unavailable",
        "Email delivery is temporarily unavailable. Try again shortly.",
        { provider: "resend" },
      );
    }

    if (!response.ok) {
      throw new DeliveryError(
        "email_delivery_failed",
        `Email delivery failed with status ${response.status}.`,
        { provider: "resend", status: response.status },
      );
    }

    let payload: unknown;
    try {
      payload = await response.json();
    } catch {
      payload = undefined;
    }
    const messageId = extractMessageId(payload);
    return messageId === undefined ? {} : { messageId };
  }
}

export interface ResendEmailDeliveryOptions {
  readonly transport?: EmailTransport;
  readonly fetch?: FetchLike;
  readonly baseUrl?: string;
  readonly timeoutMs?: number;
  readonly logger?: Logger;
}

/**
 * Provider-neutral EmailDelivery backed by Resend Free (ADR-003). Construction
 * validates the provider config and fails closed when the API key or from
 * address is missing, before any message can be sent.
 */
export class ResendEmailDelivery implements EmailDelivery {
  readonly provider = "resend" as const;
  private readonly fromAddress: string;
  private readonly transport: EmailTransport;
  private readonly logger: Logger | undefined;

  constructor(config: EmailDeliveryConfig, options: ResendEmailDeliveryOptions = {}) {
    const validated = validateEmailDeliveryConfig(config);
    this.fromAddress = validated.fromAddress;
    this.logger = options.logger;
    this.transport =
      options.transport ??
      new ResendEmailTransport({
        apiKey: validated.apiKey,
        ...(options.fetch === undefined ? {} : { fetch: options.fetch }),
        ...(options.baseUrl === undefined ? {} : { baseUrl: options.baseUrl }),
        ...(options.timeoutMs === undefined ? {} : { timeoutMs: options.timeoutMs }),
      });
  }

  private async deliver(message: EmailTransportMessage): Promise<EmailDeliveryReceipt> {
    try {
      const result = await this.transport.send(message);
      const receipt = createEmailDeliveryReceipt(this.provider, message.kind, result);
      this.logger?.info("email.delivery.accepted", {
        provider: this.provider,
        kind: message.kind,
        ...(receipt.messageId === undefined ? {} : { messageId: receipt.messageId }),
      });
      return receipt;
    } catch (error) {
      const safeError =
        error instanceof DeliveryError
          ? error
          : new DeliveryError(
              "email_delivery_unavailable",
              "Email delivery is temporarily unavailable. Try again shortly.",
              { provider: this.provider },
            );
      this.logger?.warn("email.delivery.failed", {
        provider: this.provider,
        kind: message.kind,
        code: safeError.code,
        ...(safeError.status === undefined ? {} : { status: safeError.status }),
      });
      throw safeError;
    }
  }

  async sendMfaCode(input: MfaCodeEmailInput): Promise<EmailDeliveryReceipt> {
    return this.deliver(buildMfaCodeEmail(this.fromAddress, input));
  }

  async sendEmailChangeVerificationCode(
    input: EmailChangeVerificationCodeEmailInput,
  ): Promise<EmailDeliveryReceipt> {
    return this.deliver(buildEmailChangeVerificationCodeEmail(this.fromAddress, input));
  }
}

export interface CreateEmailDeliveryOptions extends ResendEmailDeliveryOptions {
  readonly provider?: "resend";
}

/** Build the configured provider-neutral EmailDelivery adapter. */
export function createEmailDelivery(
  config: EmailDeliveryConfig,
  options: CreateEmailDeliveryOptions = {},
): EmailDelivery {
  if (
    config !== null &&
    typeof config === "object" &&
    (config as { provider?: unknown }).provider !== undefined &&
    (config as { provider?: unknown }).provider !== "resend"
  ) {
    throw new ConfigError(["EMAIL_DELIVERY_PROVIDER: Must be resend."]);
  }
  return new ResendEmailDelivery(config, options);
}
