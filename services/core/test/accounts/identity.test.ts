import type { DecodedIdToken } from "firebase-admin/auth";
import { describe, expect, it, vi } from "vitest";

import {
  createFirebaseIdentityAssertionVerifier,
  type FirebaseIdentityVerifierOptions,
} from "../../src/accounts/auth/identity.js";
import { IdentityAssertionError } from "../../src/accounts/auth/types.js";
import { ConfigError, type AuthenticationServiceConfig } from "../../src/config/index.js";

vi.setConfig({ testTimeout: 30_000, hookTimeout: 30_000 });

const validConfig: AuthenticationServiceConfig = {
  provider: "firebase",
  projectId: "envoy-test",
  clientEmail: "firebase-adminsdk@envoy-test.iam.gserviceaccount.com",
  privateKey: "-----BEGIN PRIVATE KEY-----\nsynthetic-test-key\n-----END PRIVATE KEY-----",
};

const NOW = new Date("2026-12-29T12:00:00.000Z").getTime();

function decodedToken(overrides: Record<string, unknown> = {}): DecodedIdToken {
  return {
    sub: "firebase-subject-1",
    aud: "envoy-test",
    iss: "https://securetoken.google.com/envoy-test",
    iat: Math.floor(NOW / 1000),
    exp: Math.floor(NOW / 1000) + 3600,
    auth_time: Math.floor(NOW / 1000),
    email: "maya@example.test",
    email_verified: true,
    firebase: { sign_in_provider: "password", identities: {} },
    ...overrides,
  } as unknown as DecodedIdToken;
}

function adapterWith(decoded: DecodedIdToken | Error): {
  readonly adapter: ReturnType<typeof createFirebaseIdentityAssertionVerifier>;
  readonly calls: string[];
} {
  const calls: string[] = [];
  const options: FirebaseIdentityVerifierOptions = {
    clock: () => new Date(NOW),
    verifyIdToken: async (token: string) => {
      calls.push(token);
      if (decoded instanceof Error) {
        throw decoded;
      }
      return decoded;
    },
  };
  return { adapter: createFirebaseIdentityAssertionVerifier(validConfig, options), calls };
}

async function expectReason(
  promise: Promise<unknown>,
  reason: IdentityAssertionError["reason"],
): Promise<void> {
  await expect(promise).rejects.toSatisfy(
    (error: unknown) =>
      error instanceof IdentityAssertionError && error.reason === reason,
  );
}

describe("Firebase Authentication Service identity assertion adapter (NFR-011, NFR-012, ADR-003)", () => {
  it("accepts a signed, current token and maps the provider subject to externalSubjectId", async () => {
    const { adapter, calls } = adapterWith(decodedToken());
    const token = "eyJhbGciOiJSUzI1NiJ9.synthetic.signature";

    const verified = await adapter.verify(token);

    expect(verified).toEqual({
      externalSubjectId: "firebase-subject-1",
      email: "maya@example.test",
      emailVerified: true,
      provider: "firebase",
      issuedAt: new Date(Math.floor(NOW / 1000) * 1000),
      expiresAt: new Date((Math.floor(NOW / 1000) + 3600) * 1000),
    });
    expect(calls).toEqual([token]);
  });

  it("rejects missing, invalid-signature, expired, and wrong-claim assertions without echoing the token", async () => {
    const secretToken = "eyJhbGciOiJSUzI1NiJ9.secret-payload.signature";

    const { adapter: validAdapter } = adapterWith(decodedToken());
    expect(await validAdapter.verify("").catch((e: unknown) => e)).toMatchObject({
      name: "IdentityAssertionError",
      reason: "missing",
    });

    const signatureError = Object.assign(new Error("invalid signature"), {
      code: "auth/argument-error",
    });
    const { adapter: badSignature } = adapterWith(signatureError);
    const signatureFailure = await badSignature
      .verify(secretToken)
      .catch((error: unknown) => error);
    expect(signatureFailure).toBeInstanceOf(IdentityAssertionError);
    expect((signatureFailure as IdentityAssertionError).reason).toBe("invalid");
    expect((signatureFailure as Error).message).not.toContain(secretToken);

    const expiredError = Object.assign(new Error("expired"), {
      code: "auth/id-token-expired",
    });
    const { adapter: expiredAdapter } = adapterWith(expiredError);
    await expectReason(expiredAdapter.verify(secretToken), "expired");

    const { adapter: wrongAudience } = adapterWith(decodedToken({ aud: "other-project" }));
    await expectReason(wrongAudience.verify(secretToken), "invalid");

    const { adapter: wrongIssuer } = adapterWith(
      decodedToken({ iss: "https://securetoken.google.com/other-project" }),
    );
    await expectReason(wrongIssuer.verify(secretToken), "invalid");

    const { adapter: expiredClaim } = adapterWith(
      decodedToken({ exp: Math.floor(NOW / 1000) - 1 }),
    );
    await expectReason(expiredClaim.verify(secretToken), "expired");

    const { adapter: futureIssued } = adapterWith(
      decodedToken({ iat: Math.floor(NOW / 1000) + 3600 }),
    );
    await expectReason(futureIssued.verify(secretToken), "invalid");
  });

  it("requires a verified email claim and rejects tokens without a subject", async () => {
    const { adapter: unverified } = adapterWith(decodedToken({ email_verified: false }));
    await expectReason(unverified.verify("synthetic-token"), "email_not_verified");

    const { adapter: missingEmail } = adapterWith(decodedToken({ email: undefined }));
    await expectReason(missingEmail.verify("synthetic-token"), "invalid");

    const { adapter: malformedEmail } = adapterWith(decodedToken({ email: "not-an-email" }));
    await expectReason(malformedEmail.verify("synthetic-token"), "invalid");

    const { adapter: missingSubject } = adapterWith(decodedToken({ sub: "" }));
    await expectReason(missingSubject.verify("synthetic-token"), "invalid");
  });

  it("fails closed on malformed provider configuration without exposing secret material", () => {
    const secretKey = "short-secret-material";
    let caught: unknown;
    try {
      createFirebaseIdentityAssertionVerifier({
        ...validConfig,
        privateKey: secretKey,
      });
    } catch (error) {
      caught = error;
    }
    expect(caught).toBeInstanceOf(ConfigError);
    expect((caught as Error).message).toContain("FIREBASE_PRIVATE_KEY");
    expect((caught as Error).message).not.toContain(secretKey);
  });
});
