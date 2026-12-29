export type LogLevel = "debug" | "info" | "warn" | "error";

export interface Logger {
  debug(event: string, fields?: Readonly<Record<string, unknown>>): void;
  info(event: string, fields?: Readonly<Record<string, unknown>>): void;
  warn(event: string, fields?: Readonly<Record<string, unknown>>): void;
  error(event: string, fields?: Readonly<Record<string, unknown>>): void;
  child(correlationId: string): Logger;
}

export interface LoggerOptions {
  readonly level?: LogLevel;
  readonly write?: (line: string) => void;
  readonly now?: () => Date;
  readonly correlationId?: string;
}

const LEVEL_PRIORITY: Record<LogLevel, number> = {
  debug: 10,
  info: 20,
  warn: 30,
  error: 40,
};

const REDACTED = "[REDACTED]";

const SENSITIVE_KEY_PATTERNS: readonly RegExp[] = [
  /password|passcode|passphrase/i,
  /secret/i,
  /token/i,
  /authorization|cookie/i,
  /credential/i,
  /api[-_]?key|private[-_]?key/i,
  /payment[-_]?(method|reference)|card[-_]?number|cardnumber|iban|ssn/i,
  /email|phone|address/i,
  /displayname|fullname|username|(^|[-_.])name($|[-_.])/i,
];

const EMAIL_PATTERN = /[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}/gi;
const BEARER_PATTERN = /\b(Bearer|Basic)\s+[A-Za-z0-9._~+/=-]+/gi;
const JWT_PATTERN = /\beyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\b/g;
const URL_CREDENTIAL_PATTERN = /(\/\/)[^/\s:@]+:[^/\s@]+@/g;
const KEY_VALUE_SECRET_PATTERN =
  /\b(password|passcode|passphrase|secret|token|authorization|api[_-]?key|access[_-]?token|refresh[_-]?token)\s*[:=]\s*[^\s,;]+/gi;

const MAX_LOG_DEPTH = 6;

function isSensitiveKey(key: string): boolean {
  return SENSITIVE_KEY_PATTERNS.some((pattern) => pattern.test(key));
}

/** Remove credential values and unmasked contact data from free-form log strings. */
export function sanitizeLogString(value: string): string {
  return value
    .replace(URL_CREDENTIAL_PATTERN, `$1${REDACTED}@`)
    .replace(EMAIL_PATTERN, REDACTED)
    .replace(BEARER_PATTERN, `$1 ${REDACTED}`)
    .replace(JWT_PATTERN, REDACTED)
    .replace(KEY_VALUE_SECRET_PATTERN, `$1=${REDACTED}`);
}

function sanitizeValue(
  value: unknown,
  key: string | undefined,
  seen: WeakSet<object>,
  depth: number,
): unknown {
  if (key !== undefined && isSensitiveKey(key)) {
    return REDACTED;
  }
  if (depth > MAX_LOG_DEPTH) {
    return "[Truncated]";
  }

  if (value === null) {
    return null;
  }

  switch (typeof value) {
    case "string":
      return sanitizeLogString(value);
    case "number":
      return Number.isFinite(value) ? value : String(value);
    case "boolean":
      return value;
    case "bigint":
      return value.toString();
    case "undefined":
    case "function":
    case "symbol":
      return undefined;
    case "object":
      break;
  }

  if (value instanceof Date) {
    return Number.isNaN(value.getTime()) ? "Invalid Date" : value.toISOString();
  }
  if (value instanceof URL) {
    return sanitizeLogString(value.toString());
  }
  if (value instanceof Error) {
    const details: Record<string, unknown> = { name: sanitizeLogString(value.name) };
    const code = (value as Error & { code?: unknown }).code;
    if (typeof code === "string" || typeof code === "number") {
      details["code"] = sanitizeValue(code, "code", seen, depth + 1);
    }
    return details;
  }
  if (value instanceof RegExp) {
    return value.toString();
  }

  if (seen.has(value)) {
    return "[Circular]";
  }
  seen.add(value);

  try {
    if (Array.isArray(value)) {
      return value.map((item) => {
        const sanitized = sanitizeValue(item, undefined, seen, depth + 1);
        return sanitized === undefined ? null : sanitized;
      });
    }

    const result: Record<string, unknown> = {};
    for (const [entryKey, entryValue] of Object.entries(value)) {
      if (isSensitiveKey(entryKey)) {
        result[entryKey] = REDACTED;
        continue;
      }
      const sanitized = sanitizeValue(entryValue, entryKey, seen, depth + 1);
      if (sanitized !== undefined) {
        result[entryKey] = sanitized;
      }
    }
    return result;
  } finally {
    seen.delete(value);
  }
}

function sanitizeFields(fields: Readonly<Record<string, unknown>> | undefined): Record<string, unknown> {
  if (fields === undefined) {
    return {};
  }
  const sanitized = sanitizeValue(fields, undefined, new WeakSet<object>(), 0);
  return sanitized !== null && typeof sanitized === "object" && !Array.isArray(sanitized)
    ? (sanitized as Record<string, unknown>)
    : {};
}

function createContextLogger(options: LoggerOptions, correlationId: string, threshold: number): Logger {
  const now = options.now ?? (() => new Date());
  const write = options.write ?? ((line: string) => process.stdout.write(line));

  const emit = (
    level: LogLevel,
    event: string,
    fields?: Readonly<Record<string, unknown>>,
  ): void => {
    if (LEVEL_PRIORITY[level] < threshold) {
      return;
    }

    const entry: Record<string, unknown> = {
      timestamp: now().toISOString(),
      level,
      event: sanitizeLogString(event),
      correlationId: sanitizeLogString(correlationId),
      ...sanitizeFields(fields),
    };
    write(`${JSON.stringify(entry)}\n`);
  };

  return {
    debug: (event, fields) => emit("debug", event, fields),
    info: (event, fields) => emit("info", event, fields),
    warn: (event, fields) => emit("warn", event, fields),
    error: (event, fields) => emit("error", event, fields),
    child: (childCorrelationId) =>
      createContextLogger(options, childCorrelationId, threshold),
  };
}

/**
 * Structured JSON logger. Every entry carries a correlation id, and sensitive
 * keys plus email/credential patterns are redacted before serialization
 * (NFR-015, NFR-019, docs/Envoy/analytics.md correlation_id).
 */
export function createLogger(options: LoggerOptions = {}): Logger {
  const level = options.level ?? "info";
  const correlationId = options.correlationId ?? "system";
  return createContextLogger(options, correlationId, LEVEL_PRIORITY[level]);
}
