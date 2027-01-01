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
  const informationalQuestion = isInformationalOwnerQuestion(text);

  if (
    !informationalQuestion &&
    ADD_PARTICIPANT_PATTERNS.some((pattern) => pattern.test(text))
  ) {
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
  if (
    !informationalQuestion &&
    FRIEND_THREAD_EXPLICIT_PATTERNS.some((pattern) => pattern.test(text))
  ) {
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
    !informationalQuestion &&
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

/**
 * Prefixes that frame an explicit owner action request (imperative, polite
 * question, or stated intent) rather than an informational question
 * (FEAT-003, FEAT-006, C-027).
 */
const REQUEST_LEAD_IN_PATTERN =
  "(?:(?:can|could|would|will)\\s+you\\s+(?:please\\s+)?(?:help\\s+me\\s+)?" +
  "|(?:i(?:'d|\\s+would)\\s+like|i\\s+(?:want|need))\\s+you\\s+to\\s+(?:help\\s+me\\s+)?" +
  "|(?:i(?:'d|\\s+would)\\s+like|i\\s+(?:want|need))\\s+to\\s+" +
  "|go\\s+ahead\\s+and\\s+" +
  "|(?:please|kindly)\\s+(?:help\\s+me\\s+)?" +
  "|help\\s+me\\s+)";

const GREETING_PATTERN = "(?:(?:hi|hey|hello|ok|okay)[,!\\s]+)?";

function buildOwnerRequestPattern(phrases: string): RegExp {
  return new RegExp(
    `^${GREETING_PATTERN}(?:${REQUEST_LEAD_IN_PATTERN})?(?:${phrases})\\b`,
    "i",
  );
}

const POLICY_ACTION_PHRASES: Readonly<Record<PolicyActionCategory, string>> = {
  purchases:
    "buy|purchase|pay|paying|checkout|check\\s+out|place\\s+an\\s+order",
  scheduling: "schedule|reschedule|book|make\\s+a\\s+booking",
  dataSharing:
    "share|sharing|disclose|forward|export|send\\s+(?:my|their|the)\\s+(?:data|info|information|file)",
  messaging:
    "message|text|email|dm|send\\s+(?:a\\s+|an\\s+)?(?:message|note|text|email)",
};

const ACTION_PATTERNS: ReadonlyArray<{
  readonly category: PolicyActionCategory;
  readonly pattern: RegExp;
}> = (
  ["purchases", "scheduling", "dataSharing", "messaging"] as const
).map((category) => ({
  category,
  pattern: buildOwnerRequestPattern(POLICY_ACTION_PHRASES[category]),
}));

/** Verbs that start an owner instruction to the agent rather than a question. */
const OWNER_INSTRUCTION_PATTERN = buildOwnerRequestPattern(
  [
    POLICY_ACTION_PHRASES.purchases,
    POLICY_ACTION_PHRASES.scheduling,
    POLICY_ACTION_PHRASES.dataSharing,
    POLICY_ACTION_PHRASES.messaging,
    "send",
    "plan|planning|coordinate|organize|organise|arrange|meet|meeting",
    "create|start|open|set\\s+up|propose|add|include|invite",
    "remember|note|save|keep\\s+in\\s+mind",
  ].join("|"),
);

const INFORMATIONAL_QUESTION_START = new RegExp(
  `^${GREETING_PATTERN}(?:what|when|where|who|whom|whose|which|why|how|do|does|did|is|are|was|were|am|have|has|had|can|could|would|will|should|may|might)\\b`,
  "i",
);

const REPORT_QUESTION_START = new RegExp(
  `^${GREETING_PATTERN}(?:(?:please|kindly)\\s+)?(?:(?:can|could|would|will)\\s+you\\s+(?:please\\s+)?)?(?:tell|show|remind|explain)\\s+me\\b`,
  "i",
);

const LET_ME_KNOW_START = new RegExp(
  `^${GREETING_PATTERN}(?:please\\s+)?let\\s+me\\s+know\\b`,
  "i",
);

function isOwnerInstruction(text: string): boolean {
  return OWNER_INSTRUCTION_PATTERN.test(text.trim());
}

/**
 * True when the owner asks for information (`When is my dentist
 * appointment?`, `What did I pay?`) rather than instructing an action
 * (`Book a dentist appointment`, `Pay the invoice`) (FEAT-003, FEAT-006).
 * Informational questions are model-answered and never policy-gated as
 * actions; explicit action requests are not informational questions.
 */
export function isInformationalOwnerQuestion(text: string): boolean {
  const trimmed = text.trim();
  if (trimmed.length === 0 || isOwnerInstruction(trimmed)) {
    return false;
  }
  if (/\?\s*$/u.test(trimmed)) {
    return true;
  }
  return (
    INFORMATIONAL_QUESTION_START.test(trimmed) ||
    REPORT_QUESTION_START.test(trimmed) ||
    LET_ME_KNOW_START.test(trimmed)
  );
}

function detectPolicyActionCategory(text: string): PolicyActionCategory | null {
  for (const candidate of ACTION_PATTERNS) {
    if (candidate.pattern.test(text)) {
      return candidate.category;
    }
  }
  return null;
}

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
 * (FEAT-003 policy conflict edge case; FEAT-006). Informational questions and
 * policy questions are ignored; only request-framed actions are policy-gated.
 */
export function detectRequestedPolicyAction(
  text: string,
  eligibleFriends: readonly EligibleFriend[],
): RequestedPolicyAction | null {
  const trimmed = text.trim();
  if (trimmed.length === 0 || isInformationalOwnerQuestion(trimmed)) {
    return null;
  }
  const category = detectPolicyActionCategory(trimmed);
  if (category === null) {
    return null;
  }
  return {
    category,
    counterparty: findMentionedFriend(trimmed, eligibleFriends),
  };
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
