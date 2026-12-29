import { readFile } from "node:fs/promises";
import { isAbsolute, relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { z } from "zod";
import {
  ANCHOR_FEATURE,
  EVALUATION_FEATURE_IDS,
  NFR_ANCHORS,
  type EvaluationFeatureId,
  type NfrAnchor,
} from "./anchors.js";

/**
 * Evaluation-set manifest loading and validation.
 * Layout and ownership rules live in evaluations/AGENTS.md § Structure.
 */

export const DEFAULT_DATASETS_DIR = fileURLToPath(new URL("../datasets", import.meta.url));

const idSchema = z
  .string()
  .regex(/^[a-z0-9]+(?:-[a-z0-9]+)*$/, "Must be kebab-case letters, digits, and single hyphens.")
  .max(100, "Must be 100 characters or fewer.");

const semverSchema = z
  .string()
  .regex(/^(?:0|[1-9]\d*)\.(?:0|[1-9]\d*)\.(?:0|[1-9]\d*)$/, "Must be a semantic version (major.minor.patch).");

const manifestSetSchema = z.strictObject({
  id: idSchema,
  anchor: z.enum(NFR_ANCHORS, { error: "anchor must be NFR-020, NFR-021, or NFR-022." }),
  version: semverSchema,
  file: z
    .string()
    .min(1, "file is required.")
    .max(255, "file must be 255 characters or fewer.")
    .refine((value) => value.endsWith(".json"), "file must be a .json path relative to datasets/."),
});

const manifestSchema = z.strictObject({
  manifestVersion: z.literal(1, { error: "manifestVersion must be 1." }),
  sets: z.array(manifestSetSchema),
});

const caseEnvelopeSchema = z.looseObject({
  caseId: z
    .string({ error: "caseId is required." })
    .trim()
    .min(1, "caseId must not be empty.")
    .max(128, "caseId must be 128 characters or fewer."),
  featureId: z.enum(EVALUATION_FEATURE_IDS, {
    error: "featureId must be FEAT-003, FEAT-005, or FEAT-008.",
  }),
});

export interface EvaluationCase {
  readonly caseId: string;
  readonly featureId: EvaluationFeatureId;
  /** Full case record, including set-specific input and expected outcome fields. */
  readonly payload: Readonly<Record<string, unknown>>;
}

export interface LoadedEvaluationSet {
  readonly id: string;
  readonly anchor: NfrAnchor;
  readonly version: string;
  readonly file: string;
  readonly cases: readonly EvaluationCase[];
}

export interface LoadedManifest {
  readonly manifestVersion: 1;
  readonly sets: readonly LoadedEvaluationSet[];
}

export class ManifestValidationError extends Error {
  readonly issues: readonly string[];

  constructor(issues: readonly string[]) {
    super(`Invalid evaluation manifest:\n${issues.map((issue) => `- ${issue}`).join("\n")}`);
    this.name = "ManifestValidationError";
    this.issues = issues;
  }
}

function formatZodIssues(prefix: string, error: z.ZodError): string[] {
  return error.issues.map((issue) => {
    const path = issue.path.join(".");
    return `${prefix}${path ? `.${path}` : ""}: ${issue.message}`;
  });
}

function isWithinDirectory(root: string, candidate: string): boolean {
  const relativePath = relative(root, candidate);
  return relativePath.length > 0 && !relativePath.startsWith("..") && !isAbsolute(relativePath);
}

async function loadCaseFile(
  datasetsDir: string,
  set: z.infer<typeof manifestSetSchema>,
  issues: string[],
): Promise<readonly EvaluationCase[]> {
  const resolvedFile = resolve(datasetsDir, set.file);
  if (isAbsolute(set.file) || !isWithinDirectory(datasetsDir, resolvedFile)) {
    issues.push(`sets.${set.id}.file: path must stay inside the datasets directory.`);
    return [];
  }

  let contents: string;
  try {
    contents = await readFile(resolvedFile, "utf8");
  } catch {
    issues.push(`sets.${set.id}.file: dataset file "${set.file}" could not be read.`);
    return [];
  }

  let parsed: unknown;
  try {
    parsed = JSON.parse(contents);
  } catch {
    issues.push(`sets.${set.id}.file: dataset file "${set.file}" is not valid JSON.`);
    return [];
  }

  if (!Array.isArray(parsed)) {
    issues.push(`sets.${set.id}.file: dataset file must contain a JSON array of cases.`);
    return [];
  }
  if (parsed.length === 0) {
    issues.push(`sets.${set.id}.file: dataset file must contain at least one case.`);
    return [];
  }

  const expectedFeatureId = ANCHOR_FEATURE[set.anchor];
  const cases: EvaluationCase[] = [];
  parsed.forEach((rawCase, index) => {
    const result = caseEnvelopeSchema.safeParse(rawCase);
    if (!result.success) {
      issues.push(...formatZodIssues(`sets.${set.id}.cases[${index}]`, result.error));
      return;
    }
    if (result.data.featureId !== expectedFeatureId) {
      issues.push(
        `sets.${set.id}.cases[${index}].featureId: ${set.anchor} cases must use ${expectedFeatureId}.`,
      );
      return;
    }
    cases.push({
      caseId: result.data.caseId,
      featureId: result.data.featureId,
      payload: Object.freeze({ ...result.data }),
    });
  });
  return cases;
}

/**
 * Load `manifest.json` from a datasets directory and validate every manifest
 * entry, referenced case file, and case envelope. The manifest is either empty
 * (scaffold state, before golden datasets exist) or covers all three NFR anchors.
 */
export async function loadManifest(datasetsDir: string = DEFAULT_DATASETS_DIR): Promise<LoadedManifest> {
  const root = resolve(datasetsDir);
  const manifestPath = resolve(root, "manifest.json");

  let contents: string;
  try {
    contents = await readFile(manifestPath, "utf8");
  } catch {
    throw new ManifestValidationError([`manifest.json: file could not be read at ${manifestPath}.`]);
  }

  let parsed: unknown;
  try {
    parsed = JSON.parse(contents);
  } catch {
    throw new ManifestValidationError(["manifest.json: file is not valid JSON."]);
  }

  const manifestResult = manifestSchema.safeParse(parsed);
  if (!manifestResult.success) {
    throw new ManifestValidationError(formatZodIssues("manifest", manifestResult.error));
  }

  const issues: string[] = [];
  const seenIds = new Set<string>();
  const seenAnchors = new Set<NfrAnchor>();
  const seenFiles = new Set<string>();

  for (const set of manifestResult.data.sets) {
    if (seenIds.has(set.id)) {
      issues.push(`sets: duplicate set id "${set.id}".`);
    }
    seenIds.add(set.id);

    if (seenAnchors.has(set.anchor)) {
      issues.push(`sets: duplicate anchor "${set.anchor}".`);
    }
    seenAnchors.add(set.anchor);

    if (seenFiles.has(set.file)) {
      issues.push(`sets.${set.id}.file: file "${set.file}" is referenced more than once.`);
    }
    seenFiles.add(set.file);
  }

  if (manifestResult.data.sets.length > 0) {
    for (const anchor of NFR_ANCHORS) {
      if (!seenAnchors.has(anchor)) {
        issues.push(`sets: gate must cover ${anchor}; no evaluation set is declared for it.`);
      }
    }
  }

  const loadedSets: LoadedEvaluationSet[] = [];
  if (issues.length === 0) {
    const seenCaseIds = new Set<string>();
    for (const set of manifestResult.data.sets) {
      const cases = await loadCaseFile(root, set, issues);
      for (const evaluationCase of cases) {
        if (seenCaseIds.has(evaluationCase.caseId)) {
          issues.push(`sets.${set.id}: duplicate caseId "${evaluationCase.caseId}" across evaluation sets.`);
        }
        seenCaseIds.add(evaluationCase.caseId);
      }
      loadedSets.push({
        id: set.id,
        anchor: set.anchor,
        version: set.version,
        file: set.file,
        cases,
      });
    }
  }

  if (issues.length > 0) {
    throw new ManifestValidationError(issues);
  }

  return { manifestVersion: manifestResult.data.manifestVersion, sets: loadedSets };
}
