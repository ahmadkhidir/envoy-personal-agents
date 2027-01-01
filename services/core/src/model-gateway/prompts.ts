import { z } from "zod";

/**
 * Versioned prompt artifacts for FEAT-003 owner-session behavior
 * (architecture.md § Cross-Cutting Concerns model governance; FEAT-003 Model
 * Behavior and Output contract). Prompt text, system instructions, and output
 * schemas change together and bump the prompt version.
 */
export const PROMPT_IDS = [
  "feat003.turnAnswer",
  "feat003.currentSessionSearch",
  "feat003.memoryProposal",
  "feat003.friendThreadProposal",
  "feat003.addParticipantProposal",
] as const;

export type PromptId = (typeof PROMPT_IDS)[number];

export const PromptIdSchema = z.enum(PROMPT_IDS);

/** Model-backed feature identifiers from docs/Envoy/nfr.md § Model Quality & Cost. */
export const MODEL_BACKED_FEATURE_IDS = ["FEAT-003", "FEAT-005", "FEAT-008"] as const;

export type ModelBackedFeatureId = (typeof MODEL_BACKED_FEATURE_IDS)[number];

export type ModelPromptFeatureId = "FEAT-003";

export type PromptResponseFormat = "json" | "text";

export interface PromptDefinition {
  readonly id: PromptId;
  readonly version: string;
  readonly featureId: ModelPromptFeatureId;
  readonly responseFormat: PromptResponseFormat;
  readonly description: string;
  readonly systemInstruction: string;
  readonly outputSchema: z.ZodType;
}

/** FEAT-003 turn answer: free-text answer surfaced from the structured envelope. */
export const FEAT003_TURN_ANSWER_OUTPUT_SCHEMA = z
  .object({
    answer: z.string().trim().min(1).max(8_000),
  })
  .strict();

/** FEAT-003 current-session search result: free-text result from current session only. */
export const FEAT003_SESSION_SEARCH_OUTPUT_SCHEMA = z
  .object({
    result: z.string().trim().min(1).max(8_000),
  })
  .strict();

/** FEAT-003 proposed remembered detail: structured (label, detailText). */
export const FEAT003_MEMORY_PROPOSAL_OUTPUT_SCHEMA = z
  .object({
    label: z.string().trim().min(1).max(100),
    detailText: z.string().trim().min(1).max(1_000),
  })
  .strict();

/** FEAT-003 friend-thread proposal: participants and purpose before confirmation. */
export const FEAT003_FRIEND_THREAD_PROPOSAL_OUTPUT_SCHEMA = z
  .object({
    participants: z.array(z.string().trim().min(1).max(128)).min(1).max(20),
    purpose: z.string().trim().min(1).max(1_000),
  })
  .strict();

/** FEAT-003 add-participant proposal: friendThreadId and accountId before confirmation. */
export const FEAT003_ADD_PARTICIPANT_PROPOSAL_OUTPUT_SCHEMA = z
  .object({
    friendThreadId: z.string().trim().min(1).max(128),
    accountId: z.string().trim().min(1).max(128),
  })
  .strict();

export const PROMPT_DEFINITIONS = {
  "feat003.turnAnswer": {
    id: "feat003.turnAnswer",
    version: "1.0.0",
    featureId: "FEAT-003",
    responseFormat: "json",
    description: "Answer the owner's goal in the current owner session.",
    systemInstruction: [
      "You are the owner's personal agent in an Envoy owner session.",
      "Answer the owner's latest goal using only the supplied current-session messages, confirmed memory, profile, policy, and response design.",
      "Never invent a confirmed memory; when a detail is not confirmed, say it is not confirmed.",
      "When the request conflicts with owner policy, decline that part and explain the conflict plainly.",
      "Do not claim a proposal, invitation, message, or thread was created; you can only present proposals for owner confirmation.",
      'Return one JSON object with the shape {"answer": "<plain-language answer>"} and no extra fields.',
    ].join(" "),
    outputSchema: FEAT003_TURN_ANSWER_OUTPUT_SCHEMA,
  },
  "feat003.currentSessionSearch": {
    id: "feat003.currentSessionSearch",
    version: "1.0.0",
    featureId: "FEAT-003",
    responseFormat: "json",
    description: "Search only messages in the current owner session.",
    systemInstruction: [
      "You are the owner's personal agent searching an Envoy owner session.",
      "Search only the supplied current-session messages. Never use, infer, or return content from another session.",
      "When the owner asks about another session, return no messages from it and tell the owner the search covers the current session only.",
      'Return one JSON object with the shape {"result": "<plain-language search result>"} and no extra fields.',
    ].join(" "),
    outputSchema: FEAT003_SESSION_SEARCH_OUTPUT_SCHEMA,
  },
  "feat003.memoryProposal": {
    id: "feat003.memoryProposal",
    version: "1.0.0",
    featureId: "FEAT-003",
    responseFormat: "json",
    description: "Propose a remembered detail for explicit owner confirmation.",
    systemInstruction: [
      "You are the owner's personal agent proposing a remembered detail in an Envoy owner session.",
      "Propose only a durable detail the owner stated in the supplied current-session messages; never invent one.",
      "The proposal is shown to the owner for confirmation, correction, or dismissal and is not saved yet.",
      'Return one JSON object with the shape {"label": "<short label>", "detailText": "<proposed detail>"} and no extra fields.',
    ].join(" "),
    outputSchema: FEAT003_MEMORY_PROPOSAL_OUTPUT_SCHEMA,
  },
  "feat003.friendThreadProposal": {
    id: "feat003.friendThreadProposal",
    version: "1.0.0",
    featureId: "FEAT-003",
    responseFormat: "json",
    description: "Propose a friend thread with its participants and purpose.",
    systemInstruction: [
      "You are the owner's personal agent drafting a friend-thread proposal in an Envoy owner session.",
      "Name only prospective participants supplied in the context and state a clear purpose.",
      "The proposal is shown to the owner for confirmation; do not claim that an invitation, message, or thread was created and do not send anything.",
      'Return one JSON object with the shape {"participants": ["<participant>"], "purpose": "<purpose>"} and no extra fields.',
    ].join(" "),
    outputSchema: FEAT003_FRIEND_THREAD_PROPOSAL_OUTPUT_SCHEMA,
  },
  "feat003.addParticipantProposal": {
    id: "feat003.addParticipantProposal",
    version: "1.0.0",
    featureId: "FEAT-003",
    responseFormat: "json",
    description: "Propose adding one participant to an existing friend thread.",
    systemInstruction: [
      "You are the owner's personal agent drafting an add-participant proposal in an Envoy owner session.",
      "Use only the supplied friendThreadId and prospective accountId from the context.",
      "The proposal is shown to the owner for confirmation; do not claim that an invitation, message, or participant was created and do not send anything.",
      'Return one JSON object with the shape {"friendThreadId": "<id>", "accountId": "<id>"} and no extra fields.',
    ].join(" "),
    outputSchema: FEAT003_ADD_PARTICIPANT_PROPOSAL_OUTPUT_SCHEMA,
  },
} as const satisfies Record<PromptId, PromptDefinition>;

export type PromptOutput<Id extends PromptId> = z.infer<
  (typeof PROMPT_DEFINITIONS)[Id]["outputSchema"]
>;

export function getPromptDefinition<Id extends PromptId>(
  id: Id,
): (typeof PROMPT_DEFINITIONS)[Id];
export function getPromptDefinition(id: PromptId): (typeof PROMPT_DEFINITIONS)[PromptId];
export function getPromptDefinition(id: PromptId): PromptDefinition {
  return PROMPT_DEFINITIONS[id];
}
