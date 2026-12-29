import { describe, expect, it } from "vitest";

import {
  FirebaseAccountManager,
  type FirebaseAccountUpdateProperties,
} from "../../../src/accounts/self-service/firebase-account-manager.js";
import {
  AuthenticationServiceError,
} from "../../../src/accounts/self-service/types.js";

const config = {
  provider: "firebase" as const,
  projectId: "envoy-test",
  clientEmail: "firebase-adminsdk@envoy-test.iam.gserviceaccount.com",
  privateKey:
    "-----BEGIN PRIVATE KEY-----\\nMIIEvQIBADANBgkqhkiG9w0BAQEFAASCBKcwggSjAgEAAoIBAQ==\\n-----END PRIVATE KEY-----",
};

function firebaseError(code: string): Error {
  return Object.assign(new Error("provider detail"), { code });
}

async function captureError(operation: Promise<void>): Promise<unknown> {
  try {
    await operation;
  } catch (error) {
    return error;
  }
  throw new Error("Expected the operation to reject.");
}

export function registerFirebaseAccountManagerTests(): void {
describe("FirebaseAccountManager", () => {
  it("syncs verified email and credential changes through updateUser", async () => {
    const calls: { uid: string; properties: FirebaseAccountUpdateProperties }[] = [];
    const manager = new FirebaseAccountManager(config, {
      updateUser: async (uid, properties) => {
        calls.push({ uid, properties });
      },
    });

    await manager.updateEmail({
      externalSubjectId: "firebase-uid-1",
      email: "new-address@example.test",
    });
    expect(calls).toEqual([
      {
        uid: "firebase-uid-1",
        properties: { email: "new-address@example.test", emailVerified: true },
      },
    ]);

    await manager.updateCredential({
      externalSubjectId: "firebase-uid-1",
      newCredential: "replacement-secret-value",
    });
    expect(calls[1]).toEqual({
      uid: "firebase-uid-1",
      properties: { password: "replacement-secret-value" },
    });
  });

  it("maps provider rejections and outages without leaking provider detail or secrets", async () => {
    const rejecting = new FirebaseAccountManager(config, {
      updateUser: async () => {
        throw firebaseError("auth/invalid-email");
      },
    });
    const emailError = await captureError(
      rejecting.updateEmail({
        externalSubjectId: "firebase-uid-1",
        email: "private-address@example.test",
      }),
    );
    expect(emailError).toBeInstanceOf(AuthenticationServiceError);
    expect((emailError as AuthenticationServiceError).kind).toBe("rejected");
    expect((emailError as Error).message).not.toContain("private-address");

    const rejectingCredential = new FirebaseAccountManager(config, {
      updateUser: async () => {
        throw firebaseError("auth/weak-password");
      },
    });
    const credentialError = await captureError(
      rejectingCredential.updateCredential({
        externalSubjectId: "firebase-uid-1",
        newCredential: "secret-value-sentinel",
      }),
    );
    expect(credentialError).toBeInstanceOf(AuthenticationServiceError);
    expect((credentialError as AuthenticationServiceError).kind).toBe("rejected");
    expect((credentialError as Error).message).not.toContain("secret-value-sentinel");

    const unavailable = new FirebaseAccountManager(config, {
      updateUser: async () => {
        throw firebaseError("auth/network-request-failed");
      },
    });
    const outageError = await captureError(
      unavailable.updateEmail({
        externalSubjectId: "firebase-uid-1",
        email: "outage@example.test",
      }),
    );
    expect(outageError).toBeInstanceOf(AuthenticationServiceError);
    expect((outageError as AuthenticationServiceError).kind).toBe("unavailable");

    const unknownFailure = new FirebaseAccountManager(config, {
      updateUser: async () => {
        throw new Error("provider detail with secret");
      },
    });
    const unknownError = await captureError(
      unknownFailure.updateCredential({
        externalSubjectId: "firebase-uid-1",
        newCredential: "secret-value-sentinel",
      }),
    );
    expect(unknownError).toBeInstanceOf(AuthenticationServiceError);
    expect((unknownError as AuthenticationServiceError).kind).toBe("unavailable");
    expect((unknownError as Error).message).not.toContain("provider detail");
    expect((unknownError as Error).message).not.toContain("secret-value-sentinel");
  });
});

}
