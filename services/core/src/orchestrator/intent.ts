import type { PolicyActionCategory } from "../policy/index.js";
import type { RetrievedConfirmedMemory } from "../retrieval/index.js";
import type { TurnIntentKind } from "./context.js";
import type { EligibleFriend } from "./types.js";

/** Extract lowercase alphanumeric tokens. */
export function tokenize(text: string): string[] {
  return text
    .toLowerCase()
    .split(/[^a-z0-9]+/u)
    .filter((token) => token.length >= 2);
}

const SEARCH_STOP_WORDS: ReadonlySet<string> = new Set([
  "what", "did", "say", "said", "earlier", "session", "this", "current", "about", "search",
  "find", "messages", "message", "tell", "told", "mentioned", "mention", "the", "an", "and",
  "in", "on", "of", "to", "for", "my", "me", "you", "we", "before", "previously", "have",
  "has", "had", "do", "does", "is", "are", "was", "were", "it", "that", "with", "or", "i",
  "chat", "conversation", "same", "only", "please", "can", "could", "would", "like",
]);

const MEMORY_STOP_WORDS: ReadonlySet<string> = new Set([
  "what", "do", "did", "you", "remember", "know", "about", "my", "the", "a", "an", "is", "are",
  "favorite", "favourite", "preferred", "preference", "confirmed", "memory", "detail", "have",
  "has", "had", "tell", "me", "of", "for", "to", "in", "on", "and", "or", "when", "where",
  "who", "how", "can", "could", "would", "please", "any", "anything",
]);

const ADD_PARTICIPANT_PATTERNS: readonly RegExp[] = [
  /\badd\b.*\b(to|into)\b.*\b(thread|group|conversation)\b/i,
  /\badd\s+(a\s+)?participant\b/i,
  /\binclude\b.*\b(thread|group|conversation)\b/i,
  /\binvite\b.*\b(to|into)\b.*\b(thread|group|conversation)\b/i,
];

const SEARCH_PATTERNS: readonly RegExp[] = [
  /\b(search|find)\b.*\b(session|messages?|chat|conversation)\b/i,
  /\bwhat (did|have) i (say|said|tell|told|mention|mentioned|write|wrote)\b/i,
  /\bwhat did we (talk|discuss|say)\b/i,
  /\b(did|have) i (say|mention|tell)\b/i,
  /\b(earlier|previously) in (this|the same|the) (session|chat|conversation)\b/i,
  /\bwhat did i say earlier\b/i,
  /\bsearch\s+(this|the current)\s+(session|chat|conversation)\b/i,
];

const QUESTION_MEMORY_PATTERNS: readonly RegExp[] = [
  /\b(what do you remember|do you remember|did you remember|what have you remembered|what have you saved|confirmed memory|remember about)\b/i,
  /\bmy (favorite|favourite|preferred|preference|allergies|allergy|birthday|timezone|diet)\b/i,
];

const MEMORY_PROPOSAL_PATTERNS: readonly RegExp[] = [
  /\b(please\s+)?remember\s+(that|this|my|i|me|to)\b/i,
  /\bnote\s+(that|this|down|my)\b/i,
  /\bsave\s+(that|this|my)\b/i,
  /\bkeep in mind\s+(that|this|my)\b/i,
  /^\s*remember\s*:/i,
];

const FRIEND_THREAD_EXPLICIT_PATTERNS: readonly RegExp[] = [
  /\bfriend[\s-]?thread\b/i,
  /\b(propose|start|create|open|set up)\s+(a\s+)?thread\b/i,
  /\bthread\s+with\b/i,
];

const COORDINATION_VERBS: readonly RegExp[] = [
  /\b(plan|planning|coordinate|coordination|organize|organise|arrange|meet|meeting|trip|hike|dinner|lunch|party|visit|weekend)\b/i,
];

export function classifyTurnIntent(
  ownerMessage: string,
  eligibleFriends: readonly EligibleFriend[],
): TurnIntentKind {
  const text = ownerMessage.trim();

  if (ADD_PARTICIPANT_PATTERNS.some((pattern) => pattern.test(text))) {
    return "addParticipantProposal";
  }
  if (SEARCH_PATTERNS.some((pattern) => pattern.test(text))) {
    return "currentSessionSearch";
  }
  const asksMemoryQuestion = QUESTION_MEMORY_PATTERNS.some((pattern) =>
    pattern.test(text),
  );
  if (
    !asksMemoryQuestion &&
    MEMORY_PROPOSAL_PATTERNS.some((pattern) => pattern.test(text))
  ) {
    return "memoryProposal";
  }
  if (FRIEND_THREAD_EXPLICIT_PATTERNS.some((pattern) => pattern.test(text))) {
    return "friendThreadProposal";
  }
  const lower = text.toLowerCase();
  const mentionsEligibleFriend = eligibleFriends.some((friend) => {
    const name = friend.displayName.trim().toLowerCase();
    return (
      name.length > 0 &&
      new RegExp(`(^|[^a-z0-9])${escapeRegExp(name)}([^a-z0-9]|$)`, "i").test(lower)
    );
  });
  if (
    mentionsEligibleFriend &&
    COORDINATION_VERBS.some((pattern) => pattern.test(text))
  ) {
    return "friendThreadProposal";
  }
  return "turnAnswer";
}

function escapeRegExp(value: string): string {
  return value.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

export interface RequestedPolicyAction {
  readonly category: PolicyActionCategory;
  readonly counterparty: EligibleFriend | null;
}

const ACTION_PATTERNS: ReadonlyArray<{
  readonly category: PolicyActionCategory;
  readonly pattern: RegExp;
}> = [
  { category: "purchases", pattern: /\b(buy|purchase|pay|paying|checkout|place an order)\b/i },
  { category: "scheduling", pattern: /\b(schedule|reschedule|book|booking|appointment)\b/i },
  {
    category: "dataSharing",
    pattern: /\b(share|sharing|disclose|forward|send (?:my|their|the) (?:data|info|information|file)|export)\b/i,
  },
  {
    category: "messaging",
    pattern: /\b(message|text|email|dm|send (?:a |an )?(?:message|note|text|email))\b/i,
  },
];

export function findMentionedFriend(
  text: string,
  eligibleFriends: readonly EligibleFriend[],
): EligibleFriend | null {
  const lower = text.toLowerCase();
  return (
    eligibleFriends.find((friend) => {
      const name = friend.displayName.trim().toLowerCase();
      if (name.length === 0) {
        return false;
      }
      if (
        new RegExp(`(^|[^a-z0-9])${escapeRegExp(name)}([^a-z0-9]|$)`, "i").test(
          lower,
        )
      ) {
        return true;
      }
      return lower.includes(friend.accountId.toLowerCase());
    }) ?? null
  );
}

/**
 * Detect an explicit owner request to perform a policy-governed action
 * (FEAT-003 policy conflict edge case; FEAT-006). Questions about policy
 * itself are ignored.
 */
export function detectRequestedPolicyAction(
  text: string,
  eligibleFriends: readonly EligibleFriend[],
): RequestedPolicyAction | null {
  if (/\b(policy|permission|permissions|allowed)\b/i.test(text) && /\?\s*$/u.test(text)) {
    return null;
  }
  for (const candidate of ACTION_PATTERNS) {
    if (candidate.pattern.test(text)) {
      return {
        category: candidate.category,
        counterparty: findMentionedFriend(text, eligibleFriends),
      };
    }
  }
  return null;
}

export interface MemoryRecallQuery {
  readonly tokens: readonly string[];
}

/**
 * Recognize a question asking about a remembered detail so an absent
 * ConfirmedMemory answer is never invented (FEAT-003 edge case, FEAT-010).
 */
export function detectMemoryRecall(text: string): MemoryRecallQuery | null {
  if (!QUESTION_MEMORY_PATTERNS.some((pattern) => pattern.test(text))) {
    return null;
  }
  const tokens = tokenize(text).filter((token) => !MEMORY_STOP_WORDS.has(token));
  return { tokens: [...new Set(tokens)] };
}

/** True when active confirmed memory covers the requested detail tokens. */
export function memoryMatchesRecall(
  memories: readonly RetrievedConfirmedMemory[],
  query: MemoryRecallQuery,
): boolean {
  if (memories.length === 0) {
    return false;
  }
  if (query.tokens.length === 0) {
    return true;
  }
  const memoryTokens = new Set(
    memories.flatMap((memory) => [
      ...tokenize(memory.label),
      ...tokenize(memory.detailText),
    ]),
  );
  return query.tokens.some((token) => memoryTokens.has(token));
}

/** Significant query terms for current-session search result selection. */
export function searchTerms(text: string): string[] {
  return [
    ...new Set(tokenize(text).filter((token) => !SEARCH_STOP_WORDS.has(token))),
  ];
}
