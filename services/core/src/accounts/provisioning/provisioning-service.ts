import { randomUUID } from "node:crypto";

import { eq } from "drizzle-orm";

import type { AnalyticsDispatcher } from "../../analytics/index.js";
import { accounts, personalAgents } from "../../db/schema.js";
import type { PersonalAgent } from "../../db/schema.js";
import { HttpError } from "../../http/errors.js";
import { createLogger, type Logger } from "../../http/logger.js";
import { emitAccountAnalyticsEvent } from "../auth/analytics.js";
import type {
  AccountsDatabase,
  PersonalAgentProvisioner,
  ProvisionedPersonalAgent,
  ProvisioningContext,
} from "../auth/types.js";
import type { LegalService } from "../legal/legal-service.js";

export interface ProvisioningServiceDependencies {
  readonly db: AccountsDatabase;
  readonly legalService: LegalService;
  readonly analytics: AnalyticsDispatcher;
  readonly logger?: Logger;
  readonly clock?: () => Date;
}

/**
 * Idempotent provisioning of the single PersonalAgent per Account
 * (FEAT-001, C-010). Missing owner, inactive account, or unmet legal gate
 * refuses provisioning without creating a record.
 */
export class ProvisioningService implements PersonalAgentProvisioner {
  private readonly db: AccountsDatabase;
  private readonly legalService: LegalService;
  private readonly analytics: AnalyticsDispatcher;
  private readonly logger: Logger;
  private readonly clock: () => Date;

  constructor(dependencies: ProvisioningServiceDependencies) {
    this.db = dependencies.db;
    this.legalService = dependencies.legalService;
    this.analytics = dependencies.analytics;
    this.logger = dependencies.logger ?? createLogger({ level: "info" });
    this.clock = dependencies.clock ?? (() => new Date());
  }

  async provision(
    accountId: string,
    context: ProvisioningContext,
  ): Promise<ProvisionedPersonalAgent> {
    if (typeof accountId !== "string" || accountId.trim().length === 0) {
      throw new HttpError(422, "owner_required", "An owner account is required.");
    }
    const now = this.clock();
    const [account] = await this.db
      .select()
      .from(accounts)
      .where(eq(accounts.id, accountId))
      .limit(1);
    if (account === undefined) {
      throw new HttpError(404, "owner_not_found", "The owner account was not found.");
    }
    if (account.status !== "active") {
      throw new HttpError(
        403,
        "account_inactive",
        "This account cannot provision a personal agent right now.",
      );
    }
    if (!(await this.legalService.hasCurrentAcceptances(account.id))) {
      throw new HttpError(
        403,
        "legal_gate_required",
        "Accept the current legal documents before provisioning your personal agent.",
      );
    }

    const inserted = await this.db
      .insert(personalAgents)
      .values({
        id: randomUUID(),
        accountId: account.id,
        status: "active",
        createdAt: now,
        updatedAt: now,
      })
      .onConflictDoNothing({ target: personalAgents.accountId })
      .returning();
    let agent = inserted[0];
    let created = false;
    if (agent !== undefined) {
      created = true;
    } else {
      const [existing] = await this.db
        .select()
        .from(personalAgents)
        .where(eq(personalAgents.accountId, account.id))
        .limit(1);
      agent = existing;
    }
    if (agent === undefined) {
      throw new HttpError(500, "internal_error", "Something went wrong. Please try again.");
    }

    if (created) {
      await emitAccountAnalyticsEvent(
        this.analytics,
        this.logger,
        {
          correlationId: context.correlationId,
          accountId: account.id,
          occurredAt: now,
          locale: account.locale,
          ...(context.sessionId === undefined ? {} : { sessionId: context.sessionId }),
          ...(context.platform === undefined ? {} : { platform: context.platform }),
        },
        "account_created",
        { accountId: account.id },
      );
    }
    return { agent, created };
  }

  async getPersonalAgent(accountId: string): Promise<PersonalAgent | null> {
    const [agent] = await this.db
      .select()
      .from(personalAgents)
      .where(eq(personalAgents.accountId, accountId))
      .limit(1);
    return agent ?? null;
  }
}

export function createProvisioningService(
  dependencies: ProvisioningServiceDependencies,
): ProvisioningService {
  return new ProvisioningService(dependencies);
}
