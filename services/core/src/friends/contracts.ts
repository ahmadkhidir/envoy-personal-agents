import { z } from "zod";

const EMAIL_ADDRESS_PATTERN = /^[^\s@<>]+@[^\s@<>]+\.[^\s@<>]+$/;

/** GET /friendships query string (C-019). */
export const ListFriendshipsQuerySchema = z
  .object({
    view: z.enum(["all", "received", "sent", "blocked"]).optional(),
  })
  .strict();

export type ListFriendshipsQuery = z.infer<typeof ListFriendshipsQuerySchema>;

/** POST /friendships request body (C-019); exact email lookup only, never a search. */
export const InviteFriendRequestSchema = z
  .object({
    email: z
      .string()
      .trim()
      .min(1, "Email address is required.")
      .max(320, "Email address must be 320 characters or fewer.")
      .regex(EMAIL_ADDRESS_PATTERN, "Enter a valid email address."),
  })
  .strict();

export type InviteFriendRequest = z.infer<typeof InviteFriendRequestSchema>;

/** POST /friendships/{friendshipId}/consent request body (C-020). */
export const RespondToFriendshipConsentRequestSchema = z
  .object({
    decision: z.enum(["consent", "decline", "withdraw"]),
  })
  .strict();

export type RespondToFriendshipConsentRequest = z.infer<
  typeof RespondToFriendshipConsentRequestSchema
>;

const friendGroupNameSchema = z
  .string()
  .trim()
  .min(1, "Enter a group name.")
  .max(50, "Group names must be 50 characters or fewer.");

const friendGroupMemberAccountIdSchema = z.string().trim().min(1);

/** POST /friend-groups request body (C-023). */
export const CreateFriendGroupRequestSchema = z
  .object({
    name: friendGroupNameSchema,
    memberAccountIds: z.array(friendGroupMemberAccountIdSchema),
  })
  .strict();

export type CreateFriendGroupRequest = z.infer<typeof CreateFriendGroupRequestSchema>;

/** PATCH /friend-groups/{friendGroupId} request body (C-024). */
export const UpdateFriendGroupRequestSchema = z
  .object({
    name: friendGroupNameSchema.optional(),
    memberAccountIds: z.array(friendGroupMemberAccountIdSchema).optional(),
  })
  .strict()
  .refine(
    (value) => value.name !== undefined || value.memberAccountIds !== undefined,
    "Provide a name, members, or both.",
  );

export type UpdateFriendGroupRequest = z.infer<typeof UpdateFriendGroupRequestSchema>;
