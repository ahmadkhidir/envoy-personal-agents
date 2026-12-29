import { pathToFileURL } from "node:url";

import { serve } from "@hono/node-server";

import { createApp } from "./app.js";
import { ConfigError, loadConfig, type AppConfig } from "./config/index.js";
import type { HealthCheck } from "./http/health.js";
import { createLogger, type Logger } from "./http/logger.js";

export interface StartServerOptions {
  readonly logger?: Logger;
  readonly healthCheck?: HealthCheck;
}

export interface ServerHandle {
  readonly server: ReturnType<typeof serve>;
  close(): Promise<void>;
}

/** Start the Core Service HTTP server from validated configuration (C-055). */
export function startServer(config: AppConfig, options: StartServerOptions = {}): ServerHandle {
  const logger = options.logger ?? createLogger({ level: config.logLevel });
  const app = createApp({
    logger,
    ...(options.healthCheck === undefined ? {} : { healthCheck: options.healthCheck }),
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

  return {
    server,
    close: () =>
      new Promise<void>((resolve, reject) => {
        server.close((error) => {
          if (error) {
            reject(error);
            return;
          }
          resolve();
        });
      }),
  };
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
  const running = startServer(config, { logger });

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
