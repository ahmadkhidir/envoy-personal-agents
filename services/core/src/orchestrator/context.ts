import { buildResponseDesignGuidance } from "../controls/response-design.js";
import type { PolicyActionCategory } from "../policy/index.js";
import type { OwnerSessionRetrievalContext } from "../retrieval/index.js";
import type { EligibleFriend, OwnedFriendThread } from "./types.js";

/** Maximum characters kept for any single message body in the model context. */
const MAX_CONTEXT_MESSAGE_CHARS = 4_000;

/** Maximum characters kept for one confirmed memory detail in the model context. */
const MAX_CONTEXT_MEMORY_CHARS = 500;

/** Maximum characters kept for one owner profile field in the model context. */
const MAX_CONTEXT_PROFILE_CHARS = 1_000;

/** Maximum characters kept for ResponseDesign instruction text in the model context. */
const MAX_CONTEXT_DESIGN_CHARS = 2_000;

export type TurnIntentKind =
  | "turnAnswer"
  | "currentSessionSearch"
  | "memoryProposal"
  | "friendThreadProposal"
  | "addParticipantProposal";

export interface TurnContextInput {
  readonly context: OwnerSessionRetrievalContext;
  readonly ownerRequest: string;
  readonly ownerMessageId: string;
  readonly intent: TurnIntentKind;
  readonly maxChars: number;
  readonly recallMiss: boolean;
  readonly eligibleFriends: readonly EligibleFriend[];
  readonly existingThreads: readonly OwnedFriendThread[];
}

interface SerializedMessage {
  id: string;
  sender: string;
  body: string;
  createdAt: string;
}

function truncate(value: string, maxChars: number): string {
  if (value.length <= maxChars) {
    return value;
  }
  return `${value.slice(0, Math.max(0, maxChars - 1))}…`;
}

function serializeLength(value: unknown): number {
  return JSON.stringify(value).length;
}

/**
 * Build the bounded, versioned prompt input for one FEAT-003 turn
 * (FEAT-003 Model Behavior; FEAT-006 response design; NFR-020, NFR-025).
 *
 * Only retrieved current-session content and active owner carried data enter
 * the context. Envoy disclosure rules are always placed before and above the
 * owner's response design so response design can never hide AI disclosure.
 * The serialized context stays within `maxChars` below the Model Gateway
 * context ceiling, keeping the newest messages and dropping older ones.
 */
export function buildTurnContext(input: TurnContextInput): string {
  const { context, intent, maxChars } = input;
  const design = buildResponseDesignGuidance(
    context.responseDesign?.instructionText ?? "",
  );

  const guidance = {
    responseDesign: {
      disclosureRules: design.disclosureRules,
      ownerInstructionText: design.ownerInstructionText,
      disclosureWins: design.disclosureWins,
    },
    disclosurePrecedence:
      "Envoy disclosure rules always win over response design. Identify the acting personal agent as an AI agent in every message.",
    memoryRule:
      "Only confirmedMemory entries are confirmed. If a topic has no confirmed memory, say the detail is not confirmed and never invent one.",
    policyRule:
      "Only actions permitted by policyRules may be taken. If no policy rule permits an action, tell the owner no permission covers it and do not take the action.",
    proposalRule:
      "Proposals are shown for owner confirmation only. Never claim an invitation, message, thread, or participant was created before confirmation, and never save a proposed remembered detail.",
    ...(intent === "currentSessionSearch"
      ? {
          searchScope:
            "Search covers the current session only. Never return content from another session; if asked about another session, say the search covers the current session only.",
        }
      : {}),
    ...(input.recallMiss
      ? {
          notConfirmedNotice:
            "No confirmed memory matches this request. Say the detail is not confirmed and do not invent one.",
        }
      : {}),
  };

  const baseContext: Record<string, unknown> = {
    schemaVersion: 1,
    intent,
    ownerSessionId: context.session.id,
    ownerRequest: truncate(input.ownerRequest, 4_000),
    currentSession: {
      title: context.session.title,
      messageCount: context.messages.length,
    },
    confirmedMemory: [] as Array<{ label: string; detailText: string }>,
    ownerProfile:
      context.ownerProfile === null
        ? null
        : {
            availability: truncate(
              context.ownerProfile.availabilityText,
              MAX_CONTEXT_PROFILE_CHARS,
            ),
            preferences: truncate(
              context.ownerProfile.preferencesText,
              MAX_CONTEXT_PROFILE_CHARS,
            ),
            boundaries: truncate(
              context.ownerProfile.boundariesText,
              MAX_CONTEXT_PROFILE_CHARS,
            ),
          },
    policyRules: [] as Array<{
      id: string;
      actionCategory: PolicyActionCategory;
      scopeType: string;
      scopeAccountId?: string;
      scopeFriendGroupId?: string;
      effect: string;
    }>,
    guidance,
  };

  if (intent === "friendThreadProposal" || intent === "addParticipantProposal") {
    baseContext["eligibleParticipants"] = input.eligibleFriends.map((friend) => ({
      accountId: friend.accountId,
      personalAgentId: friend.personalAgentId,
      displayName: friend.displayName,
    }));
  }
  if (intent === "addParticipantProposal") {
    baseContext["existingThreads"] = input.existingThreads.map((thread) => ({
      friendThreadId: thread.friendThreadId,
      purpose: thread.purpose,
      status: thread.status,
    }));
  }

  // Reserve room for metadata, messages, and JSON structure.
  const metadataBudget = Math.max(256, Math.floor(maxChars * 0.6));

  const memories = baseContext["confirmedMemory"] as Array<{
    label: string;
    detailText: string;
  }>;
  for (const memory of context.confirmedMemories) {
    const next = {
      label: truncate(memory.label, 100),
      detailText: truncate(memory.detailText, MAX_CONTEXT_MEMORY_CHARS),
    };
    memories.push(next);
    if (serializeLength(baseContext) > metadataBudget) {
      memories.pop();
      break;
    }
  }

  const rules = baseContext["policyRules"] as Array<Record<string, unknown>>;
  for (const rule of context.policyRules) {
    const next: Record<string, unknown> = {
      id: rule.id,
      actionCategory: rule.actionCategory,
      scopeType: rule.scopeType,
      effect: rule.effect,
    };
    if (rule.scopeAccountId !== null) {
      next["scopeAccountId"] = rule.scopeAccountId;
    }
    if (rule.scopeFriendGroupId !== null) {
      next["scopeFriendGroupId"] = rule.scopeFriendGroupId;
    }
    rules.push(next);
    if (serializeLength(baseContext) > metadataBudget) {
      rules.pop();
      break;
    }
  }

  // Keep candidate lists within metadata budget on large friend sets.
  for (const key of ["eligibleParticipants", "existingThreads"] as const) {
    const list = baseContext[key];
    if (!Array.isArray(list)) {
      continue;
    }
    while (list.length > 0 && serializeLength(baseContext) > metadataBudget) {
      list.pop();
    }
  }

  const profile = baseContext["ownerProfile"] as Record<string, string> | null;
  if (profile !== null) {
    for (const key of ["availability", "preferences", "boundaries"] as const) {
      let current = profile[key] ?? "";
      while (current.length > 0 && serializeLength(baseContext) > metadataBudget) {
        if (current.length <= 1) {
          current = "";
        } else {
          current = truncate(current, Math.floor(current.length / 2));
        }
        profile[key] = current;
      }
    }
  }
  if (design.ownerInstructionText.length > 0) {
    guidance.responseDesign.ownerInstructionText = truncate(
      design.ownerInstructionText,
      MAX_CONTEXT_DESIGN_CHARS,
    );
  }

  const messages: SerializedMessage[] = [];
  const baseLength = serializeLength({ ...baseContext, messages });
  let remaining = maxChars - baseLength - 32;
  const chronological = [...context.messages].sort((left, right) => {
    const byTime = Date.parse(left.createdAt) - Date.parse(right.createdAt);
    return byTime !== 0 ? byTime : left.id.localeCompare(right.id);
  });

  for (let index = chronological.length - 1; index >= 0; index -= 1) {
    const message = chronological[index];
    if (message === undefined) {
      continue;
    }
    const entry: SerializedMessage = {
      id: message.id,
      sender: message.senderKind === "owner" ? "owner" : "personalAgent",
      body: truncate(message.body, MAX_CONTEXT_MESSAGE_CHARS),
      createdAt: message.createdAt,
    };
    let cost = serializeLength(entry) + 1;
    if (cost > remaining) {
      if (messages.length === 0) {
        const overhead = serializeLength({ ...entry, body: "" }) + 1;
        const allowance = Math.max(0, remaining - overhead);
        entry.body = truncate(entry.body, allowance);
        cost = serializeLength(entry) + 1;
      }
      if (cost > remaining) {
        break;
      }
    }
    messages.unshift(entry);
    remaining -= cost;
  }

  const finalContext = {
    ...baseContext,
    messagesTruncated: context.messagesTruncated || messages.length < context.messages.length,
    messages,
  };
  const serialized = JSON.stringify(finalContext);
  if (serialized.length <= maxChars) {
    return serialized;
  }
  // Defensive fallback: keep the context valid JSON within the hard bound.
  return JSON.stringify({
    schemaVersion: 1,
    intent,
    ownerSessionId: context.session.id,
    messages: [],
    messagesTruncated: true,
  });
}
