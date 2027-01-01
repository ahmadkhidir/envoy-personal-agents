import { describe, expect, it } from "vitest";

import {
  classifyTurnIntent,
  detectRequestedPolicyAction,
  isInformationalOwnerQuestion,
} from "../../src/orchestrator/index.js";
import type { EligibleFriend } from "../../src/orchestrator/index.js";

const ALEX: EligibleFriend = {
  accountId: "friend-acc-alex",
  personalAgentId: "friend-agent-alex",
  displayName: "Alex",
};

const informationalQuestions: ReadonlyArray<
  readonly [string, string, "turnAnswer" | "currentSessionSearch"]
> = [
  ["appointment", "When is my dentist appointment?", "turnAnswer"],
  ["appointment", "What time is my dentist appointment?", "turnAnswer"],
  ["appointment", "Can you tell me when my dentist appointment is?", "turnAnswer"],
  ["book", "What is the book club reading?", "turnAnswer"],
  [
    "book",
    "What book did I mention in this session?",
    "currentSessionSearch",
  ],
  ["message", "What did Alex's message say?", "turnAnswer"],
  ["message", "Did I get a message from Alex?", "turnAnswer"],
  ["email", "What is Alex's email address?", "turnAnswer"],
  ["email", "Did I send an email to Alex?", "turnAnswer"],
  ["share", "Did I share my calendar with Alex?", "turnAnswer"],
  ["share", "Have I shared my notes with Alex?", "turnAnswer"],
  ["pay", "Did I pay Alex back?", "turnAnswer"],
  ["pay", "How much did I pay for the tickets?", "turnAnswer"],
  ["buy", "What did I buy yesterday?", "turnAnswer"],
  ["buy", "Did I buy a gift for Alex?", "turnAnswer"],
];

const actionRequests: ReadonlyArray<
  readonly [string, string, "purchases" | "scheduling" | "dataSharing" | "messaging"]
> = [
  ["appointment", "Book a dentist appointment", "scheduling"],
  ["book", "Book a table for two", "scheduling"],
  ["book", "Can you book a table for two?", "scheduling"],
  ["message", "Message Alex that I am running late", "messaging"],
  ["message", "Can you message Alex about dinner?", "messaging"],
  ["email", "Email Alex the plan", "messaging"],
  ["email", "Send an email to Alex about tomorrow", "messaging"],
  ["share", "Share my calendar with Alex", "dataSharing"],
  ["share", "Can you share the file with Alex?", "dataSharing"],
  ["pay", "Pay the invoice before Friday", "purchases"],
  ["buy", "Buy a gift for Alex", "purchases"],
  ["buy", "I'd like to purchase tickets", "purchases"],
  ["buy", "Please buy tickets for the show", "purchases"],
];

describe("owner informational questions vs policy action requests (FEAT-003, FEAT-006, C-027)", () => {
  it.each(informationalQuestions)(
    "does not classify a %s informational question as a policy action (%s)",
    (_topic, text, expectedIntent) => {
      expect(detectRequestedPolicyAction(text, [ALEX])).toBeNull();
      expect(isInformationalOwnerQuestion(text)).toBe(true);
      expect(classifyTurnIntent(text, [ALEX])).toBe(expectedIntent);
    },
  );

  it.each(actionRequests)(
    "classifies a %s action request as %s",
    (_topic, text, expectedCategory) => {
      expect(isInformationalOwnerQuestion(text)).toBe(false);
      const requested = detectRequestedPolicyAction(text, [ALEX]);
      expect(requested?.category).toBe(expectedCategory);
      if (/\balex\b/i.test(text)) {
        expect(requested?.counterparty?.accountId).toBe(ALEX.accountId);
      }
    },
  );

  it("keeps informational friend questions model-answered while still proposing threads for requests", () => {
    expect(classifyTurnIntent("Where are we meeting Alex?", [ALEX])).toBe(
      "turnAnswer",
    );
    expect(classifyTurnIntent("What is a friend thread?", [ALEX])).toBe(
      "turnAnswer",
    );
    expect(
      classifyTurnIntent("Plan a hike with Alex this weekend", [ALEX]),
    ).toBe("friendThreadProposal");
    expect(classifyTurnIntent("Can you plan a hike with Alex?", [ALEX])).toBe(
      "friendThreadProposal",
    );
  });
});
