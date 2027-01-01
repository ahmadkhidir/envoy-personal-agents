import type { ModelBackedFeatureId, PromptId } from "./prompts.js";

export interface ModelUsage {
  readonly inputTokens: number;
  readonly outputTokens: number;
  readonly costMinor: number;
  readonly costCurrency: string;
}

/** Request-scoped context for correlation, references, and analytics common properties. */
export interface ModelStepContext {
  readonly correlationId: string;
  readonly accountId?: string;
  readonly personalAgentId?: string;
  readonly ownerSessionId?: string;
  readonly friendThreadId?: string;
  readonly sessionId?: string;
  readonly platform?: string;
  readonly locale?: string;
}

export type ModelFallbackReason =
  | "timeout"
  | "rate_limited"
  | "provider_unavailable"
  | "provider_rejected"
  | "refusal"
  | "malformed_output"
  | "context_limit";

/** ModelUsageRecord row persisted per model step (schema.md ModelUsageRecord). */
export interface ModelUsageRecordInput {
  readonly id: string;
  readonly featureId: ModelBackedFeatureId;
  readonly accountId: string | null;
  readonly personalAgentId: string | null;
  readonly ownerSessionId: string | null;
  readonly friendThreadId: string | null;
  readonly provider: string;
  readonly modelVersion: string;
  readonly inputTokens: number;
  readonly outputTokens: number;
  readonly costMinor: number;
  readonly costCurrency: string;
  readonly createdAt: Date;
}

export interface ModelCompletionRequest<Id extends PromptId = PromptId> {
  readonly promptId: Id;
  /** Assembled context and owner request for the model; never logged or put in events. */
  readonly input: string;
  readonly context: ModelStepContext;
}

export interface ModelStepMetadata {
  readonly promptId: PromptId;
  readonly promptVersion: string;
  readonly featureId: ModelBackedFeatureId;
  readonly modelUsageRecordId: string;
  readonly latencyMs: number;
  readonly provider: string;
  readonly modelVersion: string;
}

export type ModelCompletionResult<Output> =
  | {
      readonly status: "completed";
      readonly output: Output;
      readonly usage: ModelUsage;
      readonly metadata: ModelStepMetadata;
    }
  | {
      readonly status: "fallback";
      readonly reason: ModelFallbackReason;
      readonly message: string;
      readonly metadata: ModelStepMetadata;
    };
