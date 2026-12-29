import { z } from "zod";

/**
 * Runtime environment validated at Core Service boot.
 * `src/config` is the only module allowed to read `process.env` (services/core/AGENTS.md).
 */
export const nodeEnvironmentSchema = z.enum(["development", "test", "production"], {
  error: (issue) =>
    issue.input === undefined
      ? "Required environment variable is not set."
      : "Must be development, test, or production.",
});

export const logLevelSchema = z.enum(["debug", "info", "warn", "error"], {
  error: (issue) =>
    issue.input === undefined
      ? "Required environment variable is not set."
      : "Must be debug, info, warn, or error.",
});

const requiredString = () =>
  z.string({
    error: (issue) =>
      issue.input === undefined ? "Required environment variable is not set." : "Must be a string.",
  });

const hostSchema = requiredString()
  .trim()
  .min(1, "Required environment variable is not set.")
  .max(255, "Must be 255 characters or fewer.");

const portSchema = requiredString()
  .trim()
  .min(1, "Required environment variable is not set.")
  .regex(/^\d+$/, "Must be an integer between 1 and 65535.")
  .transform((value) => Number.parseInt(value, 10))
  .pipe(z.number().int().min(1).max(65535, "Must be an integer between 1 and 65535."));

const databaseUrlSchema = requiredString()
  .trim()
  .min(1, "Required environment variable is not set.")
  .superRefine((value, context) => {
    let parsed: URL;
    try {
      parsed = new URL(value);
    } catch {
      context.addIssue({
        code: z.ZodIssueCode.custom,
        message: "Must be a valid PostgreSQL connection URL.",
      });
      return;
    }

    if (parsed.protocol !== "postgresql:" && parsed.protocol !== "postgres:") {
      context.addIssue({
        code: z.ZodIssueCode.custom,
        message: "Must use the postgresql:// or postgres:// protocol.",
      });
    }
    if (parsed.hostname.length === 0) {
      context.addIssue({
        code: z.ZodIssueCode.custom,
        message: "Must include a database host.",
      });
    }
  });

const environmentSchema = z.object({
  NODE_ENV: nodeEnvironmentSchema,
  HOST: hostSchema,
  PORT: portSchema,
  LOG_LEVEL: logLevelSchema,
  DATABASE_URL: databaseUrlSchema,
});

export type NodeEnvironment = z.infer<typeof nodeEnvironmentSchema>;
export type LogLevel = z.infer<typeof logLevelSchema>;

export interface AppConfig {
  readonly nodeEnv: NodeEnvironment;
  readonly host: string;
  readonly port: number;
  readonly logLevel: LogLevel;
  readonly databaseUrl: string;
}

/** Thrown when required Core Service configuration is absent or malformed. */
export class ConfigError extends Error {
  readonly issues: readonly string[];

  constructor(issues: readonly string[]) {
    super(`Invalid Core Service configuration:\n${issues.map((issue) => `- ${issue}`).join("\n")}`);
    this.name = "ConfigError";
    this.issues = issues;
  }
}

/**
 * Parse and validate environment configuration.
 *
 * Every input is required; failure includes only variable names and validation
 * rules so connection strings and credentials never reach logs or stderr.
 */
export function loadConfig(env: NodeJS.ProcessEnv = process.env): AppConfig {
  const result = environmentSchema.safeParse(env);

  if (!result.success) {
    const issues = result.error.issues.map((issue) => {
      const variable = issue.path.join(".") || "environment";
      return `${variable}: ${issue.message}`;
    });
    throw new ConfigError(issues);
  }

  return Object.freeze({
    nodeEnv: result.data.NODE_ENV,
    host: result.data.HOST,
    port: result.data.PORT,
    logLevel: result.data.LOG_LEVEL,
    databaseUrl: result.data.DATABASE_URL,
  });
}
