import { eq } from "drizzle-orm";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";

import { accountSessions, deviceRegistrations } from "../../../src/db/schema.js";
import {
  apiRequest,
  asRecord,
  createAccountsTestDatabase,
  createAccountsTestStack,
  registerTestIdentity,
  resetAccountsDatabase,
  signUpViaApi,
  type AccountsTestDatabase,
} from "../helpers.js";

let testDatabase: AccountsTestDatabase;

beforeAll(async () => {
  testDatabase = await createAccountsTestDatabase();
});

afterAll(async () => {
  await testDatabase.close();
});

beforeEach(async () => {
  await resetAccountsDatabase(testDatabase.db);
});

function readSignUp(stack: ReturnType<typeof createAccountsTestStack>, response: {
  readonly status: number;
  readonly text: string;
  readonly body: unknown;
}) {
  expect(response.status).toBe(201);
  const body = asRecord(response.body);
  return {
    accountId: asRecord(body["account"])["id"] as string,
    sessionId: asRecord(body["session"])["id"] as string,
    accessToken: body["accessToken"] as string,
    refreshToken: body["refreshToken"] as string,
  };
}

describe("C-006 sign-out device revocation (FEAT-013, FEAT-014, NFR-044)", () => {
  it("revokes the session and supplied device registration and deletes the push token immediately", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });
    const signup = await signUpViaApi(stack, { email: "signout-token@example.test" });
    const owner = readSignUp(stack, signup.response);
    const now = stack.clock.now();
    const pushToken = "SIGN_OUT_PUSH_TOKEN_SENTINEL";
    await testDatabase.db.insert(deviceRegistrations).values({
      id: "device-sign-out-token",
      accountId: owner.accountId,
      platform: "ios",
      pushToken,
      status: "active",
      createdAt: now,
      updatedAt: now,
    });

    const signedOut = await apiRequest(stack.app, "DELETE", "/auth/session", {
      token: owner.accessToken,
      body: { deviceRegistrationId: "device-sign-out-token" },
    });
    expect(signedOut.status).toBe(204);
    expect(signedOut.text).toBe("");

    const [session] = await testDatabase.db
      .select()
      .from(accountSessions)
      .where(eq(accountSessions.id, owner.sessionId));
    expect(session?.status).toBe("revoked");
    expect(session?.revokedAt?.toISOString()).toBe(now.toISOString());

    const [device] = await testDatabase.db
      .select()
      .from(deviceRegistrations)
      .where(eq(deviceRegistrations.id, "device-sign-out-token"));
    expect(device?.status).toBe("revoked");
    expect(device?.pushToken).not.toBe(pushToken);
    expect(device?.pushToken).not.toContain(pushToken);
    expect(device?.pushToken).toBe("revoked:device-sign-out-token");

    const afterSignOut = await apiRequest(stack.app, "GET", "/account/personal-agent", {
      token: owner.accessToken,
    });
    expect(afterSignOut.status).toBe(401);
    const rotateAfterSignOut = await apiRequest(stack.app, "POST", "/auth/session", {
      body: { refreshToken: owner.refreshToken },
    });
    expect(rotateAfterSignOut.status).toBe(401);
    expect(stack.logs.raw.join("")).not.toContain(pushToken);
  });
});

describe("C-005 recovery completion device revocation (FEAT-014, NFR-044)", () => {
  it("revokes every session and device registration and deletes all push tokens immediately", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });
    const email = "recovery-token@example.test";
    const signup = await signUpViaApi(stack, { email });
    const owner = readSignUp(stack, signup.response);
    const now = stack.clock.now();
    const tokens = ["RECOVERY_PUSH_TOKEN_ONE", "RECOVERY_PUSH_TOKEN_TWO"];
    await testDatabase.db.insert(deviceRegistrations).values(
      tokens.map((pushToken, index) => ({
        id: `device-recovery-token-${index + 1}`,
        accountId: owner.accountId,
        platform: index === 0 ? ("ios" as const) : ("android" as const),
        pushToken,
        status: "active" as const,
        createdAt: now,
        updatedAt: now,
      })),
    );

    const fresh = registerTestIdentity(stack.verifier, stack.clock, {
      externalSubjectId: signup.identity.identity.externalSubjectId,
      email,
    });
    const completed = await apiRequest(stack.app, "POST", "/auth/recovery/complete", {
      body: { identityAssertion: fresh.assertion },
      correlationId: "auth-recovery-device-token",
    });
    expect(completed.status).toBe(204);
    expect(completed.text).toBe("");

    const sessions = await testDatabase.db
      .select()
      .from(accountSessions)
      .where(eq(accountSessions.accountId, owner.accountId));
    expect(sessions.length).toBeGreaterThanOrEqual(1);
    expect(sessions.every((session) => session.status === "revoked")).toBe(true);
    expect(sessions.every((session) => session.revokedAt instanceof Date)).toBe(true);

    const devices = await testDatabase.db
      .select()
      .from(deviceRegistrations)
      .where(eq(deviceRegistrations.accountId, owner.accountId));
    expect(devices).toHaveLength(2);
    for (const device of devices) {
      expect(device.status).toBe("revoked");
      expect(device.pushToken).toBe(`revoked:${device.id}`);
      expect(tokens).not.toContain(device.pushToken);
    }

    const oldAccess = await apiRequest(stack.app, "GET", "/account/personal-agent", {
      token: owner.accessToken,
    });
    expect(oldAccess.status).toBe(401);
    const oldRefresh = await apiRequest(stack.app, "POST", "/auth/session", {
      body: { refreshToken: owner.refreshToken },
    });
    expect(oldRefresh.status).toBe(401);
    const logs = stack.logs.raw.join("");
    for (const token of tokens) {
      expect(logs).not.toContain(token);
    }
    expect(logs).not.toContain(email);
  });
});
