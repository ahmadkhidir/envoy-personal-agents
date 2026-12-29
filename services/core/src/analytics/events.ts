import { z } from "zod";

import { CorrelationIdSchema } from "../contracts/health.js";

/**
 * Analytics event taxonomy from `docs/Envoy/analytics.md` § Event Taxonomy.
 * Event names are `object_action` in snake_case, past tense for a completed fact.
 */
export const EVENT_NAME_PATTERN = /^[a-z][a-z0-9]*(?:_[a-z][a-z0-9]*)+$/;

export const EVENT_NAMES = [
  "account_created",
  "friendship_invited",
  "friendship_activated",
  "owner_session_started",
  "owner_session_message_sent",
  "friend_thread_proposed",
  "agent_joining_confirmed",
  "agent_message_sent",
  "friend_thread_confirmed",
  "friend_thread_escalated",
  "agent_action_overridden",
  "approval_decided",
  "connected_action_completed",
  "disclosure_failure_confirmed",
  "model_step_completed",
  "onboarding_completed",
  "notification_opened",
  "account_settings_updated",
  "privacy_request_submitted",
  "payment_method_connected",
  "account_recovery_completed",
  "legal_reacceptance_completed",
  "account_reactivated",
] as const;

export type EventName = (typeof EVENT_NAMES)[number];

export const EventNameSchema = z.enum(EVENT_NAMES);

/** Specification anchors for each taxonomy event, keyed by event name. */
export const EVENT_ANCHORS: Readonly<Record<EventName, string>> = {
  account_created: "EVT-001",
  friendship_invited: "EVT-002",
  friendship_activated: "EVT-003",
  owner_session_started: "EVT-004",
  owner_session_message_sent: "EVT-005",
  friend_thread_proposed: "EVT-006",
  agent_joining_confirmed: "EVT-007",
  agent_message_sent: "EVT-008",
  friend_thread_confirmed: "EVT-009",
  friend_thread_escalated: "EVT-010",
  agent_action_overridden: "EVT-011",
  approval_decided: "EVT-012",
  connected_action_completed: "EVT-013",
  disclosure_failure_confirmed: "EVT-014",
  model_step_completed: "EVT-015",
  onboarding_completed: "EVT-016",
  notification_opened: "EVT-017",
  account_settings_updated: "EVT-018",
  privacy_request_submitted: "EVT-019",
  payment_method_connected: "EVT-020",
  account_recovery_completed: "EVT-021",
  legal_reacceptance_completed: "EVT-022",
  account_reactivated: "EVT-023",
};

/** Common properties required on every event, in envelope order. */
export const ANALYTICS_COMMON_PROPERTIES = [
  "event_id",
  "occurred_at",
  "user_id",
  "anonymous_id",
  "session_id",
  "platform",
  "app_version",
  "locale",
] as const;

/** Pseudonymous identifiers only: no whitespace, `@`, or free text. */
const IdentifierSchema = z
  .string()
  .regex(
    /^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$/,
    "Must be a pseudonymous identifier of 1 to 128 characters without whitespace or '@'.",
  );

const UTC_ISO_DATETIME_PATTERN =
  /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(?:\.(\d{1,9}))?(?:Z|\+00:00)$/;

const UtcIsoDateTimeSchema = z
  .string()
  .superRefine((value, context) => {
    const match = UTC_ISO_DATETIME_PATTERN.exec(value);
    if (match === null) {
      context.addIssue({
        code: z.ZodIssueCode.custom,
        message: "Must be an ISO-8601 UTC timestamp ending in Z or +00:00.",
      });
      return;
    }

    const [, yearText, monthText, dayText, hourText, minuteText, secondText] = match;
    const year = Number(yearText);
    const month = Number(monthText);
    const day = Number(dayText);
    const hour = Number(hourText);
    const minute = Number(minuteText);
    const second = Number(secondText);

    if (
      month < 1 ||
      month > 12 ||
      day < 1 ||
      hour > 23 ||
      minute > 59 ||
      second > 59
    ) {
      context.addIssue({
        code: z.ZodIssueCode.custom,
        message: "Must be a valid calendar timestamp.",
      });
      return;
    }

    const maxDay = new Date(Date.UTC(year, month, 0)).getUTCDate();
    if (day > maxDay) {
      context.addIssue({
        code: z.ZodIssueCode.custom,
        message: "Must be a valid calendar timestamp.",
      });
    }
  })
  .transform((value) => {
    const match = UTC_ISO_DATETIME_PATTERN.exec(value);
    if (match === null) {
      return value;
    }
    const fraction = match[7];
    const milliseconds = fraction === undefined ? 0 : Number(fraction.padEnd(3, "0").slice(0, 3));
    return new Date(
      Date.UTC(
        Number(match[1]),
        Number(match[2]) - 1,
        Number(match[3]),
        Number(match[4]),
        Number(match[5]),
        Number(match[6]),
        milliseconds,
      ),
    ).toISOString();
  });

const PlatformSchema = z
  .string()
  .regex(/^[a-z][a-z0-9_-]{0,31}$/, "Must be a lowercase platform identifier.");

const AppVersionSchema = z
  .string()
  .regex(/^[A-Za-z0-9][A-Za-z0-9.+_-]{0,63}$/, "Must be an app version of 1 to 64 characters.");

const LocaleSchema = z
  .string()
  .max(20, "Must be 20 characters or fewer.")
  .regex(
    /^[A-Za-z]{2,3}(?:-[A-Za-z0-9]{2,8})*$/,
    "Must be a locale tag such as en-US.",
  );

const FeatureIdSchema = z.string().regex(/^FEAT-[0-9]{3}$/, "Must be a feature id such as FEAT-003.");
const LatencyMsSchema = z.number().finite().nonnegative();
const CategoricalTokenSchema = z
  .string()
  .regex(/^[A-Za-z][A-Za-z0-9_-]{0,63}$/, "Must be a categorical token.");

const OverrideKindSchema = z.enum(["edited", "reversed", "blocked"]);
const ApprovalDecisionSchema = z.enum(["approved", "denied"]);
const ConnectedActionStatusSchema = z.enum(["executed", "failed"]);
const PrivacyRequestTypeSchema = z.enum(["access", "export", "correction", "erasure"]);
const LegalDocumentTypeSchema = z.enum(["terms", "privacy", "aiDisclosure"]);
const NotificationKindSchema = z.enum([
  "friendInvitation",
  "joinRequest",
  "negotiationOutcome",
  "approvalRequest",
  "actionResult",
  "safety",
  "system",
]);

/**
 * Common properties required on every event (`docs/Envoy/analytics.md`
 * § Event Taxonomy). `occurred_at` is normalized to a UTC ISO-8601 string.
 */
const commonPropertiesShape = {
  event_id: IdentifierSchema,
  occurred_at: UtcIsoDateTimeSchema,
  user_id: IdentifierSchema,
  anonymous_id: IdentifierSchema,
  session_id: IdentifierSchema,
  platform: PlatformSchema,
  app_version: AppVersionSchema,
  locale: LocaleSchema,
} as const;

/** Validates the common event envelope fields required on every event. */
export const AnalyticsCommonPropertiesSchema = z.object(commonPropertiesShape).strict();

function defineEvent<const Name extends EventName, const Shape extends z.ZodRawShape>(
  eventName: Name,
  shape: Shape,
) {
  return z
    .object({
      event_name: z.literal(eventName),
      ...commonPropertiesShape,
      properties: z.object(shape).strict(),
    })
    .strict();
}

const EVENT_DEFINITIONS = {
  account_created: defineEvent("account_created", { accountId: IdentifierSchema }),
  friendship_invited: defineEvent("friendship_invited", { friendshipId: IdentifierSchema }),
  friendship_activated: defineEvent("friendship_activated", { friendshipId: IdentifierSchema }),
  owner_session_started: defineEvent("owner_session_started", { ownerSessionId: IdentifierSchema }),
  owner_session_message_sent: defineEvent("owner_session_message_sent", {
    ownerSessionId: IdentifierSchema,
  }),
  friend_thread_proposed: defineEvent("friend_thread_proposed", {
    friendThreadId: IdentifierSchema,
    ownerSessionId: IdentifierSchema,
  }),
  agent_joining_confirmed: defineEvent("agent_joining_confirmed", {
    friendThreadId: IdentifierSchema,
    personalAgentId: IdentifierSchema,
  }),
  agent_message_sent: defineEvent("agent_message_sent", {
    friendThreadId: IdentifierSchema,
    threadMessageId: IdentifierSchema,
    personalAgentId: IdentifierSchema,
  }),
  friend_thread_confirmed: defineEvent("friend_thread_confirmed", {
    friendThreadId: IdentifierSchema,
  }),
  friend_thread_escalated: defineEvent("friend_thread_escalated", {
    friendThreadId: IdentifierSchema,
  }),
  agent_action_overridden: defineEvent("agent_action_overridden", {
    actionLogEntryId: IdentifierSchema,
    overrideKind: OverrideKindSchema,
  }),
  approval_decided: defineEvent("approval_decided", {
    approvalRequestId: IdentifierSchema,
    decision: ApprovalDecisionSchema,
  }),
  connected_action_completed: defineEvent("connected_action_completed", {
    connectedActionId: IdentifierSchema,
    status: ConnectedActionStatusSchema,
  }),
  disclosure_failure_confirmed: defineEvent("disclosure_failure_confirmed", {
    friendThreadId: IdentifierSchema,
    threadMessageId: IdentifierSchema,
  }),
  model_step_completed: defineEvent("model_step_completed", {
    featureId: FeatureIdSchema,
    modelUsageRecordId: IdentifierSchema,
    correlation_id: CorrelationIdSchema,
    latency_ms: LatencyMsSchema,
  }),
  onboarding_completed: defineEvent("onboarding_completed", { accountId: IdentifierSchema }),
  notification_opened: defineEvent("notification_opened", {
    notificationId: IdentifierSchema,
    notificationKind: NotificationKindSchema,
  }),
  account_settings_updated: defineEvent("account_settings_updated", {
    accountId: IdentifierSchema,
    changedField: CategoricalTokenSchema,
  }),
  privacy_request_submitted: defineEvent("privacy_request_submitted", {
    privacyRequestId: IdentifierSchema,
    requestType: PrivacyRequestTypeSchema,
  }),
  payment_method_connected: defineEvent("payment_method_connected", {
    paymentMethodId: IdentifierSchema,
  }),
  account_recovery_completed: defineEvent("account_recovery_completed", {
    accountId: IdentifierSchema,
  }),
  legal_reacceptance_completed: defineEvent("legal_reacceptance_completed", {
    accountId: IdentifierSchema,
    documentType: LegalDocumentTypeSchema,
  }),
  account_reactivated: defineEvent("account_reactivated", { accountId: IdentifierSchema }),
} as const satisfies Record<EventName, z.ZodType>;

/** Typed analytics event envelope and per-event taxonomy payloads (EVT-001 to EVT-023). */
export const AnalyticsEventSchema = z.discriminatedUnion("event_name", [
  EVENT_DEFINITIONS.account_created,
  EVENT_DEFINITIONS.friendship_invited,
  EVENT_DEFINITIONS.friendship_activated,
  EVENT_DEFINITIONS.owner_session_started,
  EVENT_DEFINITIONS.owner_session_message_sent,
  EVENT_DEFINITIONS.friend_thread_proposed,
  EVENT_DEFINITIONS.agent_joining_confirmed,
  EVENT_DEFINITIONS.agent_message_sent,
  EVENT_DEFINITIONS.friend_thread_confirmed,
  EVENT_DEFINITIONS.friend_thread_escalated,
  EVENT_DEFINITIONS.agent_action_overridden,
  EVENT_DEFINITIONS.approval_decided,
  EVENT_DEFINITIONS.connected_action_completed,
  EVENT_DEFINITIONS.disclosure_failure_confirmed,
  EVENT_DEFINITIONS.model_step_completed,
  EVENT_DEFINITIONS.onboarding_completed,
  EVENT_DEFINITIONS.notification_opened,
  EVENT_DEFINITIONS.account_settings_updated,
  EVENT_DEFINITIONS.privacy_request_submitted,
  EVENT_DEFINITIONS.payment_method_connected,
  EVENT_DEFINITIONS.account_recovery_completed,
  EVENT_DEFINITIONS.legal_reacceptance_completed,
  EVENT_DEFINITIONS.account_reactivated,
]);

export type AnalyticsEvent = z.infer<typeof AnalyticsEventSchema>;
