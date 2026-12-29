import { z } from "zod";

/**
 * SafetyReport reason codes from docs/Envoy/schema.md SafetyReport and C-054.
 */
export const SafetyReportReasonCodeSchema = z.enum([
  "impersonation",
  "unwantedContact",
  "harmfulContent",
  "spam",
  "other",
]);

export type SafetyReportReasonCode = z.infer<typeof SafetyReportReasonCodeSchema>;

/** SafetyReport handling states from docs/Envoy/schema.md SafetyReport and C-054. */
export const SafetyReportStatusSchema = z.enum(["open", "actioned", "dismissed"]);

export type SafetyReportStatus = z.infer<typeof SafetyReportStatusSchema>;

const reportTargetIdSchema = z.string().trim().min(1);

/**
 * POST /safety-reports request body (C-054). Every field is optional in the
 * frozen shape so "no target" is refused by the domain as 422; unknown fields
 * are rejected so no unrelated session data can enter a report.
 */
export const CreateSafetyReportRequestSchema = z
  .object({
    reportedAccountId: reportTargetIdSchema.optional(),
    reportedFriendshipId: reportTargetIdSchema.optional(),
    reportedPersonalAgentId: reportTargetIdSchema.optional(),
    reportedFriendThreadId: reportTargetIdSchema.optional(),
    reportedThreadMessageId: reportTargetIdSchema.optional(),
    reportedActionLogEntryId: reportTargetIdSchema.optional(),
    reasonCode: SafetyReportReasonCodeSchema.optional(),
    descriptionText: z.string().max(2000).optional(),
  })
  .strict();

export type CreateSafetyReportRequest = z.infer<typeof CreateSafetyReportRequestSchema>;

/** Internal handling-case status update input; no public C-054 path exposes it. */
export const UpdateSafetyReportStatusRequestSchema = z
  .object({
    status: SafetyReportStatusSchema,
  })
  .strict();

export type UpdateSafetyReportStatusRequest = z.infer<
  typeof UpdateSafetyReportStatusRequestSchema
>;
