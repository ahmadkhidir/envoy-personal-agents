import { createVerify, generateKeyPairSync } from "node:crypto";

import { describe, expect, it } from "vitest";

import { ConfigError, loadPushNotificationConfig } from "../../src/config/index.js";
import {
  createPushDelivery,
  DeliveryError,
  DeliveryValidationError,
  FcmHttpTransport,
  GoogleServiceAccountAccessTokenProvider,
  type FetchLike,
  type FetchRequestInit,
} from "../../src/delivery/index.js";
import { captureLogs } from "../helpers.js";
import { FakePushTransport } from "./fake-transport.js";

const { privateKey, publicKey } = generateKeyPairSync("rsa", {
  modulusLength: 2_048,
  privateKeyEncoding: { type: "pkcs8", format: "pem" },
  publicKeyEncoding: { type: "spki", format: "pem" },
});

const validPushConfig = {
  provider: "fcm" as const,
  projectId: "envoy-test",
  clientEmail: "firebase-adminsdk@envoy-test.iam.gserviceaccount.com",
  privateKey,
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

describe("Push Notification Delivery adapter (FEAT-013, NFR-037, ADR-003, NFR-015)", () => {
  it("sends deterministic push messages through the fake transport without logging tokens", async () => {
    const transport = new FakePushTransport();
    const logs = captureLogs();
    const delivery = createPushDelivery(validPushConfig, {
      transport,
      logger: logs.logger,
    });

    const first = await delivery.send({
      token: "fcm-secret-registration-token",
      title: "New friend request",
      body: "Maya wants to connect with your agent.",
      data: { notificationId: "notification-1", sourceType: "friendship" },
    });
    const second = await delivery.send({
      token: "fcm-secret-registration-token-2",
      title: "Approval needed",
      body: "An action is waiting for your decision.",
    });

    expect(first).toEqual({ provider: "fcm", messageId: "fake-push-1" });
    expect(second).toEqual({ provider: "fcm", messageId: "fake-push-2" });
    expect(transport.messages).toEqual([
      {
        token: "fcm-secret-registration-token",
        title: "New friend request",
        body: "Maya wants to connect with your agent.",
        data: { notificationId: "notification-1", sourceType: "friendship" },
      },
      {
        token: "fcm-secret-registration-token-2",
        title: "Approval needed",
        body: "An action is waiting for your decision.",
      },
    ]);

    const serializedLogs = logs.raw.join("");
    expect(serializedLogs).not.toContain("fcm-secret-registration-token");
    expect(serializedLogs).not.toContain("Maya wants to connect");
    expect(serializedLogs).not.toContain("Approval needed");
    expect(logs.entries.map((entry) => entry["event"])).toEqual([
      "push.delivery.accepted",
      "push.delivery.accepted",
    ]);
  });

  it("fails closed on missing provider settings and rejects invalid messages safely", async () => {
    const secretToken = "fcm-super-secret-token";
    try {
      createPushDelivery({
        ...validPushConfig,
        projectId: "",
      } as unknown as typeof validPushConfig);
      expect.unreachable("createPushDelivery should fail");
    } catch (error) {
      expect(error).toBeInstanceOf(ConfigError);
      expect((error as ConfigError).message).toContain("FCM_PROJECT_ID");
      expect((error as ConfigError).message).not.toContain("fcm-super-secret-token");
    }

    expect(() => loadPushNotificationConfig({})).toThrow(ConfigError);

    const transport = new FakePushTransport();
    const delivery = createPushDelivery(validPushConfig, { transport });
    try {
      await delivery.send({
        token: secretToken,
        title: "",
        body: "Body",
      });
      expect.unreachable("send should reject an empty title");
    } catch (error) {
      expect(error).toBeInstanceOf(DeliveryValidationError);
      const validationError = error as DeliveryValidationError;
      expect(validationError.message).toContain("title");
      expect(validationError.message).not.toContain(secretToken);
    }

    expect(transport.messages).toHaveLength(0);
  });

  it("posts FCM HTTP v1 messages with the provider access token via injected fetch", async () => {
    const { fetch, calls } = fakeFetch(async () => ({
      ok: true,
      status: 200,
      json: async () => ({ name: "projects/envoy-test/messages/message-1" }),
    }));
    const transport = new FcmHttpTransport({
      projectId: "envoy-test",
      accessTokenProvider: { getAccessToken: async () => "ya29.fake-access-token" },
      fetch,
      baseUrl: "https://fcm.test/",
    });

    const result = await transport.send({
      token: "fcm-secret-token",
      title: "New friend request",
      body: "Short summary.",
      data: { notificationId: "notification-1" },
    });

    expect(result).toEqual({ messageId: "projects/envoy-test/messages/message-1" });
    expect(calls).toHaveLength(1);
    const call = calls[0];
    expect(call?.url).toBe("https://fcm.test/v1/projects/envoy-test/messages:send");
    expect(call?.init.method).toBe("POST");
    expect(call?.init.headers["Authorization"]).toBe("Bearer ya29.fake-access-token");
    expect(call?.init.headers["Content-Type"]).toBe("application/json");
    expect(call?.init.signal).toBeInstanceOf(AbortSignal);
    expect(JSON.parse(call?.init.body ?? "{}")).toEqual({
      message: {
        token: "fcm-secret-token",
        notification: { title: "New friend request", body: "Short summary." },
        data: { notificationId: "notification-1" },
      },
    });
  });

  it("exchanges a service-account JWT for a cached FCM token and never leaks it on failure", async () => {
    const nowMs = Date.parse("2026-12-29T00:00:00.000Z");
    let currentNow = nowMs;
    const { fetch, calls } = fakeFetch(async () => ({
      ok: true,
      status: 200,
      json: async () => ({ access_token: "ya29.cached-token", expires_in: 3_600 }),
    }));
    const provider = new GoogleServiceAccountAccessTokenProvider({
      clientEmail: validPushConfig.clientEmail,
      privateKey: validPushConfig.privateKey,
      fetch,
      now: () => currentNow,
    });

    expect(await provider.getAccessToken()).toBe("ya29.cached-token");
    expect(await provider.getAccessToken()).toBe("ya29.cached-token");
    expect(calls).toHaveLength(1);

    const call = calls[0];
    expect(call?.url).toBe("https://oauth2.googleapis.com/token");
    expect(call?.init.method).toBe("POST");
    expect(call?.init.headers["Content-Type"]).toBe("application/x-www-form-urlencoded");
    const params = new URLSearchParams(call?.init.body);
    expect(params.get("grant_type")).toBe("urn:ietf:params:oauth:grant-type:jwt-bearer");
    const assertion = params.get("assertion") ?? "";
    const [headerSeg, claimsSeg, signatureSeg] = assertion.split(".");
    expect(headerSeg && claimsSeg && signatureSeg).toBeTruthy();
    expect(JSON.parse(Buffer.from(headerSeg ?? "", "base64url").toString("utf8"))).toEqual({
      alg: "RS256",
      typ: "JWT",
    });
    expect(JSON.parse(Buffer.from(claimsSeg ?? "", "base64url").toString("utf8"))).toEqual({
      iss: validPushConfig.clientEmail,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: "https://oauth2.googleapis.com/token",
      iat: Math.floor(nowMs / 1_000),
      exp: Math.floor(nowMs / 1_000) + 3_600,
    });
    const verifier = createVerify("RSA-SHA256");
    verifier.update(`${headerSeg}.${claimsSeg}`);
    expect(verifier.verify(publicKey, signatureSeg ?? "", "base64url")).toBe(true);

    currentNow += 3_600_000;
    expect(await provider.getAccessToken()).toBe("ya29.cached-token");
    expect(calls).toHaveLength(2);

    const { fetch: failingFetch } = fakeFetch(async () => ({
      ok: false,
      status: 500,
      json: async () => ({ error: "token failure ya29.cached-token" }),
    }));
    const failingProvider = new GoogleServiceAccountAccessTokenProvider({
      clientEmail: validPushConfig.clientEmail,
      privateKey: validPushConfig.privateKey,
      fetch: failingFetch,
    });
    const tokenError = await failingProvider.getAccessToken().catch((error: unknown) => error);
    expect(tokenError).toBeInstanceOf(DeliveryError);
    expect(tokenError).toMatchObject({
      code: "push_delivery_failed",
      provider: "fcm",
      status: 500,
    });
    expect((tokenError as Error).message).not.toContain("ya29.cached-token");
    expect((tokenError as Error).message).not.toContain(validPushConfig.privateKey);
  });

  it("sanitizes provider, network, and transport errors without exposing tokens", async () => {
    const accessToken = "ya29.secret-access-token";
    const registrationToken = "fcm-secret-registration-token";
    const { fetch: statusFetch } = fakeFetch(async () => ({
      ok: false,
      status: 401,
      json: async () => ({ error: `${accessToken} ${registrationToken}` }),
    }));
    const transport = new FcmHttpTransport({
      projectId: "envoy-test",
      accessTokenProvider: { getAccessToken: async () => accessToken },
      fetch: statusFetch,
    });
    const statusError = await transport
      .send({ token: registrationToken, title: "Title", body: "Body" })
      .catch((error: unknown) => error);
    expect(statusError).toBeInstanceOf(DeliveryError);
    expect(statusError).toMatchObject({
      code: "push_delivery_failed",
      provider: "fcm",
      status: 401,
    });
    const statusText = String((statusError as Error).message);
    expect(statusText).not.toContain(accessToken);
    expect(statusText).not.toContain(registrationToken);

    const { fetch: networkFetch } = fakeFetch(async () => {
      throw new Error(`network failure ${accessToken}`);
    });
    const networkTransport = new FcmHttpTransport({
      projectId: "envoy-test",
      accessTokenProvider: { getAccessToken: async () => accessToken },
      fetch: networkFetch,
    });
    const networkError = await networkTransport
      .send({ token: registrationToken, title: "Title", body: "Body" })
      .catch((error: unknown) => error);
    expect(networkError).toBeInstanceOf(DeliveryError);
    expect(networkError).toMatchObject({
      code: "push_delivery_unavailable",
      provider: "fcm",
    });
    expect((networkError as Error).message).not.toContain(accessToken);

    const leakyTransport = new FakePushTransport();
    leakyTransport.failure = new Error(`raw failure ${registrationToken} ${accessToken}`);
    const logs = captureLogs();
    const delivery = createPushDelivery(validPushConfig, {
      transport: leakyTransport,
      logger: logs.logger,
    });
    const wrapped = await delivery
      .send({ token: registrationToken, title: "Title", body: "Body" })
      .catch((error: unknown) => error);
    expect(wrapped).toBeInstanceOf(DeliveryError);
    expect(wrapped).toMatchObject({
      code: "push_delivery_unavailable",
      provider: "fcm",
    });
    const serializedLogs = logs.raw.join("");
    expect(serializedLogs).not.toContain(registrationToken);
    expect(serializedLogs).not.toContain(accessToken);
  });
});
