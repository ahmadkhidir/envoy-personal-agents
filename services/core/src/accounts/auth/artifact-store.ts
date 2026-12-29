import type {
  AuthArtifactStore,
  ContinuationArtifact,
  MfaChallengeArtifact,
  RefreshTokenLookup,
  SessionCredentialArtifact,
} from "./types.js";

interface RefreshIndexEntry {
  readonly sessionId: string;
  readonly current: boolean;
}

/**
 * In-process private authentication artifact storage (NFR-048).
 *
 * Only hashes of codes and tokens are held; raw credentials never reach the
 * store. Entries are single-use where required and are purged lazily on every
 * operation once expired, so no artifact survives past its deadline. The
 * interface is provider-neutral so a durable private store can replace it
 * without changing domain code.
 */
export class InMemoryAuthArtifactStore implements AuthArtifactStore {
  private readonly mfaChallenges = new Map<string, MfaChallengeArtifact>();
  private readonly continuations = new Map<string, ContinuationArtifact>();
  private readonly sessions = new Map<string, SessionCredentialArtifact>();
  private readonly accessIndex = new Map<string, string>();
  private readonly refreshIndex = new Map<string, RefreshIndexEntry>();

  private purge(now: Date): void {
    const nowMs = now.getTime();
    for (const [id, challenge] of this.mfaChallenges) {
      const keepUntil = Math.max(
        challenge.expiresAt.getTime(),
        challenge.lockedUntil?.getTime() ?? challenge.expiresAt.getTime(),
      );
      if (keepUntil <= nowMs) {
        this.mfaChallenges.delete(id);
      }
    }
    for (const [hash, continuation] of this.continuations) {
      if (continuation.expiresAt.getTime() <= nowMs) {
        this.continuations.delete(hash);
      }
    }
  }

  async purgeExpiredSessions(now: Date): Promise<SessionCredentialArtifact[]> {
    this.purge(now);
    const nowMs = now.getTime();
    const expired: SessionCredentialArtifact[] = [];
    for (const [sessionId, session] of this.sessions) {
      const expiresAt = Math.max(
        session.idleExpiresAt.getTime(),
        session.refreshExpiresAt.getTime(),
      );
      if (expiresAt <= nowMs) {
        this.removeSessionIndexes(session);
        this.sessions.delete(sessionId);
        expired.push(session);
      }
    }
    return expired;
  }

  private removeSessionIndexes(session: SessionCredentialArtifact): void {
    this.accessIndex.delete(session.accessTokenHash);
    this.refreshIndex.delete(session.refreshTokenHash);
    for (const hash of session.previousRefreshTokenHashes) {
      this.refreshIndex.delete(hash);
    }
  }

  async saveMfaChallenge(challenge: MfaChallengeArtifact): Promise<void> {
    this.purge(challenge.createdAt);
    this.mfaChallenges.set(challenge.id, challenge);
  }

  async getMfaChallenge(id: string, now: Date): Promise<MfaChallengeArtifact | null> {
    this.purge(now);
    return this.mfaChallenges.get(id) ?? null;
  }

  async saveMfaChallengeAttempt(
    id: string,
    attempts: number,
    lockedUntil: Date | null,
    now: Date,
  ): Promise<void> {
    this.purge(now);
    const existing = this.mfaChallenges.get(id);
    if (existing === undefined) {
      return;
    }
    this.mfaChallenges.set(id, { ...existing, attempts, lockedUntil });
  }

  async deleteMfaChallenge(id: string): Promise<void> {
    this.mfaChallenges.delete(id);
  }

  async saveContinuation(artifact: ContinuationArtifact): Promise<void> {
    this.purge(artifact.createdAt);
    this.continuations.set(artifact.tokenHash, artifact);
  }

  async findContinuation(tokenHash: string, now: Date): Promise<ContinuationArtifact | null> {
    this.purge(now);
    const artifact = this.continuations.get(tokenHash);
    if (artifact === undefined || artifact.expiresAt.getTime() <= now.getTime()) {
      return null;
    }
    return artifact;
  }

  async consumeContinuation(tokenHash: string, now: Date): Promise<ContinuationArtifact | null> {
    const artifact = await this.findContinuation(tokenHash, now);
    if (artifact === null) {
      return null;
    }
    this.continuations.delete(tokenHash);
    return artifact;
  }

  async saveSessionCredentials(artifact: SessionCredentialArtifact): Promise<void> {
    this.purge(artifact.createdAt);
    const existing = this.sessions.get(artifact.sessionId);
    if (existing !== undefined) {
      this.removeSessionIndexes(existing);
    }
    this.sessions.set(artifact.sessionId, artifact);
    this.accessIndex.set(artifact.accessTokenHash, artifact.sessionId);
    this.refreshIndex.set(artifact.refreshTokenHash, {
      sessionId: artifact.sessionId,
      current: true,
    });
    for (const previous of artifact.previousRefreshTokenHashes) {
      this.refreshIndex.set(previous, { sessionId: artifact.sessionId, current: false });
    }
  }

  async findSessionByAccessTokenHash(
    hash: string,
    now: Date,
  ): Promise<SessionCredentialArtifact | null> {
    this.purge(now);
    const sessionId = this.accessIndex.get(hash);
    if (sessionId === undefined) {
      return null;
    }
    return this.sessions.get(sessionId) ?? null;
  }

  async findSessionByRefreshTokenHash(
    hash: string,
    now: Date,
  ): Promise<RefreshTokenLookup | null> {
    this.purge(now);
    const entry = this.refreshIndex.get(hash);
    if (entry === undefined) {
      return null;
    }
    const record = this.sessions.get(entry.sessionId);
    if (record === undefined) {
      return null;
    }
    return { record, isCurrent: entry.current && record.refreshTokenHash === hash };
  }

  async updateSessionCredentials(artifact: SessionCredentialArtifact): Promise<void> {
    this.purge(artifact.lastUsedAt);
    const existing = this.sessions.get(artifact.sessionId);
    if (existing !== undefined) {
      this.removeSessionIndexes(existing);
    }
    this.sessions.set(artifact.sessionId, artifact);
    this.accessIndex.set(artifact.accessTokenHash, artifact.sessionId);
    for (const previous of artifact.previousRefreshTokenHashes) {
      this.refreshIndex.set(previous, { sessionId: artifact.sessionId, current: false });
    }
    this.refreshIndex.set(artifact.refreshTokenHash, {
      sessionId: artifact.sessionId,
      current: true,
    });
  }

  async revokeSessionCredentials(sessionId: string, revokedAt: Date): Promise<void> {
    this.purge(revokedAt);
    const existing = this.sessions.get(sessionId);
    if (existing === undefined) {
      return;
    }
    this.sessions.set(sessionId, { ...existing, revokedAt: existing.revokedAt ?? revokedAt });
  }

  async revokeAllSessionCredentialsForAccount(accountId: string, revokedAt: Date): Promise<void> {
    this.purge(revokedAt);
    for (const [sessionId, existing] of this.sessions) {
      if (existing.accountId === accountId) {
        this.sessions.set(sessionId, {
          ...existing,
          revokedAt: existing.revokedAt ?? revokedAt,
        });
      }
    }
  }
}
