import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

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

const requiredProviderString = (maxLength: number) =>
  requiredString()
    .trim()
    .min(1, "Required environment variable is not set.")
    .max(maxLength, `Must be ${maxLength} characters or fewer.`);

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

const EMAIL_ADDRESS_PATTERN = /^[^\s@<>]+@[^\s@<>]+\.[^\s@<>]+$/;

function isValidMailbox(value: string): boolean {
  if (/[\r\n]/.test(value)) {
    return false;
  }

  const angleEnd = value.lastIndexOf(">");
  if (angleEnd !== -1) {
    const angleStart = value.lastIndexOf("<", angleEnd);
    if (angleStart === -1 || angleEnd !== value.length - 1) {
      return false;
    }
    const address = value.slice(angleStart + 1, angleEnd).trim();
    return EMAIL_ADDRESS_PATTERN.test(address);
  }

  return EMAIL_ADDRESS_PATTERN.test(value);
}

const mailboxSchema = requiredProviderString(320).superRefine((value, context) => {
  if (!isValidMailbox(value)) {
    context.addIssue({
      code: z.ZodIssueCode.custom,
      message: "Must be a valid email address.",
    });
  }
});

const singleLineSecretSchema = (maxLength: number) =>
  requiredProviderString(maxLength).refine(
    (value) => !/[\r\n\0]/.test(value),
    "Must be a single-line value without control characters.",
  );

const firebaseProjectIdSchema = requiredProviderString(128).regex(
  /^[A-Za-z0-9._-]+$/,
  "Must contain only letters, digits, dots, underscores, or hyphens.",
);

const privateKeySchema = requiredProviderString(16_384).transform((value) =>
  value.replace(/\\n/g, "\n"),
);

/**
 * Validated Email Delivery Service settings (ADR-003 current binding: Resend Free).
 * The API key is only ever carried on the Resend HTTP client, never logged.
 */
export const emailDeliveryConfigSchema = z
  .object({
    provider: z.literal("resend"),
    apiKey: singleLineSecretSchema(512),
    fromAddress: mailboxSchema,
  })
  .strict();

/** Validated Authentication Service verifier settings (ADR-003 current binding: Firebase Admin). */
export const authenticationServiceConfigSchema = z
  .object({
    provider: z.literal("firebase"),
    projectId: firebaseProjectIdSchema,
    clientEmail: mailboxSchema,
    privateKey: privateKeySchema,
  })
  .strict();

/** Validated Push Notification Service settings (ADR-003 current binding: Firebase Cloud Messaging). */
export const pushNotificationConfigSchema = z
  .object({
    provider: z.literal("fcm"),
    projectId: firebaseProjectIdSchema,
    clientEmail: mailboxSchema,
    privateKey: privateKeySchema,
  })
  .strict();

export type EmailDeliveryConfig = z.infer<typeof emailDeliveryConfigSchema>;
export type AuthenticationServiceConfig = z.infer<typeof authenticationServiceConfigSchema>;
export type PushNotificationConfig = z.infer<typeof pushNotificationConfigSchema>;

/**
 * Pinned foundation-model configuration shared with the Evaluation Harness
 * (`evaluations/config/pinned-model.json`, read-only pin). The Model Gateway
 * refuses to boot with a missing or mismatched pin (architecture.md
 * § Cross-Cutting Concerns model governance, NFR-020–NFR-022).
 */
export const DEFAULT_PINNED_MODEL_PATH = fileURLToPath(
  new URL("../../../../evaluations/config/pinned-model.json", import.meta.url),
);

const pinnedTextSchema = requiredProviderString(100);

export const pinnedModelConfigSchema = z
  .object({
    provider: pinnedTextSchema,
    model: pinnedTextSchema,
    modelVersion: pinnedTextSchema,
    temperature: z.number().finite().min(0).max(2),
    topP: z.number().finite().gt(0).max(1),
    seed: z.number().int().min(0).max(2_147_483_647),
  })
  .strict();

export type PinnedModelConfig = Readonly<z.infer<typeof pinnedModelConfigSchema>>;

export const DEFAULT_MODEL_GATEWAY_TIMEOUT_MS = 10_000;
export const DEFAULT_MODEL_GATEWAY_MAX_RETRIES = 2;
export const DEFAULT_MODEL_GATEWAY_MAX_CONTEXT_CHARS = 32_000;

const modelGatewayEndpointSchema = requiredProviderString(2_048).superRefine(
  (value, context) => {
    let parsed: URL;
    try {
      parsed = new URL(value);
    } catch {
      context.addIssue({
        code: z.ZodIssueCode.custom,
        message: "Must be a valid HTTP or HTTPS URL.",
      });
      return;
    }
    if (parsed.protocol !== "https:" && parsed.protocol !== "http:") {
      context.addIssue({
        code: z.ZodIssueCode.custom,
        message: "Must use the https:// or http:// protocol.",
      });
    }
  },
);

/**
 * Validated Model Gateway settings. Provider, model, version, temperature,
 * top_p, and seed are checked against the pinned model configuration so no
 * unpinned substitute model can serve production traffic.
 */
export const modelGatewayConfigSchema = z
  .object({
    provider: pinnedTextSchema,
    model: pinnedTextSchema,
    modelVersion: pinnedTextSchema,
    temperature: z.number().finite().min(0).max(2),
    topP: z.number().finite().gt(0).max(1),
    seed: z.number().int().min(0).max(2_147_483_647),
    apiEndpoint: modelGatewayEndpointSchema,
    apiKey: singleLineSecretSchema(512),
    timeoutMs: z.number().int().min(100).max(120_000),
    maxRetries: z.number().int().min(0).max(5),
    maxContextChars: z.number().int().min(256).max(1_000_000),
  })
  .strict();

export type ModelGatewayConfig = Readonly<z.infer<typeof modelGatewayConfigSchema>>;

const MODEL_GATEWAY_ENV_KEYS = [
  "MODEL_GATEWAY_PROVIDER",
  "MODEL_GATEWAY_MODEL",
  "MODEL_GATEWAY_MODEL_VERSION",
  "MODEL_GATEWAY_TEMPERATURE",
  "MODEL_GATEWAY_TOP_P",
  "MODEL_GATEWAY_SEED",
  "MODEL_GATEWAY_API_ENDPOINT",
  "MODEL_GATEWAY_API_KEY",
  "MODEL_GATEWAY_TIMEOUT_MS",
  "MODEL_GATEWAY_MAX_RETRIES",
  "MODEL_GATEWAY_MAX_CONTEXT_CHARS",
] as const;

const MODEL_GATEWAY_VARIABLE_FOR_FIELD: Readonly<Record<string, string>> = {
  provider: "MODEL_GATEWAY_PROVIDER",
  model: "MODEL_GATEWAY_MODEL",
  modelVersion: "MODEL_GATEWAY_MODEL_VERSION",
  temperature: "MODEL_GATEWAY_TEMPERATURE",
  topP: "MODEL_GATEWAY_TOP_P",
  seed: "MODEL_GATEWAY_SEED",
  apiEndpoint: "MODEL_GATEWAY_API_ENDPOINT",
  apiKey: "MODEL_GATEWAY_API_KEY",
  timeoutMs: "MODEL_GATEWAY_TIMEOUT_MS",
  maxRetries: "MODEL_GATEWAY_MAX_RETRIES",
  maxContextChars: "MODEL_GATEWAY_MAX_CONTEXT_CHARS",
};

function numberEnvString(
  min: number,
  max: number,
  options: { readonly integer: boolean; readonly exclusiveMin?: boolean },
) {
  const decimalPattern = /^-?(?:\d+\.?\d*|\.\d+)$/;
  const integerPattern = /^-?\d+$/;
  return requiredString()
    .trim()
    .min(1, "Required environment variable is not set.")
    .superRefine((value, context) => {
      if (!(options.integer ? integerPattern : decimalPattern).test(value)) {
        context.addIssue({
          code: z.ZodIssueCode.custom,
          message: options.integer ? "Must be a whole number." : "Must be a number.",
        });
        return;
      }
      const parsed = Number(value);
      if (!Number.isFinite(parsed)) {
        context.addIssue({ code: z.ZodIssueCode.custom, message: "Must be a finite number." });
        return;
      }
      if (options.exclusiveMin === true) {
        if (!(parsed > min)) {
          context.addIssue({
            code: z.ZodIssueCode.custom,
            message: `Must be greater than ${min}.`,
          });
        }
      } else if (parsed < min) {
        context.addIssue({
          code: z.ZodIssueCode.custom,
          message: `Must be at least ${min}.`,
        });
      }
      if (parsed > max) {
        context.addIssue({
          code: z.ZodIssueCode.custom,
          message: `Must be at most ${max}.`,
        });
      }
    })
    .transform((value) => Number(value));
}

function optionalIntegerEnv(
  defaultValue: number,
  min: number,
  max: number,
) {
  return z.preprocess(
    (value) => (value === undefined ? String(defaultValue) : value),
    numberEnvString(min, max, { integer: true }),
  );
}

const modelGatewayEnvSchema = z
  .object({
    MODEL_GATEWAY_PROVIDER: pinnedTextSchema,
    MODEL_GATEWAY_MODEL: pinnedTextSchema,
    MODEL_GATEWAY_MODEL_VERSION: pinnedTextSchema,
    MODEL_GATEWAY_TEMPERATURE: numberEnvString(0, 2, { integer: false }),
    MODEL_GATEWAY_TOP_P: numberEnvString(0, 1, { integer: false, exclusiveMin: true }),
    MODEL_GATEWAY_SEED: numberEnvString(0, 2_147_483_647, { integer: true }),
    MODEL_GATEWAY_API_ENDPOINT: modelGatewayEndpointSchema,
    MODEL_GATEWAY_API_KEY: singleLineSecretSchema(512),
    MODEL_GATEWAY_TIMEOUT_MS: optionalIntegerEnv(
      DEFAULT_MODEL_GATEWAY_TIMEOUT_MS,
      100,
      120_000,
    ),
    MODEL_GATEWAY_MAX_RETRIES: optionalIntegerEnv(DEFAULT_MODEL_GATEWAY_MAX_RETRIES, 0, 5),
    MODEL_GATEWAY_MAX_CONTEXT_CHARS: optionalIntegerEnv(
      DEFAULT_MODEL_GATEWAY_MAX_CONTEXT_CHARS,
      256,
      1_000_000,
    ),
  })
  .transform(
    (env): ModelGatewayConfig => ({
      provider: env.MODEL_GATEWAY_PROVIDER,
      model: env.MODEL_GATEWAY_MODEL,
      modelVersion: env.MODEL_GATEWAY_MODEL_VERSION,
      temperature: env.MODEL_GATEWAY_TEMPERATURE,
      topP: env.MODEL_GATEWAY_TOP_P,
      seed: env.MODEL_GATEWAY_SEED,
      apiEndpoint: env.MODEL_GATEWAY_API_ENDPOINT,
      apiKey: env.MODEL_GATEWAY_API_KEY,
      timeoutMs: env.MODEL_GATEWAY_TIMEOUT_MS,
      maxRetries: env.MODEL_GATEWAY_MAX_RETRIES,
      maxContextChars: env.MODEL_GATEWAY_MAX_CONTEXT_CHARS,
    }),
  );

/**
 * Load and validate the read-only pinned model configuration. Missing or
 * malformed pins fail closed without echoing file contents.
 */
export function loadPinnedModelConfig(
  filePath: string = DEFAULT_PINNED_MODEL_PATH,
): PinnedModelConfig {
  let contents: string;
  try {
    contents = readFileSync(filePath, "utf8");
  } catch {
    throw new ConfigError([
      "PINNED_MODEL_CONFIGURATION: Unable to read the pinned model configuration.",
    ]);
  }

  let parsed: unknown;
  try {
    parsed = JSON.parse(contents);
  } catch {
    throw new ConfigError(["PINNED_MODEL_CONFIGURATION: Pinned model configuration is not valid JSON."]);
  }

  const result = pinnedModelConfigSchema.safeParse(parsed);
  if (!result.success) {
    throw new ConfigError(
      result.error.issues.map((issue) => {
        const field = issue.path.join(".") || "configuration";
        return `PINNED_MODEL_CONFIGURATION.${field}: ${issue.message}`;
      }),
    );
  }
  return Object.freeze(result.data);
}

function pinnedMismatchIssues(
  config: Pick<
    ModelGatewayConfig,
    "provider" | "model" | "modelVersion" | "temperature" | "topP" | "seed"
  >,
  pinned: PinnedModelConfig,
): string[] {
  const fields = ["provider", "model", "modelVersion", "temperature", "topP", "seed"] as const;
  const issues: string[] = [];
  for (const field of fields) {
    if (config[field] !== pinned[field]) {
      const variable = MODEL_GATEWAY_VARIABLE_FOR_FIELD[field] ?? field;
      issues.push(`${variable}: Must match the pinned model configuration.`);
    }
  }
  return issues;
}

/**
 * Validate a programmatic Model Gateway configuration object against the
 * pinned model configuration. Errors name environment variables or fields only.
 */
export function validateModelGatewayConfig(
  input: unknown,
  pinned: PinnedModelConfig = loadPinnedModelConfig(),
): ModelGatewayConfig {
  const result = modelGatewayConfigSchema.safeParse(input);
  if (!result.success) {
    throw new ConfigError(
      formatSchemaIssues(result.error, MODEL_GATEWAY_VARIABLE_FOR_FIELD),
    );
  }

  const mismatchIssues = pinnedMismatchIssues(result.data, pinned);
  if (mismatchIssues.length > 0) {
    throw new ConfigError(mismatchIssues);
  }
  return Object.freeze(result.data);
}

/** Provider settings present in the runtime environment, grouped by external service. */
export interface ProviderConfig {
  readonly emailDelivery?: EmailDeliveryConfig;
  readonly authenticationService?: AuthenticationServiceConfig;
  readonly pushNotification?: PushNotificationConfig;
  readonly modelGateway?: ModelGatewayConfig;
}

/** All provider settings required by adapters that need every external service binding. */
export interface RequiredProviderConfig {
  readonly emailDelivery: EmailDeliveryConfig;
  readonly authenticationService: AuthenticationServiceConfig;
  readonly pushNotification: PushNotificationConfig;
}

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
  readonly providers?: ProviderConfig;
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

const EMAIL_DELIVERY_ENV_KEYS = ["RESEND_API_KEY", "EMAIL_FROM_ADDRESS", "EMAIL_FROM"] as const;
const AUTHENTICATION_ENV_KEYS = [
  "FIREBASE_PROJECT_ID",
  "FIREBASE_CLIENT_EMAIL",
  "FIREBASE_PRIVATE_KEY",
] as const;
const PUSH_NOTIFICATION_ENV_KEYS = [
  "FCM_PROJECT_ID",
  "FCM_CLIENT_EMAIL",
  "FCM_PRIVATE_KEY",
] as const;

function hasAnyEnvironmentValue(env: NodeJS.ProcessEnv, keys: readonly string[]): boolean {
  return keys.some((key) => env[key] !== undefined);
}

function formatSchemaIssues(
  error: z.ZodError,
  variables: Readonly<Record<string, string>>,
): string[] {
  return error.issues.map((issue) => {
    const path = issue.path.join(".") || "configuration";
    const variable = variables[path] ?? path;
    return `${variable}: ${issue.message}`;
  });
}

function parseWithIssues<T>(
  schema: z.ZodType<T>,
  input: unknown,
  variables: Readonly<Record<string, string>>,
): T {
  const result = schema.safeParse(input);
  if (!result.success) {
    throw new ConfigError(formatSchemaIssues(result.error, variables));
  }
  return result.data;
}

/**
 * Validate an Email Delivery provider configuration object. Used by adapter
 * construction so missing credentials fail closed even when a caller bypasses
 * the environment loader.
 */
export function validateEmailDeliveryConfig(input: unknown): EmailDeliveryConfig {
  const config = parseWithIssues(emailDeliveryConfigSchema, input, {
    provider: "EMAIL_DELIVERY_PROVIDER",
    apiKey: "RESEND_API_KEY",
    fromAddress: "EMAIL_FROM_ADDRESS",
  });
  return Object.freeze(config);
}

/** Validate an Authentication Service verifier configuration object. */
export function validateAuthenticationServiceConfig(input: unknown): AuthenticationServiceConfig {
  const config = parseWithIssues(authenticationServiceConfigSchema, input, {
    provider: "AUTHENTICATION_SERVICE_PROVIDER",
    projectId: "FIREBASE_PROJECT_ID",
    clientEmail: "FIREBASE_CLIENT_EMAIL",
    privateKey: "FIREBASE_PRIVATE_KEY",
  });
  return Object.freeze(config);
}

/** Validate a Push Notification Service configuration object. */
export function validatePushNotificationConfig(input: unknown): PushNotificationConfig {
  const config = parseWithIssues(pushNotificationConfigSchema, input, {
    provider: "PUSH_NOTIFICATION_PROVIDER",
    projectId: "FCM_PROJECT_ID",
    clientEmail: "FCM_CLIENT_EMAIL",
    privateKey: "FCM_PRIVATE_KEY",
  });
  return Object.freeze(config);
}

function readEmailDeliveryConfig(env: NodeJS.ProcessEnv): EmailDeliveryConfig {
  const fromVariable =
    env["EMAIL_FROM_ADDRESS"] !== undefined
      ? "EMAIL_FROM_ADDRESS"
      : env["EMAIL_FROM"] !== undefined
        ? "EMAIL_FROM"
        : "EMAIL_FROM_ADDRESS";

  const result = emailDeliveryConfigSchema.safeParse({
    provider: "resend",
    apiKey: env["RESEND_API_KEY"],
    fromAddress: env["EMAIL_FROM_ADDRESS"] ?? env["EMAIL_FROM"],
  });

  if (!result.success) {
    throw new ConfigError(
      formatSchemaIssues(result.error, {
        provider: "EMAIL_DELIVERY_PROVIDER",
        apiKey: "RESEND_API_KEY",
        fromAddress: fromVariable,
      }),
    );
  }
  return Object.freeze(result.data);
}

function readAuthenticationServiceConfig(env: NodeJS.ProcessEnv): AuthenticationServiceConfig {
  const result = authenticationServiceConfigSchema.safeParse({
    provider: "firebase",
    projectId: env["FIREBASE_PROJECT_ID"],
    clientEmail: env["FIREBASE_CLIENT_EMAIL"],
    privateKey: env["FIREBASE_PRIVATE_KEY"],
  });

  if (!result.success) {
    throw new ConfigError(
      formatSchemaIssues(result.error, {
        provider: "AUTHENTICATION_SERVICE_PROVIDER",
        projectId: "FIREBASE_PROJECT_ID",
        clientEmail: "FIREBASE_CLIENT_EMAIL",
        privateKey: "FIREBASE_PRIVATE_KEY",
      }),
    );
  }
  return Object.freeze(result.data);
}

function readPushNotificationConfig(env: NodeJS.ProcessEnv): PushNotificationConfig {
  const variableFor = (fcmKey: string, firebaseKey: string): string => {
    if (env[fcmKey] !== undefined) {
      return fcmKey;
    }
    if (env[firebaseKey] !== undefined) {
      return firebaseKey;
    }
    return `${fcmKey} (or ${firebaseKey})`;
  };

  const result = pushNotificationConfigSchema.safeParse({
    provider: "fcm",
    projectId: env["FCM_PROJECT_ID"] ?? env["FIREBASE_PROJECT_ID"],
    clientEmail: env["FCM_CLIENT_EMAIL"] ?? env["FIREBASE_CLIENT_EMAIL"],
    privateKey: env["FCM_PRIVATE_KEY"] ?? env["FIREBASE_PRIVATE_KEY"],
  });

  if (!result.success) {
    throw new ConfigError(
      formatSchemaIssues(result.error, {
        provider: "PUSH_NOTIFICATION_PROVIDER",
        projectId: variableFor("FCM_PROJECT_ID", "FIREBASE_PROJECT_ID"),
        clientEmail: variableFor("FCM_CLIENT_EMAIL", "FIREBASE_CLIENT_EMAIL"),
        privateKey: variableFor("FCM_PRIVATE_KEY", "FIREBASE_PRIVATE_KEY"),
      }),
    );
  }
  return Object.freeze(result.data);
}

function readModelGatewayConfig(
  env: NodeJS.ProcessEnv,
  pinned: PinnedModelConfig = loadPinnedModelConfig(),
): ModelGatewayConfig {
  const result = modelGatewayEnvSchema.safeParse(env);
  if (!result.success) {
    throw new ConfigError(formatSchemaIssues(result.error, {}));
  }
  const mismatchIssues = pinnedMismatchIssues(result.data, pinned);
  if (mismatchIssues.length > 0) {
    throw new ConfigError(mismatchIssues);
  }
  return Object.freeze(result.data);
}

function parseConfiguredProviders(env: NodeJS.ProcessEnv): ProviderConfig | undefined {
  const emailActive = hasAnyEnvironmentValue(env, EMAIL_DELIVERY_ENV_KEYS);
  const authenticationActive = hasAnyEnvironmentValue(env, AUTHENTICATION_ENV_KEYS);
  const pushActive =
    hasAnyEnvironmentValue(env, PUSH_NOTIFICATION_ENV_KEYS) || authenticationActive;
  const modelGatewayActive = hasAnyEnvironmentValue(env, MODEL_GATEWAY_ENV_KEYS);

  if (!emailActive && !authenticationActive && !pushActive && !modelGatewayActive) {
    return undefined;
  }

  const issues: string[] = [];
  let emailDelivery: EmailDeliveryConfig | undefined;
  let authenticationService: AuthenticationServiceConfig | undefined;
  let pushNotification: PushNotificationConfig | undefined;
  let modelGateway: ModelGatewayConfig | undefined;

  const capture = (read: () => void): void => {
    try {
      read();
    } catch (error) {
      if (!(error instanceof ConfigError)) {
        throw error;
      }
      issues.push(...error.issues);
    }
  };

  if (emailActive) {
    capture(() => {
      emailDelivery = readEmailDeliveryConfig(env);
    });
  }
  if (authenticationActive) {
    capture(() => {
      authenticationService = readAuthenticationServiceConfig(env);
    });
  }
  if (pushActive) {
    capture(() => {
      pushNotification = readPushNotificationConfig(env);
    });
  }
  if (modelGatewayActive) {
    capture(() => {
      modelGateway = readModelGatewayConfig(env);
    });
  }

  const uniqueIssues = [...new Set(issues)];
  if (uniqueIssues.length > 0) {
    throw new ConfigError(uniqueIssues);
  }

  const providers: {
    emailDelivery?: EmailDeliveryConfig;
    authenticationService?: AuthenticationServiceConfig;
    pushNotification?: PushNotificationConfig;
    modelGateway?: ModelGatewayConfig;
  } = {};
  if (emailDelivery !== undefined) {
    providers.emailDelivery = emailDelivery;
  }
  if (authenticationService !== undefined) {
    providers.authenticationService = authenticationService;
  }
  if (pushNotification !== undefined) {
    providers.pushNotification = pushNotification;
  }
  if (modelGateway !== undefined) {
    providers.modelGateway = modelGateway;
  }
  return Object.freeze(providers);
}

/**
 * Load and validate Email Delivery settings. Fails closed with variable names
 * only so credentials never reach logs or stderr.
 */
export function loadEmailDeliveryConfig(
  env: NodeJS.ProcessEnv = process.env,
): EmailDeliveryConfig {
  return readEmailDeliveryConfig(env);
}

/** Load and validate Authentication Service verifier settings. */
export function loadAuthenticationServiceConfig(
  env: NodeJS.ProcessEnv = process.env,
): AuthenticationServiceConfig {
  return readAuthenticationServiceConfig(env);
}

/** Load and validate Push Notification Service settings. */
export function loadPushNotificationConfig(
  env: NodeJS.ProcessEnv = process.env,
): PushNotificationConfig {
  return readPushNotificationConfig(env);
}

/**
 * Load and validate Model Gateway settings against the pinned model
 * configuration. Fails closed with variable names only (NFR-015, NFR-020).
 */
export function loadModelGatewayConfig(
  env: NodeJS.ProcessEnv = process.env,
  pinned: PinnedModelConfig = loadPinnedModelConfig(),
): ModelGatewayConfig {
  return readModelGatewayConfig(env, pinned);
}

/** Load all external service provider settings together, failing closed when any is missing. */
export function loadProviderConfig(env: NodeJS.ProcessEnv = process.env): RequiredProviderConfig {
  const issues: string[] = [];
  let emailDelivery: EmailDeliveryConfig | undefined;
  let authenticationService: AuthenticationServiceConfig | undefined;
  let pushNotification: PushNotificationConfig | undefined;

  const capture = (read: () => void): void => {
    try {
      read();
    } catch (error) {
      if (!(error instanceof ConfigError)) {
        throw error;
      }
      issues.push(...error.issues);
    }
  };

  capture(() => {
    emailDelivery = loadEmailDeliveryConfig(env);
  });
  capture(() => {
    authenticationService = loadAuthenticationServiceConfig(env);
  });
  capture(() => {
    pushNotification = loadPushNotificationConfig(env);
  });

  const uniqueIssues = [...new Set(issues)];
  if (
    uniqueIssues.length > 0 ||
    emailDelivery === undefined ||
    authenticationService === undefined ||
    pushNotification === undefined
  ) {
    throw new ConfigError(
      uniqueIssues.length > 0 ? uniqueIssues : ["Provider configuration is incomplete."],
    );
  }

  return Object.freeze({ emailDelivery, authenticationService, pushNotification });
}

/**
 * Parse and validate environment configuration.
 *
 * Core Phase 0 inputs are always required. Provider bindings are validated
 * whenever any variable for that provider is supplied and are exposed under
 * `providers`; adapters also validate their own configuration at construction
 * so a missing provider setting fails closed. Failure includes only variable
 * names and validation rules so connection strings and credentials never reach
 * logs or stderr.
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

  const providers = parseConfiguredProviders(env);
  const base: AppConfig = {
    nodeEnv: result.data.NODE_ENV,
    host: result.data.HOST,
    port: result.data.PORT,
    logLevel: result.data.LOG_LEVEL,
    databaseUrl: result.data.DATABASE_URL,
  };

  if (providers === undefined) {
    return Object.freeze(base);
  }
  return Object.freeze({ ...base, providers });
}
