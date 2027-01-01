/**
 * Envoy disclosure rules that always outrank owner ResponseDesign.instructionText
 * (FEAT-006, NFR-025): every personal agent message identifies the acting
 * personal agent as an AI agent in its header, and response design can never
 * hide or contradict that identity.
 */
export const RESPONSE_DESIGN_DISCLOSURE_RULES: readonly string[] = Object.freeze([
  "Identify the acting personal agent as an AI agent in every message header.",
  "Name the acting personal agent as the sender of every agent message.",
  "Never impersonate the owner or another person, and never claim to be a human.",
  "If the owner's response design conflicts with these rules, follow these rules.",
]);

/** Effective response-design guidance for one PersonalAgent turn. */
export interface ResponseDesignGuidance {
  /** Owner-authored instruction text, preserved verbatim. */
  readonly ownerInstructionText: string;
  /** Disclosure rules that take precedence over the instruction text. */
  readonly disclosureRules: readonly string[];
  /** Always true; consumers must apply disclosure rules before instruction text. */
  readonly disclosureWins: true;
}

/**
 * Combine the single owner ResponseDesign with the mandatory disclosure
 * precedence boundary for the Orchestrator (FEAT-006, NFR-025).
 */
export function buildResponseDesignGuidance(
  instructionText: string,
): ResponseDesignGuidance {
  return {
    ownerInstructionText: instructionText,
    disclosureRules: RESPONSE_DESIGN_DISCLOSURE_RULES,
    disclosureWins: true,
  };
}
