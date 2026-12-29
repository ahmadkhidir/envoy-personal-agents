import { cert, getApps, initializeApp, type App } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";

import {
  ConfigError,
  validateAuthenticationServiceConfig,
  type AuthenticationServiceConfig,
} from "../../config/index.js";
import {
  AuthenticationServiceError,
  type AuthenticationServiceAccountManager,
} from "./types.js";

export interface FirebaseAccountUpdateProperties {
  readonly email?: string;
  readonly emailVerified?: boolean;
  readonly password?: string;
}

/** Injectable write boundary so tests never make live Firebase calls. */
export type FirebaseUpdateUser = (
  uid: string,
  properties: FirebaseAccountUpdateProperties,
) => Promise<void>;

export interface FirebaseAccountManagerOptions {
  readonly app?: App;
  readonly updateUser?: FirebaseUpdateUser;
}

/**
 * Firebase Admin account write adapter (ADR-003 current Authentication
 * Service binding). Isolates provider SDK usage behind the provider-neutral
 * account manager; credentials and provider error details never escape.
 */
export class FirebaseAccountManager implements AuthenticationServiceAccountManager {
  readonly provider = "firebase" as const;
  private readonly updateUser: FirebaseUpdateUser;

  constructor(config: AuthenticationServiceConfig, options: FirebaseAccountManagerOptions = {}) {
    const validated = validateAuthenticationServiceConfig(config);
    if (options.updateUser !== undefined) {
      this.updateUser = options.updateUser;
      return;
    }

    let app: App;
    try {
      app = options.app ?? FirebaseAccountManager.initializeApp(validated);
    } catch (error) {
      if (error instanceof ConfigError) {
        throw error;
      }
      throw new ConfigError(["FIREBASE_PRIVATE_KEY: Must be a valid PEM private key."]);
    }
    const auth = getAuth(app);
    this.updateUser = async (uid, properties) => {
      await auth.updateUser(uid, properties);
    };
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

  private async run(operation: () => Promise<void>): Promise<void> {
    try {
      await operation();
    } catch (error) {
      const code =
        error !== null && typeof error === "object" && "code" in error
          ? (error as { readonly code?: unknown }).code
          : undefined;
      const unavailableCodes = new Set([
        "auth/internal-error",
        "auth/service-unavailable",
        "auth/network-request-failed",
        "auth/quota-exceeded",
        "auth/too-many-requests",
      ]);
      if (typeof code === "string" && code.startsWith("auth/") && !unavailableCodes.has(code)) {
        throw new AuthenticationServiceError(
          "rejected",
          "The authentication service did not accept that change.",
        );
      }
      throw new AuthenticationServiceError(
        "unavailable",
        "The authentication service is temporarily unavailable. Try again shortly.",
      );
    }
  }

  async updateEmail(input: {
    readonly externalSubjectId: string;
    readonly email: string;
  }): Promise<void> {
    await this.run(() =>
      this.updateUser(input.externalSubjectId, {
        email: input.email,
        emailVerified: true,
      }),
    );
  }

  async updateCredential(input: {
    readonly externalSubjectId: string;
    readonly newCredential: string;
  }): Promise<void> {
    await this.run(() =>
      this.updateUser(input.externalSubjectId, { password: input.newCredential }),
    );
  }
}
