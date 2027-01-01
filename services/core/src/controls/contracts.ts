import { z } from "zod";

/**
 * Zod request and response validators derived from the frozen C-035 policy
 * rules, C-036 conflict validation, C-037 rule edit/delete, and C-038
 * response design contracts plus docs/Envoy/schema.md entities PolicyRule and
 * ResponseDesign (FEAT-006).
 */

/** PolicyRule.actionCategory (schema.md PolicyRule, C-035/C-036). */
export const PolicyActionCategorySchema = z.enum([
  "messaging",
  "scheduling",
  "dataSharing",
  "purchases",
]);
export type PolicyActionCategory = z.infer<typeof PolicyActionCategorySchema>;

/** PolicyRule.scopeType (schema.md PolicyRule, C-035/C-036). */
export const PolicyScopeTypeSchema = z.enum(["friend", "friendGroup", "allFriends"]);
export type PolicyScopeType = z.infer<typeof PolicyScopeTypeSchema>;

/** PolicyRule.effect (schema.md PolicyRule, C-035/C-036). */
export const PolicyEffectSchema = z.enum(["allow", "deny", "approvalRequired"]);
export type PolicyEffect = z.infer<typeof PolicyEffectSchema>;

const ReferenceIdSchema = z.string().trim().min(1);
const UtcDateTimeSchema = z.iso.datetime({ offset: true });

/** Transport projection of PolicyRule (schema.md PolicyRule, C-035–C-038). */
export const PolicyRuleResponseSchema = z
  .object({
    id: ReferenceIdSchema,
    accountId: ReferenceIdSchema,
    personalAgentId: ReferenceIdSchema,
    actionCategory: PolicyActionCategorySchema,
    scopeType: PolicyScopeTypeSchema,
    scopeAccountId: ReferenceIdSchema.optional(),
    scopeFriendGroupId: ReferenceIdSchema.optional(),
    effect: PolicyEffectSchema,
    createdAt: UtcDateTimeSchema,
    updatedAt: UtcDateTimeSchema,
  })
  .strict()
  .superRefine((value, context) => {
    const hasAccount = value.scopeAccountId !== undefined;
    const hasGroup = value.scopeFriendGroupId !== undefined;
    if (
      !(
        (value.scopeType === "friend" && hasAccount && !hasGroup) ||
        (value.scopeType === "friendGroup" && hasGroup && !hasAccount) ||
        (value.scopeType === "allFriends" && !hasAccount && !hasGroup)
      )
    ) {
      context.addIssue({
        code: z.ZodIssueCode.custom,
        path: ["scopeType"],
        message: "Scope fields must match the rule scope type.",
      });
    }
  });

export type PolicyRuleResponse = z.infer<typeof PolicyRuleResponseSchema>;

/** GET /policy-rules response body (C-035). */
export const ListPolicyRulesResponseSchema = z
  .object({
    items: z.array(PolicyRuleResponseSchema),
  })
  .strict();

export type ListPolicyRulesResponse = z.infer<typeof ListPolicyRulesResponseSchema>;

/** POST /policy-rules request body (C-035). */
export const CreatePolicyRuleRequestSchema = z
  .object({
    actionCategory: PolicyActionCategorySchema,
    scopeType: PolicyScopeTypeSchema,
    scopeAccountId: ReferenceIdSchema.optional(),
    scopeFriendGroupId: ReferenceIdSchema.optional(),
    effect: PolicyEffectSchema,
  })
  .strict();

export type CreatePolicyRuleRequest = z.infer<typeof CreatePolicyRuleRequestSchema>;

/** POST /policy-rules/validation request body (C-036). */
export const ValidatePolicyRuleRequestSchema = z
  .object({
    policyRuleId: ReferenceIdSchema.optional(),
    actionCategory: PolicyActionCategorySchema,
    scopeType: PolicyScopeTypeSchema,
    scopeAccountId: ReferenceIdSchema.optional(),
    scopeFriendGroupId: ReferenceIdSchema.optional(),
    effect: PolicyEffectSchema,
  })
  .strict();

export type ValidatePolicyRuleRequest = z.infer<typeof ValidatePolicyRuleRequestSchema>;

const PolicyRuleConflictSchema = z
  .object({
    broaderRule: PolicyRuleResponseSchema,
    narrowerRule: PolicyRuleResponseSchema,
  })
  .strict();

/** POST /policy-rules/validation response body (C-036). */
export const ValidatePolicyRuleResponseSchema = z
  .object({
    conflicts: z.array(PolicyRuleConflictSchema),
  })
  .strict();

export type ValidatePolicyRuleResponse = z.infer<
  typeof ValidatePolicyRuleResponseSchema
>;

/** PATCH /policy-rules/{policyRuleId} request body (C-037). */
export const UpdatePolicyRuleRequestSchema = z
  .object({
    actionCategory: PolicyActionCategorySchema.optional(),
    scopeType: PolicyScopeTypeSchema.optional(),
    scopeAccountId: ReferenceIdSchema.optional(),
    scopeFriendGroupId: ReferenceIdSchema.optional(),
    effect: PolicyEffectSchema.optional(),
  })
  .strict()
  .refine((value) => Object.keys(value).length > 0, {
    message: "At least one policy rule field is required.",
  });

export type UpdatePolicyRuleRequest = z.infer<typeof UpdatePolicyRuleRequestSchema>;

/** Transport projection of ResponseDesign (schema.md ResponseDesign, C-038). */
export const ResponseDesignResponseSchema = z
  .object({
    id: ReferenceIdSchema,
    accountId: ReferenceIdSchema,
    personalAgentId: ReferenceIdSchema,
    instructionText: z.string().max(2000),
    createdAt: UtcDateTimeSchema,
    updatedAt: UtcDateTimeSchema,
  })
  .strict();

export type ResponseDesignResponse = z.infer<typeof ResponseDesignResponseSchema>;

/** PUT /response-design request body (C-038). */
export const UpdateResponseDesignRequestSchema = z
  .object({
    instructionText: z.string().max(2000),
  })
  .strict();

export type UpdateResponseDesignRequest = z.infer<
  typeof UpdateResponseDesignRequestSchema
>;
