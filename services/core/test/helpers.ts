import { createLogger, type Logger, type LogLevel } from "../src/http/logger.js";

export const validEnvironment = {
  NODE_ENV: "test",
  HOST: "127.0.0.1",
  PORT: "3000",
  LOG_LEVEL: "info",
  DATABASE_URL: "postgresql://envoy_dev:envoy_dev_password@localhost:5432/envoy_dev",
} as const satisfies NodeJS.ProcessEnv;

export interface CapturedLogs {
  readonly logger: Logger;
  readonly entries: Record<string, unknown>[];
  readonly raw: string[];
}

export function captureLogs(level: LogLevel = "debug"): CapturedLogs {
  const entries: Record<string, unknown>[] = [];
  const raw: string[] = [];
  const logger = createLogger({
    level,
    now: () => new Date("2026-12-29T00:00:00.000Z"),
    write: (line) => {
      raw.push(line);
      entries.push(JSON.parse(line) as Record<string, unknown>);
    },
  });
  return { logger, entries, raw };
}
