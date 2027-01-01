import { randomUUID } from "node:crypto";

import { and, asc, eq } from "drizzle-orm";
import type { ZodType } from "zod";

import type { AuthenticatedOwner } from "../accounts/auth/types.js";
import {
  accounts,
  friendGroupMembers,
  friendGroups,
  policyRules,
  responseDesigns,
  type PolicyRule,
} from "../db/schema.js";
import { HttpError } from "../http/errors.js";
import { detectPolicyConflicts } from "../policy/conflicts.js";
import type { PolicyGroupMembership } from "../policy/types.js";
import {
  CreatePolicyRuleRequestSchema,
  ListPolicyRulesResponseSchema,
  PolicyRuleResponseSchema,
  ResponseDesignResponseSchema,
  UpdatePolicyRuleRequestSchema,
  UpdateResponseDesignRequestSchema,
  ValidatePolicyRuleRequestSchema,
  ValidatePolicyRuleResponseSchema,
  type CreatePolicyRuleRequest,
  type ListPolicyRulesResponse,
  type PolicyActionCategory,
  type PolicyEffect,
  type PolicyRuleResponse,
  type PolicyScopeType,
  type ResponseDesignResponse,
  type UpdatePolicyRuleRequest,
  type ValidatePolicyRuleRequest,
  type ValidatePolicyRuleResponse,
} from "./contracts.js";
import { projectPolicyRule, projectResponseDesign } from "./projections.js";
import type { ControlsDatabase } from "./types.js";

export interface ControlsServiceDependencies {
  readonly db: ControlsDatabase;
  readonly clock?: () => Date;
}

interface ResolvedScope {
  readonly scopeAccountId: string | null;
  readonly scopeFriendGroupId: string | null;
}

interface ScopeFieldsInput {
  readonly scopeType: PolicyScopeType;
  scopeAccountId?: string | undefined;
  scopeFriendGroupId?: string | undefined;
}

function parseRequestInput<T>(schema: ZodType<T>, input: unknown): T {
  const parsed = schema.safeParse(input);
  if (!parsed.success) {
    throw new HttpError(400, "invalid_request", "Check the request details and try again.");
  }
  return parsed.data;
}

function parseResponseDesignInput(input: unknown): { readonly instructionText: string } {
  const parsed = UpdateResponseDesignRequestSchema.safeParse(input);
  if (!parsed.success) {
    throw new HttpError(422, "validation_error", "Check the response design and try again.");
  }
  return parsed.data;
}

function validationError(message: string): HttpError {
  return new HttpError(422, "validation_error", message);
}

/**
 * Validate that the scope fields match the declared scopeType exactly
 * (schema.md PolicyRule, C-035–C-037): a friend rule needs only
 * scopeAccountId, a friendGroup rule only scopeFriendGroupId, and an
 * allFriends rule neither.
 */
function resolveScopeShape(input: ScopeFieldsInput): ResolvedScope {
  const hasAccount = input.scopeAccountId !== undefined;
  const hasGroup = input.scopeFriendGroupId !== undefined;
  switch (input.scopeType) {
    case "friend":
      if (!hasAccount) {
        throw validationError("Choose a friend for a friend-scoped rule.");
      }
      if (hasGroup) {
        throw validationError("A friend-scoped rule cannot include a friend group.");
      }
      return {
        scopeAccountId: input.scopeAccountId ?? null,
        scopeFriendGroupId: null,
      };
    case "friendGroup":
      if (!hasGroup) {
        throw validationError("Choose a friend group for a friend-group-scoped rule.");
      }
      if (hasAccount) {
        throw validationError("A friend-group rule cannot include a friend account.");
      }
      return {
        scopeAccountId: null,
        scopeFriendGroupId: input.scopeFriendGroupId ?? null,
      };
    case "allFriends":
      if (hasAccount || hasGroup) {
        throw validationError(
          "An all-friends rule cannot include a friend or friend group.",
        );
      }
      return { scopeAccountId: null, scopeFriendGroupId: null };
  }
}

/**
 * Policy rules are owner-scoped. Friend targets must reference an existing
 * account other than the owner, and friend-group targets must belong to the
 * acting owner; foreign or missing targets return the same 422 so another
 * owner's records never leak through rule creation.
 */
async function assertScopeTargetsOwned(
  db: ControlsDatabase,
  ownerAccountId: string,
  scope: ResolvedScope,
): Promise<void> {
  if (scope.scopeAccountId !== null) {
    if (scope.scopeAccountId === ownerAccountId) {
      throw validationError("A policy rule cannot be scoped to your own account.");
    }
    const [friendAccount] = await db
      .select({ id: accounts.id })
      .from(accounts)
      .where(eq(accounts.id, scope.scopeAccountId))
      .limit(1);
    if (friendAccount === undefined) {
      throw validationError("The selected friend account was not found.");
    }
  }
  if (scope.scopeFriendGroupId !== null) {
    const [group] = await db
      .select({ id: friendGroups.id })
      .from(friendGroups)
      .where(
        and(
          eq(friendGroups.id, scope.scopeFriendGroupId),
          eq(friendGroups.ownerAccountId, ownerAccountId),
        ),
      )
      .limit(1);
    if (group === undefined) {
      throw validationError("The selected friend group was not found.");
    }
  }
}

/**
 * Owner controls service: C-035 policy rule list/create, C-036 conflict
 * validation, C-037 rule edit/delete, and C-038 response design (FEAT-006).
 * Every read and write is scoped to the authenticated owner's accountId and
 * single PersonalAgent; another owner's policy rule id returns 404 and
 * another owner's friend group returns 422. Only the owner can alter these
 * records, so a personal agent can never widen its own policy, approval,
 * spend, or data-sharing permission.
 */
export class ControlsService {
  private readonly db: ControlsDatabase;
  private readonly clock: () => Date;

  constructor(dependencies: ControlsServiceDependencies) {
    this.db = dependencies.db;
    this.clock = dependencies.clock ?? (() => new Date());
  }

  private requireActivePersonalAgent(owner: AuthenticatedOwner) {
    if (owner.account.status !== "active") {
      throw new HttpError(
        403,
        "account_inactive",
        "This account cannot change agent controls right now.",
      );
    }
    if (owner.personalAgent === null || owner.personalAgent.status !== "active") {
      throw new HttpError(
        403,
        "personal_agent_unavailable",
        "Your personal agent is not available right now.",
      );
    }
    return owner.personalAgent;
  }

  private requirePersonalAgent(owner: AuthenticatedOwner) {
    if (owner.personalAgent === null) {
      throw new HttpError(
        422,
        "personal_agent_unavailable",
        "Provision your personal agent before setting a response design.",
      );
    }
    return owner.personalAgent;
  }

  private async loadOwnedRule(
    ownerAccountId: string,
    policyRuleId: string,
  ): Promise<PolicyRule> {
    const [rule] = await this.db
      .select()
      .from(policyRules)
      .where(
        and(
          eq(policyRules.id, policyRuleId),
          eq(policyRules.accountId, ownerAccountId),
        ),
      )
      .limit(1);
    if (rule === undefined) {
      throw new HttpError(404, "policy_rule_not_found", "The requested resource was not found.");
    }
    return rule;
  }

  private async membershipsForOwner(
    ownerAccountId: string,
  ): Promise<PolicyGroupMembership[]> {
    const rows = await this.db
      .select({
        friendGroupId: friendGroupMembers.friendGroupId,
        memberAccountId: friendGroupMembers.memberAccountId,
      })
      .from(friendGroupMembers)
      .innerJoin(friendGroups, eq(friendGroups.id, friendGroupMembers.friendGroupId))
      .where(eq(friendGroups.ownerAccountId, ownerAccountId));
    return rows;
  }

  /** C-035 GET: list the owner's policy rules. */
  async listPolicyRules(ownerAccountId: string): Promise<ListPolicyRulesResponse> {
    const rows = await this.db
      .select()
      .from(policyRules)
      .where(eq(policyRules.accountId, ownerAccountId))
      .orderBy(asc(policyRules.createdAt), asc(policyRules.id));
    return ListPolicyRulesResponseSchema.parse({
      items: rows.map(projectPolicyRule),
    });
  }

  /** C-035 POST: create one owner policy rule. */
  async createPolicyRule(
    owner: AuthenticatedOwner,
    input: CreatePolicyRuleRequest,
  ): Promise<PolicyRuleResponse> {
    const parsed = parseRequestInput(CreatePolicyRuleRequestSchema, input);
    const agent = this.requireActivePersonalAgent(owner);
    const scope = resolveScopeShape(parsed);
    await assertScopeTargetsOwned(this.db, owner.accountId, scope);

    const now = this.clock();
    const [row] = await this.db
      .insert(policyRules)
      .values({
        id: randomUUID(),
        accountId: owner.accountId,
        personalAgentId: agent.id,
        actionCategory: parsed.actionCategory,
        scopeType: parsed.scopeType,
        scopeAccountId: scope.scopeAccountId,
        scopeFriendGroupId: scope.scopeFriendGroupId,
        effect: parsed.effect,
        createdAt: now,
        updatedAt: now,
      })
      .returning();
    if (row === undefined) {
      throw new HttpError(500, "internal_error", "Something went wrong. Please try again.");
    }
    return PolicyRuleResponseSchema.parse(projectPolicyRule(row));
  }

  /**
   * C-036 POST: validate a candidate rule against existing owner rules and
   * return every overlapping broader/narrower pair with different effects.
   * Nothing is persisted by this operation.
   */
  async validatePolicyRule(
    owner: AuthenticatedOwner,
    input: ValidatePolicyRuleRequest,
  ): Promise<ValidatePolicyRuleResponse> {
    const parsed = parseRequestInput(ValidatePolicyRuleRequestSchema, input);
    const scope = resolveScopeShape(parsed);
    if (owner.personalAgent === null) {
      throw validationError("Provision your personal agent before validating policy rules.");
    }
    await assertScopeTargetsOwned(this.db, owner.accountId, scope);

    let existingRow: PolicyRule | undefined;
    if (parsed.policyRuleId !== undefined) {
      const [row] = await this.db
        .select()
        .from(policyRules)
        .where(
          and(
            eq(policyRules.id, parsed.policyRuleId),
            eq(policyRules.accountId, owner.accountId),
          ),
        )
        .limit(1);
      if (row === undefined) {
        throw new HttpError(
          422,
          "validation_error",
          "The policy rule to validate was not found.",
        );
      }
      existingRow = row;
    }

    const now = this.clock();
    const candidate: PolicyRule = {
      id: existingRow?.id ?? randomUUID(),
      accountId: owner.accountId,
      personalAgentId: existingRow?.personalAgentId ?? owner.personalAgent.id,
      actionCategory: parsed.actionCategory,
      scopeType: parsed.scopeType,
      scopeAccountId: scope.scopeAccountId,
      scopeFriendGroupId: scope.scopeFriendGroupId,
      effect: parsed.effect,
      createdAt: existingRow?.createdAt ?? now,
      updatedAt: existingRow?.updatedAt ?? now,
    };

    const [existingRules, memberships] = await Promise.all([
      this.db
        .select()
        .from(policyRules)
        .where(
          and(
            eq(policyRules.accountId, owner.accountId),
            eq(policyRules.personalAgentId, candidate.personalAgentId),
          ),
        ),
      this.membershipsForOwner(owner.accountId),
    ]);

    const conflicts = detectPolicyConflicts({
      candidate,
      existingRules,
      memberships,
    });
    return ValidatePolicyRuleResponseSchema.parse({
      conflicts: conflicts.map((conflict) => ({
        broaderRule: projectPolicyRule(conflict.broaderRule),
        narrowerRule: projectPolicyRule(conflict.narrowerRule),
      })),
    });
  }

  /** C-037 PATCH: edit one owner-scoped policy rule. */
  async updatePolicyRule(
    owner: AuthenticatedOwner,
    policyRuleId: string,
    input: UpdatePolicyRuleRequest,
  ): Promise<PolicyRuleResponse> {
    const parsed = parseRequestInput(UpdatePolicyRuleRequestSchema, input);
    const existing = await this.loadOwnedRule(owner.accountId, policyRuleId);

    const nextActionCategory: PolicyActionCategory =
      parsed.actionCategory ?? existing.actionCategory;
    const nextEffect: PolicyEffect = parsed.effect ?? existing.effect;
    const nextScopeType: PolicyScopeType = parsed.scopeType ?? existing.scopeType;
    const scopeTypeChanged =
      parsed.scopeType !== undefined && parsed.scopeType !== existing.scopeType;

    const rawScope: ScopeFieldsInput = { scopeType: nextScopeType };
    if (scopeTypeChanged) {
      if (parsed.scopeAccountId !== undefined) {
        rawScope.scopeAccountId = parsed.scopeAccountId;
      }
      if (parsed.scopeFriendGroupId !== undefined) {
        rawScope.scopeFriendGroupId = parsed.scopeFriendGroupId;
      }
    } else {
      const scopeAccountId = parsed.scopeAccountId ?? existing.scopeAccountId;
      if (scopeAccountId !== null) {
        rawScope.scopeAccountId = scopeAccountId;
      }
      const scopeFriendGroupId =
        parsed.scopeFriendGroupId ?? existing.scopeFriendGroupId;
      if (scopeFriendGroupId !== null) {
        rawScope.scopeFriendGroupId = scopeFriendGroupId;
      }
    }
    const scope = resolveScopeShape(rawScope);
    await assertScopeTargetsOwned(this.db, owner.accountId, scope);

    const now = this.clock();
    const [row] = await this.db
      .update(policyRules)
      .set({
        actionCategory: nextActionCategory,
        scopeType: nextScopeType,
        scopeAccountId: scope.scopeAccountId,
        scopeFriendGroupId: scope.scopeFriendGroupId,
        effect: nextEffect,
        updatedAt: now,
      })
      .where(
        and(
          eq(policyRules.id, existing.id),
          eq(policyRules.accountId, owner.accountId),
        ),
      )
      .returning();
    if (row === undefined) {
      throw new HttpError(404, "policy_rule_not_found", "The requested resource was not found.");
    }
    return PolicyRuleResponseSchema.parse(projectPolicyRule(row));
  }

  /** C-037 DELETE: delete one owner-scoped policy rule. */
  async deletePolicyRule(ownerAccountId: string, policyRuleId: string): Promise<void> {
    const deleted = await this.db
      .delete(policyRules)
      .where(
        and(
          eq(policyRules.id, policyRuleId),
          eq(policyRules.accountId, ownerAccountId),
        ),
      )
      .returning({ id: policyRules.id });
    if (deleted.length === 0) {
      throw new HttpError(404, "policy_rule_not_found", "The requested resource was not found.");
    }
  }

  /** C-038 GET: return the single ResponseDesign for the owner PersonalAgent. */
  async getResponseDesign(owner: AuthenticatedOwner): Promise<ResponseDesignResponse> {
    const agent = this.requirePersonalAgent(owner);
    const [existing] = await this.db
      .select()
      .from(responseDesigns)
      .where(eq(responseDesigns.accountId, owner.accountId))
      .limit(1);
    if (existing !== undefined) {
      return ResponseDesignResponseSchema.parse(projectResponseDesign(existing));
    }

    const now = this.clock();
    const [inserted] = await this.db
      .insert(responseDesigns)
      .values({
        id: randomUUID(),
        accountId: owner.accountId,
        personalAgentId: agent.id,
        instructionText: "",
        createdAt: now,
        updatedAt: now,
      })
      .onConflictDoNothing({ target: responseDesigns.accountId })
      .returning();
    if (inserted !== undefined) {
      return ResponseDesignResponseSchema.parse(projectResponseDesign(inserted));
    }

    const [raced] = await this.db
      .select()
      .from(responseDesigns)
      .where(eq(responseDesigns.accountId, owner.accountId))
      .limit(1);
    if (raced === undefined) {
      throw new HttpError(500, "internal_error", "Something went wrong. Please try again.");
    }
    return ResponseDesignResponseSchema.parse(projectResponseDesign(raced));
  }

  /** C-038 PUT: save the owner's single ResponseDesign instruction text. */
  async updateResponseDesign(
    owner: AuthenticatedOwner,
    input: unknown,
  ): Promise<ResponseDesignResponse> {
    const parsed = parseResponseDesignInput(input);
    const agent = this.requirePersonalAgent(owner);
    const now = this.clock();
    const [row] = await this.db
      .insert(responseDesigns)
      .values({
        id: randomUUID(),
        accountId: owner.accountId,
        personalAgentId: agent.id,
        instructionText: parsed.instructionText,
        createdAt: now,
        updatedAt: now,
      })
      .onConflictDoUpdate({
        target: responseDesigns.accountId,
        set: {
          instructionText: parsed.instructionText,
          updatedAt: now,
        },
      })
      .returning();
    if (row === undefined) {
      throw new HttpError(500, "internal_error", "Something went wrong. Please try again.");
    }
    return ResponseDesignResponseSchema.parse(projectResponseDesign(row));
  }
}

export function createControlsService(
  dependencies: ControlsServiceDependencies,
): ControlsService {
  return new ControlsService(dependencies);
}
