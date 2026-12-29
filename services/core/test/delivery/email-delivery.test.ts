import { describe, expect, it } from "vitest";

import { ConfigError, loadEmailDeliveryConfig } from "../../src/config/index.js";
import {
  buildMfaCodeEmail,
  createEmailDelivery,
  DeliveryError,
  DeliveryValidationError,
  ResendEmailTransport,
  type EmailTransport,
  type FetchLike,
  type FetchRequestInit,
} from "../../src/delivery/index.js";
import { captureLogs } from "../helpers.js";
import { FakeEmailTransport } from "./fake-transport.js";

const validEmailConfig = {
  provider: "resend" as const,
  apiKey: "re_test_secret_key_123456",
  fromAddress: "Envoy Security <security@envoy.test>",
};

interface FetchCall {
  readonly url: string;
  readonly init: FetchRequestInit;
}

function fakeFetch(
  respond: (url: string, init: FetchRequestInit) => Promise<{
    readonly ok: boolean;
    readonly status: number;
    json(): Promise<unknown>;
  }>,
): { readonly fetch: FetchLike; readonly calls: FetchCall[] } {
  const calls: FetchCall[] = [];
  return {
    calls,
    fetch: async (url, init) => {
      calls.push({ url, init });
      return respond(url, init);
    },
  };
}

describe("Email Delivery adapter (FEAT-012, FEAT-014, ADR-003, NFR-015)", () => {
  it("delivers deterministic MFA and email-change codes without logging secrets or recipient data", async () => {
    const transport = new FakeEmailTransport();
    const logs = captureLogs();
    const delivery = createEmailDelivery(validEmailConfig, {
      transport,
      logger: logs.logger,
    });

    const mfaReceipt = await delivery.sendMfaCode({
      to: "maya@example.com",
      code: "482913",
    });
    const changeReceipt = await delivery.sendEmailChangeVerificationCode({
      to: "maya.new@example.com",
      code: "918204",
      expiresInMinutes: 5,
    });

    expect(mfaReceipt).toEqual({
      provider: "resend",
      kind: "mfa_code",
      messageId: "fake-email-1",
    });
    expect(changeReceipt).toEqual({
      provider: "resend",
      kind: "email_change_verification_code",
      messageId: "fake-email-2",
    });

    expect(transport.messages).toHaveLength(2);
    const [mfaMessage, changeMessage] = transport.messages;
    expect(mfaMessage).toMatchObject({
      kind: "mfa_code",
      from: validEmailConfig.fromAddress,
      to: "maya@example.com",
    });
    expect(mfaMessage?.subject).toContain("sign-in code");
    expect(mfaMessage?.text).toContain("482913");
    expect(mfaMessage?.text).toContain("10 minutes");
    expect(mfaMessage?.html).toContain("482913");
    expect(changeMessage).toMatchObject({
      kind: "email_change_verification_code",
      from: validEmailConfig.fromAddress,
      to: "maya.new@example.com",
    });
    expect(changeMessage?.subject).toContain("new email");
    expect(changeMessage?.text).toContain("918204");
    expect(changeMessage?.text).toContain("5 minutes");
    expect(changeMessage?.text).not.toContain("http");

    const serializedMessages = JSON.stringify(transport.messages);
    expect(serializedMessages).not.toContain(validEmailConfig.apiKey);
    const serializedLogs = logs.raw.join("");
    expect(serializedLogs).not.toContain(validEmailConfig.apiKey);
    expect(serializedLogs).not.toContain("maya@example.com");
    expect(serializedLogs).not.toContain("maya.new@example.com");
    expect(serializedLogs).not.toContain("482913");
    expect(serializedLogs).not.toContain("918204");
    expect(logs.entries.map((entry) => entry["event"])).toEqual([
      "email.delivery.accepted",
      "email.delivery.accepted",
    ]);
  });

  it("fails closed on missing or malformed provider settings without echoing secrets", () => {
    const secretKey = "re_super_secret_key_never_echo";

    try {
      createEmailDelivery({
        provider: "resend",
        apiKey: secretKey,
        fromAddress: "",
      } as unknown as typeof validEmailConfig);
      expect.unreachable("createEmailDelivery should fail");
    } catch (error) {
      expect(error).toBeInstanceOf(ConfigError);
      const configError = error as ConfigError;
      expect(configError.message).toContain("EMAIL_FROM_ADDRESS");
      expect(configError.message).not.toContain(secretKey);
    }

    try {
      loadEmailDeliveryConfig({ RESEND_API_KEY: secretKey });
      expect.unreachable("loadEmailDeliveryConfig should fail");
    } catch (error) {
      expect(error).toBeInstanceOf(ConfigError);
      const configError = error as ConfigError;
      expect(configError.message).toContain("EMAIL_FROM_ADDRESS");
      expect(configError.message).not.toContain(secretKey);
    }

    expect(() =>
      createEmailDelivery({
        provider: "resend",
        apiKey: secretKey,
        fromAddress: "not-an-email",
      }),
    ).toThrow(/EMAIL_FROM_ADDRESS/);
    expect(() => new ResendEmailTransport({ apiKey: "  " })).toThrow(ConfigError);

    const loaded = loadEmailDeliveryConfig({
      RESEND_API_KEY: secretKey,
      EMAIL_FROM: "security@envoy.test",
    });
    expect(loaded).toEqual({
      provider: "resend",
      apiKey: secretKey,
      fromAddress: "security@envoy.test",
    });
    expect(Object.isFrozen(loaded)).toBe(true);
  });

  it("rejects invalid message inputs before transport and keeps values out of errors", async () => {
    const transport = new FakeEmailTransport();
    const delivery = createEmailDelivery(validEmailConfig, { transport });

    const recipient = "not-an-email@invalid";
    try {
      await delivery.sendMfaCode({ to: recipient, code: "482913" });
      expect.unreachable("sendMfaCode should reject an invalid recipient");
    } catch (error) {
      expect(error).toBeInstanceOf(DeliveryValidationError);
      const validationError = error as DeliveryValidationError;
      expect(validationError.message).toContain("to");
      expect(validationError.message).not.toContain(recipient);
      expect(validationError.message).not.toContain("482913");
    }

    try {
      await delivery.sendEmailChangeVerificationCode({
        to: "maya@example.com",
        code: "918\n204",
      });
      expect.unreachable("sendEmailChangeVerificationCode should reject a control character");
    } catch (error) {
      expect(error).toBeInstanceOf(DeliveryValidationError);
      expect((error as DeliveryValidationError).message).not.toContain("918\n204");
    }

    expect(transport.messages).toHaveLength(0);
  });

  it("posts the Resend email payload through the injected fetch boundary", async () => {
    const { fetch, calls } = fakeFetch(async () => ({
      ok: true,
      status: 200,
      json: async () => ({ id: "email_abc123" }),
    }));
    const transport = new ResendEmailTransport({
      apiKey: validEmailConfig.apiKey,
      fetch,
      baseUrl: "https://resend.test/",
    });
    const message = buildMfaCodeEmail(validEmailConfig.fromAddress, {
      to: "maya@example.com",
      code: "482913",
    });

    const result = await transport.send(message);

    expect(result).toEqual({ messageId: "email_abc123" });
    expect(calls).toHaveLength(1);
    const call = calls[0];
    expect(call?.url).toBe("https://resend.test/emails");
    expect(call?.init.method).toBe("POST");
    expect(call?.init.headers["Authorization"]).toBe(`Bearer ${validEmailConfig.apiKey}`);
    expect(call?.init.headers["Content-Type"]).toBe("application/json");
    expect(call?.init.signal).toBeInstanceOf(AbortSignal);

    const body = JSON.parse(call?.init.body ?? "{}") as Record<string, unknown>;
    expect(body).toEqual({
      from: validEmailConfig.fromAddress,
      to: ["maya@example.com"],
      subject: message.subject,
      text: message.text,
      html: message.html,
    });
  });

  it("wraps provider and network failures into safe errors and logs without secrets", async () => {
    const { fetch: statusFetch } = fakeFetch(async () => ({
      ok: false,
      status: 429,
      json: async () => ({
        message: `rate limited for maya@example.com using ${validEmailConfig.apiKey}`,
      }),
    }));
    const statusTransport = new ResendEmailTransport({
      apiKey: validEmailConfig.apiKey,
      fetch: statusFetch,
    });
    const message = buildMfaCodeEmail(validEmailConfig.fromAddress, {
      to: "maya@example.com",
      code: "482913",
    });

    const statusError = await statusTransport.send(message).catch((error: unknown) => error);
    expect(statusError).toBeInstanceOf(DeliveryError);
    expect(statusError).toMatchObject({
      code: "email_delivery_failed",
      provider: "resend",
      status: 429,
    });
    const statusText = String((statusError as Error).message);
    expect(statusText).not.toContain(validEmailConfig.apiKey);
    expect(statusText).not.toContain("maya@example.com");
    expect(statusText).not.toContain("482913");

    const { fetch: networkFetch } = fakeFetch(async () => {
      throw new Error(`socket closed while using ${validEmailConfig.apiKey}`);
    });
    const networkTransport = new ResendEmailTransport({
      apiKey: validEmailConfig.apiKey,
      fetch: networkFetch,
    });
    const networkError = await networkTransport.send(message).catch((error: unknown) => error);
    expect(networkError).toBeInstanceOf(DeliveryError);
    expect(networkError).toMatchObject({
      code: "email_delivery_unavailable",
      provider: "resend",
    });
    expect((networkError as Error).message).not.toContain(validEmailConfig.apiKey);

    const leakyTransport: EmailTransport = {
      async send() {
        throw new Error(`provider failure ${validEmailConfig.apiKey} maya@example.com 482913`);
      },
    };
    const logs = captureLogs();
    const delivery = createEmailDelivery(validEmailConfig, {
      transport: leakyTransport,
      logger: logs.logger,
    });
    const wrapped = await delivery
      .sendMfaCode({ to: "maya@example.com", code: "482913" })
      .catch((error: unknown) => error);
    expect(wrapped).toBeInstanceOf(DeliveryError);
    expect(wrapped).toMatchObject({
      code: "email_delivery_unavailable",
      provider: "resend",
    });
    const serializedLogs = logs.raw.join("");
    expect(serializedLogs).not.toContain(validEmailConfig.apiKey);
    expect(serializedLogs).not.toContain("maya@example.com");
    expect(serializedLogs).not.toContain("482913");
  });
});
