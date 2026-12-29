/**
 * Content-exclusion checks for analytics payloads (`docs/Envoy/analytics.md`
 * § Analytics Data Governance): properties carry record IDs and categorical
 * states only. Message bodies, thread purposes, memory text, report
 * descriptions, email, names, and tokens never enter an event.
 */
export interface ContentExclusionIssue {
  readonly path: string;
  readonly message: string;
}

const FORBIDDEN_KEY_EXACT = new Set([
  "message",
  "body",
  "content",
  "text",
  "purpose",
  "memory",
  "summary",
  "description",
  "name",
  "email",
  "password",
  "passcode",
  "secret",
  "token",
  "authorization",
  "cookie",
  "credential",
  "credentials",
  "bearer",
  "phone",
  "address",
  "ssn",
  "iban",
  "cardnumber",
  "apikey",
  "privatekey",
]);

const FORBIDDEN_KEY_SUFFIXES = [
  "body",
  "content",
  "purpose",
  "summary",
  "description",
  "text",
  "memory",
  "message",
  "name",
  "email",
  "token",
  "password",
  "passcode",
  "secret",
  "credential",
  "credentials",
  "authorization",
  "cookie",
  "bearer",
  "phone",
  "address",
  "ssn",
  "iban",
  "cardnumber",
  "apikey",
  "privatekey",
];

const FORBIDDEN_KEY_FRAGMENTS = [
  "email",
  "token",
  "password",
  "passcode",
  "secret",
  "credential",
  "authorization",
  "cookie",
  "phone",
  "address",
  "cardnumber",
  "apikey",
  "privatekey",
];

const FORBIDDEN_VALUE_PATTERNS: ReadonlyArray<{ readonly pattern: RegExp; readonly message: string }> = [
  {
    pattern: /[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}/i,
    message: "Event payloads must not contain email addresses.",
  },
  {
    pattern: /\b(?:Bearer|Basic)\s+\S+/i,
    message: "Event payloads must not contain authorization credentials.",
  },
  {
    pattern: /\beyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\b/,
    message: "Event payloads must not contain tokens.",
  },
];

function normalizeKey(key: string): string {
  return key.toLowerCase().replace(/[^a-z0-9]/g, "");
}

function isForbiddenKey(key: string): boolean {
  const normalized = normalizeKey(key);
  if (normalized.length === 0) {
    return false;
  }
  if (FORBIDDEN_KEY_EXACT.has(normalized)) {
    return true;
  }
  return (
    FORBIDDEN_KEY_SUFFIXES.some((suffix) => normalized.endsWith(suffix)) ||
    FORBIDDEN_KEY_FRAGMENTS.some((fragment) => normalized.includes(fragment))
  );
}

function scanValue(
  value: unknown,
  path: string,
  issues: ContentExclusionIssue[],
  seen: WeakSet<object>,
): void {
  if (typeof value === "string") {
    for (const { pattern, message } of FORBIDDEN_VALUE_PATTERNS) {
      if (pattern.test(value)) {
        issues.push({ path, message });
      }
    }
    return;
  }

  if (Array.isArray(value)) {
    value.forEach((item, index) => scanValue(item, `${path}[${index}]`, issues, seen));
    return;
  }

  if (value === null || typeof value !== "object") {
    return;
  }

  if (seen.has(value)) {
    return;
  }
  seen.add(value);
  try {
    for (const [key, nested] of Object.entries(value)) {
      const childPath = `${path}.${key}`;
      if (isForbiddenKey(key)) {
        issues.push({
          path: childPath,
          message: `Event must not include forbidden content key "${key}".`,
        });
        continue;
      }
      scanValue(nested, childPath, issues, seen);
    }
  } finally {
    seen.delete(value);
  }
}

/**
 * Return every forbidden content key or forbidden value in an event payload.
 * Scans the dynamic `properties` object recursively plus unknown envelope keys.
 */
export function findForbiddenContent(input: unknown): ContentExclusionIssue[] {
  if (input === null || typeof input !== "object" || Array.isArray(input)) {
    return [];
  }

  const issues: ContentExclusionIssue[] = [];
  const seen = new WeakSet<object>();

  for (const [key, value] of Object.entries(input)) {
    if (key === "event_name") {
      continue;
    }
    if (key === "properties") {
      scanValue(value, "properties", issues, seen);
      continue;
    }
    if (isForbiddenKey(key)) {
      issues.push({
        path: key,
        message: `Event must not include forbidden content key "${key}".`,
      });
      continue;
    }
    if (value !== null && typeof value === "object") {
      scanValue(value, key, issues, seen);
    }
  }

  return issues;
}
