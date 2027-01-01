export type ModelTransportErrorCode =
  | "timeout"
  | "rate_limited"
  | "provider_unavailable"
  | "provider_rejected"
  | "malformed_response";

/**
 * Safe Model Gateway transport failure. Messages exclude credentials, message
 * content, model output, and provider response bodies (NFR-015, NFR-020).
 */
export class ModelTransportError extends Error {
  readonly code: ModelTransportErrorCode;
  readonly status: number | undefined;

  constructor(code: ModelTransportErrorCode, message: string, status?: number) {
    super(message);
    this.name = "ModelTransportError";
    this.code = code;
    this.status = status;
  }
}

export interface ModelGatewayValidationIssue {
  readonly path: string;
  readonly message: string;
}

/** Invalid Model Gateway input or missing wiring; issues carry field names only. */
export class ModelGatewayValidationError extends Error {
  readonly issues: readonly ModelGatewayValidationIssue[];

  constructor(issues: readonly ModelGatewayValidationIssue[]) {
    super(
      `Invalid Model Gateway request:\n${issues
        .map((issue) => `- ${issue.path}: ${issue.message}`)
        .join("\n")}`,
    );
    this.name = "ModelGatewayValidationError";
    this.issues = issues;
  }
}
