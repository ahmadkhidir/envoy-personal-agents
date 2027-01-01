import {
  createAnalyticsDispatcher,
  type AnalyticsDispatchRecord,
  type AnalyticsDispatcher,
} from "../../src/analytics/index.js";
import {
  loadModelGatewayConfig,
  type ModelGatewayConfig,
} from "../../src/config/index.js";
import { ModelTransportError } from "../../src/model-gateway/errors.js";
import type {
  ModelTransport,
  ModelTransportCompletion,
  ModelTransportRequest,
} from "../../src/model-gateway/opencode-go.js";
import type {
  ModelUsageRecordInput,
  ModelUsageStore,
} from "../../src/model-gateway/usage.js";

export const validModelGatewayEnv = {
  MODEL_GATEWAY_PROVIDER: "OpenCode Go",
  MODEL_GATEWAY_MODEL: "Muse Ember 1.1",
  MODEL_GATEWAY_MODEL_VERSION: "1.1",
  MODEL_GATEWAY_TEMPERATURE: "0",
  MODEL_GATEWAY_TOP_P: "1",
  MODEL_GATEWAY_SEED: "0",
  MODEL_GATEWAY_API_ENDPOINT: "https://inference.example.test/v1/completions",
  MODEL_GATEWAY_API_KEY: "ocg_test_synthetic_key_123456",
} as const satisfies NodeJS.ProcessEnv;

export function testModelGatewayConfig(
  overrides: NodeJS.ProcessEnv = {},
): ModelGatewayConfig {
  return loadModelGatewayConfig({ ...validModelGatewayEnv, ...overrides });
}

export const successfulCompletion: ModelTransportCompletion = {
  text: JSON.stringify({ answer: "Synthetic unconfirmed test answer." }),
  refusal: false,
  inputTokens: 42,
  outputTokens: 17,
  costMinor: 3,
  costCurrency: "USD",
};

export type FakeTransportResponse =
  | ModelTransportCompletion
  | ModelTransportError
  | Error;

export class FakeModelTransport implements ModelTransport {
  readonly requests: ModelTransportRequest[] = [];
  private readonly responses: FakeTransportResponse[] = [];
  onComplete: (() => void) | undefined;

  enqueue(...responses: FakeTransportResponse[]): void {
    this.responses.push(...responses);
  }

  async complete(request: ModelTransportRequest): Promise<ModelTransportCompletion> {
    this.requests.push(request);
    this.onComplete?.();
    const next = this.responses.shift();
    if (next === undefined) {
      throw new Error("Fake transport has no queued response.");
    }
    if (next instanceof Error) {
      throw next;
    }
    return next;
  }
}

export class FakeModelUsageStore implements ModelUsageStore {
  readonly records: ModelUsageRecordInput[] = [];
  failure: Error | undefined;

  async record(record: ModelUsageRecordInput): Promise<void> {
    if (this.failure !== undefined) {
      throw this.failure;
    }
    this.records.push(record);
  }
}

export interface AnalyticsCapture {
  readonly dispatcher: AnalyticsDispatcher;
  readonly records: AnalyticsDispatchRecord[];
}

export function createAnalyticsCapture(): AnalyticsCapture {
  const records: AnalyticsDispatchRecord[] = [];
  const dispatcher = createAnalyticsDispatcher({
    sink: {
      write(record) {
        records.push(record);
      },
    },
  });
  return { dispatcher, records };
}

export class MutableClock {
  private currentMs: number;

  constructor(initialIso = "2027-01-01T12:00:00.000Z") {
    this.currentMs = new Date(initialIso).getTime();
  }

  now = (): Date => new Date(this.currentMs);

  advanceMs(ms: number): void {
    this.currentMs += ms;
  }
}
