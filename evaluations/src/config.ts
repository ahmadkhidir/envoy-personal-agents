import { readFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import { z } from "zod";

export const DEFAULT_PINNED_CONFIG_PATH = fileURLToPath(
  new URL("../config/pinned-model.json", import.meta.url),
);

/**
 * Pinned provider, model, and decoding configuration for evaluation runs.
 * evaluations/AGENTS.md § Discipline requires provider, model version,
 * temperature, top_p, and seed to be pinned and checked against the Model
 * Gateway configuration before a run starts.
 */
const pinnedText = (label: string) =>
  z
    .string({
      error: (issue) =>
        issue.input === undefined ? `${label} is required.` : `${label} must be a string.`,
    })
    .trim()
    .min(1, `${label} must not be empty.`)
    .max(100, `${label} must be 100 characters or fewer.`);

export const pinnedConfigSchema = z.strictObject({
  provider: pinnedText("provider"),
  model: pinnedText("model"),
  modelVersion: pinnedText("modelVersion"),
  temperature: z
    .number({ error: "temperature must be a number." })
    .min(0, "temperature must be between 0 and 2.")
    .max(2, "temperature must be between 0 and 2."),
  topP: z
    .number({ error: "topP must be a number." })
    .gt(0, "topP must be greater than 0.")
    .max(1, "topP must be 1 or less."),
  seed: z
    .number({ error: "seed must be a number." })
    .int("seed must be an integer.")
    .min(0, "seed must be between 0 and 2147483647.")
    .max(2_147_483_647, "seed must be between 0 and 2147483647."),
});

export type PinnedConfig = Readonly<z.infer<typeof pinnedConfigSchema>>;

export class PinnedConfigValidationError extends Error {
  readonly issues: readonly string[];

  constructor(issues: readonly string[]) {
    super(`Invalid pinned evaluation configuration:\n${issues.map((issue) => `- ${issue}`).join("\n")}`);
    this.name = "PinnedConfigValidationError";
    this.issues = issues;
  }
}

export interface PinDifference {
  readonly field: keyof PinnedConfig;
  readonly pinned: string | number;
  readonly gateway: string | number;
}

export class PinnedConfigMismatchError extends Error {
  readonly differences: readonly PinDifference[];

  constructor(differences: readonly PinDifference[]) {
    super(
      `Refusing to run: evaluation pins differ from the Model Gateway configuration:\n${differences
        .map((difference) => `- ${difference.field}: pinned ${String(difference.pinned)}, gateway ${String(difference.gateway)}`)
        .join("\n")}`,
    );
    this.name = "PinnedConfigMismatchError";
    this.differences = differences;
  }
}

/** Parse and freeze a pinned configuration object; unknown fields are rejected. */
export function parsePinnedConfig(raw: unknown): PinnedConfig {
  const result = pinnedConfigSchema.safeParse(raw);
  if (!result.success) {
    const issues = result.error.issues.map((issue) => {
      const path = issue.path.join(".") || "config";
      return `${path}: ${issue.message}`;
    });
    throw new PinnedConfigValidationError(issues);
  }
  return Object.freeze(result.data);
}

/** Read and validate a pinned configuration JSON artifact. No fallback is applied. */
export async function loadPinnedConfig(filePath: string): Promise<PinnedConfig> {
  let contents: string;
  try {
    contents = await readFile(filePath, "utf8");
  } catch {
    throw new PinnedConfigValidationError([`${filePath}: unable to read pinned configuration file.`]);
  }

  let parsed: unknown;
  try {
    parsed = JSON.parse(contents);
  } catch {
    throw new PinnedConfigValidationError([`${filePath}: file is not valid JSON.`]);
  }

  return parsePinnedConfig(parsed);
}

const PIN_FIELDS: readonly (keyof PinnedConfig)[] = [
  "provider",
  "model",
  "modelVersion",
  "temperature",
  "topP",
  "seed",
];

/**
 * Compare the evaluation run pin with the Model Gateway pin field by field.
 * Throws when any pin differs so no unpinned substitute model can run.
 */
export function assertPinnedConfigMatchesGateway(
  pinned: PinnedConfig,
  gateway: PinnedConfig,
): void {
  const differences: PinDifference[] = [];
  for (const field of PIN_FIELDS) {
    if (pinned[field] !== gateway[field]) {
      differences.push({ field, pinned: pinned[field], gateway: gateway[field] });
    }
  }
  if (differences.length > 0) {
    throw new PinnedConfigMismatchError(differences);
  }
}
