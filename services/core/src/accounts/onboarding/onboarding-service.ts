import { and, eq, isNull, or } from "drizzle-orm";

import type { AnalyticsDispatcher } from "../../analytics/index.js";
import {
  accounts,
  confirmedMemories,
  friendships,
  ownerProfiles,
  paymentMethods,
  personalAgents,
  policyRules,
} from "../../db/schema.js";
import { HttpError } from "../../http/errors.js";
import { createLogger, type Logger } from "../../http/logger.js";
import { emitAccountAnalyticsEvent } from "../auth/analytics.js";
import {
  projectAccountView,
  type AccountView,
} from "../auth/projections.js";
import type { AccountsDatabase } from "../auth/types.js";
import type { LegalService } from "../legal/legal-service.js";

export const ONBOARDING_STEPS = [
  "ownerProfile",
  "agentControls",
  "memory",
  "friendConnections",
  "paymentMethods",
] as const;

export type OnboardingStep = (typeof ONBOARDING_STEPS)[number];

export interface OnboardingStepState {
  readonly step: OnboardingStep;
  readonly complete: boolean;
}

/** Transport read model for Screen 11 setup checklist (C-009). */
export interface OnboardingStateView {
  readonly onboardingCompletedAt?: string;
  readonly steps: readonly OnboardingStepState[];
}

export interface OnboardingCompleteContext {
  readonly correlationId: string;
  readonly sessionId?: string;
  readonly platform?: string;
  readonly locale?: string;
}

export interface OnboardingServiceDependencies {
  readonly db: AccountsDatabase;
  readonly legalService: LegalService;
  readonly analytics: AnalyticsDispatcher;
  readonly logger?: Logger;
  readonly clock?: () => Date;
}

/**
 * Owner onboarding state and completion (C-009, FEAT-012). The setup checklist
 * is derived from owner records so it stays reopenable from Settings.
 */
export class OnboardingService {
  private readonly db: AccountsDatabase;
  private readonly legalService: LegalService;
  private readonly analytics: AnalyticsDispatcher;
  private readonly logger: Logger;
  private readonly clock: () => Date;

  constructor(dependencies: OnboardingServiceDependencies) {
    this.db = dependencies.db;
    this.legalService = dependencies.legalService;
    this.analytics = dependencies.analytics;
    this.logger = dependencies.logger ?? createLogger({ level: "info" });
    this.clock = dependencies.clock ?? (() => new Date());
  }

  private async stepCompletion(
    accountId: string,
  ): Promise<Record<OnboardingStep, boolean>> {
    const [
      profileRows,
      policyRows,
      memoryRows,
      friendshipRows,
      paymentRows,
    ] = await Promise.all([
      this.db
        .select({ id: ownerProfiles.id })
        .from(ownerProfiles)
        .where(eq(ownerProfiles.accountId, accountId))
        .limit(1),
      this.db
        .select({ id: policyRules.id })
        .from(policyRules)
        .where(eq(policyRules.accountId, accountId))
        .limit(1),
      this.db
        .select({ id: confirmedMemories.id })
        .from(confirmedMemories)
        .where(
          and(
            eq(confirmedMemories.accountId, accountId),
            eq(confirmedMemories.status, "active"),
          ),
        )
        .limit(1),
      this.db
        .select({ id: friendships.id })
        .from(friendships)
        .where(
          and(
            or(
              eq(friendships.accountAId, accountId),
              eq(friendships.accountBId, accountId),
            ),
            eq(friendships.status, "active"),
          ),
        )
        .limit(1),
      this.db
        .select({ id: paymentMethods.id })
        .from(paymentMethods)
        .where(
          and(
            eq(paymentMethods.accountId, accountId),
            eq(paymentMethods.status, "active"),
          ),
        )
        .limit(1),
    ]);

    return {
      ownerProfile: profileRows.length > 0,
      agentControls: policyRows.length > 0,
      memory: memoryRows.length > 0,
      friendConnections: friendshipRows.length > 0,
      paymentMethods: paymentRows.length > 0,
    };
  }

  async getOnboardingState(accountId: string): Promise<OnboardingStateView> {
    const [account] = await this.db
      .select()
      .from(accounts)
      .where(eq(accounts.id, accountId))
      .limit(1);
    if (account === undefined) {
      throw new HttpError(404, "account_not_found", "Account was not found.");
    }
    const completion = await this.stepCompletion(account.id);
    const state: {
      onboardingCompletedAt?: string;
      steps: OnboardingStepState[];
    } = {
      steps: ONBOARDING_STEPS.map((step) => ({ step, complete: completion[step] })),
    };
    if (account.onboardingCompletedAt !== null) {
      state.onboardingCompletedAt = account.onboardingCompletedAt.toISOString();
    }
    return state;
  }

  async completeOnboarding(
    accountId: string,
    context: OnboardingCompleteContext,
  ): Promise<AccountView> {
    const now = this.clock();
    const [account] = await this.db
      .select()
      .from(accounts)
      .where(eq(accounts.id, accountId))
      .limit(1);
    if (account === undefined) {
      throw new HttpError(404, "account_not_found", "Account was not found.");
    }
    if (account.status !== "active") {
      throw new HttpError(
        403,
        "account_inactive",
        "This account cannot complete onboarding right now.",
      );
    }
    if (!(await this.legalService.hasCurrentAcceptances(account.id))) {
      throw new HttpError(
        403,
        "legal_gate_required",
        "Accept the current legal documents before continuing.",
      );
    }
    const [agent] = await this.db
      .select()
      .from(personalAgents)
      .where(eq(personalAgents.accountId, account.id))
      .limit(1);
    if (agent === undefined || agent.status !== "active") {
      throw new HttpError(
        403,
        "agent_unavailable",
        "Your personal agent is not ready yet. Try again shortly.",
      );
    }

    if (account.onboardingCompletedAt !== null) {
      return projectAccountView(account);
    }

    const [updated] = await this.db
      .update(accounts)
      .set({ onboardingCompletedAt: now, updatedAt: now })
      .where(and(eq(accounts.id, account.id), isNull(accounts.onboardingCompletedAt)))
      .returning();
    if (updated === undefined) {
      const [current] = await this.db
        .select()
        .from(accounts)
        .where(eq(accounts.id, account.id))
        .limit(1);
      if (current === undefined) {
        throw new HttpError(404, "account_not_found", "Account was not found.");
      }
      return projectAccountView(current);
    }

    await emitAccountAnalyticsEvent(
      this.analytics,
      this.logger,
      {
        correlationId: context.correlationId,
        accountId: updated.id,
        occurredAt: now,
        locale: updated.locale,
        ...(context.sessionId === undefined ? {} : { sessionId: context.sessionId }),
        ...(context.platform === undefined ? {} : { platform: context.platform }),
      },
      "onboarding_completed",
      { accountId: updated.id },
    );
    return projectAccountView(updated);
  }
}

export function createOnboardingService(
  dependencies: OnboardingServiceDependencies,
): OnboardingService {
  return new OnboardingService(dependencies);
}
