import { z } from "zod";

import { DeliveryValidationError } from "./errors.js";

/** Email kinds Core Service owns: MFA second factors and email-change codes (FEAT-014). */
export const ACCOUNT_SECURITY_EMAIL_KINDS = [
  "mfa_code",
  "email_change_verification_code",
] as const;

export type AccountSecurityEmailKind = (typeof ACCOUNT_SECURITY_EMAIL_KINDS)[number];

/** Default code lifetime shown in copy; callers may set a shorter or longer bounded expiry. */
export const DEFAULT_CODE_EXPIRY_MINUTES = 10;

const EMAIL_ADDRESS_PATTERN = /^[^\s@<>]+@[^\s@<>]+\.[^\s@<>]+$/;

const recipientSchema = z
  .string()
  .trim()
  .min(1, "Recipient email is required.")
  .max(320, "Recipient email must be 320 characters or fewer.")
  .regex(EMAIL_ADDRESS_PATTERN, "Recipient email must be a valid email address.");

const codeSchema = z
  .string()
  .trim()
  .min(1, "Verification code is required.")
  .max(64, "Verification code must be 64 characters or fewer.")
  .refine((value) => !/[\r\n\0]/.test(value), "Verification code must not contain control characters.");

const expiresInMinutesSchema = z
  .number()
  .int("Expiry must be a whole number of minutes.")
  .min(1, "Expiry must be at least 1 minute.")
  .max(60, "Expiry must be 60 minutes or fewer.");

const mfaCodeInputSchema = z
  .object({
    to: recipientSchema,
    code: codeSchema,
    expiresInMinutes: expiresInMinutesSchema.optional(),
  })
  .strict();

const emailChangeVerificationCodeInputSchema = z
  .object({
    to: recipientSchema,
    code: codeSchema,
    expiresInMinutes: expiresInMinutesSchema.optional(),
  })
  .strict();

export interface MfaCodeEmailInput {
  readonly to: string;
  readonly code: string;
  readonly expiresInMinutes?: number;
}

export interface EmailChangeVerificationCodeEmailInput {
  readonly to: string;
  readonly code: string;
  readonly expiresInMinutes?: number;
}

export interface EmailTransportMessage {
  readonly kind: AccountSecurityEmailKind;
  readonly from: string;
  readonly to: string;
  readonly subject: string;
  readonly text: string;
  readonly html: string;
}

export interface EmailTransportResult {
  readonly messageId?: string;
}

/** Provider transport boundary; provider-neutral delivery code only calls this. */
export interface EmailTransport {
  send(message: EmailTransportMessage): Promise<EmailTransportResult>;
}

export interface EmailDeliveryReceipt {
  readonly provider: string;
  readonly kind: AccountSecurityEmailKind;
  readonly messageId?: string;
}

/**
 * Provider-neutral Email Delivery Service boundary. Only Core Service account
 * security messages are exposed; sign-up verification and password recovery
 * messages belong to the Authentication Service client flows (FEAT-012,
 * FEAT-014, ADR-003).
 */
export interface EmailDelivery {
  sendMfaCode(input: MfaCodeEmailInput): Promise<EmailDeliveryReceipt>;
  sendEmailChangeVerificationCode(
    input: EmailChangeVerificationCodeEmailInput,
  ): Promise<EmailDeliveryReceipt>;
}

function escapeHtml(value: string): string {
  return value.replace(/[&<>"']/g, (character) => {
    switch (character) {
      case "&":
        return "&amp;";
      case "<":
        return "&lt;";
      case ">":
        return "&gt;";
      case '"':
        return "&quot;";
      case "'":
        return "&#39;";
      default:
        return character;
    }
  });
}

function expiryCopy(expiresInMinutes: number): string {
  return expiresInMinutes === 1 ? "1 minute" : `${expiresInMinutes} minutes`;
}

function buildHtmlBody(kind: AccountSecurityEmailKind, code: string, expiry: string): string {
  const intro =
    kind === "mfa_code"
      ? "Use this code to finish signing in to Envoy."
      : "Use this code to confirm your new email address for Envoy.";
  const footer =
    kind === "mfa_code"
      ? "If you did not try to sign in, you can ignore this email."
      : "If you did not ask to change your email, ignore this email and keep your current address.";

  return [
    "<!doctype html>",
    '<html lang="en">',
    "<body>",
    '<div style="font-family: Arial, sans-serif; line-height: 1.5; color: #1f2937;">',
    `<p>${escapeHtml(intro)}</p>`,
    `<p style="font-size: 28px; font-weight: 700; letter-spacing: 4px; margin: 24px 0;">${escapeHtml(code)}</p>`,
    `<p>This code expires in ${escapeHtml(expiry)}.</p>`,
    `<p>${escapeHtml(footer)}</p>`,
    "<p>Envoy</p>",
    "</div>",
    "</body>",
    "</html>",
  ].join("");
}

function createEmailTransportMessage(
  kind: AccountSecurityEmailKind,
  from: string,
  input: MfaCodeEmailInput | EmailChangeVerificationCodeEmailInput,
): EmailTransportMessage {
  const schema =
    kind === "mfa_code" ? mfaCodeInputSchema : emailChangeVerificationCodeInputSchema;
  const result = schema.safeParse(input);
  if (!result.success) {
    throw new DeliveryValidationError(
      result.error.issues.map((issue) => {
        const field = issue.path.join(".") || "message";
        return `${field}: ${issue.message}`;
      }),
    );
  }
  const parsed = result.data;
  const expiresInMinutes = parsed.expiresInMinutes ?? DEFAULT_CODE_EXPIRY_MINUTES;
  const expiry = expiryCopy(expiresInMinutes);

  const subject =
    kind === "mfa_code" ? "Your Envoy sign-in code" : "Confirm your new email for Envoy";
  const intro =
    kind === "mfa_code"
      ? "Use this code to finish signing in to Envoy:"
      : "Use this code to confirm your new email address for Envoy:";
  const footer =
    kind === "mfa_code"
      ? "If you did not try to sign in, you can ignore this email."
      : "If you did not ask to change your email, ignore this email and keep your current address.";

  const text = [
    intro,
    "",
    parsed.code,
    "",
    `This code expires in ${expiry}.`,
    footer,
    "",
    "Envoy",
  ].join("\n");

  return {
    kind,
    from,
    to: parsed.to,
    subject,
    text,
    html: buildHtmlBody(kind, parsed.code, expiry),
  };
}

export function buildMfaCodeEmail(
  from: string,
  input: MfaCodeEmailInput,
): EmailTransportMessage {
  return createEmailTransportMessage("mfa_code", from, input);
}

export function buildEmailChangeVerificationCodeEmail(
  from: string,
  input: EmailChangeVerificationCodeEmailInput,
): EmailTransportMessage {
  return createEmailTransportMessage("email_change_verification_code", from, input);
}

export function createEmailDeliveryReceipt(
  provider: string,
  kind: AccountSecurityEmailKind,
  result: EmailTransportResult,
): EmailDeliveryReceipt {
  return result.messageId === undefined
    ? Object.freeze({ provider, kind })
    : Object.freeze({ provider, kind, messageId: result.messageId });
}
