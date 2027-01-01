import { z } from "zod";

/**
 * Zod request and response validators derived from the frozen C-045 approval
 * list and C-046 approval detail/decision contracts plus docs/Envoy/schema.md
 * entities ApprovalRequest, ConnectedAction, PersonalAgent, Account,
 * OwnerSession, and FriendThread (FEAT-007).
 */

/** ApprovalRequest decision state (schema.md ApprovalRequest.status). */
export const ApprovalStatusSchema = z.enum(["pending", "approved", "denied"]);
export type ApprovalStatus = z.infer<typeof ApprovalStatusSchema>;

/** Policy action category (schema.md ApprovalRequest.actionCategory). */
export const ApprovalActionCategorySchema = z.enum([
  "messaging",
  "scheduling",
  "dataSharing",
  "purchases",
]);
export type ApprovalActionCategory = z.infer<typeof ApprovalActionCategorySchema>;

/** Kind of gated action presented to the owner. */
export const ApprovalActionTypeSchema = z.enum([
  "email",
  "calendar",
  "purchase",
  "contract",
  "other",
]);
export type ApprovalActionType = z.infer<typeof ApprovalActionTypeSchema>;

/** Gate reason that put the action in front of the owner. */
export const ApprovalReasonSchema = z.enum(["highRisk", "overSpendLimit", "contract"]);
export type ApprovalReason = z.infer<typeof ApprovalReasonSchema>;

const UtcDateTimeSchema = z.iso.datetime({ offset: true });
const CurrencyCodeSchema = z.string().regex(/^[A-Z]{3}$/);
const ReferenceIdSchema = z.string().min(1);

function nonBlankText(maxLength: number) {
  return z
    .string()
    .max(maxLength)
    .refine((value) => value.trim().length > 0, "Must not be blank.");
}

/** ApprovalRequest entity projection (schema.md ApprovalRequest). */
export const ApprovalRequestSchema = z
  .object({
    id: ReferenceIdSchema,
    accountId: ReferenceIdSchema,
    personalAgentId: ReferenceIdSchema,
    ownerSessionId: ReferenceIdSchema.optional(),
    friendThreadId: ReferenceIdSchema.optional(),
    actionCategory: ApprovalActionCategorySchema,
    actionType: ApprovalActionTypeSchema,
    actionSummary: nonBlankText(1000),
    counterpartyLabel: nonBlankText(200),
    amountMinor: z.number().int().min(0).optional(),
    amountCurrency: CurrencyCodeSchema.optional(),
    approvalReason: ApprovalReasonSchema.optional(),
    status: ApprovalStatusSchema,
    decidedAt: UtcDateTimeSchema.optional(),
    createdAt: UtcDateTimeSchema,
  })
  .strict()
  .superRefine((value, context) => {
    if ((value.amountMinor === undefined) !== (value.amountCurrency === undefined)) {
      context.addIssue({
        code: z.ZodIssueCode.custom,
        path: ["amountCurrency"],
        message: "amountCurrency is present exactly when amountMinor is present.",
      });
    }
    if ((value.status === "pending") !== (value.decidedAt === undefined)) {
      context.addIssue({
        code: z.ZodIssueCode.custom,
        path: ["decidedAt"],
        message: "decidedAt is present exactly when status is approved or denied.",
      });
    }
  });

export type ApprovalRequestEntity = z.infer<typeof ApprovalRequestSchema>;

/** ConnectedAction entity projection (schema.md ConnectedAction). */
export const ConnectedActionSchema = z
  .object({
    id: ReferenceIdSchema,
    connectedAccountId: ReferenceIdSchema,
    approvalRequestId: ReferenceIdSchema.optional(),
    personalAgentId: ReferenceIdSchema,
    actionType: z.enum([
      "emailSend",
      "calendarCreate",
      "calendarUpdate",
      "purchase",
      "other",
    ]),
    targetSummary: nonBlankText(1000),
    amountMinor: z.number().int().min(0).optional(),
    amountCurrency: CurrencyCodeSchema.optional(),
    idempotencyKey: nonBlankText(128),
    status: z.enum(["proposed", "executed", "failed", "denied", "unknown"]),
    resultSummary: nonBlankText(2000).optional(),
    createdAt: UtcDateTimeSchema,
    completedAt: UtcDateTimeSchema.optional(),
  })
  .strict()
  .superRefine((value, context) => {
    if ((value.amountMinor === undefined) !== (value.amountCurrency === undefined)) {
      context.addIssue({
        code: z.ZodIssueCode.custom,
        path: ["amountCurrency"],
        message: "amountCurrency is present exactly when amountMinor is present.",
      });
    }
    if ((value.actionType === "purchase") !== (value.amountMinor !== undefined)) {
      context.addIssue({
        code: z.ZodIssueCode.custom,
        path: ["amountMinor"],
        message: "Purchase actions carry amountMinor and amountCurrency.",
      });
    }
    const closed = value.status === "executed" || value.status === "failed" || value.status === "denied";
    if (closed !== (value.completedAt !== undefined)) {
      context.addIssue({
        code: z.ZodIssueCode.custom,
        path: ["completedAt"],
        message: "completedAt is present when status is executed, failed, or denied.",
      });
    }
  });

export type ConnectedActionEntity = z.infer<typeof ConnectedActionSchema>;

/** Transport-only actor projection (OpenAPI components.schemas.PersonalAgentActor). */
export const PersonalAgentActorSchema = z
  .object({
    personalAgentId: ReferenceIdSchema,
    accountId: ReferenceIdSchema,
    ownerDisplayName: nonBlankText(100),
  })
  .strict();

export type PersonalAgentActorView = z.infer<typeof PersonalAgentActorSchema>;

/** ApprovalRequestView returned by C-045 list and C-046 GET (OpenAPI). */
export const ApprovalRequestViewSchema = z
  .object({
    approvalRequest: ApprovalRequestSchema,
    requester: PersonalAgentActorSchema,
    sourceAvailable: z.boolean(),
    connectedAction: ConnectedActionSchema.optional(),
  })
  .strict();

export type ApprovalRequestView = z.infer<typeof ApprovalRequestViewSchema>;

/** GET /approvals query string (C-045). */
export const ListApprovalsQuerySchema = z
  .object({
    status: ApprovalStatusSchema.optional(),
  })
  .strict();

export type ListApprovalsQuery = z.infer<typeof ListApprovalsQuerySchema>;

/** GET /approvals response envelope (C-045). */
export const ApprovalListResponseSchema = z
  .object({
    items: z.array(ApprovalRequestViewSchema),
    pendingCount: z.number().int().min(0),
  })
  .strict();

export type ApprovalListResponse = z.infer<typeof ApprovalListResponseSchema>;

/** PATCH /approvals/{approvalRequestId} request body (C-046). */
export const DecideApprovalRequestSchema = z
  .object({
    decision: z.enum(["approve", "deny"]),
  })
  .strict();

export type DecideApprovalRequest = z.infer<typeof DecideApprovalRequestSchema>;

/** PATCH /approvals/{approvalRequestId} response body (C-046). */
export const ApprovalDecisionResultSchema = z
  .object({
    approvalRequest: ApprovalRequestSchema,
    connectedAction: ConnectedActionSchema.optional(),
  })
  .strict();

export type ApprovalDecisionResult = z.infer<typeof ApprovalDecisionResultSchema>;

/**
 * Internal createApprovalRequest input for Policy/Approval consumers; there is
 * no HTTP creation contract (FEAT-007). Unknown fields are rejected so no
 * unrelated session data enters an ApprovalRequest.
 */
export const CreateApprovalRequestInputSchema = z
  .object({
    personalAgentId: ReferenceIdSchema,
    actionCategory: ApprovalActionCategorySchema,
    actionType: ApprovalActionTypeSchema,
    actionSummary: nonBlankText(1000),
    counterpartyLabel: nonBlankText(200),
    amountMinor: z.number().int().min(0).optional(),
    amountCurrency: CurrencyCodeSchema.optional(),
    approvalReason: ApprovalReasonSchema.optional(),
    ownerSessionId: ReferenceIdSchema.optional(),
    friendThreadId: ReferenceIdSchema.optional(),
  })
  .strict()
  .superRefine((value, context) => {
    if ((value.amountMinor === undefined) !== (value.amountCurrency === undefined)) {
      context.addIssue({
        code: z.ZodIssueCode.custom,
        path: ["amountCurrency"],
        message: "amountCurrency is present exactly when amountMinor is present.",
      });
    }
  });

export type CreateApprovalRequestInput = z.infer<typeof CreateApprovalRequestInputSchema>;
