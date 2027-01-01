import { z } from "zod";

import {
  validateModelGatewayConfig,
  type ModelGatewayConfig,
} from "../config/index.js";
import { ModelTransportError } from "./errors.js";
import {
  defaultFetch,
  timeoutSignal,
  type FetchLike,
  type FetchResponseLike,
} from "./http.js";

export type ModelTransportResponseFormat = "json" | "text";

/** Provider-neutral completion request handed to a model transport. */
export interface ModelTransportRequest {
  readonly systemInstruction: string;
  readonly userMessage: string;
  readonly responseFormat: ModelTransportResponseFormat;
}

/** Provider-neutral completion result, including measured usage and cost. */
export interface ModelTransportCompletion {
  readonly text: string;
  readonly refusal: boolean;
  readonly inputTokens: number;
  readonly outputTokens: number;
  readonly costMinor: number;
  readonly costCurrency: string;
}

/**
 * Provider transport boundary. The Model Gateway speaks only this interface;
 * adapters own provider HTTP details and never log credentials or content.
 */
export interface ModelTransport {
  complete(request: ModelTransportRequest): Promise<ModelTransportCompletion>;
}

const providerUsageSchema = z
  .object({
    input_tokens: z.number().int().min(0),
    output_tokens: z.number().int().min(0),
    cost_minor: z.number().int().min(0),
    cost_currency: z.string().regex(/^[A-Z]{3}$/),
  })
  .strict();

const providerResponseSchema = z
  .object({
    model: z.string().min(1).max(100).optional(),
    model_version: z.string().min(1).max(100).optional(),
    finish_reason: z.enum(["stop", "length", "refusal", "content_filter"]).optional(),
    output: z
      .object({
        text: z.string().optional(),
        refusal: z.string().nullable().optional(),
      })
      .strict(),
    usage: providerUsageSchema,
  })
  .strict();

export interface OpenCodeGoTransportOptions {
  readonly config: ModelGatewayConfig;
  readonly fetch?: FetchLike;
}

function isTimeoutFailure(error: unknown): boolean {
  if (error === null || typeof error !== "object") {
    return false;
  }
  const name = (error as { readonly name?: unknown }).name;
  return name === "TimeoutError" || name === "AbortError";
}

/**
 * OpenCode Go inference API transport (architecture.md § Component: Model
 * Gateway, NFR-020–NFR-022). Built on the server only, with an injectable
 * fetch boundary so tests make zero live network calls. Credentials stay on
 * the outbound Authorization header and never enter errors or logs.
 */
export class OpenCodeGoTransport implements ModelTransport {
  private readonly config: ModelGatewayConfig;
  private readonly fetch: FetchLike;

  constructor(options: OpenCodeGoTransportOptions) {
    this.config = validateModelGatewayConfig(options.config);
    this.fetch = options.fetch ?? defaultFetch();
  }

  async complete(request: ModelTransportRequest): Promise<ModelTransportCompletion> {
    const body = JSON.stringify({
      model: this.config.model,
      model_version: this.config.modelVersion,
      input: {
        system: request.systemInstruction,
        user: request.userMessage,
      },
      temperature: this.config.temperature,
      top_p: this.config.topP,
      seed: this.config.seed,
      response_format: {
        type: request.responseFormat === "json" ? "json_object" : "text",
      },
    });

    let response: FetchResponseLike;
    try {
      response = await this.fetch(this.config.apiEndpoint, {
        method: "POST",
        headers: {
          Authorization: `Bearer ${this.config.apiKey}`,
          "Content-Type": "application/json",
        },
        body,
        signal: timeoutSignal(this.config.timeoutMs),
      });
    } catch (error) {
      if (isTimeoutFailure(error)) {
        throw new ModelTransportError("timeout", "Model provider request timed out.");
      }
      throw new ModelTransportError(
        "provider_unavailable",
        "Model provider is unavailable.",
      );
    }

    if (!response.ok) {
      if (response.status === 429) {
        throw new ModelTransportError(
          "rate_limited",
          "Model provider rate limited the request.",
          response.status,
        );
      }
      if (response.status >= 500) {
        throw new ModelTransportError(
          "provider_unavailable",
          "Model provider is unavailable.",
          response.status,
        );
      }
      throw new ModelTransportError(
        "provider_rejected",
        "Model provider rejected the request.",
        response.status,
      );
    }

    let payload: unknown;
    try {
      payload = await response.json();
    } catch {
      throw new ModelTransportError(
        "malformed_response",
        "Model provider returned an unreadable response.",
        response.status,
      );
    }

    const parsed = providerResponseSchema.safeParse(payload);
    if (!parsed.success) {
      throw new ModelTransportError(
        "malformed_response",
        "Model provider returned a malformed response.",
        response.status,
      );
    }

    const data = parsed.data;
    if (
      (data.model !== undefined && data.model !== this.config.model) ||
      (data.model_version !== undefined &&
        data.model_version !== this.config.modelVersion)
    ) {
      throw new ModelTransportError(
        "malformed_response",
        "Model provider response did not match the pinned model configuration.",
        response.status,
      );
    }

    const refusal =
      data.finish_reason === "refusal" ||
      data.finish_reason === "content_filter" ||
      (data.output.refusal !== undefined &&
        data.output.refusal !== null &&
        data.output.refusal.trim().length > 0);

    const text = data.output.text ?? "";
    if (!refusal && text.trim().length === 0) {
      throw new ModelTransportError(
        "malformed_response",
        "Model provider returned no usable output.",
        response.status,
      );
    }

    return {
      text,
      refusal,
      inputTokens: data.usage.input_tokens,
      outputTokens: data.usage.output_tokens,
      costMinor: data.usage.cost_minor,
      costCurrency: data.usage.cost_currency,
    };
  }
}
