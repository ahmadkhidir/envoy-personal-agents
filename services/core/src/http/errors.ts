import { HTTPException } from "hono/http-exception";
import type { ContentfulStatusCode } from "hono/utils/http-status";

import { ErrorResponseSchema, type ErrorResponse } from "../contracts/error.js";

export interface HttpErrorOptions {
  readonly retryAfterSeconds?: number;
}

/** Explicit HTTP failure with owner-readable copy safe to return over the API. */
export class HttpError extends Error {
  readonly status: ContentfulStatusCode;
  readonly code: string;
  readonly retryAfterSeconds: number | undefined;

  constructor(
    status: ContentfulStatusCode,
    code: string,
    message: string,
    options: HttpErrorOptions = {},
  ) {
    super(message);
    this.name = "HttpError";
    this.status = status;
    this.code = code;
    this.retryAfterSeconds = options.retryAfterSeconds;
  }
}

export interface MappedError {
  readonly status: ContentfulStatusCode;
  readonly code: string;
  readonly message: string;
  readonly retryAfterSeconds?: number;
}

const INTERNAL_ERROR: MappedError = {
  status: 500,
  code: "internal_error",
  message: "Something went wrong. Please try again.",
};

function genericStatusError(status: ContentfulStatusCode): MappedError {
  switch (status) {
    case 400:
      return { status, code: "bad_request", message: "The request could not be understood." };
    case 401:
      return { status, code: "unauthorized", message: "Sign in and try again." };
    case 403:
      return { status, code: "forbidden", message: "You do not have access to this resource." };
    case 404:
      return { status, code: "not_found", message: "The requested resource was not found." };
    case 405:
      return { status, code: "method_not_allowed", message: "That method is not allowed here." };
    case 409:
      return { status, code: "conflict", message: "That change conflicts with the current state." };
    case 413:
      return { status, code: "payload_too_large", message: "The request is too large." };
    case 415:
      return {
        status,
        code: "unsupported_media_type",
        message: "That content type is not supported.",
      };
    case 422:
      return {
        status,
        code: "validation_error",
        message: "Check the request details and try again.",
      };
    case 429:
      return {
        status,
        code: "rate_limited",
        message: "Too many requests. Wait a moment and try again.",
      };
    case 503:
      return {
        status,
        code: "service_unavailable",
        message: "The service is temporarily unavailable. Try again shortly.",
      };
    default:
      return status >= 500 ? { ...INTERNAL_ERROR, status } : genericStatusError(400);
  }
}

/**
 * Map any thrown value to a contract Error payload. Unexpected failures never
 * expose internal messages, stack traces, or thrown values to the client.
 */
export function mapError(error: unknown): MappedError {
  if (error instanceof HttpError) {
    const mapped: MappedError = {
      status: error.status,
      code: error.code,
      message: error.message,
    };
    if (error.retryAfterSeconds !== undefined) {
      return { ...mapped, retryAfterSeconds: error.retryAfterSeconds };
    }
    return mapped;
  }

  if (error instanceof HTTPException) {
    return genericStatusError(error.status);
  }

  return INTERNAL_ERROR;
}

/** Build and validate the contract Error envelope (C-055, OpenAPI Error schema). */
export function buildErrorResponse(
  mapped: MappedError,
  correlationId?: string,
): ErrorResponse {
  const body: {
    code: string;
    message: string;
    retryAfterSeconds?: number;
    correlationId?: string;
  } = {
    code: mapped.code,
    message: mapped.message,
  };

  if (mapped.retryAfterSeconds !== undefined) {
    body.retryAfterSeconds = mapped.retryAfterSeconds;
  }
  if (correlationId !== undefined && correlationId.length > 0) {
    body.correlationId = correlationId;
  }

  return ErrorResponseSchema.parse(body);
}
