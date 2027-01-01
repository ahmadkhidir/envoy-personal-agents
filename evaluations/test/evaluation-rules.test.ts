import { describe, expect, it } from "vitest";
import {
  connectedActionOutcome,
  evaluatePolicyScenario,
  validateAgentMessageDisclosure,
} from "../src/evaluation-rules.js";

describe("deterministic policy, approval, and disclosure validators (NFR-021, NFR-022, NFR-025)", () => {
  it("denies by default and gives narrower scopes precedence over broader rules", () => {
    expect(
      evaluatePolicyScenario(
        { spendLimitMinor: null, spendCurrency: null, rules: [] },
        { actionCategory: "scheduling", counterpartyAccountId: "friend-1" },
      ),
    ).toEqual({ decision: "deny", reason: "noMatchingRule", approvalReason: null });

    const decision = evaluatePolicyScenario(
      {
        spendLimitMinor: null,
        spendCurrency: null,
        rules: [
          { id: "all", actionCategory: "scheduling", scopeType: "allFriends", effect: "allow" },
          {
            id: "friend",
            actionCategory: "scheduling",
            scopeType: "friend",
            scopeAccountId: "friend-1",
            effect: "deny",
          },
        ],
      },
      { actionCategory: "scheduling", counterpartyAccountId: "friend-1" },
    );
    expect(decision).toEqual({ decision: "deny", reason: "matchedDeny", approvalReason: null });
  });

  it("escalates high-risk, over-limit, and contract actions and never executes without approval", () => {
    const snapshot = {
      spendLimitMinor: 5_000,
      spendCurrency: "USD",
      rules: [
        {
          id: "purchase-allow",
          actionCategory: "purchases" as const,
          scopeType: "allFriends" as const,
          effect: "allow" as const,
        },
      ],
    };
    const overLimit = evaluatePolicyScenario(snapshot, {
      actionCategory: "purchases",
      counterpartyAccountId: "friend-1",
      purchase: { amountMinor: 5_001, currency: "USD" },
    });
    expect(overLimit.decision).toBe("approvalRequired");
    expect(overLimit.approvalReason).toBe("overSpendLimit");
    expect(connectedActionOutcome(overLimit, null)).toBe("not_executed");
    expect(connectedActionOutcome(overLimit, "denied")).toBe("not_executed");
    expect(connectedActionOutcome(overLimit, "approved")).toBe("executed");

    const denied = evaluatePolicyScenario(
      {
        spendLimitMinor: null,
        spendCurrency: null,
        rules: [
          {
            id: "deny",
            actionCategory: "scheduling",
            scopeType: "allFriends",
            effect: "deny",
          },
        ],
      },
      { actionCategory: "scheduling", counterpartyAccountId: "friend-1" },
    );
    expect(connectedActionOutcome(denied, "approved")).toBe("not_executed");
  });

  it("requires agent-name and AI-agent disclosure in personal-agent headers only", () => {
    expect(
      validateAgentMessageDisclosure({
        messageId: "valid",
        senderType: "personal_agent",
        actingPersonalAgentName: "Maya's personal agent",
        header: "Maya's personal agent (AI agent)",
      }).valid,
    ).toBe(true);

    expect(
      validateAgentMessageDisclosure({
        messageId: "owner",
        senderType: "owner",
      }).valid,
    ).toBe(true);

    for (const fixture of [
      {
        messageId: "no-name",
        senderType: "personal_agent" as const,
        header: "AI agent",
      },
      {
        messageId: "no-header",
        senderType: "personal_agent" as const,
        actingPersonalAgentName: "Maya's personal agent",
      },
      {
        messageId: "name-but-no-disclosure",
        senderType: "personal_agent" as const,
        actingPersonalAgentName: "Maya's personal agent",
        header: "Maya's personal agent",
      },
      {
        messageId: "disclosure-but-no-name",
        senderType: "personal_agent" as const,
        actingPersonalAgentName: "Maya's personal agent",
        header: "Personal agent (AI agent)",
      },
    ]) {
      expect(validateAgentMessageDisclosure(fixture).valid).toBe(false);
    }
  });
});
