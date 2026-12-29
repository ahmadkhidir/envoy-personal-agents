import { and, eq, or } from "drizzle-orm";
import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";

import {
  IdentityAssertionError,
  type PersonalAgentProvisioner,
} from "../../src/accounts/auth/types.js";
import { createAnalyticsDispatcher } from "../../src/analytics/index.js";
import {
  accounts,
  accountSessions,
  confirmedMemories,
  deviceRegistrations,
  friendships,
  legalAcceptances,
  legalDocuments,
  ownerProfiles,
  paymentMethods,
  personalAgents,
  policyRules,
} from "../../src/db/schema.js";
import { DeliveryError } from "../../src/delivery/index.js";
import { HttpError } from "../../src/http/errors.js";
import {
  apiRequest,
  asRecord,
  createAccountsTestDatabase,
  createAccountsTestStack,
  currentLegalAcceptanceInputs,
  registerTestIdentity,
  resetAccountsDatabase,
  signUpViaApi,
  type AccountsTestDatabase,
  type AccountsTestStack,
  type TestIdentity,
} from "./helpers.js";

vi.setConfig({ testTimeout: 30_000, hookTimeout: 30_000 });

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

async function counts(stack: AccountsTestStack): Promise<{
  accounts: number;
  agents: number;
  sessions: number;
  acceptances: number;
}> {
  const [accountRows, agentRows, sessionRows, acceptanceRows] = await Promise.all([
    stack.db.select({ id: accounts.id }).from(accounts),
    stack.db.select({ id: personalAgents.id }).from(personalAgents),
    stack.db.select({ id: accountSessions.id }).from(accountSessions),
    stack.db.select({ id: legalAcceptances.id }).from(legalAcceptances),
  ]);
  return {
    accounts: accountRows.length,
    agents: agentRows.length,
    sessions: sessionRows.length,
    acceptances: acceptanceRows.length,
  };
}

async function signIn(
  stack: AccountsTestStack,
  identity: TestIdentity | string,
  overrides: { readonly deviceLabel?: string; readonly platform?: "ios" | "android" } = {},
) {
  const assertion = typeof identity === "string" ? identity : identity.assertion;
  return apiRequest(stack.app, "POST", "/auth/sign-in", {
    body: {
      identityAssertion: assertion,
      deviceLabel: overrides.deviceLabel ?? "Maya's phone",
      platform: overrides.platform ?? "ios",
    },
  });
}

async function insertLegalVersion(
  stack: AccountsTestStack,
  documentType: "terms" | "privacy" | "aiDisclosure",
  version: string,
  effectiveAt?: Date,
): Promise<void> {
  const when = effectiveAt ?? stack.clock.now();
  await stack.db.insert(legalDocuments).values({
    id: `legal_document_${documentType}_${version}`,
    documentType,
    version,
    title: `Envoy ${documentType} ${version}`,
    bodyText: `Synthetic ${documentType} ${version} body.`,
    effectiveAt: when,
    createdAt: when,
    updatedAt: when,
  });
}

function latestMfaCode(stack: AccountsTestStack): string {
  const message = stack.emailDelivery.mfaMessages.at(-1);
  if (message === undefined) {
    throw new Error("Expected an MFA email message.");
  }
  return message.code;
}

async function signUpOwner(
  stack: AccountsTestStack,
  email?: string,
): Promise<{
  readonly accountId: string;
  readonly agentId: string;
  readonly accessToken: string;
}> {
  const signup = await signUpViaApi(stack, email === undefined ? {} : { email });
  expect(signup.response.status).toBe(201);
  const body = asRecord(signup.response.body);
  return {
    accountId: asRecord(body["account"])["id"] as string,
    agentId: asRecord(body["personalAgent"])["id"] as string,
    accessToken: body["accessToken"] as string,
  };
}

describe("C-002 sign-up and FEAT-001 personal agent provisioning", () => {
  it("creates one account, legal acceptances, personal agent, session, and emits EVT-001 with no PII", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });
    const { response, identity } = await signUpViaApi(stack, {
      email: "maya@example.test",
      displayName: "Maya Lin",
    });

    expect(response.status).toBe(201);
    const body = asRecord(response.body);
    const account = asRecord(body["account"]);
    expect(account).toMatchObject({
      email: "maya@example.test",
      displayName: "Maya Lin",
      status: "active",
      locale: "en-US",
      mfaEnabled: false,
    });
    expect(account).not.toHaveProperty("externalSubjectId");
    expect(typeof account["id"]).toBe("string");
    expect(typeof account["emailVerifiedAt"]).toBe("string");
    expect(typeof account["ageConfirmedAt"]).toBe("string");

    const acceptances = body["legalAcceptances"] as Record<string, unknown>[];
    expect(acceptances).toHaveLength(3);
    expect(acceptances.map((item) => item["documentType"]).sort()).toEqual([
      "aiDisclosure",
      "privacy",
      "terms",
    ]);
    for (const acceptance of acceptances) {
      expect(acceptance).toMatchObject({
        accountId: account["id"],
        documentVersion: "v1",
      });
      expect(typeof acceptance["acceptedAt"]).toBe("string");
    }

    const agent = asRecord(body["personalAgent"]);
    expect(agent).toMatchObject({ accountId: account["id"], status: "active" });
    const session = asRecord(body["session"]);
    expect(session).toMatchObject({
      accountId: account["id"],
      deviceLabel: "Maya's phone",
      platform: "ios",
      status: "active",
    });
    expect(typeof body["accessToken"]).toBe("string");
    expect(typeof body["refreshToken"]).toBe("string");
    expect(new Date(body["expiresAt"] as string).getTime()).toBeGreaterThan(
      stack.clock.now().getTime(),
    );

    expect(await counts(stack)).toEqual({
      accounts: 1,
      agents: 1,
      sessions: 1,
      acceptances: 3,
    });
    const stored = await stack.db.select().from(accounts).where(eq(accounts.id, account["id"] as string));
    expect(stored[0]?.externalSubjectId).toBe(identity.identity.externalSubjectId);

    expect(stack.analytics.records).toHaveLength(1);
    const record = stack.analytics.records[0];
    expect(record?.event.event_name).toBe("account_created");
    expect(record?.event.properties).toEqual({ accountId: account["id"] });
    expect(record?.event.user_id).toBe(account["id"]);
    expect(record?.correlationId).toBeTruthy();
    const serializedEvent = JSON.stringify(record?.event);
    expect(serializedEvent).not.toContain("maya@example.test");
    expect(serializedEvent).not.toContain("Maya Lin");
    expect(serializedEvent).not.toContain(String(body["accessToken"]));
    expect(serializedEvent).not.toContain(String(body["refreshToken"]));

    const serializedLogs = stack.logs.raw.join("");
    expect(serializedLogs).not.toContain("maya@example.test");
    expect(serializedLogs).not.toContain("Maya Lin");
    expect(serializedLogs).not.toContain(String(body["accessToken"]));
    expect(serializedLogs).not.toContain(String(body["refreshToken"]));
  });

  it("rejects unverified email, underage, missing or stale legal acceptance, and invalid shape without creating records", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });
    const legal = await currentLegalAcceptanceInputs(stack.legalService);

    const unverified = await signUpViaApi(stack, { emailVerified: false });
    expect(unverified.response.status).toBe(422);
    expect(await counts(stack)).toEqual({
      accounts: 0,
      agents: 0,
      sessions: 0,
      acceptances: 0,
    });

    const underage = await signUpViaApi(stack, { ageConfirmed: false });
    expect(underage.response.status).toBe(422);

    const staleLegal = await signUpViaApi(stack, {
      legalAcceptances: legal.map((item) =>
        item.documentType === "privacy"
          ? { ...item, documentVersion: "v0" }
          : item,
      ),
    });
    expect(staleLegal.response.status).toBe(422);

    const duplicateTypeLegal = await signUpViaApi(stack, {
      legalAcceptances: [
        legal[0] as (typeof legal)[number],
        legal[0] as (typeof legal)[number],
        legal[1] as (typeof legal)[number],
      ],
    });
    expect(duplicateTypeLegal.response.status).toBe(422);

    const tooFew = await signUpViaApi(stack, {
      legalAcceptances: [legal[0] as (typeof legal)[number]],
    });
    expect(tooFew.response.status).toBe(400);

    const identity = registerTestIdentity(stack.verifier, stack.clock);
    for (const body of [
      {
        identityAssertion: identity.assertion,
        displayName: "Maya",
        locale: "en-US",
        ageConfirmed: true,
        legalAcceptances: legal,
        deviceLabel: "Phone",
        platform: "ios",
        extra: true,
      },
      {
        identityAssertion: identity.assertion,
        displayName: "Maya",
        locale: "en-US",
        ageConfirmed: true,
        legalAcceptances: legal,
        deviceLabel: "Phone",
        platform: "windows",
      },
    ]) {
      const response = await apiRequest(stack.app, "POST", "/auth/sign-up", { body });
      expect(response.status).toBe(400);
    }

    const missingAssertion = await apiRequest(stack.app, "POST", "/auth/sign-up", {
      body: {
        displayName: "Maya",
        locale: "en-US",
        ageConfirmed: true,
        legalAcceptances: legal,
        deviceLabel: "Phone",
        platform: "ios",
      },
    });
    expect(missingAssertion.status).toBe(401);

    const emptyAssertion = await apiRequest(stack.app, "POST", "/auth/sign-up", {
      body: {
        identityAssertion: "   ",
        displayName: "Maya",
        locale: "en-US",
        ageConfirmed: true,
        legalAcceptances: legal,
        deviceLabel: "Phone",
        platform: "ios",
      },
    });
    expect(emptyAssertion.status).toBe(401);

    const invalidAssertion = await apiRequest(stack.app, "POST", "/auth/sign-up", {
      body: {
        identityAssertion: "unknown-assertion",
        displayName: "Maya",
        locale: "en-US",
        ageConfirmed: true,
        legalAcceptances: legal,
        deviceLabel: "Phone",
        platform: "ios",
      },
    });
    expect(invalidAssertion.status).toBe(401);

    const now = stack.clock.now();
    stack.verifier.register("expired-assertion", {
      externalSubjectId: "subject-expired",
      email: "expired@example.test",
      emailVerified: true,
      provider: "firebase",
      issuedAt: new Date(now.getTime() - 7200_000),
      expiresAt: new Date(now.getTime() - 3600_000),
    });
    const expiredAssertion = await apiRequest(stack.app, "POST", "/auth/sign-up", {
      body: {
        identityAssertion: "expired-assertion",
        displayName: "Maya",
        locale: "en-US",
        ageConfirmed: true,
        legalAcceptances: legal,
        deviceLabel: "Phone",
        platform: "ios",
      },
    });
    expect(expiredAssertion.status).toBe(401);

    stack.verifier.register("missing-subject-assertion", {
      externalSubjectId: "",
      email: "no-subject@example.test",
      emailVerified: true,
      provider: "firebase",
      issuedAt: now,
      expiresAt: new Date(now.getTime() + 3600_000),
    });
    const missingSubject = await apiRequest(stack.app, "POST", "/auth/sign-up", {
      body: {
        identityAssertion: "missing-subject-assertion",
        displayName: "Maya",
        locale: "en-US",
        ageConfirmed: true,
        legalAcceptances: legal,
        deviceLabel: "Phone",
        platform: "ios",
      },
    });
    expect(missingSubject.status).toBe(401);

    stack.verifier.fail(
      "unverified-from-adapter",
      new IdentityAssertionError("email_not_verified"),
    );
    const adapterUnverified = await apiRequest(stack.app, "POST", "/auth/sign-up", {
      body: {
        identityAssertion: "unverified-from-adapter",
        displayName: "Maya",
        locale: "en-US",
        ageConfirmed: true,
        legalAcceptances: legal,
        deviceLabel: "Phone",
        platform: "ios",
      },
    });
    expect(adapterUnverified.status).toBe(422);

    const missingAssertionField = await apiRequest(stack.app, "POST", "/auth/sign-up", {
      rawBody: "...",
    });
    expect(missingAssertionField.status).toBe(400);

    expect(await counts(stack)).toEqual({
      accounts: 0,
      agents: 0,
      sessions: 0,
      acceptances: 0,
    });
    expect(stack.analytics.records).toHaveLength(0);
  });

  it("rejects duplicate identity and duplicate email with 409 and creates no duplicate records", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });
    const { response, payload } = await signUpViaApi(stack, {
      email: "duplicate@example.test",
      externalSubjectId: "subject-duplicate",
    });
    expect(response.status).toBe(201);

    const replay = await apiRequest(stack.app, "POST", "/auth/sign-up", { body: payload });
    expect(replay.status).toBe(409);

    const sameEmailNewSubject = await signUpViaApi(stack, {
      email: "DUPLICATE@example.test",
      externalSubjectId: "subject-duplicate-2",
    });
    expect(sameEmailNewSubject.response.status).toBe(409);

    const sameSubjectNewEmail = await signUpViaApi(stack, {
      email: "other@example.test",
      externalSubjectId: "subject-duplicate",
    });
    expect(sameSubjectNewEmail.response.status).toBe(409);

    expect(await counts(stack)).toEqual({
      accounts: 1,
      agents: 1,
      sessions: 1,
      acceptances: 3,
    });
    expect(stack.analytics.records).toHaveLength(1);
  });

  it("leaves provisioning pending when the personal agent step fails and completes once on C-010 retry", async () => {
    let attempts = 0;
    let delegate: PersonalAgentProvisioner | undefined;
    const flakyProvisioner: PersonalAgentProvisioner = {
      async provision(accountId, context) {
        attempts += 1;
        if (attempts === 1) {
          throw new Error("synthetic provisioning failure");
        }
        if (delegate === undefined) {
          throw new Error("delegate missing");
        }
        return delegate.provision(accountId, context);
      },
    };
    const stack = createAccountsTestStack({
      db: testDatabase.db,
      provisioner: flakyProvisioner,
    });
    delegate = stack.provisioningService;

    const { response } = await signUpViaApi(stack);
    expect(response.status).toBe(201);
    const body = asRecord(response.body);
    expect(body).not.toHaveProperty("personalAgent");
    expect(await counts(stack)).toEqual({
      accounts: 1,
      agents: 0,
      sessions: 1,
      acceptances: 3,
    });
    expect(stack.analytics.records).toHaveLength(0);

    const accessToken = body["accessToken"] as string;
    const created = await apiRequest(stack.app, "POST", "/account/personal-agent", {
      token: accessToken,
    });
    expect(created.status).toBe(201);
    const agent = asRecord(created.body);
    expect(agent).toMatchObject({
      accountId: asRecord(body["account"])["id"],
      status: "active",
    });

    const retry = await apiRequest(stack.app, "POST", "/account/personal-agent", {
      token: accessToken,
    });
    expect(retry.status).toBe(200);
    expect(asRecord(retry.body)["id"]).toBe(agent["id"]);
    expect(await counts(stack)).toEqual({
      accounts: 1,
      agents: 1,
      sessions: 1,
      acceptances: 3,
    });
    expect(stack.analytics.records).toHaveLength(1);
    expect(stack.analytics.records[0]?.event.event_name).toBe("account_created");
    expect(stack.analytics.records[0]?.event.properties).toEqual({
      accountId: asRecord(body["account"])["id"],
    });
  });

  it("does not roll back account creation when analytics emission fails", async () => {
    const failingDispatcher = createAnalyticsDispatcher({
      sink: {
        write() {
          throw new Error("synthetic analytics outage");
        },
      },
    });
    const stack = createAccountsTestStack({
      db: testDatabase.db,
      analytics: { dispatcher: failingDispatcher, records: [] },
    });

    const { response } = await signUpViaApi(stack);
    expect(response.status).toBe(201);
    expect(await counts(stack)).toEqual({
      accounts: 1,
      agents: 1,
      sessions: 1,
      acceptances: 3,
    });
  });
});

describe("C-003 sign-in and C-006 rotating session credentials (NFR-011, NFR-017)", () => {
  it("signs in a verified owner, returns rotating credentials and owner projection, and rejects unknown or invalid identities", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });
    const signup = await signUpViaApi(stack, { email: "signin@example.test" });
    expect(signup.response.status).toBe(201);
    const signupBody = asRecord(signup.response.body);

    const signedIn = await signIn(stack, signup.identity);
    expect(signedIn.status).toBe(200);
    const body = asRecord(signedIn.body);
    expect(body["status"]).toBe("signedIn");
    expect(asRecord(body["account"])).toMatchObject({
      id: asRecord(signupBody["account"])["id"],
      email: "signin@example.test",
    });
    expect(asRecord(body["personalAgent"])).toMatchObject({
      id: asRecord(signupBody["personalAgent"])["id"],
    });
    expect(asRecord(body["session"])["id"]).not.toBe(asRecord(signupBody["session"])["id"]);
    expect(typeof body["accessToken"]).toBe("string");
    expect(typeof body["refreshToken"]).toBe("string");
    expect(typeof body["expiresAt"]).toBe("string");

    const protectedCall = await apiRequest(stack.app, "GET", "/account/personal-agent", {
      token: body["accessToken"] as string,
    });
    expect(protectedCall.status).toBe(200);
    expect(asRecord(protectedCall.body)["id"]).toBe(
      asRecord(body["personalAgent"])["id"],
    );

    const noAccountIdentity = {
      assertion: "no-account-assertion",
      identity: {
        externalSubjectId: "subject-no-account",
        email: "nobody@example.test",
        emailVerified: true,
        provider: "firebase",
        issuedAt: stack.clock.now(),
        expiresAt: new Date(stack.clock.now().getTime() + 3600_000),
      },
    };
    stack.verifier.register(noAccountIdentity.assertion, noAccountIdentity.identity);
    const notFound = await signIn(stack, noAccountIdentity);
    expect(notFound.status).toBe(404);

    const invalid = await apiRequest(stack.app, "POST", "/auth/sign-in", {
      body: {
        identityAssertion: "invalid-token",
        deviceLabel: "Phone",
        platform: "ios",
      },
    });
    expect(invalid.status).toBe(401);

    const missing = await apiRequest(stack.app, "POST", "/auth/sign-in", {
      body: { deviceLabel: "Phone", platform: "ios" },
    });
    expect(missing.status).toBe(401);

    const unknownField = await apiRequest(stack.app, "POST", "/auth/sign-in", {
      body: {
        identityAssertion: signup.identity.assertion,
        deviceLabel: "Phone",
        platform: "ios",
        extra: "nope",
      },
    });
    expect(unknownField.status).toBe(400);
  });

  it("rotates refresh credentials, rejects reuse of old refresh tokens, and revokes the session on reuse", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });
    const signup = await signUpViaApi(stack);
    const signin = await signIn(stack, signup.identity);
    const first = asRecord(signin.body);
    const firstAccess = first["accessToken"] as string;
    const firstRefresh = first["refreshToken"] as string;
    const sessionId = asRecord(first["session"])["id"] as string;

    const oldAccessBeforeRotation = await apiRequest(stack.app, "GET", "/account/personal-agent", {
      token: firstAccess,
    });
    expect(oldAccessBeforeRotation.status).toBe(200);

    const rotatedResponse = await apiRequest(stack.app, "POST", "/auth/session", {
      body: { refreshToken: firstRefresh },
    });
    expect(rotatedResponse.status).toBe(200);
    const rotated = asRecord(rotatedResponse.body);
    expect(asRecord(rotated["session"])["id"]).toBe(sessionId);
    expect(rotated["refreshToken"]).not.toBe(firstRefresh);
    expect(rotated["accessToken"]).not.toBe(firstAccess);
    const secondAccess = rotated["accessToken"] as string;
    const secondRefresh = rotated["refreshToken"] as string;

    const oldAccessAfterRotation = await apiRequest(stack.app, "GET", "/account/personal-agent", {
      token: firstAccess,
    });
    expect(oldAccessAfterRotation.status).toBe(401);
    const newAccess = await apiRequest(stack.app, "GET", "/account/personal-agent", {
      token: secondAccess,
    });
    expect(newAccess.status).toBe(200);

    const reuse = await apiRequest(stack.app, "POST", "/auth/session", {
      body: { refreshToken: firstRefresh },
    });
    expect(reuse.status).toBe(401);

    const revokedNewAccess = await apiRequest(stack.app, "GET", "/account/personal-agent", {
      token: secondAccess,
    });
    expect(revokedNewAccess.status).toBe(401);
    const revokedNewRefresh = await apiRequest(stack.app, "POST", "/auth/session", {
      body: { refreshToken: secondRefresh },
    });
    expect(revokedNewRefresh.status).toBe(401);

    const [storedSession] = await stack.db
      .select()
      .from(accountSessions)
      .where(eq(accountSessions.id, sessionId));
    expect(storedSession?.status).toBe("revoked");
    expect(storedSession?.revokedAt).toBeInstanceOf(Date);
    expect(
      stack.logs.entries.some((entry) => entry["event"] === "auth.session.reuse_rejected"),
    ).toBe(true);

    const invalidRefresh = await apiRequest(stack.app, "POST", "/auth/session", {
      body: { refreshToken: "not-a-real-refresh-token" },
    });
    expect(invalidRefresh.status).toBe(401);
    const malformed = await apiRequest(stack.app, "POST", "/auth/session", {
      body: { refreshToken: "x", extra: true },
    });
    expect(malformed.status).toBe(400);
  });

  it("signs out the active session and revokes only the owner's supplied device registration", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });
    const firstOwner = await signUpViaApi(stack, { email: "owner-one@example.test" });
    const secondOwner = await signUpViaApi(stack, { email: "owner-two@example.test" });
    const firstBody = asRecord(firstOwner.response.body);
    const secondBody = asRecord(secondOwner.response.body);
    const firstAccountId = asRecord(firstBody["account"])["id"] as string;
    const secondAccountId = asRecord(secondBody["account"])["id"] as string;

    const now = stack.clock.now();
    await stack.db.insert(deviceRegistrations).values([
      {
        id: "device-one",
        accountId: firstAccountId,
        platform: "ios",
        pushToken: "push-token-one",
        status: "active",
        createdAt: now,
        updatedAt: now,
      },
      {
        id: "device-two",
        accountId: secondAccountId,
        platform: "android",
        pushToken: "push-token-two",
        status: "active",
        createdAt: now,
        updatedAt: now,
      },
    ]);

    const signin = await signIn(stack, firstOwner.identity);
    const credentials = asRecord(signin.body);
    const accessToken = credentials["accessToken"] as string;
    const refreshToken = credentials["refreshToken"] as string;
    const sessionId = asRecord(credentials["session"])["id"] as string;

    // Supplying another owner's device id must not revoke that device.
    const foreignDevice = await apiRequest(stack.app, "DELETE", "/auth/session", {
      token: accessToken,
      body: { deviceRegistrationId: "device-two" },
    });
    expect(foreignDevice.status).toBe(204);
    const secondDevice = await stack.db
      .select()
      .from(deviceRegistrations)
      .where(eq(deviceRegistrations.id, "device-two"));
    expect(secondDevice[0]?.status).toBe("active");

    const secondSignin = await signIn(stack, firstOwner.identity);
    const secondCredentials = asRecord(secondSignin.body);
    const secondSessionId = asRecord(secondCredentials["session"])["id"] as string;
    const badBody = await apiRequest(stack.app, "DELETE", "/auth/session", {
      token: secondCredentials["accessToken"] as string,
      rawBody: "{",
    });
    expect(badBody.status).toBe(400);
    const secondSignout = await apiRequest(stack.app, "DELETE", "/auth/session", {
      token: secondCredentials["accessToken"] as string,
      body: { deviceRegistrationId: "device-one" },
    });
    expect(secondSignout.status).toBe(204);
    expect(secondSignout.text).toBe("");
    const firstDevice = await stack.db
      .select()
      .from(deviceRegistrations)
      .where(eq(deviceRegistrations.id, "device-one"));
    expect(firstDevice[0]?.status).toBe("revoked");

    const storedSessions = await stack.db.select().from(accountSessions);
    expect(
      storedSessions.find((session) => session.id === sessionId)?.status,
    ).toBe("revoked");
    expect(
      storedSessions.find((session) => session.id === secondSessionId)?.status,
    ).toBe("revoked");

    const accessAfterSignOut = await apiRequest(stack.app, "GET", "/account/personal-agent", {
      token: accessToken,
    });
    expect(accessAfterSignOut.status).toBe(401);
    const refreshAfterSignOut = await apiRequest(stack.app, "POST", "/auth/session", {
      body: { refreshToken },
    });
    expect(refreshAfterSignOut.status).toBe(401);

    const unauthenticated = await apiRequest(stack.app, "DELETE", "/auth/session");
    expect(unauthenticated.status).toBe(401);
  });

  it("enforces access-token expiry and 30-day idle expiry with rotation still available inside the window", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });
    const signup = await signUpViaApi(stack);
    const signin = await signIn(stack, signup.identity);
    const credentials = asRecord(signin.body);
    const accessToken = credentials["accessToken"] as string;
    const refreshToken = credentials["refreshToken"] as string;

    stack.clock.advanceSeconds(15 * 60 + 1);
    const afterAccessExpiry = await apiRequest(stack.app, "GET", "/account/personal-agent", {
      token: accessToken,
    });
    expect(afterAccessExpiry.status).toBe(401);

    const rotatedResponse = await apiRequest(stack.app, "POST", "/auth/session", {
      body: { refreshToken },
    });
    expect(rotatedResponse.status).toBe(200);
    const rotated = asRecord(rotatedResponse.body);
    const rotatedAccess = rotated["accessToken"] as string;
    const rotatedRefresh = rotated["refreshToken"] as string;

    const working = await apiRequest(stack.app, "GET", "/account/personal-agent", {
      token: rotatedAccess,
    });
    expect(working.status).toBe(200);

    stack.clock.advanceSeconds(30 * 24 * 60 * 60 + 1);
    const idleExpired = await apiRequest(stack.app, "POST", "/auth/session", {
      body: { refreshToken: rotatedRefresh },
    });
    expect(idleExpired.status).toBe(401);
    const sessionId = asRecord(rotated["session"])["id"] as string;
    const [session] = await stack.db
      .select()
      .from(accountSessions)
      .where(eq(accountSessions.id, sessionId));
    expect(session?.status).toBe("revoked");
  });
});

describe("C-003/C-004 MFA gate, legal re-acceptance, and reactivation", () => {
  it("issues an MFA challenge by email, throttles and locks wrong codes, then signs in and rejects challenge reuse", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });
    const signup = await signUpViaApi(stack, { email: "mfa@example.test" });
    const signupBody = asRecord(signup.response.body);
    const accountId = asRecord(signupBody["account"])["id"] as string;

    await stack.db.update(accounts).set({ mfaEnabled: true }).where(eq(accounts.id, accountId));

    const started = await signIn(stack, signup.identity.assertion);
    expect(started.status).toBe(200);
    const startedBody = asRecord(started.body);
    expect(startedBody["status"]).toBe("mfaRequired");
    expect(startedBody).not.toHaveProperty("accessToken");
    const challengeId = startedBody["mfaChallengeId"] as string;
    expect(typeof challengeId).toBe("string");

    expect(stack.emailDelivery.mfaMessages).toHaveLength(1);
    const message = stack.emailDelivery.mfaMessages[0];
    expect(message?.to).toBe("mfa@example.test");
    expect(message?.code).toMatch(/^\d{6}$/);
    expect(message?.expiresInMinutes).toBe(10);
    const code = message?.code as string;

    for (let attempt = 1; attempt <= 4; attempt += 1) {
      const wrong = await apiRequest(stack.app, "POST", "/auth/sign-in/continuation", {
        body: { step: "mfa", mfaChallengeId: challengeId, code: "000000" },
      });
      expect(wrong.status, `wrong attempt ${attempt}`).toBe(401);
    }
    const locked = await apiRequest(stack.app, "POST", "/auth/sign-in/continuation", {
      body: { step: "mfa", mfaChallengeId: challengeId, code: "000000" },
    });
    expect(locked.status).toBe(429);
    expect((locked.body as Record<string, unknown>)["retryAfterSeconds"]).toBe(300);

    const correctWhileLocked = await apiRequest(
      stack.app,
      "POST",
      "/auth/sign-in/continuation",
      { body: { step: "mfa", mfaChallengeId: challengeId, code } },
    );
    expect(correctWhileLocked.status).toBe(429);
    expect(
      Number((correctWhileLocked.body as Record<string, unknown>)["retryAfterSeconds"]),
    ).toBeGreaterThan(0);

    stack.clock.advanceSeconds(5 * 60 + 1);
    const completed = await apiRequest(stack.app, "POST", "/auth/sign-in/continuation", {
      body: { step: "mfa", mfaChallengeId: challengeId, code },
    });
    expect(completed.status).toBe(200);
    const completedBody = asRecord(completed.body);
    expect(completedBody["status"]).toBe("signedIn");
    expect(typeof completedBody["accessToken"]).toBe("string");

    const reusedChallenge = await apiRequest(stack.app, "POST", "/auth/sign-in/continuation", {
      body: { step: "mfa", mfaChallengeId: challengeId, code },
    });
    expect(reusedChallenge.status).toBe(401);

    const unknownChallenge = await apiRequest(stack.app, "POST", "/auth/sign-in/continuation", {
      body: { step: "mfa", mfaChallengeId: "missing-challenge", code },
    });
    expect(unknownChallenge.status).toBe(401);
  });

  it("surfaces delivery failure on MFA challenge without issuing a session and supports retry", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });
    const signup = await signUpViaApi(stack);
    const accountId = asRecord(asRecord(signup.response.body)["account"])["id"] as string;
    await stack.db.update(accounts).set({ mfaEnabled: true }).where(eq(accounts.id, accountId));

    stack.emailDelivery.failure = new DeliveryError(
      "email_delivery_failed",
      "Email delivery failed.",
      { provider: "fake", status: 503 },
    );
    const failed = await signIn(stack, signup.identity.assertion);
    expect(failed.status).toBe(503);
    expect((failed.body as Record<string, unknown>)["code"]).toBe("service_unavailable");

    stack.emailDelivery.failure = undefined;
    const retried = await signIn(stack, signup.identity.assertion);
    expect(retried.status).toBe(200);
    expect(asRecord(retried.body)["status"]).toBe("mfaRequired");
    expect(stack.emailDelivery.mfaMessages).toHaveLength(1);
  });

  it("checks MFA before legal re-acceptance and continues the same state machine to signedIn", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });
    const signup = await signUpViaApi(stack);
    const accountId = asRecord(asRecord(signup.response.body)["account"])["id"] as string;
    await stack.db.update(accounts).set({ mfaEnabled: true }).where(eq(accounts.id, accountId));
    await insertLegalVersion(stack, "privacy", "v2");

    const started = await signIn(stack, signup.identity.assertion);
    const startedBody = asRecord(started.body);
    expect(startedBody["status"]).toBe("mfaRequired");
    const challengeId = startedBody["mfaChallengeId"] as string;

    const afterMfa = await apiRequest(stack.app, "POST", "/auth/sign-in/continuation", {
      body: { step: "mfa", mfaChallengeId: challengeId, code: latestMfaCode(stack) },
    });
    expect(afterMfa.status).toBe(200);
    const legalState = asRecord(afterMfa.body);
    expect(legalState["status"]).toBe("legalReacceptanceRequired");
    const pending = legalState["pendingLegalDocuments"] as Record<string, unknown>[];
    expect(pending.map((doc) => doc["documentType"])).toEqual(["privacy"]);
    expect(typeof legalState["reacceptanceToken"]).toBe("string");

    const accepted = await apiRequest(stack.app, "POST", "/auth/sign-in/continuation", {
      body: {
        step: "legalReacceptance",
        reacceptanceToken: legalState["reacceptanceToken"],
        documentType: "privacy",
        documentVersion: "v2",
      },
    });
    expect(accepted.status).toBe(200);
    expect(asRecord(accepted.body)["status"]).toBe("signedIn");
    expect(
      stack.analytics.records.filter(
        (record) => record.event.event_name === "legal_reacceptance_completed",
      ),
    ).toHaveLength(1);
  });

  it("pauses sign-in at legal re-acceptance for changed documents, requires every current version, and emits EVT-022", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });
    const signup = await signUpViaApi(stack);
    const signupBody = asRecord(signup.response.body);
    const accountId = asRecord(signupBody["account"])["id"] as string;
    await insertLegalVersion(stack, "terms", "v2");
    await insertLegalVersion(stack, "privacy", "v2");

    const started = await signIn(stack, signup.identity.assertion);
    expect(started.status).toBe(200);
    const body = asRecord(started.body);
    expect(body["status"]).toBe("legalReacceptanceRequired");
    const pending = body["pendingLegalDocuments"] as Record<string, unknown>[];
    expect(pending.map((doc) => doc["documentType"])).toEqual(["terms", "privacy"]);
    expect(pending.every((doc) => doc["version"] === "v2")).toBe(true);
    const firstToken = body["reacceptanceToken"] as string;

    const stale = await apiRequest(stack.app, "POST", "/auth/sign-in/continuation", {
      body: {
        step: "legalReacceptance",
        reacceptanceToken: firstToken,
        documentType: "terms",
        documentVersion: "v1",
      },
    });
    expect(stale.status).toBe(400);

    const acceptedTerms = await apiRequest(stack.app, "POST", "/auth/sign-in/continuation", {
      body: {
        step: "legalReacceptance",
        reacceptanceToken: firstToken,
        documentType: "terms",
        documentVersion: "v2",
      },
    });
    expect(acceptedTerms.status).toBe(200);
    const nextState = asRecord(acceptedTerms.body);
    expect(nextState["status"]).toBe("legalReacceptanceRequired");
    const remaining = nextState["pendingLegalDocuments"] as Record<string, unknown>[];
    expect(remaining.map((doc) => doc["documentType"])).toEqual(["privacy"]);
    const secondToken = nextState["reacceptanceToken"] as string;
    expect(secondToken).not.toBe(firstToken);

    const reusedToken = await apiRequest(stack.app, "POST", "/auth/sign-in/continuation", {
      body: {
        step: "legalReacceptance",
        reacceptanceToken: firstToken,
        documentType: "privacy",
        documentVersion: "v2",
      },
    });
    expect(reusedToken.status).toBe(401);

    const acceptedPrivacy = await apiRequest(stack.app, "POST", "/auth/sign-in/continuation", {
      body: {
        step: "legalReacceptance",
        reacceptanceToken: secondToken,
        documentType: "privacy",
        documentVersion: "v2",
      },
    });
    expect(acceptedPrivacy.status).toBe(200);
    const signedIn = asRecord(acceptedPrivacy.body);
    expect(signedIn["status"]).toBe("signedIn");
    expect(typeof signedIn["accessToken"]).toBe("string");

    const legalEvents = stack.analytics.records.filter(
      (record) => record.event.event_name === "legal_reacceptance_completed",
    );
    expect(legalEvents).toHaveLength(2);
    expect(legalEvents.map((record) => record.event.properties)).toEqual([
      { accountId, documentType: "terms" },
      { accountId, documentType: "privacy" },
    ]);

    const recorded = await stack.db
      .select()
      .from(legalAcceptances)
      .where(
        and(
          eq(legalAcceptances.accountId, accountId),
          eq(legalAcceptances.documentVersion, "v2"),
        ),
      );
    expect(recorded.map((row) => row.documentType).sort()).toEqual(["privacy", "terms"]);

    const laterSignIn = await signIn(stack, signup.identity.assertion);
    expect(asRecord(laterSignIn.body)["status"]).toBe("signedIn");
  });

  it("keeps remaining pending documents when a valid current document is accepted in a continuation step", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });
    const signup = await signUpViaApi(stack);
    await insertLegalVersion(stack, "terms", "v2");
    const started = await signIn(stack, signup.identity.assertion);
    const body = asRecord(started.body);
    expect(body["status"]).toBe("legalReacceptanceRequired");
    const token = body["reacceptanceToken"] as string;

    const acceptedOtherCurrent = await apiRequest(
      stack.app,
      "POST",
      "/auth/sign-in/continuation",
      {
        body: {
          step: "legalReacceptance",
          reacceptanceToken: token,
          documentType: "privacy",
          documentVersion: "v1",
        },
      },
    );
    expect(acceptedOtherCurrent.status).toBe(200);
    const next = asRecord(acceptedOtherCurrent.body);
    expect(next["status"]).toBe("legalReacceptanceRequired");
    expect(
      (next["pendingLegalDocuments"] as Record<string, unknown>[]).map(
        (doc) => doc["documentType"],
      ),
    ).toEqual(["terms"]);
    expect(typeof next["reacceptanceToken"]).toBe("string");

    const invalidStep = await apiRequest(stack.app, "POST", "/auth/sign-in/continuation", {
      body: { step: "legalReacceptance", reacceptanceToken: token },
    });
    expect(invalidStep.status).toBe(400);
  });

  it("reactivates a deactivated account at sign-in, signs out prior sessions, and emits EVT-023", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });
    const signup = await signUpViaApi(stack);
    const signupBody = asRecord(signup.response.body);
    const accountId = asRecord(signupBody["account"])["id"] as string;
    const originalAccess = signupBody["accessToken"] as string;

    await stack.db
      .update(accounts)
      .set({ status: "deactivated", updatedAt: stack.clock.now() })
      .where(eq(accounts.id, accountId));

    const started = await signIn(stack, signup.identity.assertion);
    expect(started.status).toBe(200);
    const startBody = asRecord(started.body);
    expect(startBody["status"]).toBe("reactivationRequired");
    const token = startBody["reactivationToken"] as string;
    expect(typeof token).toBe("string");
    expect(startBody).not.toHaveProperty("accessToken");

    const reactivated = await apiRequest(stack.app, "POST", "/auth/sign-in/continuation", {
      body: { step: "reactivation", reactivationToken: token },
    });
    expect(reactivated.status).toBe(200);
    const reactivatedBody = asRecord(reactivated.body);
    expect(reactivatedBody["status"]).toBe("signedIn");
    expect(asRecord(reactivatedBody["account"])["status"]).toBe("active");

    const [storedAccount] = await stack.db
      .select()
      .from(accounts)
      .where(eq(accounts.id, accountId));
    expect(storedAccount?.status).toBe("active");

    const originalSessionId = asRecord(signupBody["session"])["id"] as string;
    const [originalSession] = await stack.db
      .select()
      .from(accountSessions)
      .where(eq(accountSessions.id, originalSessionId));
    expect(originalSession?.status).toBe("revoked");
    const oldAccess = await apiRequest(stack.app, "GET", "/account/personal-agent", {
      token: originalAccess,
    });
    expect(oldAccess.status).toBe(401);

    const reactivationEvents = stack.analytics.records.filter(
      (record) => record.event.event_name === "account_reactivated",
    );
    expect(reactivationEvents).toHaveLength(1);
    expect(reactivationEvents[0]?.event.properties).toEqual({ accountId });

    const reused = await apiRequest(stack.app, "POST", "/auth/sign-in/continuation", {
      body: { step: "reactivation", reactivationToken: token },
    });
    expect(reused.status).toBe(401);

    const newAccess = await apiRequest(stack.app, "GET", "/account/personal-agent", {
      token: reactivatedBody["accessToken"] as string,
    });
    expect(newAccess.status).toBe(200);
  });

  it("continues reactivation into the MFA gate when MFA is enabled", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });
    const signup = await signUpViaApi(stack);
    const accountId = asRecord(asRecord(signup.response.body)["account"])["id"] as string;
    await stack.db
      .update(accounts)
      .set({ status: "deactivated", mfaEnabled: true })
      .where(eq(accounts.id, accountId));

    const started = await signIn(stack, signup.identity.assertion);
    const startBody = asRecord(started.body);
    expect(startBody["status"]).toBe("reactivationRequired");
    const reactivated = await apiRequest(stack.app, "POST", "/auth/sign-in/continuation", {
      body: { step: "reactivation", reactivationToken: startBody["reactivationToken"] },
    });
    expect(reactivated.status).toBe(200);
    const afterReactivation = asRecord(reactivated.body);
    expect(afterReactivation["status"]).toBe("mfaRequired");
    const challengeId = afterReactivation["mfaChallengeId"] as string;

    const completed = await apiRequest(stack.app, "POST", "/auth/sign-in/continuation", {
      body: { step: "mfa", mfaChallengeId: challengeId, code: latestMfaCode(stack) },
    });
    expect(completed.status).toBe(200);
    expect(asRecord(completed.body)["status"]).toBe("signedIn");
  });
});

describe("C-005 account recovery completion (FEAT-014, NFR-017, EVT-021)", () => {
  it("verifies a fresh assertion, revokes every session and device registration, and emits EVT-021", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });
    const signup = await signUpViaApi(stack, {
      email: "recovery@example.test",
      displayName: "Recovery Owner",
    });
    const signupBody = asRecord(signup.response.body);
    const account = asRecord(signupBody["account"]);
    const accountId = account["id"] as string;
    const accessToken = signupBody["accessToken"] as string;
    const refreshToken = signupBody["refreshToken"] as string;

    const secondSignIn = await apiRequest(stack.app, "POST", "/auth/sign-in", {
      body: {
        identityAssertion: signup.identity.assertion,
        deviceLabel: "Tablet",
        platform: "android",
      },
    });
    expect(secondSignIn.status).toBe(200);
    const secondCredentials = asRecord(secondSignIn.body);
    const secondAccess = secondCredentials["accessToken"] as string;

    const now = stack.clock.now();
    await stack.db.insert(deviceRegistrations).values([
      {
        id: "device-recovery-one",
        accountId,
        platform: "ios",
        pushToken: "push-recovery-one",
        status: "active",
        createdAt: now,
        updatedAt: now,
      },
      {
        id: "device-recovery-two",
        accountId,
        platform: "android",
        pushToken: "push-recovery-two",
        status: "active",
        createdAt: now,
        updatedAt: now,
      },
    ]);

    const completed = await apiRequest(stack.app, "POST", "/auth/recovery/complete", {
      body: { identityAssertion: signup.identity.assertion },
      correlationId: "recovery-corr-1",
    });
    expect(completed.status).toBe(204);
    expect(completed.text).toBe("");

    const sessions = await stack.db.select().from(accountSessions);
    expect(sessions.length).toBeGreaterThanOrEqual(2);
    expect(sessions.every((session) => session.status === "revoked")).toBe(true);
    expect(sessions.every((session) => session.revokedAt instanceof Date)).toBe(true);

    const devices = await stack.db.select().from(deviceRegistrations);
    expect(devices).toHaveLength(2);
    expect(devices.every((device) => device.status === "revoked")).toBe(true);

    const oldAccess = await apiRequest(stack.app, "GET", "/account/personal-agent", {
      token: accessToken,
    });
    expect(oldAccess.status).toBe(401);
    const secondOldAccess = await apiRequest(stack.app, "GET", "/account/personal-agent", {
      token: secondAccess,
    });
    expect(secondOldAccess.status).toBe(401);
    const oldRefresh = await apiRequest(stack.app, "POST", "/auth/session", {
      body: { refreshToken },
    });
    expect(oldRefresh.status).toBe(401);

    const events = stack.analytics.records.filter(
      (record) => record.event.event_name === "account_recovery_completed",
    );
    expect(events).toHaveLength(1);
    expect(events[0]?.event.properties).toEqual({ accountId });
    expect(events[0]?.correlationId).toBe("recovery-corr-1");
    const serialized = JSON.stringify(events[0]?.event);
    expect(serialized).not.toContain("recovery@example.test");
    expect(serialized).not.toContain("Recovery Owner");
    expect(serialized).not.toContain(accessToken);
    expect(serialized).not.toContain(refreshToken);

    expect(JSON.stringify(stack.logs.raw)).not.toContain("recovery@example.test");
  });

  it("returns 404 for no matching account, 409 for deleted account, and 401 for invalid or missing assertions", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });
    const signup = await signUpViaApi(stack);
    const accountId = asRecord(asRecord(signup.response.body)["account"])["id"] as string;

    const noAccount = await apiRequest(stack.app, "POST", "/auth/recovery/complete", {
      body: { identityAssertion: "unknown-recovery-token" },
    });
    expect(noAccount.status).toBe(401);

    const unknownIdentity = {
      externalSubjectId: "subject-recovery-none",
      email: "none@example.test",
      emailVerified: true,
      provider: "firebase",
      issuedAt: stack.clock.now(),
      expiresAt: new Date(stack.clock.now().getTime() + 3600_000),
    };
    stack.verifier.register("no-account-recovery", unknownIdentity);
    const notFound = await apiRequest(stack.app, "POST", "/auth/recovery/complete", {
      body: { identityAssertion: "no-account-recovery" },
    });
    expect(notFound.status).toBe(404);

    await stack.db.update(accounts).set({ status: "deleted" }).where(eq(accounts.id, accountId));
    const deleted = await apiRequest(stack.app, "POST", "/auth/recovery/complete", {
      body: { identityAssertion: signup.identity.assertion },
    });
    expect(deleted.status).toBe(409);

    const missing = await apiRequest(stack.app, "POST", "/auth/recovery/complete", {
      body: {},
    });
    expect(missing.status).toBe(401);

    const empty = await apiRequest(stack.app, "POST", "/auth/recovery/complete", {
      body: { identityAssertion: "" },
    });
    expect(empty.status).toBe(401);

    const extraField = await apiRequest(stack.app, "POST", "/auth/recovery/complete", {
      body: { identityAssertion: signup.identity.assertion, recoveryCode: "123456" },
    });
    expect(extraField.status).toBe(400);
  });
});

describe("C-007 legal documents and C-008 owner legal acceptances", () => {
  it("lists current published legal documents with full text, supports filtering, and ignores not-yet-effective versions", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });

    const all = await apiRequest(stack.app, "GET", "/legal-documents");
    expect(all.status).toBe(200);
    const items = asRecord(all.body)["items"] as Record<string, unknown>[];
    expect(items.map((item) => item["documentType"])).toEqual([
      "terms",
      "privacy",
      "aiDisclosure",
    ]);
    for (const document of items) {
      expect(document["version"]).toBe("v1");
      expect(typeof document["bodyText"]).toBe("string");
      expect(String(document["bodyText"]).length).toBeGreaterThan(0);
      expect(typeof document["title"]).toBe("string");
      expect(typeof document["effectiveAt"]).toBe("string");
      expect(typeof document["createdAt"]).toBe("string");
      expect(typeof document["updatedAt"]).toBe("string");
    }

    const filtered = await apiRequest(
      stack.app,
      "GET",
      "/legal-documents?documentType=privacy",
    );
    expect(filtered.status).toBe(200);
    expect(
      (asRecord(filtered.body)["items"] as Record<string, unknown>[]).map(
        (item) => item["documentType"],
      ),
    ).toEqual(["privacy"]);

    const invalidFilter = await apiRequest(
      stack.app,
      "GET",
      "/legal-documents?documentType=cookies",
    );
    expect(invalidFilter.status).toBe(400);

    const future = new Date(stack.clock.now().getTime() + 24 * 60 * 60 * 1000);
    await insertLegalVersion(stack, "terms", "v2", future);
    const beforeEffective = await apiRequest(
      stack.app,
      "GET",
      "/legal-documents?documentType=terms",
    );
    expect(
      (asRecord(beforeEffective.body)["items"] as Record<string, unknown>[])[0]?.["version"],
    ).toBe("v1");

    stack.clock.advanceSeconds(24 * 60 * 60 + 1);
    const afterEffective = await apiRequest(
      stack.app,
      "GET",
      "/legal-documents?documentType=terms",
    );
    expect(
      (asRecord(afterEffective.body)["items"] as Record<string, unknown>[])[0]?.["version"],
    ).toBe("v2");
  });

  it("reports each required legal document type with latest acceptance, current document, and re-acceptance flag", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });
    const signup = await signUpViaApi(stack);
    const body = asRecord(signup.response.body);
    const accountId = asRecord(body["account"])["id"] as string;
    const accessToken = body["accessToken"] as string;

    const unauthenticated = await apiRequest(
      stack.app,
      "GET",
      "/account/legal-acceptances",
    );
    expect(unauthenticated.status).toBe(401);
    const invalidToken = await apiRequest(
      stack.app,
      "GET",
      "/account/legal-acceptances",
      { token: "invalid" },
    );
    expect(invalidToken.status).toBe(401);

    const initial = await apiRequest(stack.app, "GET", "/account/legal-acceptances", {
      token: accessToken,
    });
    expect(initial.status).toBe(200);
    const statuses = asRecord(initial.body)["items"] as Record<string, unknown>[];
    expect(statuses).toHaveLength(3);
    for (const status of statuses) {
      expect(status["requiresAcceptance"]).toBe(false);
      const accepted = asRecord(status["accepted"]);
      const current = asRecord(status["currentDocument"]);
      expect(accepted["accountId"]).toBe(accountId);
      expect(accepted["documentVersion"]).toBe(current["version"]);
    }
    expect(
      statuses.map((status) => asRecord(status["currentDocument"])["documentType"]),
    ).toEqual(["terms", "privacy", "aiDisclosure"]);

    await insertLegalVersion(stack, "privacy", "v2", stack.clock.now());
    const afterChange = await apiRequest(stack.app, "GET", "/account/legal-acceptances", {
      token: accessToken,
    });
    const changed = asRecord(afterChange.body)["items"] as Record<string, unknown>[];
    const privacy = changed.find(
      (item) => asRecord(item["currentDocument"])["documentType"] === "privacy",
    );
    expect(privacy?.["requiresAcceptance"]).toBe(true);
    expect(asRecord(privacy?.["accepted"])["documentVersion"]).toBe("v1");
    expect(asRecord(privacy?.["currentDocument"])["version"]).toBe("v2");
    const terms = changed.find(
      (item) => asRecord(item["currentDocument"])["documentType"] === "terms",
    );
    expect(terms?.["requiresAcceptance"]).toBe(false);
  });

  it("records acceptance of the current version, rejects stale versions, and emits EVT-022 per acceptance", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });
    const signup = await signUpViaApi(stack);
    const signupBody = asRecord(signup.response.body);
    const accountId = asRecord(signupBody["account"])["id"] as string;
    const accessToken = signupBody["accessToken"] as string;
    const otherOwner = await signUpViaApi(stack);
    const otherBody = asRecord(otherOwner.response.body);
    const otherAccountId = asRecord(otherBody["account"])["id"] as string;
    const otherAccessToken = otherBody["accessToken"] as string;

    await insertLegalVersion(stack, "terms", "v2", stack.clock.now());

    const stale = await apiRequest(stack.app, "POST", "/account/legal-acceptances", {
      token: accessToken,
      body: { documentType: "terms", documentVersion: "v1" },
    });
    expect(stale.status).toBe(409);

    const invalidBody = await apiRequest(stack.app, "POST", "/account/legal-acceptances", {
      token: accessToken,
      body: { documentType: "terms" },
    });
    expect(invalidBody.status).toBe(400);
    const unknownField = await apiRequest(stack.app, "POST", "/account/legal-acceptances", {
      token: accessToken,
      body: { documentType: "terms", documentVersion: "v2", extra: true },
    });
    expect(unknownField.status).toBe(400);
    const unauthenticated = await apiRequest(
      stack.app,
      "POST",
      "/account/legal-acceptances",
      { body: { documentType: "terms", documentVersion: "v2" } },
    );
    expect(unauthenticated.status).toBe(401);

    const accepted = await apiRequest(stack.app, "POST", "/account/legal-acceptances", {
      token: accessToken,
      body: { documentType: "terms", documentVersion: "v2" },
    });
    expect(accepted.status).toBe(201);
    const acceptance = asRecord(accepted.body);
    expect(acceptance).toMatchObject({
      accountId,
      documentType: "terms",
      documentVersion: "v2",
    });
    expect(typeof acceptance["id"]).toBe("string");
    expect(typeof acceptance["acceptedAt"]).toBe("string");
    expect(typeof acceptance["createdAt"]).toBe("string");

    const repeat = await apiRequest(stack.app, "POST", "/account/legal-acceptances", {
      token: accessToken,
      body: { documentType: "terms", documentVersion: "v2" },
    });
    expect(repeat.status).toBe(201);
    expect(asRecord(repeat.body)["id"]).toBe(acceptance["id"]);

    const rows = await stack.db
      .select()
      .from(legalAcceptances)
      .where(
        and(
          eq(legalAcceptances.accountId, accountId),
          eq(legalAcceptances.documentType, "terms"),
          eq(legalAcceptances.documentVersion, "v2"),
        ),
      );
    expect(rows).toHaveLength(1);
    const otherRows = await stack.db
      .select()
      .from(legalAcceptances)
      .where(eq(legalAcceptances.accountId, otherAccountId));
    expect(otherRows.every((row) => row.documentVersion === "v1")).toBe(true);

    const otherAccepted = await apiRequest(stack.app, "POST", "/account/legal-acceptances", {
      token: otherAccessToken,
      body: { documentType: "terms", documentVersion: "v2" },
    });
    expect(otherAccepted.status).toBe(201);
    expect(asRecord(otherAccepted.body)["accountId"]).toBe(otherAccountId);

    const events = stack.analytics.records.filter(
      (record) => record.event.event_name === "legal_reacceptance_completed",
    );
    expect(events).toHaveLength(3);
    expect(events[0]?.event.properties).toEqual({ accountId, documentType: "terms" });
    expect(events[2]?.event.properties).toEqual({
      accountId: otherAccountId,
      documentType: "terms",
    });
  });
});

describe("C-009 onboarding state and completion (FEAT-012, EVT-016)", () => {
  it("derives every setup step from owner records and keeps completion reopenable", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });
    const owner = await signUpOwner(stack);
    const other = await signUpOwner(stack);

    const unauthenticated = await apiRequest(stack.app, "GET", "/account/onboarding");
    expect(unauthenticated.status).toBe(401);

    const empty = await apiRequest(stack.app, "GET", "/account/onboarding", {
      token: owner.accessToken,
    });
    expect(empty.status).toBe(200);
    const emptyBody = asRecord(empty.body);
    expect(emptyBody).not.toHaveProperty("onboardingCompletedAt");
    expect(
      (emptyBody["steps"] as Record<string, unknown>[]).map((step) => [
        step["step"],
        step["complete"],
      ]),
    ).toEqual([
      ["ownerProfile", false],
      ["agentControls", false],
      ["memory", false],
      ["friendConnections", false],
      ["paymentMethods", false],
    ]);

    const now = stack.clock.now();
    await stack.db.insert(ownerProfiles).values([
      {
        id: "profile-a",
        accountId: owner.accountId,
        availabilityText: "Weekdays",
        preferencesText: "Concise",
        boundariesText: "No purchases",
        createdAt: now,
        updatedAt: now,
      },
      {
        id: "profile-b",
        accountId: other.accountId,
        availabilityText: "",
        preferencesText: "",
        boundariesText: "",
        createdAt: now,
        updatedAt: now,
      },
    ]);
    await stack.db.insert(policyRules).values({
      id: "rule-a",
      accountId: owner.accountId,
      personalAgentId: owner.agentId,
      actionCategory: "messaging",
      scopeType: "allFriends",
      effect: "allow",
      createdAt: now,
      updatedAt: now,
    });
    await stack.db.insert(confirmedMemories).values({
      id: "memory-a",
      accountId: owner.accountId,
      personalAgentId: owner.agentId,
      label: "Coffee",
      detailText: "Prefers oat milk",
      status: "active",
      confirmedAt: now,
      updatedAt: now,
    });
    const [accountAId, accountBId] =
      owner.accountId < other.accountId
        ? [owner.accountId, other.accountId]
        : [other.accountId, owner.accountId];
    await stack.db.insert(friendships).values({
      id: "friendship-a",
      accountAId,
      accountBId,
      accountAConsentStatus: "consented",
      accountBConsentStatus: "consented",
      status: "active",
      createdAt: now,
      updatedAt: now,
    });
    await stack.db.insert(paymentMethods).values({
      id: "payment-a",
      accountId: owner.accountId,
      provider: "stripe",
      providerReference: "pm_ref_a",
      label: "Personal card",
      brand: "visa",
      last4: "4242",
      isDefault: true,
      status: "active",
      connectedAt: now,
      updatedAt: now,
    });

    const complete = await apiRequest(stack.app, "GET", "/account/onboarding", {
      token: owner.accessToken,
    });
    expect(complete.status).toBe(200);
    expect(
      (asRecord(complete.body)["steps"] as Record<string, unknown>[]).every(
        (step) => step["complete"] === true,
      ),
    ).toBe(true);

    await stack.db
      .update(confirmedMemories)
      .set({ status: "deleted", deletedAt: now })
      .where(eq(confirmedMemories.id, "memory-a"));
    await stack.db
      .update(paymentMethods)
      .set({ status: "revoked", revokedAt: now })
      .where(eq(paymentMethods.id, "payment-a"));
    await stack.db
      .update(friendships)
      .set({ status: "blocked", blockedByAccountId: owner.accountId })
      .where(eq(friendships.id, "friendship-a"));
    await stack.db.delete(policyRules).where(eq(policyRules.id, "rule-a"));
    await stack.db.delete(ownerProfiles).where(eq(ownerProfiles.id, "profile-a"));

    const reopened = await apiRequest(stack.app, "GET", "/account/onboarding", {
      token: owner.accessToken,
    });
    expect(
      (asRecord(reopened.body)["steps"] as Record<string, unknown>[]).every(
        (step) => step["complete"] === false,
      ),
    ).toBe(true);
  });

  it("records onboarding completion once, returns the AccountView, and emits EVT-016", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });
    const owner = await signUpOwner(stack);

    const completed = await apiRequest(stack.app, "POST", "/account/onboarding", {
      token: owner.accessToken,
    });
    expect(completed.status).toBe(200);
    const account = asRecord(completed.body);
    expect(account["id"]).toBe(owner.accountId);
    expect(account).not.toHaveProperty("externalSubjectId");
    expect(typeof account["onboardingCompletedAt"]).toBe("string");
    const completedAt = account["onboardingCompletedAt"] as string;

    const state = await apiRequest(stack.app, "GET", "/account/onboarding", {
      token: owner.accessToken,
    });
    expect(asRecord(state.body)["onboardingCompletedAt"]).toBe(completedAt);

    const events = stack.analytics.records.filter(
      (record) => record.event.event_name === "onboarding_completed",
    );
    expect(events).toHaveLength(1);
    expect(events[0]?.event.properties).toEqual({ accountId: owner.accountId });
    expect(JSON.stringify(events[0]?.event)).not.toContain("example.test");

    stack.clock.advanceSeconds(60);
    const second = await apiRequest(stack.app, "POST", "/account/onboarding", {
      token: owner.accessToken,
    });
    expect(second.status).toBe(200);
    expect(asRecord(second.body)["onboardingCompletedAt"]).toBe(completedAt);
    expect(
      stack.analytics.records.filter(
        (record) => record.event.event_name === "onboarding_completed",
      ),
    ).toHaveLength(1);
  });

  it("refuses onboarding completion when the legal gate fails or the agent is not usable", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });
    const owner = await signUpOwner(stack);

    const now = stack.clock.now();
    await stack.db.insert(legalDocuments).values({
      id: "legal_document_privacy_v2",
      documentType: "privacy",
      version: "v2",
      title: "Envoy Privacy Policy v2",
      bodyText: "Synthetic privacy v2 body.",
      effectiveAt: now,
      createdAt: now,
      updatedAt: now,
    });
    const legalGate = await apiRequest(stack.app, "POST", "/account/onboarding", {
      token: owner.accessToken,
    });
    expect(legalGate.status).toBe(403);

    await stack.db.delete(legalDocuments).where(eq(legalDocuments.id, "legal_document_privacy_v2"));
    await stack.db
      .update(personalAgents)
      .set({ status: "paused" })
      .where(eq(personalAgents.accountId, owner.accountId));
    const pausedAgent = await apiRequest(stack.app, "POST", "/account/onboarding", {
      token: owner.accessToken,
    });
    expect(pausedAgent.status).toBe(403);

    await stack.db
      .update(personalAgents)
      .set({ status: "suspended" })
      .where(eq(personalAgents.accountId, owner.accountId));
    const suspendedAgent = await apiRequest(stack.app, "POST", "/account/onboarding", {
      token: owner.accessToken,
    });
    expect(suspendedAgent.status).toBe(403);

    await stack.db.delete(personalAgents).where(eq(personalAgents.accountId, owner.accountId));
    const missingAgent = await apiRequest(stack.app, "POST", "/account/onboarding", {
      token: owner.accessToken,
    });
    expect(missingAgent.status).toBe(403);

    await stack.db
      .update(accounts)
      .set({ status: "deactivated" })
      .where(eq(accounts.id, owner.accountId));
    const inactive = await stack.onboardingService
      .completeOnboarding(owner.accountId, { correlationId: "inactive-corr" })
      .catch((error: unknown) => error);
    expect(inactive).toBeInstanceOf(HttpError);
    expect((inactive as HttpError).status).toBe(403);
  });
});

describe("C-010 personal agent provisioning and status (FEAT-001, EVT-001)", () => {
  it("provisions exactly one personal agent idempotently, emits EVT-001 once, and reports 404 before provisioning", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });
    const owner = await signUpOwner(stack);
    await stack.db.delete(personalAgents).where(eq(personalAgents.accountId, owner.accountId));
    stack.analytics.records.length = 0;

    const unauthenticated = await apiRequest(stack.app, "GET", "/account/personal-agent");
    expect(unauthenticated.status).toBe(401);
    const missing = await apiRequest(stack.app, "GET", "/account/personal-agent", {
      token: owner.accessToken,
    });
    expect(missing.status).toBe(404);

    const created = await apiRequest(stack.app, "POST", "/account/personal-agent", {
      token: owner.accessToken,
    });
    expect(created.status).toBe(201);
    const agent = asRecord(created.body);
    expect(agent).toMatchObject({ accountId: owner.accountId, status: "active" });

    const retry = await apiRequest(stack.app, "POST", "/account/personal-agent", {
      token: owner.accessToken,
    });
    expect(retry.status).toBe(200);
    expect(asRecord(retry.body)["id"]).toBe(agent["id"]);

    const fetched = await apiRequest(stack.app, "GET", "/account/personal-agent", {
      token: owner.accessToken,
    });
    expect(fetched.status).toBe(200);
    expect(asRecord(fetched.body)["id"]).toBe(agent["id"]);

    const storedAgents = await stack.db.select().from(personalAgents);
    expect(storedAgents).toHaveLength(1);
    const events = stack.analytics.records.filter(
      (record) => record.event.event_name === "account_created",
    );
    expect(events).toHaveLength(1);
    expect(events[0]?.event.properties).toEqual({ accountId: owner.accountId });

    await stack.db
      .update(personalAgents)
      .set({ status: "paused" })
      .where(eq(personalAgents.id, agent["id"] as string));
    const paused = await apiRequest(stack.app, "GET", "/account/personal-agent", {
      token: owner.accessToken,
    });
    expect(asRecord(paused.body)["status"]).toBe("paused");
    await stack.db
      .update(personalAgents)
      .set({ status: "suspended" })
      .where(eq(personalAgents.id, agent["id"] as string));
    const suspended = await apiRequest(stack.app, "GET", "/account/personal-agent", {
      token: owner.accessToken,
    });
    expect(asRecord(suspended.body)["status"]).toBe("suspended");
  });

  it("keeps one personal agent under concurrent provisioning requests", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });
    const owner = await signUpOwner(stack);
    await stack.db.delete(personalAgents).where(eq(personalAgents.accountId, owner.accountId));
    stack.analytics.records.length = 0;

    const [first, second] = await Promise.all([
      apiRequest(stack.app, "POST", "/account/personal-agent", {
        token: owner.accessToken,
      }),
      apiRequest(stack.app, "POST", "/account/personal-agent", {
        token: owner.accessToken,
      }),
    ]);
    expect([first.status, second.status].sort()).toEqual([200, 201]);
    expect(asRecord(first.body)["id"]).toBe(asRecord(second.body)["id"]);
    const stored = await stack.db
      .select()
      .from(personalAgents)
      .where(eq(personalAgents.accountId, owner.accountId));
    expect(stored).toHaveLength(1);
    expect(
      stack.analytics.records.filter(
        (record) => record.event.event_name === "account_created",
      ),
    ).toHaveLength(1);
  });

  it("refuses provisioning when the owner or legal gate is missing and returns 403 for an inactive account", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });
    const owner = await signUpOwner(stack);
    await stack.db.delete(personalAgents).where(eq(personalAgents.accountId, owner.accountId));

    const now = stack.clock.now();
    await stack.db.insert(legalDocuments).values({
      id: "legal_document_terms_v2",
      documentType: "terms",
      version: "v2",
      title: "Envoy Terms v2",
      bodyText: "Synthetic terms v2 body.",
      effectiveAt: now,
      createdAt: now,
      updatedAt: now,
    });

    const legalGate = await apiRequest(stack.app, "POST", "/account/personal-agent", {
      token: owner.accessToken,
    });
    expect(legalGate.status).toBe(403);
    expect(
      await stack.db
        .select()
        .from(personalAgents)
        .where(eq(personalAgents.accountId, owner.accountId)),
    ).toHaveLength(0);

    const legalOwnerError = await stack.provisioningService
      .provision(owner.accountId, { correlationId: "legal-gate" })
      .catch((error: unknown) => error);
    expect(legalOwnerError).toBeInstanceOf(HttpError);
    expect((legalOwnerError as HttpError).status).toBe(403);

    await stack.db.delete(legalDocuments).where(eq(legalDocuments.id, "legal_document_terms_v2"));
    await stack.db
      .update(accounts)
      .set({ status: "deactivated" })
      .where(eq(accounts.id, owner.accountId));
    const inactive = await stack.provisioningService
      .provision(owner.accountId, { correlationId: "inactive" })
      .catch((error: unknown) => error);
    expect(inactive).toBeInstanceOf(HttpError);
    expect((inactive as HttpError).status).toBe(403);

    const missingOwner = await stack.provisioningService
      .provision("", { correlationId: "missing-owner" })
      .catch((error: unknown) => error);
    expect(missingOwner).toBeInstanceOf(HttpError);
    expect((missingOwner as HttpError).status).toBe(422);
    const unknownOwner = await stack.provisioningService
      .provision("missing-account-id", { correlationId: "unknown-owner" })
      .catch((error: unknown) => error);
    expect(unknownOwner).toBeInstanceOf(HttpError);
    expect((unknownOwner as HttpError).status).toBe(404);

    expect(await stack.db.select().from(personalAgents)).toHaveLength(0);
  });

  it("scopes personal agent status and provisioning to the authenticated owner", async () => {
    const stack = createAccountsTestStack({ db: testDatabase.db });
    const first = await signUpOwner(stack);
    const second = await signUpOwner(stack);

    const firstAgent = await apiRequest(stack.app, "GET", "/account/personal-agent", {
      token: first.accessToken,
    });
    const secondAgent = await apiRequest(stack.app, "GET", "/account/personal-agent", {
      token: second.accessToken,
    });
    expect(firstAgent.status).toBe(200);
    expect(secondAgent.status).toBe(200);
    expect(asRecord(firstAgent.body)["accountId"]).toBe(first.accountId);
    expect(asRecord(secondAgent.body)["accountId"]).toBe(second.accountId);
    expect(asRecord(firstAgent.body)["id"]).not.toBe(asRecord(secondAgent.body)["id"]);

    const firstAgentRows = await stack.db
      .select()
      .from(personalAgents)
      .where(
        or(
          eq(personalAgents.accountId, first.accountId),
          eq(personalAgents.accountId, second.accountId),
        ),
      );
    expect(firstAgentRows).toHaveLength(2);
    const identities = await stack.db
      .select()
      .from(accounts)
      .where(
        and(
          eq(accounts.id, first.accountId),
          eq(accounts.id, second.accountId),
        ),
      );
    expect(identities).toHaveLength(0);
  });
});
