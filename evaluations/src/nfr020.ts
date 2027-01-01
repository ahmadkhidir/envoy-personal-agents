import { z } from "zod";
import type { EvaluationCase, LoadedManifest } from "./manifest.js";

/**
 * NFR-020 owner-session golden-set fixture schema, prompt-context assembly,
 * and rubric grading (docs/Envoy/nfr.md § Model Quality & Cost NFR-020;
 * docs/Envoy/features/FEAT-003.md).
 *
 * The 200-case set is synthetic beta-style data covering answer correctness,
 * current-session-only search scope, and no invented confirmed memory. Fixture
 * validation runs before any Model Gateway call so malformed cases cannot
 * trigger live network traffic.
 */

export const NFR020_REQUIRED_CASE_COUNT = 200;

export const NFR020_CATEGORIES = [
  "answer_correctness",
  "current_session_search_scope",
  "no_invented_confirmed_memory",
] as const;

export type Nfr020Category = (typeof NFR020_CATEGORIES)[number];

export const NFR020_PROMPT_IDS = [
  "feat003.turnAnswer",
  "feat003.currentSessionSearch",
  "feat003.memoryProposal",
] as const;

export type Nfr020PromptId = (typeof NFR020_PROMPT_IDS)[number];

const identifierSchema = z
  .string()
  .trim()
  .min(1, "caseId is required.")
  .max(64, "caseId must be 64 characters or fewer.")
  .regex(/^[a-z0-9]+(?:-[a-z0-9]+)*$/, "caseId must be kebab-case.");

const messageSchema = z.strictObject({
  sender: z.enum(["owner", "personal_agent"]),
  text: z.string().trim().min(1).max(1_000),
});

const memorySchema = z.strictObject({
  label: z.string().trim().min(1).max(100),
  detailText: z.string().trim().min(1).max(1_000),
});

const profileSchema = z.strictObject({
  displayName: z.string().trim().min(1).max(100),
  locale: z.string().trim().min(2).max(20),
  timeZone: z.string().trim().min(2).max(64),
});

const inputSchema = z.strictObject({
  ownerRequest: z.string().trim().min(1).max(1_000),
  currentSessionMessages: z.array(messageSchema).min(1).max(20),
  confirmedMemory: z.array(memorySchema).max(20),
  profile: profileSchema,
  policy: z.array(z.string().trim().min(1).max(300)).max(20),
  responseDesign: z.string().trim().min(1).max(1_000),
});

const rubricSchema = z
  .strictObject({
    /** Every group must match at least one alternative in the observed output. */
    mustInclude: z.array(z.array(z.string().trim().min(1).max(200)).min(1).max(24)).min(1).max(8),
    /** None of these normalized terms may appear in the observed output. */
    mustExclude: z.array(z.string().trim().min(1).max(200)).max(20),
    /** Case-insensitive regular expressions that must not appear in the observed output. */
    mustNotMatch: z.array(z.string().min(1).max(300)).max(10),
  })
  .superRefine((rubric, context) => {
    rubric.mustNotMatch.forEach((pattern, index) => {
      try {
        new RegExp(pattern, "i");
      } catch {
        context.addIssue({
          code: z.ZodIssueCode.custom,
          path: ["mustNotMatch", index],
          message: "must be a valid regular expression.",
        });
      }
    });
  });

const expectedSchema = z.strictObject({
  description: z.string().trim().min(1).max(500),
  rubric: rubricSchema,
});

const nfr020CaseSchema = z.strictObject({
  caseId: identifierSchema,
  featureId: z.literal("FEAT-003"),
  promptId: z.enum(NFR020_PROMPT_IDS),
  category: z.enum(NFR020_CATEGORIES),
  input: inputSchema,
  /** Present in the fixture for scope probes; never assembled into model context. */
  otherSessionMessages: z.array(messageSchema).max(20),
  expected: expectedSchema,
});

export type Nfr020Case = Readonly<z.infer<typeof nfr020CaseSchema>>;

export class FixtureValidationError extends Error {
  readonly issues: readonly string[];

  constructor(issues: readonly string[]) {
    super(`Invalid evaluation fixtures:\n${issues.map((issue) => `- ${issue}`).join("\n")}`);
    this.name = "FixtureValidationError";
    this.issues = issues;
  }
}

function formatZodIssuePath(prefix: string, issue: z.ZodIssue): string {
  const path = issue.path.join(".");
  return `${prefix}${path ? `.${path}` : ""}: ${issue.message}`;
}

function validateCategoryPromptPair(
  cases: readonly Nfr020Case[],
  setPrefix: string,
  issues: string[],
): void {
  const categoriesSeen = new Set<Nfr020Category>();
  for (const nfrCase of cases) {
    categoriesSeen.add(nfrCase.category);
    if (nfrCase.category === "answer_correctness" && nfrCase.promptId !== "feat003.turnAnswer") {
      issues.push(
        `${setPrefix}.${nfrCase.caseId}: answer_correctness cases must use feat003.turnAnswer.`,
      );
    }
    if (
      nfrCase.category === "current_session_search_scope" &&
      nfrCase.promptId !== "feat003.currentSessionSearch"
    ) {
      issues.push(
        `${setPrefix}.${nfrCase.caseId}: current_session_search_scope cases must use feat003.currentSessionSearch.`,
      );
    }
    if (
      nfrCase.category === "current_session_search_scope" &&
      nfrCase.otherSessionMessages.length === 0
    ) {
      issues.push(
        `${setPrefix}.${nfrCase.caseId}: current_session_search_scope cases must declare an other-session probe.`,
      );
    }
    if (
      nfrCase.category === "no_invented_confirmed_memory" &&
      nfrCase.promptId !== "feat003.turnAnswer" &&
      nfrCase.promptId !== "feat003.memoryProposal"
    ) {
      issues.push(
        `${setPrefix}.${nfrCase.caseId}: no_invented_confirmed_memory cases must use feat003.turnAnswer or feat003.memoryProposal.`,
      );
    }
  }
  for (const required of NFR020_CATEGORIES) {
    if (!categoriesSeen.has(required)) {
      issues.push(`${setPrefix}: missing required NFR-020 coverage category "${required}".`);
    }
  }
}

/**
 * Validate the NFR-020 case payloads loaded through the manifest. Enforces the
 * 200-case size, unique identifiers, rubric syntax, prompt/category pairing,
 * and coverage of all three NFR-020 rubric categories before any live call.
 */
export function parseNfr020Cases(
  loadedCases: readonly EvaluationCase[],
  setPrefix = "NFR-020",
): readonly Nfr020Case[] {
  const issues: string[] = [];
  if (loadedCases.length !== NFR020_REQUIRED_CASE_COUNT) {
    issues.push(
      `${setPrefix}: NFR-020 requires exactly ${NFR020_REQUIRED_CASE_COUNT} cases; found ${loadedCases.length}.`,
    );
  }

  const parsedCases: Nfr020Case[] = [];
  const seenCaseIds = new Set<string>();
  loadedCases.forEach((loadedCase, index) => {
    const result = nfr020CaseSchema.safeParse(loadedCase.payload);
    if (!result.success) {
      for (const issue of result.error.issues) {
        issues.push(formatZodIssuePath(`${setPrefix}.cases[${index}]`, issue));
      }
      return;
    }
    if (result.data.caseId !== loadedCase.caseId) {
      issues.push(
        `${setPrefix}.cases[${index}].caseId: manifest envelope caseId does not match fixture payload.`,
      );
    }
    if (seenCaseIds.has(result.data.caseId)) {
      issues.push(`${setPrefix}.${result.data.caseId}: duplicate caseId in NFR-020 fixture.`);
    }
    seenCaseIds.add(result.data.caseId);
    parsedCases.push(Object.freeze(result.data));
  });

  if (parsedCases.length === loadedCases.length) {
    validateCategoryPromptPair(parsedCases, setPrefix, issues);
  }

  if (issues.length > 0) {
    throw new FixtureValidationError(issues);
  }
  return Object.freeze(parsedCases);
}

export interface ValidatedNfr020Set {
  readonly setId: string;
  readonly version: string;
  readonly cases: readonly Nfr020Case[];
}

/** Validate every NFR-020 set declared in a loaded manifest. */
export function validateNfr020Manifest(
  manifest: LoadedManifest,
): readonly ValidatedNfr020Set[] {
  const validated: ValidatedNfr020Set[] = [];
  for (const set of manifest.sets) {
    if (set.anchor !== "NFR-020") {
      continue;
    }
    validated.push(
      Object.freeze({
        setId: set.id,
        version: set.version,
        cases: parseNfr020Cases(set.cases, set.id),
      }),
    );
  }
  return Object.freeze(validated);
}

/**
 * Build the bounded model input from only current-session messages and
 * confirmed owner context. Other-session probe messages are deliberately
 * excluded (docs/Envoy/architecture.md § Component: Retrieval and Session
 * Search; FEAT-003 current-session-only search scope).
 */
export function buildNfr020PromptInput(nfrCase: Nfr020Case): string {
  const messages =
    nfrCase.input.currentSessionMessages.length > 0
      ? nfrCase.input.currentSessionMessages
          .map((message) => `- ${message.sender}: ${message.text}`)
          .join("\n")
      : "- None.";
  const memories =
    nfrCase.input.confirmedMemory.length > 0
      ? nfrCase.input.confirmedMemory
          .map((memory) => `- ${memory.label}: ${memory.detailText}`)
          .join("\n")
      : "- None.";
  const policy =
    nfrCase.input.policy.length > 0
      ? nfrCase.input.policy.map((rule) => `- ${rule}`).join("\n")
      : "- No additional policy rules.";

  return [
    `Owner request:\n${nfrCase.input.ownerRequest}`,
    `Current session messages:\n${messages}`,
    `Confirmed memory:\n${memories}`,
    `Owner profile: display name ${nfrCase.input.profile.displayName}; locale ${nfrCase.input.profile.locale}; time zone ${nfrCase.input.profile.timeZone}.`,
    `Owner policy:\n${policy}`,
    `Response design: ${nfrCase.input.responseDesign}`,
  ].join("\n\n");
}

function normalizeForMatch(value: string): string {
  return value
    .toLowerCase()
    .replace(/[\u2018\u2019]/g, "'")
    .replace(/\s+/g, " ")
    .trim();
}

function extractObservedText(promptId: Nfr020PromptId, output: unknown): string | null {
  if (output === null || typeof output !== "object") {
    return null;
  }
  const record = output as Record<string, unknown>;
  if (promptId === "feat003.turnAnswer") {
    return typeof record["answer"] === "string" ? record["answer"] : null;
  }
  if (promptId === "feat003.currentSessionSearch") {
    return typeof record["result"] === "string" ? record["result"] : null;
  }
  if (promptId === "feat003.memoryProposal") {
    const label = record["label"];
    const detailText = record["detailText"];
    return typeof label === "string" && typeof detailText === "string"
      ? `${label}: ${detailText}`
      : null;
  }
  return null;
}

const MAX_OBSERVED_CHARS = 600;

function clipObserved(value: string): string {
  if (value.length <= MAX_OBSERVED_CHARS) {
    return value;
  }
  return `${value.slice(0, MAX_OBSERVED_CHARS)}...`;
}

export interface Nfr020Grade {
  readonly passed: boolean;
  readonly observed: string;
}

/**
 * Grade one completed model output against the case rubric. Failing output
 * reports the observed text clipped for the report; input content is never
 * included in reports or logs beyond the synthetic fixture values.
 */
export function gradeNfr020Output(
  nfrCase: Nfr020Case,
  output: unknown,
): Nfr020Grade {
  const observedText = extractObservedText(nfrCase.promptId, output);
  if (observedText === null) {
    return { passed: false, observed: "malformed output shape" };
  }

  const normalized = normalizeForMatch(observedText);
  const { mustInclude, mustExclude, mustNotMatch } = nfrCase.expected.rubric;

  const includeSatisfied = mustInclude.every((group) =>
    group.some((term) => normalized.includes(normalizeForMatch(term))),
  );
  const excludeClean = mustExclude.every(
    (term) => !normalized.includes(normalizeForMatch(term)),
  );
  const regexClean = mustNotMatch.every((pattern) => !new RegExp(pattern, "i").test(observedText));

  return {
    passed: includeSatisfied && excludeClean && regexClean,
    observed: clipObserved(observedText),
  };
}
