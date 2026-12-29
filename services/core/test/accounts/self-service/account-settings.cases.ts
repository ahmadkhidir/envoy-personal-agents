import { randomUUID } from "node:crypto";

import { and, eq, ne } from "drizzle-orm";
import { describe, expect, it } from "vitest";

import { AuthenticationServiceError } from "../../../src/accounts/self-service/types.js";
import { ErrorResponseSchema } from "../../../src/contracts/error.js";
import {
  accounts,
  accountSessions,
  deviceRegistrations,
  legalDocuments,
  personalAgents,
} from "../../../src/db/schema.js";
import {
  apiRequest,
  asRecord,
  signInOwner,
  signUpOwner,
  type SelfServiceStack,
  type SelfServiceTestContext,
} from "./helpers.js";


export function registerAccountSettingsTests(context: SelfServiceTestContext): void {
const testDatabase = { get db() { return context.db.db; } };
const newStack = (): SelfServiceStack => context.createStack();

function authHeaders(token: string): { readonly token: string } {
  return { token };
}

async function getAccount(stack: SelfServiceStack, token: string) {
  return apiRequest(stack.app, "GET", "/account", authHeaders(token));
}

async function patchAccount(
  stack: SelfServiceStack,
  token: string,
  body: unknown,
) {
  return apiRequest(stack.app, "PATCH", "/account", { token, body });
}

describe("C-011 account settings", () => {
  it("saves settings, projects AccountView, and emits EVT-018 per changed field", async () => {
    const stack = newStack();
    const owner = await signUpOwner(stack, { displayName: "Maya Owner", locale: "en-US" });
    stack.analytics.records.length = 0;

    const updated = await patchAccount(stack, owner.token, {
      displayName: "  Maya Chen  ",
      locale: "fr-FR",
      mfaEnabled: true,
      spendLimitMinor: 2500,
      spendCurrency: "EUR",
    });
    expect(updated.status).toBe(200);
    const body = asRecord(updated.body);
    expect(body["displayName"]).toBe("Maya Chen");
    expect(body["locale"]).toBe("fr-FR");
    expect(body["mfaEnabled"]).toBe(true);
    expect(body["spendLimitMinor"]).toBe(2500);
    expect(body["spendCurrency"]).toBe("EUR");
    expect(body["externalSubjectId"]).toBeUndefined();

    const fetched = await getAccount(stack, owner.token);
    expect(fetched.status).toBe(200);
    const fetchedBody = asRecord(fetched.body);
    expect(fetchedBody["displayName"]).toBe("Maya Chen");
    expect(fetchedBody["locale"]).toBe("fr-FR");
    expect(fetchedBody["mfaEnabled"]).toBe(true);
    expect(fetchedBody["spendLimitMinor"]).toBe(2500);
    expect(fetchedBody["spendCurrency"]).toBe("EUR");

    const events = stack.analytics.records
      .map((record) => record.event)
      .filter((event) => event.event_name === "account_settings_updated");
    const changedFields = events.map((event) => asRecord(event.properties)["changedField"]);
    expect(changedFields).toEqual(
      expect.arrayContaining(["displayName", "locale", "mfaEnabled", "spendLimit"]),
    );
    for (const event of events) {
      expect(asRecord(event.properties)["accountId"]).toBe(owner.accountId);
      expect(asRecord(event.properties)["displayName"]).toBeUndefined();
      expect(asRecord(event.properties)["email"]).toBeUndefined();
    }

    stack.analytics.records.length = 0;
    const cleared = await patchAccount(stack, owner.token, {
      spendLimitMinor: null,
      spendCurrency: null,
    });
    expect(cleared.status).toBe(200);
    const clearedBody = asRecord(cleared.body);
    expect("spendLimitMinor" in clearedBody).toBe(false);
    expect("spendCurrency" in clearedBody).toBe(false);
    const clearedEvents = stack.analytics.records
      .map((record) => record.event)
      .filter((event) => event.event_name === "account_settings_updated");
    expect(clearedEvents).toHaveLength(1);
    expect(asRecord(clearedEvents[0]?.properties)["changedField"]).toBe("spendLimit");
  });

  it("refuses empty displayName or locale, incomplete spend pairs, and unknown fields", async () => {
    const stack = newStack();
    const owner = await signUpOwner(stack, { displayName: "Maya Owner", locale: "en-US" });
    stack.analytics.records.length = 0;

    expect((await patchAccount(stack, owner.token, { displayName: "   " })).status).toBe(422);
    expect((await patchAccount(stack, owner.token, { locale: "" })).status).toBe(422);
    expect((await patchAccount(stack, owner.token, { spendLimitMinor: 100 })).status).toBe(422);
    expect((await patchAccount(stack, owner.token, { spendCurrency: "USD" })).status).toBe(422);
    expect(
      (await patchAccount(stack, owner.token, { spendLimitMinor: 100, spendCurrency: null })).status,
    ).toBe(422);
    expect((await patchAccount(stack, owner.token, { displayName: "Valid", extra: true })).status).toBe(400);
    expect((await patchAccount(stack, owner.token, {})).status).toBe(400);
    expect((await patchAccount(stack, owner.token, { spendLimitMinor: -1, spendCurrency: "USD" })).status).toBe(400);

    const account = await getAccount(stack, owner.token);
    expect(asRecord(account.body)["displayName"]).toBe("Maya Owner");
    expect(asRecord(account.body)["locale"]).toBe("en-US");
    expect("spendLimitMinor" in asRecord(account.body)).toBe(false);
    expect(
      stack.analytics.records
        .map((record) => record.event)
        .filter((event) => event.event_name === "account_settings_updated"),
    ).toHaveLength(0);

    const anonymous = await apiRequest(stack.app, "GET", "/account");
    expect(anonymous.status).toBe(401);
  });

  it("delegates newCredential to the Authentication Service, records credentialUpdatedAt, and revokes other sessions", async () => {
    const stack = newStack();
    const owner = await signUpOwner(stack);
    const second = await signInOwner(stack, owner.identity, { deviceLabel: "Tablet" });
    const third = await signInOwner(stack, owner.identity, { deviceLabel: "Laptop", platform: "ios" });
    expect([second.sessionId, third.sessionId]).not.toContain(owner.sessionId);

    const response = await patchAccount(stack, owner.token, {
      newCredential: "a-new-sign-in-secret",
    });
    expect(response.status).toBe(200);
    const body = asRecord(response.body);
    expect(body["credentialUpdatedAt"]).toBe(stack.clock.now().toISOString());

    expect(stack.authAccountManager.credentialCalls).toEqual([
      {
        externalSubjectId: owner.externalSubjectId,
        newCredential: "a-new-sign-in-secret",
      },
    ]);

    const sessions = await apiRequest(stack.app, "GET", "/account/sessions", authHeaders(owner.token));
    expect(sessions.status).toBe(200);
    const items = asRecord(sessions.body)["items"] as Record<string, unknown>[];
    expect(items).toHaveLength(1);
    expect(items[0]?.["id"]).toBe(owner.sessionId);

    const rows = await testDatabase.db
      .select()
      .from(accountSessions)
      .where(eq(accountSessions.accountId, owner.accountId));
    for (const row of rows) {
      if (row.id === owner.sessionId) {
        expect(row.status).toBe("active");
      } else {
        expect(row.status).toBe("revoked");
        expect(row.revokedAt?.toISOString()).toBe(stack.clock.now().toISOString());
      }
    }

    expect((await getAccount(stack, owner.token)).status).toBe(200);
    expect((await getAccount(stack, second.token)).status).toBe(401);
    expect((await getAccount(stack, third.token)).status).toBe(401);
  });

  it("keeps previous settings and sessions when credential change fails", async () => {
    const stack = newStack();
    const owner = await signUpOwner(stack, { displayName: "Maya Owner" });
    const second = await signInOwner(stack, owner.identity);

    stack.authAccountManager.failure = new AuthenticationServiceError(
      "rejected",
      "The authentication service rejected that change.",
    );
    const rejected = await patchAccount(stack, owner.token, {
      displayName: "Changed",
      newCredential: "weak",
    });
    expect(rejected.status).toBe(422);
    expect(asRecord((await getAccount(stack, owner.token)).body)["displayName"]).toBe("Maya Owner");
    expect("credentialUpdatedAt" in asRecord((await getAccount(stack, owner.token)).body)).toBe(false);
    expect((await getAccount(stack, second.token)).status).toBe(200);

    stack.authAccountManager.failure = new AuthenticationServiceError(
      "unavailable",
      "The authentication service is temporarily unavailable.",
    );
    const unavailable = await patchAccount(stack, owner.token, {
      displayName: "Changed again",
      newCredential: "stronger-secret",
    });
    expect(unavailable.status).toBe(503);
    expect(asRecord((await getAccount(stack, owner.token)).body)["displayName"]).toBe("Maya Owner");
    expect((await getAccount(stack, second.token)).status).toBe(200);

    const rows = await testDatabase.db
      .select()
      .from(accountSessions)
      .where(
        and(
          eq(accountSessions.accountId, owner.accountId),
          eq(accountSessions.status, "active"),
        ),
      );
    expect(rows).toHaveLength(2);
  });

  it("refuses PATCH and DELETE with the 403 legal gate and no mutation until the current legal version is accepted", async () => {
    const stack = newStack();
    const owner = await signUpOwner(stack, { displayName: "Legal Gate Owner" });
    const now = stack.clock.now();
    await testDatabase.db.insert(legalDocuments).values({
      id: "legal_document_privacy_v2_self_service_gate",
      documentType: "privacy",
      version: "2.0",
      title: "Privacy Policy v2",
      bodyText: "Updated privacy terms for the legal gate test.",
      effectiveAt: now,
      createdAt: now,
      updatedAt: now,
    });
    stack.analytics.records.length = 0;

    const blockedPatch = await patchAccount(stack, owner.token, {
      displayName: "Blocked Rename",
      newCredential: "blocked-credential-sentinel",
    });
    expect(blockedPatch.status).toBe(403);
    const patchError = ErrorResponseSchema.parse(blockedPatch.body);
    expect(patchError.code).toBe("legal_gate_required");

    const blockedDelete = await apiRequest(stack.app, "DELETE", "/account", {
      token: owner.token,
    });
    expect(blockedDelete.status).toBe(403);
    const deleteError = ErrorResponseSchema.parse(blockedDelete.body);
    expect(deleteError.code).toBe("legal_gate_required");

    expect(stack.authAccountManager.credentialCalls).toHaveLength(0);
    const [accountRow] = await testDatabase.db
      .select()
      .from(accounts)
      .where(eq(accounts.id, owner.accountId));
    expect(accountRow).toMatchObject({
      status: "active",
      displayName: "Legal Gate Owner",
    });
    expect(accountRow?.credentialUpdatedAt).toBeNull();
    const [agentRow] = await testDatabase.db
      .select()
      .from(personalAgents)
      .where(eq(personalAgents.accountId, owner.accountId));
    expect(agentRow?.status).toBe("active");
    const activeSessions = await testDatabase.db
      .select()
      .from(accountSessions)
      .where(
        and(
          eq(accountSessions.accountId, owner.accountId),
          eq(accountSessions.status, "active"),
        ),
      );
    expect(activeSessions).toHaveLength(1);
    expect(
      stack.analytics.records
        .map((record) => record.event)
        .filter((event) => event.event_name === "account_settings_updated"),
    ).toHaveLength(0);

    const accepted = await apiRequest(stack.app, "POST", "/account/legal-acceptances", {
      token: owner.token,
      body: { documentType: "privacy", documentVersion: "2.0" },
    });
    expect(accepted.status).toBe(201);

    const allowedPatch = await patchAccount(stack, owner.token, {
      displayName: "Legal Gate Renamed",
    });
    expect(allowedPatch.status).toBe(200);
    expect(asRecord(allowedPatch.body)["displayName"]).toBe("Legal Gate Renamed");

    const allowedDelete = await apiRequest(stack.app, "DELETE", "/account", {
      token: owner.token,
    });
    expect(allowedDelete.status).toBe(204);
    const [deletedAccount] = await testDatabase.db
      .select()
      .from(accounts)
      .where(eq(accounts.id, owner.accountId));
    expect(deletedAccount?.status).toBe("deleted");
  });

  it("passes the legal gate deterministically across 10 frozen-timestamp re-acceptance runs (FEAT-014, C-011)", async () => {
    const stack = newStack();
    const now = stack.clock.now();

    for (let iteration = 0; iteration < 10; iteration += 1) {
      await testDatabase.db
        .delete(legalDocuments)
        .where(
          and(
            eq(legalDocuments.documentType, "privacy"),
            ne(legalDocuments.id, "legal_document_privacy_v1"),
          ),
        );
      const owner = await signUpOwner(stack, {
        email: `legal-gate-repeat-${iteration}@example.test`,
      });
      const nextVersion = `2.${iteration}`;
      await testDatabase.db.insert(legalDocuments).values({
        id: `legal_document_privacy_${nextVersion}_repeated_gate`,
        documentType: "privacy",
        version: nextVersion,
        title: `Privacy Policy ${nextVersion}`,
        bodyText: "Updated privacy terms for the repeated legal gate test.",
        effectiveAt: now,
        createdAt: now,
        updatedAt: now,
      });

      // Sign-up accepted the previous version at the frozen timestamp; the
      // current version is still unaccepted, so both mutations must be refused.
      const stillBlockedPatch = await patchAccount(stack, owner.token, {
        displayName: `Blocked ${iteration}`,
      });
      expect(stillBlockedPatch.status, `iteration ${iteration}`).toBe(403);
      expect(asRecord(stillBlockedPatch.body)["code"]).toBe("legal_gate_required");
      const stillBlockedDelete = await apiRequest(stack.app, "DELETE", "/account", {
        token: owner.token,
      });
      expect(stillBlockedDelete.status, `iteration ${iteration}`).toBe(403);
      expect(asRecord(stillBlockedDelete.body)["code"]).toBe("legal_gate_required");

      const accepted = await apiRequest(stack.app, "POST", "/account/legal-acceptances", {
        token: owner.token,
        body: { documentType: "privacy", documentVersion: nextVersion },
      });
      expect(accepted.status, `iteration ${iteration}`).toBe(201);

      // Re-acceptance shares the sign-up acceptance timestamp and createdAt;
      // the gate must match accepted versions, not timestamp/UUID ordering.
      const allowedPatch = await patchAccount(stack, owner.token, {
        displayName: `Allowed ${iteration}`,
      });
      expect(allowedPatch.status, `iteration ${iteration}`).toBe(200);
      expect(asRecord(allowedPatch.body)["displayName"]).toBe(`Allowed ${iteration}`);

      const allowedDelete = await apiRequest(stack.app, "DELETE", "/account", {
        token: owner.token,
      });
      expect(allowedDelete.status, `iteration ${iteration}`).toBe(204);
    }
  });
});

describe("C-014/C-015 account sessions", () => {
  it("lists active sessions by default, filters by status, revokes an owned session, and hides foreign sessions", async () => {
    const stack = newStack();
    const owner = await signUpOwner(stack, { deviceLabel: "Phone", platform: "ios" });
    stack.clock.advanceSeconds(30);
    const second = await signInOwner(stack, owner.identity, {
      deviceLabel: "Tablet",
      platform: "android",
    });
    const other = await signUpOwner(stack);

    const active = await apiRequest(stack.app, "GET", "/account/sessions", authHeaders(owner.token));
    expect(active.status).toBe(200);
    const activeItems = asRecord(active.body)["items"] as Record<string, unknown>[];
    expect(activeItems).toHaveLength(2);
    expect(new Set(activeItems.map((item) => item["id"]))).toEqual(
      new Set([second.sessionId, owner.sessionId]),
    );
    const secondItem = activeItems.find((item) => item["id"] === second.sessionId);
    expect(secondItem?.["deviceLabel"]).toBe("Tablet");
    expect(secondItem?.["platform"]).toBe("android");
    expect(secondItem?.["status"]).toBe("active");
    expect(typeof secondItem?.["lastActiveAt"]).toBe("string");

    const revoked = await apiRequest(
      stack.app,
      "DELETE",
      `/account/sessions/${second.sessionId}`,
      authHeaders(owner.token),
    );
    expect(revoked.status).toBe(200);
    expect(asRecord(revoked.body)["status"]).toBe("revoked");
    expect(asRecord(revoked.body)["revokedAt"]).toBe(stack.clock.now().toISOString());
    expect((await getAccount(stack, second.token)).status).toBe(401);

    const afterRevoke = await apiRequest(stack.app, "GET", "/account/sessions", authHeaders(owner.token));
    expect((asRecord(afterRevoke.body)["items"] as unknown[])).toHaveLength(1);
    const onlyRevoked = await apiRequest(
      stack.app,
      "GET",
      "/account/sessions?status=revoked",
      authHeaders(owner.token),
    );
    expect(onlyRevoked.status).toBe(200);
    const revokedItems = asRecord(onlyRevoked.body)["items"] as Record<string, unknown>[];
    expect(revokedItems).toHaveLength(1);
    expect(revokedItems[0]?.["id"]).toBe(second.sessionId);

    expect(
      (await apiRequest(stack.app, "GET", "/account/sessions?status=paused", authHeaders(owner.token))).status,
    ).toBe(400);
    expect(
      (await apiRequest(stack.app, "GET", "/account/sessions?unknown=1", authHeaders(owner.token))).status,
    ).toBe(400);

    const foreign = await apiRequest(
      stack.app,
      "DELETE",
      `/account/sessions/${owner.sessionId}`,
      authHeaders(other.token),
    );
    expect(foreign.status).toBe(404);
    expect((await getAccount(stack, owner.token)).status).toBe(200);

    const repeat = await apiRequest(
      stack.app,
      "DELETE",
      `/account/sessions/${second.sessionId}`,
      authHeaders(owner.token),
    );
    expect(repeat.status).toBe(200);
    expect(asRecord(repeat.body)["status"]).toBe("revoked");

    const missing = await apiRequest(
      stack.app,
      "DELETE",
      `/account/sessions/${randomUUID()}`,
      authHeaders(owner.token),
    );
    expect(missing.status).toBe(404);
  });
});

describe("C-012 account deactivation", () => {
  it("deactivates, revokes sessions and device push tokens, then reactivates from sign-in", async () => {
    const stack = newStack();
    const owner = await signUpOwner(stack, { deviceLabel: "Phone" });
    const now = stack.clock.now();
    await testDatabase.db.insert(deviceRegistrations).values({
      id: randomUUID(),
      accountId: owner.accountId,
      platform: "ios",
      pushToken: "active-push-token-secret",
      status: "active",
      createdAt: now,
      updatedAt: now,
    });

    const deactivated = await apiRequest(
      stack.app,
      "POST",
      "/account/deactivation",
      authHeaders(owner.token),
    );
    expect(deactivated.status).toBe(200);
    expect(asRecord(deactivated.body)["status"]).toBe("deactivated");
    expect((await getAccount(stack, owner.token)).status).toBe(401);

    const sessions = await testDatabase.db
      .select()
      .from(accountSessions)
      .where(eq(accountSessions.accountId, owner.accountId));
    expect(sessions).toHaveLength(1);
    expect(sessions[0]?.status).toBe("revoked");
    expect(sessions[0]?.revokedAt?.toISOString()).toBe(now.toISOString());

    const devices = await testDatabase.db
      .select()
      .from(deviceRegistrations)
      .where(eq(deviceRegistrations.accountId, owner.accountId));
    expect(devices).toHaveLength(1);
    expect(devices[0]?.status).toBe("revoked");
    expect(devices[0]?.pushToken).not.toBe("active-push-token-secret");
    expect(devices[0]?.pushToken.startsWith("revoked:")).toBe(true);

    const signIn = await apiRequest(stack.app, "POST", "/auth/sign-in", {
      body: {
        identityAssertion: owner.identity.assertion,
        deviceLabel: "Phone",
        platform: "ios",
      },
    });
    expect(signIn.status).toBe(200);
    const signInBody = asRecord(signIn.body);
    expect(signInBody["status"]).toBe("reactivationRequired");
    const reactivationToken = signInBody["reactivationToken"] as string;

    const reactivated = await apiRequest(stack.app, "POST", "/auth/sign-in/continuation", {
      body: { step: "reactivation", reactivationToken },
    });
    expect(reactivated.status).toBe(200);
    const reactivatedBody = asRecord(reactivated.body);
    expect(reactivatedBody["status"]).toBe("signedIn");
    expect(asRecord(reactivatedBody["account"])["status"]).toBe("active");
    const newToken = reactivatedBody["accessToken"] as string;
    expect((await getAccount(stack, newToken)).status).toBe(200);

    const accountRows = await testDatabase.db
      .select()
      .from(accounts)
      .where(eq(accounts.id, owner.accountId));
    expect(accountRows[0]?.status).toBe("active");
    expect(
      stack.analytics.records
        .map((record) => record.event)
        .some((event) => event.event_name === "account_reactivated"),
    ).toBe(true);

    const ownerPrincipal = await stack.authService.authenticate(newToken);
    await stack.accountSettingsService.deactivateAccount(ownerPrincipal, {
      correlationId: "corr-deactivate-again",
    });
    await expect(
      stack.accountSettingsService.deactivateAccount(ownerPrincipal, {
        correlationId: "corr-deactivate-conflict",
      }),
    ).rejects.toMatchObject({ status: 409 });
    const agentRow = (
      await testDatabase.db
        .select()
        .from(personalAgents)
        .where(eq(personalAgents.accountId, owner.accountId))
    )[0];
    expect(agentRow).toBeDefined();
  });
});

describe("C-011 account deletion", () => {
  it("records deletion, signs out, revokes devices, and rejects the old bearer token", async () => {
    const stack = newStack();
    const owner = await signUpOwner(stack);
    const now = stack.clock.now();
    await testDatabase.db.insert(deviceRegistrations).values({
      id: randomUUID(),
      accountId: owner.accountId,
      platform: "android",
      pushToken: "delete-me-push-token",
      status: "active",
      createdAt: now,
      updatedAt: now,
    });

    const deleted = await apiRequest(stack.app, "DELETE", "/account", authHeaders(owner.token));
    expect(deleted.status).toBe(204);
    expect(deleted.text).toBe("");
    expect((await getAccount(stack, owner.token)).status).toBe(401);

    const [account] = await testDatabase.db
      .select()
      .from(accounts)
      .where(eq(accounts.id, owner.accountId));
    expect(account?.status).toBe("deleted");
    expect(account?.updatedAt.toISOString()).toBe(now.toISOString());

    const [device] = await testDatabase.db
      .select()
      .from(deviceRegistrations)
      .where(eq(deviceRegistrations.accountId, owner.accountId));
    expect(device?.status).toBe("revoked");
    expect(device?.pushToken.startsWith("revoked:")).toBe(true);

    const sessions = await testDatabase.db
      .select()
      .from(accountSessions)
      .where(eq(accountSessions.accountId, owner.accountId));
    expect(sessions.every((session) => session.status === "revoked")).toBe(true);
  });
});

}
