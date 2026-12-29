import type { EmailChangeCodeArtifact, EmailChangeCodeStore } from "./types.js";

/**
 * In-process private email-change verification code storage (NFR-048).
 *
 * A single active code exists per account; saving a new code replaces and
 * invalidates the previous one. Only hashed codes are stored and expired
 * artifacts are purged lazily on every operation. The interface is
 * provider-neutral so durable private auth storage can replace it without
 * changing domain code.
 */
export class InMemoryEmailChangeCodeStore implements EmailChangeCodeStore {
  private readonly codes = new Map<string, EmailChangeCodeArtifact>();

  private purge(now: Date): void {
    const nowMs = now.getTime();
    for (const [accountId, artifact] of this.codes) {
      if (artifact.expiresAt.getTime() <= nowMs) {
        this.codes.delete(accountId);
      }
    }
  }

  async save(artifact: EmailChangeCodeArtifact): Promise<void> {
    this.purge(artifact.createdAt);
    this.codes.set(artifact.accountId, artifact);
  }

  async find(accountId: string, now: Date): Promise<EmailChangeCodeArtifact | null> {
    this.purge(now);
    return this.codes.get(accountId) ?? null;
  }

  async delete(accountId: string): Promise<void> {
    this.codes.delete(accountId);
  }
}
