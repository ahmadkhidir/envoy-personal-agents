import { pathToFileURL } from "node:url";

import { serve } from "@hono/node-server";

import { createFirebaseIdentityAssertionVerifier } from "./accounts/auth/identity.js";
import { FirebaseAccountManager } from "./accounts/self-service/firebase-account-manager.js";
import { createAnalyticsDispatcher, type AnalyticsDispatcher } from "./analytics/index.js";
import { createApp, createCoreServices, type CoreServices } from "./app.js";
import {
  ConfigError,
  loadConfig,
  type AppConfig,
  type AuthenticationServiceConfig,
  type EmailDeliveryConfig,
  type ModelGatewayConfig,
  type PushNotificationConfig,
  type RequiredProviderConfig,
} from "./config/index.js";
import { createDatabase, type DatabaseHandle } from "./db/client.js";
import { createEmailDelivery, createPushDelivery } from "./delivery/index.js";
import type { HealthCheck } from "./http/health.js";
import { createLogger, type Logger } from "./http/logger.js";

export interface StartServerOptions {
  readonly logger?: Logger;
  readonly healthCheck?: HealthCheck;
  /** Prebuilt domain services used by integration tests instead of provider config. */
  readonly services?: CoreServices;
  /** Optional analytics dispatcher override for tests and evaluations. */
  readonly analytics?: AnalyticsDispatcher;
}

export interface ServerHandle {
  readonly server: ReturnType<typeof serve>;
  close(): Promise<void>;
}

/** Runtime assembled from validated configuration, PostgreSQL, and provider adapters. */
export interface CoreRuntime {
  readonly services: CoreServices;
  readonly database: DatabaseHandle;
  close(): Promise<void>;
}

/** External provider bindings required by the Core Service HTTP runtime. */
export interface CoreRequiredProviders extends RequiredProviderConfig {
  readonly modelGateway: ModelGatewayConfig;
}

/** Required model credential variables named when the provider binding is absent. */
export const REQUIRED_MODEL_GATEWAY_VARIABLES = [
  "MODEL_GATEWAY_PROVIDER",
  "MODEL_GATEWAY_MODEL",
  "MODEL_GATEWAY_MODEL_VERSION",
  "MODEL_GATEWAY_TEMPERATURE",
  "MODEL_GATEWAY_TOP_P",
  "MODEL_GATEWAY_SEED",
  "MODEL_GATEWAY_API_ENDPOINT",
  "MODEL_GATEWAY_API_KEY",
] as const;

/**
 * Validate that every external provider binding the Core Service depends on is
 * configured, including the pinned Model Gateway binding. Issues name
 * environment variables only and never echo configured values or credentials
 * (NFR-015, NFR-020).
 */
export function requireCoreProviders(config: AppConfig): CoreRequiredProviders {
  const providers = config.providers;
  const emailDelivery: EmailDeliveryConfig | undefined = providers?.emailDelivery;
  const authenticationService: AuthenticationServiceConfig | undefined =
    providers?.authenticationService;
  const pushNotification: PushNotificationConfig | undefined = providers?.pushNotification;
  const modelGateway: ModelGatewayConfig | undefined = providers?.modelGateway;

  const issues: string[] = [];
  if (emailDelivery === undefined) {
    issues.push(
      "RESEND_API_KEY: Required for Email Delivery (configure with EMAIL_FROM_ADDRESS).",
      "EMAIL_FROM_ADDRESS: Required for Email Delivery.",
    );
  }
  if (authenticationService === undefined) {
    issues.push(
      "FIREBASE_PROJECT_ID: Required for the Authentication Service.",
      "FIREBASE_CLIENT_EMAIL: Required for the Authentication Service.",
      "FIREBASE_PRIVATE_KEY: Required for the Authentication Service.",
    );
  }
  if (pushNotification === undefined) {
    issues.push(
      "FCM_PROJECT_ID: Required for Push Notification Service (or FIREBASE_PROJECT_ID).",
      "FCM_CLIENT_EMAIL: Required for Push Notification Service (or FIREBASE_CLIENT_EMAIL).",
      "FCM_PRIVATE_KEY: Required for Push Notification Service (or FIREBASE_PRIVATE_KEY).",
    );
  }
  if (modelGateway === undefined) {
    issues.push(
      ...REQUIRED_MODEL_GATEWAY_VARIABLES.map(
        (variable) => `${variable}: Required for the Model Gateway.`,
      ),
    );
  }
  if (
    issues.length > 0 ||
    emailDelivery === undefined ||
    authenticationService === undefined ||
    pushNotification === undefined ||
    modelGateway === undefined
  ) {
    throw new ConfigError(issues);
  }

  return Object.freeze({
    emailDelivery,
    authenticationService,
    pushNotification,
    modelGateway,
  });
}

/**
 * Assemble the Core Service runtime from validated config: one PostgreSQL
 * pool, the provider-neutral Authentication, Email, and Push adapters backed
 * by their current bindings (ADR-003), the Model Gateway over the pinned
 * provider, the analytics dispatcher, and shared Phase 1 and Phase 2 domain
 * services. Missing or malformed configuration throws before the server
 * listens.
 */
export function createCoreRuntime(
  config: AppConfig,
  options: { readonly logger?: Logger; readonly analytics?: AnalyticsDispatcher } = {},
): CoreRuntime {
  const logger = options.logger ?? createLogger({ level: config.logLevel });
  const providers = requireCoreProviders(config);
  const identityVerifier = createFirebaseIdentityAssertionVerifier(
    providers.authenticationService,
  );
  const authAccountManager = new FirebaseAccountManager(providers.authenticationService);
  const emailDelivery = createEmailDelivery(providers.emailDelivery, { logger });
  const pushDelivery = createPushDelivery(providers.pushNotification, { logger });
  const analytics = options.analytics ?? createAnalyticsDispatcher({ logger });
  const database = createDatabase({ databaseUrl: config.databaseUrl }, { logger });

  try {
    const services = createCoreServices({
      db: database.db,
      identityVerifier,
      emailDelivery,
      pushDelivery,
      authAccountManager,
      analytics,
      logger,
      modelGatewayConfig: providers.modelGateway,
    });

    return {
      services,
      database,
      close: () => database.close(),
    };
  } catch (error) {
    void database.close().catch(() => undefined);
    throw error;
  }
}

/**
 * Start the Core Service HTTP server from validated configuration (C-055).
 * Full provider configuration mounts all Phase 1 contract routes. The Phase 0
 * baseline tests start with `NODE_ENV=test` and no provider bindings, so that
 * test-only path keeps serving the health/middleware baseline; every other
 * environment fails fast on missing provider configuration.
 */
export function startServer(config: AppConfig, options: StartServerOptions = {}): ServerHandle {
  const logger = options.logger ?? createLogger({ level: config.logLevel });
  let services = options.services;
  let runtime: CoreRuntime | undefined;

  if (services === undefined) {
    if (config.nodeEnv === "test" && config.providers === undefined) {
      services = undefined;
    } else {
      runtime = createCoreRuntime(config, {
        logger,
        ...(options.analytics === undefined ? {} : { analytics: options.analytics }),
      });
      services = runtime.services;
    }
  }

  const app = createApp({
    logger,
    ...(options.healthCheck === undefined ? {} : { healthCheck: options.healthCheck }),
    ...(services === undefined ? {} : { services }),
  });

  const server = serve(
    {
      fetch: app.fetch,
      hostname: config.host,
      port: config.port,
    },
    (info) => {
      logger.info("server.started", {
        nodeEnv: config.nodeEnv,
        host: info.address,
        port: info.port,
      });
    },
  );

  let closing: Promise<void> | undefined;
  const close = (): Promise<void> => {
    closing ??= (async () => {
      try {
        await new Promise<void>((resolve, reject) => {
          server.close((error) => {
            if (error) {
              reject(error);
              return;
            }
            resolve();
          });
        });
      } finally {
        await runtime?.close();
      }
    })();
    return closing;
  };

  return { server, close };
}

function isMainModule(): boolean {
  const entry = process.argv[1];
  return entry !== undefined && import.meta.url === pathToFileURL(entry).href;
}

function boot(): void {
  let config: AppConfig;
  try {
    config = loadConfig();
  } catch (error) {
    if (error instanceof ConfigError) {
      process.stderr.write(`${error.message}\n`);
      process.exitCode = 1;
      return;
    }
    throw error;
  }

  const logger = createLogger({ level: config.logLevel });
  let running: ServerHandle;
  try {
    running = startServer(config, { logger });
  } catch (error) {
    if (error instanceof ConfigError) {
      process.stderr.write(`${error.message}\n`);
      process.exitCode = 1;
      return;
    }
    throw error;
  }

  running.server.on("error", (error) => {
    logger.error("server.error", { error });
    process.exitCode = 1;
  });

  let stopping = false;
  const shutdown = (signal: NodeJS.Signals): void => {
    if (stopping) {
      return;
    }
    stopping = true;
    logger.info("server.stopping", { signal });
    running
      .close()
      .then(() => {
        logger.info("server.stopped", { signal });
        process.exit(0);
      })
      .catch((error: unknown) => {
        logger.error("server.stop_failed", {
          errorName: error instanceof Error ? error.name : "UnknownError",
        });
        process.exit(1);
      });
  };

  process.once("SIGINT", () => shutdown("SIGINT"));
  process.once("SIGTERM", () => shutdown("SIGTERM"));
}

if (isMainModule()) {
  boot();
}
