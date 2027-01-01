import { describe, expect, it } from "vitest";

import { ConfigError } from "../../src/config/index.js";
import { ModelTransportError } from "../../src/model-gateway/errors.js";
import type {
  FetchLike,
  FetchRequestInit,
  FetchResponseLike,
} from "../../src/model-gateway/http.js";
import { OpenCodeGoTransport } from "../../src/model-gateway/opencode-go.js";
import { testModelGatewayConfig } from "./helpers.js";

interface CapturedCall {
  readonly url: string;
  readonly init: FetchRequestInit;
}

function jsonResponse(body: unknown, status = 200): FetchResponseLike {
  return {
    ok: status >= 200 && status < 300,
    status,
    async json() {
      return body;
    },
  };
}

function recordedFetch(
  handler: (url: string, init: FetchRequestInit) => Promise<FetchResponseLike>,
): { readonly fetch: FetchLike; readonly calls: CapturedCall[] } {
  const calls: CapturedCall[] = [];
  return {
    calls,
    fetch: async (url, init) => {
      calls.push({ url, init });
      return handler(url, init);
    },
  };
}

const validProviderResponse = {
  model: "Muse Ember 1.1",
  model_version: "1.1",
  finish_reason: "stop",
  output: { text: '{"answer":"Hello from the pinned model."}' },
  usage: {
    input_tokens: 12,
    output_tokens: 8,
    cost_minor: 4,
    cost_currency: "USD",
  },
};

describe("OpenCode Go Model Gateway transport (NFR-020)", () => {
  it("calls the configured inference endpoint with the pinned model parameters", async () => {
    const config = testModelGatewayConfig();
    const { fetch, calls } = recordedFetch(async () => jsonResponse(validProviderResponse));
    const transport = new OpenCodeGoTransport({ config, fetch });

    const completion = await transport.complete({
      systemInstruction: "System instruction.",
      userMessage: "Owner request.",
      responseFormat: "json",
    });

    expect(calls).toHaveLength(1);
    expect(calls[0]?.url).toBe(config.apiEndpoint);
    expect(calls[0]?.init.method).toBe("POST");
    expect(calls[0]?.init.headers["Authorization"]).toBe(
      `Bearer ${config.apiKey}`,
    );
    expect(calls[0]?.init.headers["Content-Type"]).toBe("application/json");
    expect(calls[0]?.init.signal).toBeInstanceOf(AbortSignal);

    const body = JSON.parse(calls[0]?.init.body ?? "{}") as Record<string, unknown>;
    expect(body).toMatchObject({
      model: "Muse Ember 1.1",
      model_version: "1.1",
      input: { system: "System instruction.", user: "Owner request." },
      temperature: 0,
      top_p: 1,
      seed: 0,
      response_format: { type: "json_object" },
    });
    expect(completion).toEqual({
      text: '{"answer":"Hello from the pinned model."}',
      refusal: false,
      inputTokens: 12,
      outputTokens: 8,
      costMinor: 4,
      costCurrency: "USD",
    });
  });

  it("reports provider refusals without treating them as usable output", async () => {
    const config = testModelGatewayConfig();
    const { fetch } = recordedFetch(async () =>
      jsonResponse({
        ...validProviderResponse,
        finish_reason: "refusal",
        output: { text: "", refusal: "Request refused." },
      }),
    );
    const transport = new OpenCodeGoTransport({ config, fetch });

    const completion = await transport.complete({
      systemInstruction: "System instruction.",
      userMessage: "Owner request.",
      responseFormat: "json",
    });

    expect(completion.refusal).toBe(true);
  });

  it.each([
    [429, "rate_limited"],
    [500, "provider_unavailable"],
    [503, "provider_unavailable"],
    [400, "provider_rejected"],
    [401, "provider_rejected"],
  ] as const)("maps HTTP %i to %s without leaking credentials or bodies", async (status, code) => {
    const config = testModelGatewayConfig();
    const { fetch } = recordedFetch(async () =>
      jsonResponse({ error: `provider body mentioning ${config.apiKey}` }, status),
    );
    const transport = new OpenCodeGoTransport({ config, fetch });

    try {
      await transport.complete({
        systemInstruction: "System instruction.",
        userMessage: "Owner request.",
        responseFormat: "json",
      });
      expect.unreachable("transport should fail");
    } catch (error) {
      expect(error).toBeInstanceOf(ModelTransportError);
      const transportError = error as ModelTransportError;
      expect(transportError.code).toBe(code);
      expect(transportError.status).toBe(status);
      expect(transportError.message).not.toContain(config.apiKey);
    }
  });

  it("maps a timeout or network failure to a safe transport error", async () => {
    const config = testModelGatewayConfig();
    const timeout = Object.assign(new Error("aborted"), { name: "TimeoutError" });
    const timeoutFetch: FetchLike = async () => {
      throw timeout;
    };
    await expect(
      new OpenCodeGoTransport({ config, fetch: timeoutFetch }).complete({
        systemInstruction: "System instruction.",
        userMessage: "Owner request.",
        responseFormat: "json",
      }),
    ).rejects.toMatchObject({ code: "timeout" });

    const networkFetch: FetchLike = async () => {
      throw new Error(`connect ECONNREFUSED with ${config.apiKey}`);
    };
    try {
      await new OpenCodeGoTransport({ config, fetch: networkFetch }).complete({
        systemInstruction: "System instruction.",
        userMessage: "Owner request.",
        responseFormat: "json",
      });
      expect.unreachable("transport should fail");
    } catch (error) {
      const transportError = error as ModelTransportError;
      expect(transportError.code).toBe("provider_unavailable");
      expect(transportError.message).not.toContain(config.apiKey);
    }
  });

  it("rejects malformed responses and mismatched pinned model versions", async () => {
    const config = testModelGatewayConfig();
    const responses: FetchResponseLike[] = [
      {
        ok: true,
        status: 200,
        async json() {
          throw new SyntaxError("invalid json");
        },
      },
      jsonResponse({ unexpected: true }),
      jsonResponse({ ...validProviderResponse, output: { text: "   " } }),
      jsonResponse({ ...validProviderResponse, model_version: "2.0" }),
      jsonResponse({ ...validProviderResponse, model: "Unpinned Substitute" }),
    ];

    for (const response of responses) {
      const transport = new OpenCodeGoTransport({
        config,
        fetch: async () => response,
      });
      await expect(
        transport.complete({
          systemInstruction: "System instruction.",
          userMessage: "Owner request.",
          responseFormat: "json",
        }),
      ).rejects.toMatchObject({ code: "malformed_response" });
    }
  });

  it("validates the provider configuration at adapter construction", () => {
    const config = testModelGatewayConfig();
    expect(() =>
      new OpenCodeGoTransport({
        config: { ...config, model: "Substitute Model" },
      }),
    ).toThrow(ConfigError);
  });
});
