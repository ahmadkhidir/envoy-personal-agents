import { z } from "zod";

/**
 * Zod request, response, and transport-validation shapes derived from the
 * frozen HTTP contracts C-025 (owner sessions), C-026 (owner session detail,
 * rename, deletion), and C-027 (owner session messages, search, turns).
 */

export const OwnerSessionStatusSchema = z.enum(["active", "closed", "deleted"]);
export type OwnerSessionStatus = z.infer<typeof OwnerSessionStatusSchema>;

export const MessageSenderKindSchema = z.enum(["owner", "personalAgent"]);
export type MessageSenderKind = z.infer<typeof MessageSenderKindSchema>;

const DateTimeSchema = z.string();

/** OwnerSession entity (schema.md OwnerSession, C-025/C-026). */
export const OwnerSessionSchema = z
  .object({
    id: z.string().min(1),
    accountId: z.string().min(1),
    personalAgentId: z.string().min(1),
    title: z.string().max(100),
    previewText: z.string().max(200),
    status: OwnerSessionStatusSchema,
    deletedAt: DateTimeSchema.optional(),
    createdAt: DateTimeSchema,
    updatedAt: DateTimeSchema,
  })
  .strict()
  .superRefine((value, context) => {
    const hasDeletedAt = value.deletedAt !== undefined;
    if ((value.status === "deleted") !== hasDeletedAt) {
      context.addIssue({
        code: z.ZodIssueCode.custom,
        path: ["deletedAt"],
        message: "deletedAt is present exactly when status is deleted.",
      });
    }
  });

export type OwnerSessionView = z.infer<typeof OwnerSessionSchema>;

/** SessionMessage entity (schema.md SessionMessage, C-027). */
export const SessionMessageSchema = z
  .object({
    id: z.string().min(1),
    ownerSessionId: z.string().min(1),
    senderKind: MessageSenderKindSchema,
    senderAccountId: z.string().min(1),
    senderPersonalAgentId: z.string().min(1).optional(),
    body: z.string().max(10000),
    createdAt: DateTimeSchema,
  })
  .strict()
  .superRefine((value, context) => {
    const hasAgent = value.senderPersonalAgentId !== undefined;
    if ((value.senderKind === "personalAgent") !== hasAgent) {
      context.addIssue({
        code: z.ZodIssueCode.custom,
        path: ["senderPersonalAgentId"],
        message: "senderPersonalAgentId is present exactly when senderKind is personalAgent.",
      });
    }
  });

export type SessionMessageView = z.infer<typeof SessionMessageSchema>;

/** GET /owner-sessions response envelope (C-025). */
export const OwnerSessionListResponseSchema = z
  .object({
    items: z.array(OwnerSessionSchema),
  })
  .strict();

export type OwnerSessionListResponse = z.infer<typeof OwnerSessionListResponseSchema>;

/** GET /owner-sessions/{ownerSessionId}/messages response envelope (C-027). */
export const SessionMessageListResponseSchema = z
  .object({
    items: z.array(SessionMessageSchema),
    nextCursor: z.string().optional(),
  })
  .strict();

export type SessionMessageListResponse = z.infer<typeof SessionMessageListResponseSchema>;

/** POST /owner-sessions request body (C-025). */
export const CreateOwnerSessionRequestSchema = z
  .object({
    title: z.string().max(100).optional(),
  })
  .strict();

export type CreateOwnerSessionRequest = z.infer<typeof CreateOwnerSessionRequestSchema>;

/** PATCH /owner-sessions/{ownerSessionId} request body (C-026). */
export const RenameOwnerSessionRequestSchema = z
  .object({
    title: z.string().max(100),
  })
  .strict();

export type RenameOwnerSessionRequest = z.infer<typeof RenameOwnerSessionRequestSchema>;

/** POST /owner-sessions/{ownerSessionId}/messages request body (C-027). */
export const SubmitOwnerSessionMessageRequestSchema = z
  .object({
    body: z.string().max(10000),
  })
  .strict();

export type SubmitOwnerSessionMessageRequest = z.infer<
  typeof SubmitOwnerSessionMessageRequestSchema
>;

const MAX_CURSOR_LIMIT = Number.MAX_SAFE_INTEGER - 1;

/** GET /owner-sessions/{ownerSessionId}/messages query string (C-027). */
export const ListOwnerSessionMessagesQuerySchema = z
  .object({
    q: z.string().optional(),
    cursor: z.string().min(1).optional(),
    limit: z
      .string()
      .regex(/^[1-9][0-9]*$/, "Limit must be a positive whole number.")
      .transform((value) => Number(value))
      .pipe(z.number().int().min(1).max(MAX_CURSOR_LIMIT))
      .optional(),
  })
  .strict();

export type ListOwnerSessionMessagesQuery = z.infer<
  typeof ListOwnerSessionMessagesQuerySchema
>;

/** Transport-only unsaved remembered-detail proposal (C-027). */
export const MemoryProposalSchema = z
  .object({
    label: z.string().max(100),
    detailText: z.string().max(5000),
  })
  .strict();

export type MemoryProposal = z.infer<typeof MemoryProposalSchema>;

/** Transport-only proposal participant projection (C-027). */
export const ProposalParticipantSchema = z
  .object({
    accountId: z.string().min(1),
    personalAgentId: z.string().min(1),
    displayName: z.string().max(100),
  })
  .strict();

export type ProposalParticipant = z.infer<typeof ProposalParticipantSchema>;

/** Transport-only ephemeral friend-thread proposal (C-027). */
export const FriendThreadProposalSchema = z
  .object({
    proposalId: z.string().min(1),
    purpose: z.string().max(500),
    participants: z.array(ProposalParticipantSchema),
  })
  .strict();

export type FriendThreadProposal = z.infer<typeof FriendThreadProposalSchema>;

/** Transport-only ephemeral add-participant proposal (C-027). */
export const AddParticipantProposalSchema = z
  .object({
    proposalId: z.string().min(1),
    friendThreadId: z.string().min(1),
    ownerSessionId: z.string().min(1).optional(),
    accountId: z.string().min(1),
    personalAgentId: z.string().min(1),
    displayName: z.string().max(100),
    purpose: z.string().max(500),
  })
  .strict();

export type AddParticipantProposal = z.infer<typeof AddParticipantProposalSchema>;

/** Transport-only envelope for one owner-session turn (C-027). */
export const SessionTurnResultSchema = z
  .object({
    status: z.enum(["completed", "failed"]),
    ownerMessage: SessionMessageSchema,
    agentMessage: SessionMessageSchema.optional(),
    searchResults: z.array(SessionMessageSchema).optional(),
    memoryProposal: MemoryProposalSchema.optional(),
    friendThreadProposal: FriendThreadProposalSchema.optional(),
    addParticipantProposal: AddParticipantProposalSchema.optional(),
  })
  .strict()
  .superRefine((value, context) => {
    if (
      value.status === "failed" &&
      (value.friendThreadProposal !== undefined ||
        value.addParticipantProposal !== undefined)
    ) {
      context.addIssue({
        code: z.ZodIssueCode.custom,
        path: ["status"],
        message: "A failed turn never carries a proposal.",
      });
    }
  });

export type SessionTurnResult = z.infer<typeof SessionTurnResultSchema>;
