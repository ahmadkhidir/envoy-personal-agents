/** Safe delivery failure shape; messages never include recipient data or credentials. */
export type DeliveryErrorCode =
  | "email_delivery_failed"
  | "email_delivery_unavailable"
  | "push_delivery_failed"
  | "push_delivery_unavailable";

export interface DeliveryErrorOptions {
  readonly provider: string;
  readonly status?: number;
}

/**
 * Failure raised by an outbound delivery adapter. Callers can surface the
 * feature retry path (FEAT-012, FEAT-014, FEAT-013) without leaking provider
 * payloads, credentials, recipient addresses, codes, or push tokens.
 */
export class DeliveryError extends Error {
  readonly code: DeliveryErrorCode;
  readonly provider: string;
  readonly status: number | undefined;

  constructor(code: DeliveryErrorCode, message: string, options: DeliveryErrorOptions) {
    super(message);
    this.name = "DeliveryError";
    this.code = code;
    this.provider = options.provider;
    this.status = options.status;
  }
}

/**
 * Invalid outbound message input. Issues name only the offending field and
 * rule so recipient addresses, codes, and push tokens never enter error text.
 */
export class DeliveryValidationError extends Error {
  readonly issues: readonly string[];

  constructor(issues: readonly string[]) {
    super(
      `Invalid delivery message:\n${issues.map((issue) => `- ${issue}`).join("\n")}`,
    );
    this.name = "DeliveryValidationError";
    this.issues = issues;
  }
}
