import { cert, getApps, initializeApp, type App } from "firebase-admin/app";
import { getAuth, type DecodedIdToken } from "firebase-admin/auth";

import {
  ConfigError,
  validateAuthenticationServiceConfig,
  type AuthenticationServiceConfig,
} from "../../config/index.js";
import {
  IdentityAssertionError,
  type IdentityAssertionVerifier,
  type VerifiedIdentity,
} from "./types.js";

const EMAIL_PATTERN = /^[^\s@<>]+@[^\s@<>]+\.[^\s@<>]+$/;
const FIREBASE_ISSUER_PREFIX = "https://securetoken.google.com/";

export interface FirebaseIdentityVerifierOptions {
  /** Prebuilt Firebase Admin app; when omitted one is initialized from config. */
  readonly app?: App;
  /** Injectable token verifier used by deterministic tests; never a live network call. */
  readonly verifyIdToken?: (token: string) => Promise<DecodedIdToken>;
  /** Clock used to check expiry/issued-at claims; defaults to the system clock. */
  readonly clock?: () => Date;
}

function firebaseErrorReason(error: unknown): "expired" | "invalid" {
  if (typeof error === "object" && error !== null && "code" in error) {
    const code = (error as { readonly code?: unknown }).code;
    if (typeof code === "string" && code.toLowerCase().includes("expired")) {
      return "expired";
    }
  }
  return "invalid";
}

/**
 * Provider-neutral Firebase Authentication identity-assertion verifier
 * (ADR-003, NFR-011). The Firebase Admin SDK validates the token signature,
 * issuer, audience, and expiry; this adapter re-checks every security claim
 * explicitly and requires a verified email before exposing the identity.
 */
export class FirebaseIdentityAssertionVerifier implements IdentityAssertionVerifier {
  readonly provider = "firebase" as const;
  private readonly projectId: string;
  private readonly verifyToken: (token: string) => Promise<DecodedIdToken>;
  private readonly clock: () => Date;

  constructor(config: AuthenticationServiceConfig, options: FirebaseIdentityVerifierOptions = {}) {
    const validated = validateAuthenticationServiceConfig(config);
    this.projectId = validated.projectId;
    this.clock = options.clock ?? (() => new Date());

    if (options.verifyIdToken !== undefined) {
      this.verifyToken = options.verifyIdToken;
    } else {
      let app: App;
      try {
        app = options.app ?? FirebaseIdentityAssertionVerifier.initializeApp(validated);
      } catch (error) {
        if (error instanceof ConfigError) {
          throw error;
        }
        throw new ConfigError(["FIREBASE_PRIVATE_KEY: Must be a valid PEM private key."]);
      }
      const auth = getAuth(app);
      this.verifyToken = (token) => auth.verifyIdToken(token);
    }
  }

  private static initializeApp(config: AuthenticationServiceConfig): App {
    const appName = `envoy-core-auth-${config.projectId}`;
    const existing = getApps().find((app) => app.name === appName);
    if (existing !== undefined) {
      return existing;
    }
    return initializeApp(
      {
        credential: cert({
          projectId: config.projectId,
          clientEmail: config.clientEmail,
          privateKey: config.privateKey,
        }),
        projectId: config.projectId,
      },
      appName,
    );
  }

  private validateClaims(decoded: DecodedIdToken): VerifiedIdentity {
    const nowMs = this.clock().getTime();
    const subject = decoded.sub;
    if (typeof subject !== "string" || subject.trim().length === 0) {
      throw new IdentityAssertionError("invalid");
    }

    const audience = decoded.aud;
    if (typeof audience !== "string" || audience !== this.projectId) {
      throw new IdentityAssertionError("invalid");
    }
    const issuer = decoded.iss;
    if (typeof issuer !== "string" || issuer !== `${FIREBASE_ISSUER_PREFIX}${this.projectId}`) {
      throw new IdentityAssertionError("invalid");
    }

    const issuedAt = decoded.iat;
    const expiresAt = decoded.exp;
    if (typeof issuedAt !== "number" || !Number.isFinite(issuedAt) || typeof expiresAt !== "number" || !Number.isFinite(expiresAt)) {
      throw new IdentityAssertionError("invalid");
    }
    if (expiresAt * 1000 <= nowMs) {
      throw new IdentityAssertionError("expired");
    }
    // Reject tokens claiming an issue time materially in the future.
    if (issuedAt * 1000 > nowMs + 5 * 60 * 1000) {
      throw new IdentityAssertionError("invalid");
    }

    const email = decoded.email;
    if (typeof email !== "string" || !EMAIL_PATTERN.test(email.trim())) {
      throw new IdentityAssertionError("invalid");
    }
    if (decoded.email_verified !== true) {
      throw new IdentityAssertionError("email_not_verified");
    }

    return {
      externalSubjectId: subject.trim(),
      email: email.trim(),
      emailVerified: true,
      provider: this.provider,
      issuedAt: new Date(issuedAt * 1000),
      expiresAt: new Date(expiresAt * 1000),
    };
  }

  async verify(assertion: string): Promise<VerifiedIdentity> {
    if (typeof assertion !== "string" || assertion.trim().length === 0) {
      throw new IdentityAssertionError("missing");
    }

    let decoded: DecodedIdToken;
    try {
      decoded = await this.verifyToken(assertion.trim());
    } catch (error) {
      if (error instanceof IdentityAssertionError) {
        throw error;
      }
      throw new IdentityAssertionError(firebaseErrorReason(error));
    }
    return this.validateClaims(decoded);
  }
}

/** Build the configured Authentication Service identity verifier (ADR-003 current binding). */
export function createFirebaseIdentityAssertionVerifier(
  config: AuthenticationServiceConfig,
  options: FirebaseIdentityVerifierOptions = {},
): FirebaseIdentityAssertionVerifier {
  return new FirebaseIdentityAssertionVerifier(config, options);
}
