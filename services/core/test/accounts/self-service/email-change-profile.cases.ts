import { describe, expect, it } from "vitest";

import { AuthenticationServiceError } from "../../../src/accounts/self-service/types.js";
import { DeliveryError } from "../../../src/delivery/index.js";
import {
  apiRequest,
  asRecord,
  signUpOwner,
  type SelfServiceStack,
  type SelfServiceTestContext,
} from "./helpers.js";

export function registerEmailChangeAndProfileTests(context: SelfServiceTestContext): void {
const newEmailStack = (): SelfServiceStack => {
  let counter = 0;
  return context.createStack({
    // Deterministic six-digit codes: 000001, 000002, ...
    emailChangeCodeGenerator: () => {
      counter += 1;
      return counter.toString().padStart(6, "0");
    },
  });
};

async function getAccount(stack: SelfServiceStack, token: string) {
  return apiRequest(stack.app, "GET", "/account", { token });
}

describe("C-013 account email change", () => {
  it("stores pendingEmail, verifies the code, syncs through the Authentication Service, and emits EVT-018", async () => {
    const stack = newEmailStack();
    const owner = await signUpOwner(stack, { email: "old-address@example.test" });
    stack.analytics.records.length = 0;

    const started = await apiRequest(stack.app, "POST", "/account/email-change", {
      token: owner.token,
      body: { email: "new-address@example.test" },
    });
    expect(started.status).toBe(200);
    const startedBody = asRecord(started.body);
    expect(startedBody["email"]).toBe("old-address@example.test");
    expect(startedBody["pendingEmail"]).toBe("new-address@example.test");
    expect(stack.emailDelivery.emailChangeMessages).toHaveLength(1);
    expect(stack.emailDelivery.emailChangeMessages[0]?.to).toBe("new-address@example.test");
    expect(stack.emailDelivery.emailChangeMessages[0]?.code).toBe("000001");
    expect(stack.authAccountManager.emailCalls).toHaveLength(0);

    const wrong = await apiRequest(stack.app, "PUT", "/account/email-change", {
      token: owner.token,
      body: { verificationCode: "999999" },
    });
    expect(wrong.status).toBe(409);
    const afterWrong = asRecord((await getAccount(stack, owner.token)).body);
    expect(afterWrong["email"]).toBe("old-address@example.test");
    expect(afterWrong["pendingEmail"]).toBe("new-address@example.test");
    expect(stack.authAccountManager.emailCalls).toHaveLength(0);

    const verified = await apiRequest(stack.app, "PUT", "/account/email-change", {
      token: owner.token,
      body: { verificationCode: "000001" },
    });
    expect(verified.status).toBe(200);
    const verifiedBody = asRecord(verified.body);
    expect(verifiedBody["email"]).toBe("new-address@example.test");
    expect("pendingEmail" in verifiedBody).toBe(false);
    expect(verifiedBody["emailVerifiedAt"]).toBe(stack.clock.now().toISOString());
    expect(stack.authAccountManager.emailCalls).toEqual([
      {
        externalSubjectId: owner.externalSubjectId,
        email: "new-address@example.test",
      },
    ]);

    const events = stack.analytics.records
      .map((record) => record.event)
      .filter((event) => event.event_name === "account_settings_updated");
    expect(events).toHaveLength(1);
    expect(asRecord(events[0]?.properties)).toEqual({
      accountId: owner.accountId,
      changedField: "email",
    });
    expect(JSON.stringify(events[0])).not.toContain("new-address@example.test");
    expect(JSON.stringify(events[0])).not.toContain("old-address@example.test");

    const fetched = asRecord((await getAccount(stack, owner.token)).body);
    expect(fetched["email"]).toBe("new-address@example.test");

    const reused = await apiRequest(stack.app, "PUT", "/account/email-change", {
      token: owner.token,
      body: { verificationCode: "000001" },
    });
    expect(reused.status).toBe(409);
  });

  it("resending invalidates the previous code and cancel clears pendingEmail while rejecting late codes", async () => {
    const stack = newEmailStack();
    const owner = await signUpOwner(stack, { email: "first@example.test" });

    expect(
      (
        await apiRequest(stack.app, "POST", "/account/email-change", {
          token: owner.token,
          body: { email: "second@example.test" },
        })
      ).status,
    ).toBe(200);
    expect(
      (
        await apiRequest(stack.app, "POST", "/account/email-change", {
          token: owner.token,
          body: { email: "second@example.test" },
        })
      ).status,
    ).toBe(200);
    expect(stack.emailDelivery.emailChangeMessages.map((message) => message.code)).toEqual([
      "000001",
      "000002",
    ]);

    const stale = await apiRequest(stack.app, "PUT", "/account/email-change", {
      token: owner.token,
      body: { verificationCode: "000001" },
    });
    expect(stale.status).toBe(409);
    expect(asRecord((await getAccount(stack, owner.token)).body)["pendingEmail"]).toBe(
      "second@example.test",
    );

    const verified = await apiRequest(stack.app, "PUT", "/account/email-change", {
      token: owner.token,
      body: { verificationCode: "000002" },
    });
    expect(verified.status).toBe(200);
    expect(asRecord(verified.body)["email"]).toBe("second@example.test");

    const restarted = await apiRequest(stack.app, "POST", "/account/email-change", {
      token: owner.token,
      body: { email: "third@example.test" },
    });
    expect(restarted.status).toBe(200);
    expect(asRecord(restarted.body)["pendingEmail"]).toBe("third@example.test");
    expect(stack.emailDelivery.emailChangeMessages.at(-1)?.code).toBe("000003");

    const cancelled = await apiRequest(stack.app, "DELETE", "/account/email-change", {
      token: owner.token,
    });
    expect(cancelled.status).toBe(200);
    const cancelledBody = asRecord(cancelled.body);
    expect(cancelledBody["email"]).toBe("second@example.test");
    expect("pendingEmail" in cancelledBody).toBe(false);

    const late = await apiRequest(stack.app, "PUT", "/account/email-change", {
      token: owner.token,
      body: { verificationCode: "000003" },
    });
    expect(late.status).toBe(409);
    const afterLate = asRecord((await getAccount(stack, owner.token)).body);
    expect(afterLate["email"]).toBe("second@example.test");
    expect("pendingEmail" in afterLate).toBe(false);
  });

  it("rejects expired codes while keeping the pending notice and allows a resend after expiry", async () => {
    const stack = newEmailStack();
    const owner = await signUpOwner(stack, { email: "expiry-old@example.test" });

    await apiRequest(stack.app, "POST", "/account/email-change", {
      token: owner.token,
      body: { email: "expiry-new@example.test" },
    });
    stack.clock.advanceSeconds(10 * 60 + 1);

    const expired = await apiRequest(stack.app, "PUT", "/account/email-change", {
      token: owner.token,
      body: { verificationCode: "000001" },
    });
    expect(expired.status).toBe(409);
    const pending = asRecord((await getAccount(stack, owner.token)).body);
    expect(pending["email"]).toBe("expiry-old@example.test");
    expect(pending["pendingEmail"]).toBe("expiry-new@example.test");

    const resent = await apiRequest(stack.app, "POST", "/account/email-change", {
      token: owner.token,
      body: { email: "expiry-new@example.test" },
    });
    expect(resent.status).toBe(200);
    expect(stack.emailDelivery.emailChangeMessages.at(-1)?.code).toBe("000002");

    const verified = await apiRequest(stack.app, "PUT", "/account/email-change", {
      token: owner.token,
      body: { verificationCode: "000002" },
    });
    expect(verified.status).toBe(200);
    expect(asRecord(verified.body)["email"]).toBe("expiry-new@example.test");
  });

  it("keeps the old email when code delivery fails and rejects the unsent code", async () => {
    const stack = newEmailStack();
    const owner = await signUpOwner(stack, { email: "delivery-old@example.test" });
    stack.emailDelivery.failure = new DeliveryError(
      "email_delivery_unavailable",
      "Email delivery is temporarily unavailable.",
      { provider: "resend" },
    );

    const failed = await apiRequest(stack.app, "POST", "/account/email-change", {
      token: owner.token,
      body: { email: "delivery-new@example.test" },
    });
    expect(failed.status).toBe(503);
    const afterFailure = asRecord((await getAccount(stack, owner.token)).body);
    expect(afterFailure["email"]).toBe("delivery-old@example.test");

    const unsentCode = await apiRequest(stack.app, "PUT", "/account/email-change", {
      token: owner.token,
      body: { verificationCode: "000001" },
    });
    expect(unsentCode.status).toBe(409);

    stack.emailDelivery.failure = undefined;
    const resend = await apiRequest(stack.app, "POST", "/account/email-change", {
      token: owner.token,
      body: { email: "delivery-new@example.test" },
    });
    expect(resend.status).toBe(200);
    expect(stack.emailDelivery.emailChangeMessages.at(-1)?.code).toBe("000002");
    const verified = await apiRequest(stack.app, "PUT", "/account/email-change", {
      token: owner.token,
      body: { verificationCode: "000002" },
    });
    expect(verified.status).toBe(200);
    expect(asRecord(verified.body)["email"]).toBe("delivery-new@example.test");
  });

  it("rejects unchanged or duplicate addresses and invalid request shapes", async () => {
    const stack = newEmailStack();
    const owner = await signUpOwner(stack, { email: "owner-one@example.test" });
    const other = await signUpOwner(stack, { email: "owner-two@example.test" });

    const unchanged = await apiRequest(stack.app, "POST", "/account/email-change", {
      token: owner.token,
      body: { email: "OWNER-ONE@example.test" },
    });
    expect(unchanged.status).toBe(422);

    const duplicate = await apiRequest(stack.app, "POST", "/account/email-change", {
      token: other.token,
      body: { email: "owner-one@example.test" },
    });
    expect(duplicate.status).toBe(422);

    expect(
      (
        await apiRequest(stack.app, "POST", "/account/email-change", {
          token: owner.token,
          body: { email: "not-an-email" },
        })
      ).status,
    ).toBe(400);
    expect(
      (
        await apiRequest(stack.app, "POST", "/account/email-change", {
          token: owner.token,
          body: { email: "valid@example.test", extra: 1 },
        })
      ).status,
    ).toBe(400);
    expect(
      (
        await apiRequest(stack.app, "PUT", "/account/email-change", {
          token: owner.token,
          body: { verificationCode: "   " },
        })
      ).status,
    ).toBe(400);
    expect(
      (
        await apiRequest(stack.app, "POST", "/account/email-change", {
          body: { email: "valid@example.test" },
        })
      ).status,
    ).toBe(401);
  });

  it("does not clear the verified email when the Authentication Service rejects the sync", async () => {
    const stack = newEmailStack();
    const owner = await signUpOwner(stack, { email: "sync-old@example.test" });
    await apiRequest(stack.app, "POST", "/account/email-change", {
      token: owner.token,
      body: { email: "sync-new@example.test" },
    });
    stack.authAccountManager.failure = new AuthenticationServiceError(
      "unavailable",
      "Authentication service unavailable.",
    );

    const failed = await apiRequest(stack.app, "PUT", "/account/email-change", {
      token: owner.token,
      body: { verificationCode: "000001" },
    });
    expect(failed.status).toBe(503);
    const account = asRecord((await getAccount(stack, owner.token)).body);
    expect(account["email"]).toBe("sync-old@example.test");
    expect(account["pendingEmail"]).toBe("sync-new@example.test");

    stack.authAccountManager.failure = undefined;
    const retried = await apiRequest(stack.app, "PUT", "/account/email-change", {
      token: owner.token,
      body: { verificationCode: "000001" },
    });
    expect(retried.status).toBe(200);
    expect(asRecord(retried.body)["email"]).toBe("sync-new@example.test");
  });
});

describe("C-018 owner profile", () => {
  it("returns an empty profile before save and persists updates including empty strings", async () => {
    const stack = newEmailStack();
    const owner = await signUpOwner(stack);

    const initial = await apiRequest(stack.app, "GET", "/account/profile", { token: owner.token });
    expect(initial.status).toBe(200);
    const initialBody = asRecord(initial.body);
    expect(initialBody["accountId"]).toBe(owner.accountId);
    expect(initialBody["availabilityText"]).toBe("");
    expect(initialBody["preferencesText"]).toBe("");
    expect(initialBody["boundariesText"]).toBe("");
    expect(initialBody["createdAt"]).toBe(stack.clock.now().toISOString());
    expect(initialBody["updatedAt"]).toBe(stack.clock.now().toISOString());
    const profileId = initialBody["id"];

    const saved = await apiRequest(stack.app, "PUT", "/account/profile", {
      token: owner.token,
      body: {
        availabilityText: "Weekdays after 6pm",
        preferencesText: "Short replies",
        boundariesText: "No purchases over 20 EUR",
      },
    });
    expect(saved.status).toBe(200);
    const savedBody = asRecord(saved.body);
    expect(savedBody["id"]).toBe(profileId);
    expect(savedBody["availabilityText"]).toBe("Weekdays after 6pm");
    expect(savedBody["preferencesText"]).toBe("Short replies");
    expect(savedBody["boundariesText"]).toBe("No purchases over 20 EUR");

    stack.clock.advanceSeconds(15);
    const updated = await apiRequest(stack.app, "PUT", "/account/profile", {
      token: owner.token,
      body: {
        availabilityText: "",
        preferencesText: "Evenings only",
        boundariesText: "",
      },
    });
    expect(updated.status).toBe(200);
    const updatedBody = asRecord(updated.body);
    expect(updatedBody["id"]).toBe(profileId);
    expect(updatedBody["createdAt"]).toBe(initialBody["createdAt"]);
    expect(updatedBody["updatedAt"]).toBe(stack.clock.now().toISOString());
    expect(updatedBody["availabilityText"]).toBe("");
    expect(updatedBody["preferencesText"]).toBe("Evenings only");
    expect(updatedBody["boundariesText"]).toBe("");

    const refetched = asRecord(
      (await apiRequest(stack.app, "GET", "/account/profile", { token: owner.token })).body,
    );
    expect(refetched["preferencesText"]).toBe("Evenings only");

    const emptyAll = await apiRequest(stack.app, "PUT", "/account/profile", {
      token: owner.token,
      body: { availabilityText: "", preferencesText: "", boundariesText: "" },
    });
    expect(emptyAll.status).toBe(200);
    expect(asRecord(emptyAll.body)["preferencesText"]).toBe("");
  });

  it("validates profile request shape and requires authentication", async () => {
    const stack = newEmailStack();
    const owner = await signUpOwner(stack);

    expect(
      (
        await apiRequest(stack.app, "PUT", "/account/profile", {
          token: owner.token,
          body: { availabilityText: "a", preferencesText: "b" },
        })
      ).status,
    ).toBe(400);
    expect(
      (
        await apiRequest(stack.app, "PUT", "/account/profile", {
          token: owner.token,
          body: {
            availabilityText: "a".repeat(2001),
            preferencesText: "",
            boundariesText: "",
          },
        })
      ).status,
    ).toBe(400);
    expect(
      (
        await apiRequest(stack.app, "PUT", "/account/profile", {
          token: owner.token,
          body: { availabilityText: "", preferencesText: "", boundariesText: "", extra: true },
        })
      ).status,
    ).toBe(400);
    expect((await apiRequest(stack.app, "GET", "/account/profile")).status).toBe(401);
    expect(
      (
        await apiRequest(stack.app, "PUT", "/account/profile", {
          body: { availabilityText: "", preferencesText: "", boundariesText: "" },
        })
      ).status,
    ).toBe(401);
  });
});

}
