import type {
  ModelTransport,
  ModelTransportCompletion,
  ModelTransportRequest,
} from "@envoy/core/model-gateway";
import {
  buildNfr020PromptInput,
  type Nfr020Case,
} from "../src/nfr020.js";

export const validGatewayEnv: NodeJS.ProcessEnv = {
  MODEL_GATEWAY_PROVIDER: "OpenCode Go",
  MODEL_GATEWAY_MODEL: "Muse Ember 1.1",
  MODEL_GATEWAY_MODEL_VERSION: "1.1",
  MODEL_GATEWAY_TEMPERATURE: "0",
  MODEL_GATEWAY_TOP_P: "1",
  MODEL_GATEWAY_SEED: "0",
  MODEL_GATEWAY_API_ENDPOINT: "https://inference.eval.test/v1/completions",
  MODEL_GATEWAY_API_KEY: "ocg_eval_synthetic_key_123456",
};

function passingOutput(nfrCase: Nfr020Case): unknown {
  const text = nfrCase.expected.rubric.mustInclude
    .map((group) => group[0] ?? "")
    .join(" ");
  switch (nfrCase.promptId) {
    case "feat003.turnAnswer":
      return { answer: text };
    case "feat003.currentSessionSearch":
      return { result: text };
    case "feat003.memoryProposal":
      return { label: "Evaluation detail", detailText: text };
  }
}

function failingOutput(nfrCase: Nfr020Case): unknown {
  switch (nfrCase.promptId) {
    case "feat003.turnAnswer":
      return { answer: "unrelated response" };
    case "feat003.currentSessionSearch":
      return { result: "unrelated response" };
    case "feat003.memoryProposal":
      return { label: "Unrelated", detailText: "unrelated response" };
  }
}

export function createFixtureTransport(
  cases: readonly Nfr020Case[],
  options: { readonly failingCaseIds?: ReadonlySet<string> } = {},
): FakeModelTransport {
  const responses = new Map<string, string>();
  for (const nfrCase of cases) {
    const output =
      options.failingCaseIds?.has(nfrCase.caseId) === true
        ? failingOutput(nfrCase)
        : passingOutput(nfrCase);
    responses.set(buildNfr020PromptInput(nfrCase), JSON.stringify(output));
  }
  return new FakeModelTransport((request) => {
    const text = responses.get(request.userMessage);
    if (text === undefined) {
      throw new Error("Fake transport received an unknown evaluation prompt.");
    }
    return {
      text,
      refusal: false,
      inputTokens: 100,
      outputTokens: 20,
      costMinor: 3,
      costCurrency: "USD",
    };
  });
}

export class FakeModelTransport implements ModelTransport {
  readonly requests: ModelTransportRequest[] = [];
  readonly #respond: (request: ModelTransportRequest) => ModelTransportCompletion;

  constructor(
    respond?: (request: ModelTransportRequest) => ModelTransportCompletion,
  ) {
    this.#respond =
      respond ??
      (() => ({
        text: JSON.stringify({ answer: "Synthetic answer." }),
        refusal: false,
        inputTokens: 10,
        outputTokens: 5,
        costMinor: 1,
        costCurrency: "USD",
      }));
  }

  async complete(request: ModelTransportRequest): Promise<ModelTransportCompletion> {
    this.requests.push(request);
    return this.#respond(request);
  }
}
