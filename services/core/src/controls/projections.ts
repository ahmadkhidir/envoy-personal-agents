import type { PolicyRule, ResponseDesign } from "../db/schema.js";
import type {
  PolicyRuleResponse,
  ResponseDesignResponse,
} from "./contracts.js";

/**
 * Transport projection of PolicyRule: omit absent scope fields rather than
 * emitting nulls, matching the frozen C-035–C-038 schema (schema.md PolicyRule).
 */
export function projectPolicyRule(rule: PolicyRule): PolicyRuleResponse {
  const view: {
    id: string;
    accountId: string;
    personalAgentId: string;
    actionCategory: PolicyRule["actionCategory"];
    scopeType: PolicyRule["scopeType"];
    scopeAccountId?: string;
    scopeFriendGroupId?: string;
    effect: PolicyRule["effect"];
    createdAt: string;
    updatedAt: string;
  } = {
    id: rule.id,
    accountId: rule.accountId,
    personalAgentId: rule.personalAgentId,
    actionCategory: rule.actionCategory,
    scopeType: rule.scopeType,
    effect: rule.effect,
    createdAt: rule.createdAt.toISOString(),
    updatedAt: rule.updatedAt.toISOString(),
  };
  if (rule.scopeAccountId !== null) {
    view.scopeAccountId = rule.scopeAccountId;
  }
  if (rule.scopeFriendGroupId !== null) {
    view.scopeFriendGroupId = rule.scopeFriendGroupId;
  }
  return view;
}

/** Transport projection of ResponseDesign (schema.md ResponseDesign, C-038). */
export function projectResponseDesign(design: ResponseDesign): ResponseDesignResponse {
  return {
    id: design.id,
    accountId: design.accountId,
    personalAgentId: design.personalAgentId,
    instructionText: design.instructionText,
    createdAt: design.createdAt.toISOString(),
    updatedAt: design.updatedAt.toISOString(),
  };
}
