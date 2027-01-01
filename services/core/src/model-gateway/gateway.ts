import { randomUUID } from "node:crypto";

import { z } from "zod";

import type { AnalyticsDispatcher } from "../analytics/index.js";
import {
  validateModelGatewayConfig,
  type ModelGatewayConfig,
} from "../config/index.js";
import { CorrelationIdSchema } from "../contracts/health.js";
import { createLogger, type Logger } from "../http/logger.js";
import { emitModelStepCompletedEvent } from "./analytics.js";
import {
  ModelGatewayValidationError,
  ModelTransportError,
  type ModelTransportErrorCode,
} from "./errors.js";
import type { FetchLike } from "./http.js";
import {
  OpenCodeGoTransport,
  type ModelTransport,
  type ModelTransportCompletion,
  type ModelTransportRequest,
} from "./opencode-go.js";
import {
  getPromptDefinition,
  PromptIdSchema,
  type PromptDefinition,
  type PromptId,
  type PromptOutput,
} from "./prompts.js";
import type {
  ModelCompletionRequest,
  ModelCompletionResult,
  ModelFallbackReason,
  ModelStepMetadata,
  ModelUsage,
  ModelUsageRecordInput,
} from "./types.js";
import {
  createPostgresModelUsageStore,
  type ModelGatewayDatabase,
  type ModelUsageStore,
} from "./usage.js";

export const MODEL_RETRY_BASE_DELAY_MS = 100;

const FEAT003_FALLBACK_MESSAGE =
  "I couldn't complete that just now. Please try rephrasing or clarifying your request.";

const contextIdentifierSchema = z
  .string()
  .min(1)
  .max(128)
  .regex(/^[A-Za-z0-9][A-Za-z0-9._:-]*$/, "Must be an identifier without whitespace.");

const optionalContextIdentifierSchema = contextIdentifierSchema.optional();

const modelStepContextSchema = z
  .object({
    correlationId: CorrelationIdSchema,
    accountId: optionalContextIdentifierSchema,
    personalAgentId: optionalContextIdentifierSchema,
    ownerSessionId: optionalContextIdentifierSchema,
    friendThreadId: optionalContextIdentifierSchema,
    sessionId: optionalContextIdentifierSchema,
    platform: z.string().max(32).optional(),
    locale: z.string().max(20).optional(),
  })
  .strict();

const modelCompletionRequestSchema = z
  .object({
    promptId: PromptIdSchema,
    input: z.string().min(1).max(1_000_000),
    context: modelStepContextSchema,
  })
  .strict();

const transportCompletionSchema = z
  .object({
    text: z.string().max(1_000_000),
    refusal: z.boolean(),
    inputTokens: z.number().int().min(0),
    outputTokens: z.number().int().min(0),
    costMinor: z.number().int().min(0),
    costCurrency: z.string().regex(/^[A-Z]{3}$/),
  })
  .strict();

/** Provider-neutral completion gateway consumed by the Agent Orchestrator and Evaluation Harness. */
export interface ModelGateway {
  complete<Id extends PromptId>(
    request: ModelCompletionRequest<Id>,
  ): Promise<ModelCompletionResult<PromptOutput<Id>>>;
}

export interface CreateModelGatewayOptions {
  readonly config: ModelGatewayConfig;
  readonly analytics: AnalyticsDispatcher;
  readonly db?: ModelGatewayDatabase;
  readonly usageStore?: ModelUsageStore;
  readonly transport?: ModelTransport;
  readonly fetch?: FetchLike;
  readonly logger?: Logger;
  readonly clock?: () => Date;
  readonly sleep?: (delayMs: number) => Promise<void>;
}

function zeroUsage(): ModelUsage {
  return { inputTokens: 0, outputTokens: 0, costMinor: 0, costCurrency: "USD" };
}

function fallbackMessageFor(): string {
  return FEAT003_FALLBACK_MESSAGE;
}

function fallbackReasonForTransportError(error: ModelTransportError): ModelFallbackReason {
  switch (error.code) {
    case "timeout":
      return "timeout";
    case "rate_limited":
      return "rate_limited";
    case "provider_unavailable":
      return "provider_unavailable";
    case "provider_rejected":
      return "provider_rejected";
    case "malformed_response":
      return "malformed_output";
  }
}

const RETRYABLE_TRANSPORT_ERRORS: ReadonlySet<ModelTransportErrorCode> = new Set([
  "timeout",
  "rate_limited",
  "provider_unavailable",
]);

function parsePromptOutput(
  prompt: PromptDefinition,
  text: string,
): { readonly success: true; readonly data: unknown } | { readonly success: false } {
  if (prompt.responseFormat === "text") {
    const parsed = prompt.outputSchema.safeParse(text.trim());
    return parsed.success ? { success: true, data: parsed.data } : { success: false };
  }

  let raw: unknown;
  try {
    raw = JSON.parse(text);
  } catch {
    return { success: false };
  }
  const parsed = prompt.outputSchema.safeParse(raw);
  return parsed.success ? { success: true, data: parsed.data } : { success: false };
}

function defaultSleep(delayMs: number): Promise<void> {
  return new Promise((resolve) => {
    setTimeout(resolve, delayMs);
  });
}

function defaultClock(): Date {
  return new Date();
}

class ModelGatewayService implements ModelGateway {
  private readonly config: ModelGatewayConfig;
  private readonly analytics: AnalyticsDispatcher;
  private readonly usageStore: ModelUsageStore;
  private readonly transport: ModelTransport;
  private readonly logger: Logger;
  private readonly clock: () => Date;
  private readonly sleep: (delayMs: number) => Promise<void>;

  constructor(
    config: ModelGatewayConfig,
    analytics: AnalyticsDispatcher,
    usageStore: ModelUsageStore,
    transport: ModelTransport,
    logger: Logger,
    clock: () => Date,
    sleep: (delayMs: number) => Promise<void>,
  ) {
    this.config = config;
    this.analytics = analytics;
    this.usageStore = usageStore;
    this.transport = transport;
    this.logger = logger;
    this.clock = clock;
    this.sleep = sleep;
  }

  async complete<Id extends PromptId>(
    rawRequest: ModelCompletionRequest<Id>,
  ): Promise<ModelCompletionResult<PromptOutput<Id>>> {
    const parsedRequest = modelCompletionRequestSchema.safeParse(rawRequest);
    if (!parsedRequest.success) {
      throw new ModelGatewayValidationError(
        parsedRequest.error.issues.map((issue) => ({
          path: issue.path.length > 0 ? issue.path.join(".") : "request",
          message: issue.message,
        })),
      );
    }

    const request = parsedRequest.data;
    const prompt = getPromptDefinition(request.promptId) as PromptDefinition;
    const startedAt = this.clock();
    let usage: ModelUsage = zeroUsage();
    let output: unknown;
    let completed = false;
    let fallbackReason: ModelFallbackReason | undefined;
    let attemptCount = 0;

    if (request.input.length > this.config.maxContextChars) {
      fallbackReason = "context_limit";
    } else {
      const maxAttempts = this.config.maxRetries + 1;
      for (let attempt = 0; attempt < maxAttempts; attempt += 1) {
        attemptCount = attempt + 1;
        const transportRequest: ModelTransportRequest = {
          systemInstruction: prompt.systemInstruction,
          userMessage: request.input,
          responseFormat: prompt.responseFormat,
        };

        let rawCompletion: ModelTransportCompletion;
        try {
          rawCompletion = await this.transport.complete(transportRequest);
        } catch (error) {
          const transportError =
            error instanceof ModelTransportError
              ? error
              : new ModelTransportError(
                  "provider_unavailable",
                  "Model provider is unavailable.",
                );
          const reason = fallbackReasonForTransportError(transportError);
          if (
            !RETRYABLE_TRANSPORT_ERRORS.has(transportError.code) ||
            attempt === maxAttempts - 1
          ) {
            fallbackReason = reason;
            break;
          }
          await this.sleep(MODEL_RETRY_BASE_DELAY_MS * 2 ** attempt);
          continue;
        }

        const parsedCompletion = transportCompletionSchema.safeParse(rawCompletion);
        if (!parsedCompletion.success) {
          fallbackReason = "malformed_output";
          break;
        }
        const completion = parsedCompletion.data;
        usage = {
          inputTokens: completion.inputTokens,
          outputTokens: completion.outputTokens,
          costMinor: completion.costMinor,
          costCurrency: completion.costCurrency,
        };

        if (completion.refusal) {
          fallbackReason = "refusal";
          break;
        }

        const parsedOutput = parsePromptOutput(prompt, completion.text);
        if (!parsedOutput.success) {
          fallbackReason = "malformed_output";
          break;
        }

        output = parsedOutput.data;
        completed = true;
        break;
      }

      if (!completed && fallbackReason === undefined) {
        fallbackReason = "provider_unavailable";
      }
    }

    const completedAt = this.clock();
    const latencyMs = Math.max(0, completedAt.getTime() - startedAt.getTime());
    const modelUsageRecordId = randomUUID();
    const record: ModelUsageRecordInput = {
      id: modelUsageRecordId,
      featureId: prompt.featureId,
      accountId: request.context.accountId ?? null,
      personalAgentId: request.context.personalAgentId ?? null,
      ownerSessionId: request.context.ownerSessionId ?? null,
      friendThreadId: request.context.friendThreadId ?? null,
      provider: this.config.provider,
      modelVersion: this.config.modelVersion,
      inputTokens: usage.inputTokens,
      outputTokens: usage.outputTokens,
      costMinor: usage.costMinor,
      costCurrency: usage.costCurrency,
      createdAt: completedAt,
    };
    await this.usageStore.record(record);

    const metadata: ModelStepMetadata = {
      promptId: prompt.id,
      promptVersion: prompt.version,
      featureId: prompt.featureId,
      modelUsageRecordId,
      latencyMs,
      provider: this.config.provider,
      modelVersion: this.config.modelVersion,
    };

    await emitModelStepCompletedEvent(
      this.analytics,
      this.logger,
      {
        correlationId: request.context.correlationId,
        ...(request.context.accountId === undefined
          ? {}
          : { accountId: request.context.accountId }),
        ...(request.context.sessionId === undefined
          ? {}
          : { sessionId: request.context.sessionId }),
        ...(request.context.platform === undefined
          ? {}
          : { platform: request.context.platform }),
        ...(request.context.locale === undefined
          ? {}
          : { locale: request.context.locale }),
        occurredAt: completedAt,
      },
      {
        featureId: prompt.featureId,
        modelUsageRecordId,
        latencyMs,
      },
    );

    const logFields = {
      featureId: prompt.featureId,
      promptId: prompt.id,
      promptVersion: prompt.version,
      provider: this.config.provider,
      modelVersion: this.config.modelVersion,
      modelUsageRecordId,
      attemptCount,
      latencyMs,
    };
    const log = this.logger.child(request.context.correlationId);

    if (!completed || fallbackReason !== undefined) {
      const reason = fallbackReason ?? "provider_unavailable";
      log.warn("model.step.fallback", { ...logFields, reason });
      return {
        status: "fallback",
        reason,
        message: fallbackMessageFor(),
        metadata,
      };
    }

    log.info("model.step.completed", logFields);
    return {
      status: "completed",
      output: output as PromptOutput<Id>,
      usage,
      metadata,
    };
  }
}

/**
 * Build the programmatic Model Gateway entry point (architecture.md
 * § Component: Model Gateway). Construction validates provider, model,
 * version, temperature, top_p, seed, endpoint, and credentials against the
 * pinned model configuration; no unpinned substitute model can be selected.
 */
export function createModelGateway(options: CreateModelGatewayOptions): ModelGateway {
  const config = validateModelGatewayConfig(options.config);

  if (options.usageStore === undefined && options.db === undefined) {
    throw new ModelGatewayValidationError([
      {
        path: "usageStore",
        message: "A usage store or database is required to persist ModelUsageRecord.",
      },
    ]);
  }

  const usageStore =
    options.usageStore ??
    createPostgresModelUsageStore(options.db as ModelGatewayDatabase);
  const transport =
    options.transport ??
    new OpenCodeGoTransport({
      config,
      ...(options.fetch === undefined ? {} : { fetch: options.fetch }),
    });
  const logger = options.logger ?? createLogger({ level: "info" });
  const clock = options.clock ?? defaultClock;
  const sleep = options.sleep ?? defaultSleep;

  return new ModelGatewayService(
    config,
    options.analytics,
    usageStore,
    transport,
    logger,
    clock,
    sleep,
  );
}
