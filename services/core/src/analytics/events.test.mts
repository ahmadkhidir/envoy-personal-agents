import { describe, expect, it } from "vitest";

import {
  ANALYTICS_COMMON_PROPERTIES,
  EVENT_ANCHORS,
  EVENT_NAME_PATTERN,
  EVENT_NAMES,
  validateAnalyticsEvent,
} from "./index.js";

const BASE_EVENT = {
  event_name: "account_created",
  event_id: "evt_01HZX000000000000000000000",
  occurred_at: "2026-12-29T00:00:00.000Z",
  user_id: "usr_pseudonymous_123",
  anonymous_id: "anon_123",
  session_id: "ses_123",
  platform: "ios",
  app_version: "1.0.0",
  locale: "en-US",
  properties: { accountId: "acc_123" },
} as const;

const VALID_EVENT_FIXTURES: Record<
  (typeof EVENT_NAMES)[number],
  Record<string, string | number>
> = {
  account_created: { accountId: "acc_123" },
  friendship_invited: { friendshipId: "fr_123" },
  friendship_activated: { friendshipId: "fr_123" },
  owner_session_started: { ownerSessionId: "os_123" },
  owner_session_message_sent: { ownerSessionId: "os_123" },
  friend_thread_proposed: { friendThreadId: "ft_123", ownerSessionId: "os_123" },
  agent_joining_confirmed: { friendThreadId: "ft_123", personalAgentId: "pa_123" },
  agent_message_sent: {
    friendThreadId: "ft_123",
    threadMessageId: "tm_123",
    personalAgentId: "pa_123",
  },
  friend_thread_confirmed: { friendThreadId: "ft_123" },
  friend_thread_escalated: { friendThreadId: "ft_123" },
  agent_action_overridden: { actionLogEntryId: "al_123", overrideKind: "edited" },
  approval_decided: { approvalRequestId: "ar_123", decision: "approved" },
  connected_action_completed: { connectedActionId: "ca_123", status: "executed" },
  disclosure_failure_confirmed: { friendThreadId: "ft_123", threadMessageId: "tm_123" },
  model_step_completed: {
    featureId: "FEAT-003",
    modelUsageRecordId: "mur_123",
    correlation_id: "corr-abc-123",
    latency_ms: 42.5,
  },
  onboarding_completed: { accountId: "acc_123" },
  notification_opened: { notificationId: "ntf_123", notificationKind: "approvalRequest" },
  account_settings_updated: { accountId: "acc_123", changedField: "locale" },
  privacy_request_submitted: { privacyRequestId: "pr_123", requestType: "export" },
  payment_method_connected: { paymentMethodId: "pm_123" },
  account_recovery_completed: { accountId: "acc_123" },
  legal_reacceptance_completed: { accountId: "acc_123", documentType: "privacy" },
  account_reactivated: { accountId: "acc_123" },
};

function eventFor(name: (typeof EVENT_NAMES)[number]) {
  return {
    ...BASE_EVENT,
    event_name: name,
    properties: VALID_EVENT_FIXTURES[name],
  };
}

describe("analytics event taxonomy (analytics.md § Event Taxonomy)", () => {
  it("lists all 23 EVT-001..EVT-023 events with their anchors", () => {
    expect(EVENT_NAMES).toHaveLength(23);
    const anchors = Object.values(EVENT_ANCHORS);
    expect(new Set(anchors).size).toBe(23);
    for (let index = 0; index < 23; index += 1) {
      expect(anchors[index]).toBe(`EVT-${String(index + 1).padStart(3, "0")}`);
    }
  });

  it("uses snake_case past-tense event names", () => {
    for (const name of EVENT_NAMES) {
      expect(name).toMatch(EVENT_NAME_PATTERN);
      expect(name).not.toMatch(/^(create|invite|start|send|propose|confirm|decide)_/);
    }
    expect(EVENT_NAME_PATTERN.test("AccountCreated")).toBe(false);
    expect(EVENT_NAME_PATTERN.test("account create")).toBe(false);
    expect(EVENT_NAME_PATTERN.test("account")).toBe(false);
  });

  it("requires every common envelope property", () => {
    const requiredFields = [
      "event_id",
      "occurred_at",
      "user_id",
      "anonymous_id",
      "session_id",
      "platform",
      "app_version",
      "locale",
    ] as const;
    expect([...ANALYTICS_COMMON_PROPERTIES]).toEqual(requiredFields);

    for (const field of requiredFields) {
      const input: Record<string, unknown> = { ...eventFor("account_created") };
      delete input[field];
      expect(() => validateAnalyticsEvent(input)).toThrowError(
        expect.objectContaining({
          name: "AnalyticsValidationError",
          issues: expect.arrayContaining([expect.objectContaining({ path: field })]),
        }),
      );
    }
  });

  it("rejects invalid envelope values", () => {
    const invalidCases: Array<[string, Record<string, unknown>]> = [
      ["non-UTC occurred_at offset", { occurred_at: "2026-12-29T02:00:00+02:00" }],
      ["missing timezone", { occurred_at: "2026-12-29T00:00:00" }],
      ["impossible calendar date", { occurred_at: "2026-02-30T00:00:00.000Z" }],
      ["email used as pseudo id", { user_id: "owner@example.com" }],
      ["blank mocked id", { session_id: "" }],
      ["uppercase platform", { platform: "iOS" }],
      ["invalid locale", { locale: "english language" }],
      ["malformed app version", { app_version: "1.0.0 beta" }],
      ["non-object properties", { properties: "accountId=acc_123" }],
    ];

    for (const [label, override] of invalidCases) {
      expect(
        () => validateAnalyticsEvent({ ...eventFor("account_created"), ...override }),
        label,
      ).toThrowError(expect.objectContaining({ name: "AnalyticsValidationError" }));
    }
  });

  it("normalizes occurred_at with +00:00 to canonical UTC ISO-8601", () => {
    const event = validateAnalyticsEvent({
      ...eventFor("account_created"),
      occurred_at: "2026-12-29T00:00:00+00:00",
    });
    expect(event.occurred_at).toBe("2026-12-29T00:00:00.000Z");
  });

  it.each(EVENT_NAMES)("accepts a schema-valid %s event", (name) => {
    const event = validateAnalyticsEvent(eventFor(name));
    expect(event.event_name).toBe(name);
    expect(event.properties).toEqual(VALID_EVENT_FIXTURES[name]);
  });

  it("rejects unknown or incorrectly cased event names", () => {
    for (const eventName of [
      "AccountCreated",
      "account_create",
      "account created",
      "account_deleted",
      "",
    ]) {
      expect(() =>
        validateAnalyticsEvent({ ...eventFor("account_created"), event_name: eventName }),
      ).toThrowError(
        expect.objectContaining({
          issues: expect.arrayContaining([expect.objectContaining({ path: "event_name" })]),
        }),
      );
    }
  });

  it("rejects missing, unknown, or invalid event-specific properties", () => {
    expect(() =>
      validateAnalyticsEvent({ ...eventFor("account_created"), properties: {} }),
    ).toThrowError(
      expect.objectContaining({
        issues: expect.arrayContaining([expect.objectContaining({ path: "properties.accountId" })]),
      }),
    );

    expect(() =>
      validateAnalyticsEvent({
        ...eventFor("account_created"),
        properties: { accountId: "acc_123", friendshipId: "fr_123" },
      }),
    ).toThrowError(expect.objectContaining({ name: "AnalyticsValidationError" }));

    expect(() =>
      validateAnalyticsEvent({
        ...eventFor("agent_action_overridden"),
        properties: { actionLogEntryId: "al_123", overrideKind: "deleted" },
      }),
    ).toThrowError(expect.objectContaining({ name: "AnalyticsValidationError" }));

    expect(() =>
      validateAnalyticsEvent({
        ...eventFor("model_step_completed"),
        properties: {
          featureId: "FEAT-003",
          modelUsageRecordId: "mur_123",
          correlation_id: "corr-abc-123",
          latency_ms: -1,
        },
      }),
    ).toThrowError(expect.objectContaining({ name: "AnalyticsValidationError" }));
  });
});
