import {
  createModelGateway,
  loadModelGatewayConfig,
  type CreateModelGatewayOptions,
  type ModelGateway,
  type ModelGatewayConfig,
  type ModelTransport,
  type ModelUsageRecordInput,
  type ModelUsageStore,
} from "@envoy/core/model-gateway";
import type { PinnedConfig } from "./config.js";

/**
 * Live Model Gateway wiring for the evaluation gate only (NFR-020 to NFR-022;
 * docs/Envoy/architecture.md § Component: Evaluation Harness).
 *
 * The harness consumes the programmatic Model Gateway from P2-01 through its
 * public workspace export; product code never imports the harness. Pinned
 * configuration is validated before a client exists, and unit tests inject a
 * fake transport so the suite makes zero live network calls.
 */

export const PLACEHOLDER_API_KEY = "replace_with_opencode_go_api_key";
export const PLACEHOLDER_API_ENDPOINT = "https://inference.opencode.example/v1/completions";

export class LiveGatewayConfigurationError extends Error {
  readonly issues: readonly string[];

  constructor(issues: readonly string[]) {
    super(
      `Live Model Gateway configuration is unavailable:\n${issues
        .map((issue) => `- ${issue}`)
        .join("\n")}`,
    );
    this.name = "LiveGatewayConfigurationError";
    this.issues = issues;
  }
}

export interface RecordingAnalyticsRecord {
  readonly event: unknown;
  readonly correlationId: string;
}

export interface RecordingAnalyticsDispatcher {
  readonly records: RecordingAnalyticsRecord[];
  readonly dispatcher: CreateModelGatewayOptions["analytics"];
}

/**
 * Capture EVT-015 dispatches from the Model Gateway without logging message
 * content. The dispatcher mirrors the core analytics boundary enough for the
 * evaluation gate and deterministic cost-recording checks.
 */
export function createRecordingAnalyticsDispatcher(): RecordingAnalyticsDispatcher {
  const records: RecordingAnalyticsRecord[] = [];
  const dispatcher = {
    async dispatch(input: unknown, options: { readonly correlationId: string }) {
      records.push({ event: input, correlationId: options.correlationId });
      return {
        event: input as never,
        correlationId: options.correlationId,
        delivered: true,
      };
    },
  } as unknown as CreateModelGatewayOptions["analytics"];
  return { records, dispatcher };
}

export interface CapturingModelUsageStore extends ModelUsageStore {
  readonly records: ModelUsageRecordInput[];
}

/** In-memory ModelUsageRecord store used to derive per-feature cost for the gate. */
export function createCapturingModelUsageStore(): CapturingModelUsageStore {
  const records: ModelUsageRecordInput[] = [];
  return {
    records,
    async record(record: ModelUsageRecordInput): Promise<void> {
      records.push(record);
    },
  };
}

export function createSilentLogger(): NonNullable<CreateModelGatewayOptions["logger"]> {
  const logger: NonNullable<CreateModelGatewayOptions["logger"]> = {
    debug(): void {},
    info(): void {},
    warn(): void {},
    error(): void {},
    child(): NonNullable<CreateModelGatewayOptions["logger"]> {
      return logger;
    },
  };
  return logger;
}

/**
 * Resolve and validate Model Gateway configuration against the pinned model.
 * Missing variables, pin mismatches, and example placeholders all fail closed
 * with variable names only; no credential or pin value is echoed.
 */
export function resolveModelGatewayConfig(
  env: NodeJS.ProcessEnv,
  pinnedConfig: PinnedConfig,
): ModelGatewayConfig {
  let config: ModelGatewayConfig;
  try {
    config = loadModelGatewayConfig(env, pinnedConfig);
  } catch (error) {
    const issues =
      error instanceof Error
        ? error.message
            .split("\n")
            .map((line) => line.replace(/^\s*-\s*/, "").trim())
            .filter(
              (line) =>
                line.length > 0 && !line.startsWith("Invalid Core Service configuration"),
            )
        : ["Model Gateway configuration could not be validated."];
    throw new LiveGatewayConfigurationError(
      issues.length > 0 ? issues : ["Model Gateway configuration could not be validated."],
    );
  }

  const issues: string[] = [];
  if (
    config.apiKey === PLACEHOLDER_API_KEY ||
    config.apiKey.startsWith("replace_with")
  ) {
    issues.push("MODEL_GATEWAY_API_KEY: placeholder credential is not a live credential.");
  }
  if (config.apiEndpoint === PLACEHOLDER_API_ENDPOINT) {
    issues.push("MODEL_GATEWAY_API_ENDPOINT: example endpoint is not a live endpoint.");
  }
  if (issues.length > 0) {
    throw new LiveGatewayConfigurationError(issues);
  }
  return config;
}

export interface CreateEvaluationGatewayOptions {
  readonly config: ModelGatewayConfig;
  readonly transport?: ModelTransport;
  readonly logger?: CreateModelGatewayOptions["logger"];
  readonly clock?: () => Date;
  readonly sleep?: (delayMs: number) => Promise<void>;
}

export interface EvaluationGatewayStack {
  readonly gateway: ModelGateway;
  readonly usageStore: CapturingModelUsageStore;
  readonly analytics: RecordingAnalyticsDispatcher;
}

/** Build the programmatic Model Gateway used by the evaluation gate. */
export function createEvaluationGateway(
  options: CreateEvaluationGatewayOptions,
): EvaluationGatewayStack {
  const usageStore = createCapturingModelUsageStore();
  const analytics = createRecordingAnalyticsDispatcher();
  const gateway = createModelGateway({
    config: options.config,
    analytics: analytics.dispatcher,
    usageStore,
    logger: options.logger ?? createSilentLogger(),
    ...(options.transport === undefined ? {} : { transport: options.transport }),
    ...(options.clock === undefined ? {} : { clock: options.clock }),
    ...(options.sleep === undefined ? {} : { sleep: options.sleep }),
  });
  return { gateway, usageStore, analytics };
}
