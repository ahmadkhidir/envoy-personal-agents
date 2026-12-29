import { describe, expect, it } from "vitest";

import { findForbiddenContent, validateAnalyticsEvent } from "./index.js";

const BASE_EVENT = {
  event_name: "account_created",
  event_id: "evt_1",
  occurred_at: "2026-12-29T00:00:00.000Z",
  user_id: "usr_pseudonymous_123",
  anonymous_id: "anon_123",
  session_id: "ses_123",
  platform: "ios",
  app_version: "1.0.0",
  locale: "en-US",
  properties: { accountId: "acc_123" },
} as const;

function withProperty(key: string, value: unknown) {
  return {
    ...BASE_EVENT,
    properties: { ...BASE_EVENT.properties, [key]: value },
  };
}

describe("analytics content exclusion (analytics.md § Analytics Data Governance)", () => {
  it.each([
    "message",
    "messageBody",
    "message_body",
    "body",
    "content",
    "text",
    "threadPurpose",
    "purpose",
    "memoryText",
    "memory",
    "reportDescription",
    "summary",
    "email",
    "emailAddress",
    "name",
    "displayName",
    "fullName",
    "pushToken",
    "access_token",
    "password",
    "secret",
    "authorization",
    "credential",
    "phoneNumber",
    "addressLine1",
    "cardNumber",
  ])("rejects forbidden content key %s", (key) => {
    expect(() => validateAnalyticsEvent(withProperty(key, "sensitive"))).toThrowError(
      expect.objectContaining({
        name: "AnalyticsValidationError",
        issues: expect.arrayContaining([
          expect.objectContaining({
            path: `properties.${key}`,
            message: expect.stringContaining("forbidden content key"),
          }),
        ]),
      }),
    );
  });

  it("rejects forbidden keys nested inside arrays and objects", () => {
    const issues = findForbiddenContent(
      withProperty("nested", [{ messageBody: "private text" }, { ownerEmail: "a@b.com" }]),
    );
    expect(issues).toEqual(
      expect.arrayContaining([
        expect.objectContaining({ path: "properties.nested[0].messageBody" }),
        expect.objectContaining({ path: "properties.nested[1].ownerEmail" }),
      ]),
    );
  });

  it("rejects forbidden content keys at the top level", () => {
    expect(() =>
      validateAnalyticsEvent({ ...BASE_EVENT, email: "owner@example.com" }),
    ).toThrowError(
      expect.objectContaining({
        issues: expect.arrayContaining([expect.objectContaining({ path: "email" })]),
      }),
    );
  });

  it("rejects email addresses, bearer credentials, and JWTs in property values", () => {
    expect(() =>
      validateAnalyticsEvent({
        ...BASE_EVENT,
        properties: { accountId: "owner@example.com" },
      }),
    ).toThrowError(
      expect.objectContaining({
        issues: expect.arrayContaining([
          expect.objectContaining({
            path: "properties.accountId",
            message: expect.stringContaining("email"),
          }),
        ]),
      }),
    );

    const jwt = "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjMifQ.signature";
    for (const value of [`Bearer ${jwt}`, jwt]) {
      expect(() =>
        validateAnalyticsEvent({
          ...BASE_EVENT,
          event_name: "notification_opened",
          properties: { notificationId: value, notificationKind: "system" },
        }),
      ).toThrowError(
        expect.objectContaining({
          name: "AnalyticsValidationError",
          issues: expect.arrayContaining([
            expect.objectContaining({
              path: "properties.notificationId",
              message: expect.stringMatching(/credentials|tokens/),
            }),
          ]),
        }),
      );
    }
  });

  it("allows taxonomy keys that contain safe id words", () => {
    const event = validateAnalyticsEvent({
      ...BASE_EVENT,
      event_name: "agent_message_sent",
      properties: {
        friendThreadId: "ft_123",
        threadMessageId: "tm_123",
        personalAgentId: "pa_123",
      },
    });
    expect(event.properties).toEqual({
      friendThreadId: "ft_123",
      threadMessageId: "tm_123",
      personalAgentId: "pa_123",
    });
    expect(findForbiddenContent(event)).toEqual([]);
  });
});
