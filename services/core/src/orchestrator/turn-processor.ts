import { randomUUID } from "node:crypto";

import { desc, eq } from "drizzle-orm";

import type { AnalyticsDispatcher } from "../analytics/index.js";
import { sessionMessages, type SessionMessage } from "../db/schema.js";
import { HttpError } from "../http/errors.js";
import { createLogger, type Logger } from "../http/logger.js";
import {
  FEAT003_ADD_PARTICIPANT_PROPOSAL_OUTPUT_SCHEMA,
  FEAT003_FRIEND_THREAD_PROPOSAL_OUTPUT_SCHEMA,
  FEAT003_MEMORY_PROPOSAL_OUTPUT_SCHEMA,
  FEAT003_SESSION_SEARCH_OUTPUT_SCHEMA,
  FEAT003_TURN_ANSWER_OUTPUT_SCHEMA,
  type ModelGateway,
  type ModelStepContext,
} from "../model-gateway/index.js";
import {
  createPolicyEngine,
  type PolicyActionCategory,
  type PolicyEngine,
} from "../policy/index.js";
import {
  createRetrievalService,
  type OwnerSessionRetrievalContext,
  type RetrievalService,
} from "../retrieval/index.js";
import {
  FriendThreadProposalSchema,
  AddParticipantProposalSchema,
  projectSessionMessage,
} from "../sessions/index.js";
import type {
  OwnerSessionTurnInput,
  OwnerSessionTurnProcessor,
} from "../sessions/types.js";
import type {
  AddParticipantProposal,
  FriendThreadProposal,
  MemoryProposal,
  SessionMessageView,
  SessionTurnResult,
} from "../sessions/contracts.js";
import { emitFriendThreadProposedEvent } from "./analytics.js";
import { buildTurnContext, type TurnIntentKind } from "./context.js";
import {
  classifyTurnIntent,
  detectMemoryRecall,
  detectRequestedPolicyAction,
  isInformationalOwnerQuestion,
  memoryMatchesRecall,
  searchTerms,
} from "./intent.js";
import {
  loadEligibleFriends,
  loadOwnedThreads,
  resolveAddParticipantTarget,
  resolveProposalParticipants,
} from "./participants.js";
import {
  DEFAULT_TURN_CONTEXT_MAX_CHARS,
  DEFAULT_TURN_CONTEXT_MAX_MESSAGES,
  type EligibleFriend,
  type OrchestratorDatabase,
  type OwnerSessionTurnProcessorDependencies,
} from "./types.js";

/** Fallback copy shown by FEAT-003 when no usable model output exists. */
export const TURN_FALLBACK_MESSAGE =
  "I couldn't complete that just now. Please try rephrasing or clarifying your request.";

/** Deterministic answer when no confirmed memory covers a recall question (FEAT-003, FEAT-010). */
export const UNCONFIRMED_MEMORY_ANSWER =
  "That detail is not confirmed. I don't have a confirmed memory about it, so I won't guess.";

const ACTION_CATEGORY_LABELS: Readonly<Record<PolicyActionCategory, string>> = {
  messaging: "messaging",
  scheduling: "scheduling",
  dataSharing: "data sharing",
  purchases: "purchases",
};

/**
 * Acting personal agent identity and AI disclosure header persisted on every
 * personal-agent SessionMessage (FEAT-003, FEAT-006, NFR-025). Envoy
 * disclosure rules always win over owner response design, so this header is
 * never model-controlled.
 */
export function formatAgentMessageBody(personalAgentId: string, content: string): string {
  return `Acting personal agent (AI) · ${personalAgentId}\n\n${content.trim()}`;
}

class UnusableModelOutputError extends Error {
  constructor() {
    super("Unusable model output.");
    this.name = "UnusableModelOutputError";
  }
}

function nextTimestampAfter(previous: Date | undefined, anchor: Date): Date {
  if (previous === undefined) {
    return anchor;
  }
  return anchor.getTime() > previous.getTime()
    ? anchor
    : new Date(previous.getTime() + 1);
}

function truncateBody(body: string): string {
  return body.length <= 10_000 ? body : body.slice(0, 10_000);
}

function parseSearchResults(
  context: OwnerSessionRetrievalContext,
  ownerRequest: string,
  ownerMessageId: string,
): SessionMessageView[] {
  const earlier = context.messages.filter(
    (message) =>
      message.id !== ownerMessageId &&
      message.ownerSessionId === context.session.id,
  );
  const terms = searchTerms(ownerRequest);
  if (terms.length === 0) {
    return earlier;
  }
  return earlier.filter((message) => {
    const body = message.body.toLowerCase();
    return terms.some((term) => body.includes(term));
  });
}

function declineExplanation(
  category: PolicyActionCategory,
  friend: EligibleFriend | null,
  reason: "matchedDeny" | "noMatchingRule",
): string {
  const label = ACTION_CATEGORY_LABELS[category];
  const withFriend = friend === null ? label : `${label} with ${friend.displayName}`;
  if (reason === "matchedDeny") {
    return `That conflicts with your policy for ${withFriend}, so I can't do that. You can update this in Agent Controls.`;
  }
  return `No permission in your policy covers ${withFriend}, so I can't do that. You can add permission in Agent Controls.`;
}

function promptIdForIntent(intent: TurnIntentKind) {
  switch (intent) {
    case "turnAnswer":
      return "feat003.turnAnswer" as const;
    case "currentSessionSearch":
      return "feat003.currentSessionSearch" as const;
    case "memoryProposal":
      return "feat003.memoryProposal" as const;
    case "friendThreadProposal":
      return "feat003.friendThreadProposal" as const;
    case "addParticipantProposal":
      return "feat003.addParticipantProposal" as const;
  }
}

/**
 * OwnerSessionTurnProcessor implementation (FEAT-003, FEAT-004, FEAT-006,
 * FEAT-010, C-027, NFR-016, NFR-020, NFR-025, NFR-046).
 *
 * Builds a bounded turn context from Retrieval and Session Search only,
 * enforces policy conflicts and confirmed-memory truthfulness, calls only the
 * Model Gateway pinned model with versioned prompts, persists the acting
 * personal agent's SessionMessage with its AI disclosure header, and stores
 * friend-thread and add-participant proposals as private ephemeral drafts.
 * Nothing is invited, messaged, threaded, added, or remembered before owner
 * confirmation.
 */
export class OwnerSessionTurnProcessorService
  implements OwnerSessionTurnProcessor
{
  private readonly db: OrchestratorDatabase;
  private readonly modelGateway: ModelGateway;
  private readonly analytics: AnalyticsDispatcher;
  private readonly proposalDraftStore: OwnerSessionTurnProcessorDependencies["proposalDraftStore"];
  private readonly retrieval: RetrievalService;
  private readonly policyEngine: PolicyEngine;
  private readonly logger: Logger;
  private readonly clock: () => Date;
  private readonly maxContextChars: number;
  private readonly maxContextMessages: number;

  constructor(dependencies: OwnerSessionTurnProcessorDependencies) {
    this.db = dependencies.db;
    this.modelGateway = dependencies.modelGateway;
    this.analytics = dependencies.analytics;
    this.proposalDraftStore = dependencies.proposalDraftStore;
    this.retrieval =
      dependencies.retrieval ??
      createRetrievalService({
        db: dependencies.db,
        ...(dependencies.maxContextMessages === undefined
          ? {}
          : { maxMessages: dependencies.maxContextMessages }),
      });
    this.policyEngine =
      dependencies.policyEngine ?? createPolicyEngine({ db: dependencies.db });
    this.logger = dependencies.logger ?? createLogger({ level: "info" });
    this.clock = dependencies.clock ?? (() => new Date());
    this.maxContextChars =
      dependencies.maxContextChars ?? DEFAULT_TURN_CONTEXT_MAX_CHARS;
    this.maxContextMessages =
      dependencies.maxContextMessages ?? DEFAULT_TURN_CONTEXT_MAX_MESSAGES;
  }

  private async persistAgentMessage(
    input: OwnerSessionTurnInput,
    content: string,
  ): Promise<SessionMessageView> {
    const [latest] = await this.db
      .select({ createdAt: sessionMessages.createdAt })
      .from(sessionMessages)
      .where(eq(sessionMessages.ownerSessionId, input.ownerSessionId))
      .orderBy(desc(sessionMessages.createdAt), desc(sessionMessages.id))
      .limit(1);
    const ownerMessageTime = Date.parse(input.ownerMessage.createdAt);
    const anchor = new Date(
      Math.max(
        this.clock().getTime(),
        input.now.getTime(),
        Number.isNaN(ownerMessageTime) ? 0 : ownerMessageTime,
      ),
    );
    const createdAt = nextTimestampAfter(latest?.createdAt, anchor);
    const body = truncateBody(formatAgentMessageBody(input.personalAgentId, content));

    const [inserted] = await this.db
      .insert(sessionMessages)
      .values({
        id: randomUUID(),
        ownerSessionId: input.ownerSessionId,
        senderKind: "personalAgent",
        senderAccountId: input.accountId,
        senderPersonalAgentId: input.personalAgentId,
        body,
        createdAt,
      })
      .returning();
    if (inserted === undefined) {
      throw new HttpError(
        500,
        "internal_error",
        "Something went wrong. Please try again.",
      );
    }
    return this.projectAgentMessage(inserted);
  }

  private projectAgentMessage(row: SessionMessage): SessionMessageView {
    return projectSessionMessage(row);
  }

  private modelStepContext(input: OwnerSessionTurnInput): ModelStepContext {
    return {
      correlationId: input.correlationId,
      accountId: input.accountId,
      personalAgentId: input.personalAgentId,
      ownerSessionId: input.ownerSessionId,
      ...(input.sessionId === undefined ? {} : { sessionId: input.sessionId }),
      ...(input.platform === undefined ? {} : { platform: input.platform }),
      ...(input.locale === undefined ? {} : { locale: input.locale }),
    };
  }

  private failedTurn(
    input: OwnerSessionTurnInput,
    agentMessage: SessionMessageView,
  ): SessionTurnResult {
    return {
      status: "failed",
      ownerMessage: input.ownerMessage,
      agentMessage,
    };
  }

  async process(input: OwnerSessionTurnInput): Promise<SessionTurnResult> {
    const log = this.logger.child(input.correlationId);
    const context = await this.retrieval.getOwnerSessionContext({
      accountId: input.accountId,
      ownerSessionId: input.ownerSessionId,
      personalAgentId: input.personalAgentId,
      maxMessages: this.maxContextMessages,
    });
    const eligibleFriends = await loadEligibleFriends(this.db, input.accountId);
    const intent = classifyTurnIntent(input.ownerMessage.body, eligibleFriends);
    const informationalQuestion = isInformationalOwnerQuestion(
      input.ownerMessage.body,
    );
    const recallQuery =
      intent === "turnAnswer" ? detectMemoryRecall(input.ownerMessage.body) : null;

    // Deterministic policy gate for explicit action requests (FEAT-003 policy
    // conflict edge case, FEAT-006, NFR-016). Informational questions that
    // merely mention an appointment, book, message, email, sharing, payment,
    // or purchase stay model-answered; search and memory proposals are not
    // agent actions; proposals for a thread still pass this gate before any
    // thread proposal is presented.
    if (
      !informationalQuestion &&
      recallQuery === null &&
      intent !== "currentSessionSearch" &&
      intent !== "memoryProposal"
    ) {
      const requested = detectRequestedPolicyAction(
        input.ownerMessage.body,
        eligibleFriends,
      );
      if (requested !== null) {
        const evaluation = await this.policyEngine.evaluate({
          accountId: input.accountId,
          personalAgentId: input.personalAgentId,
          actionCategory: requested.category,
          ...(requested.counterparty === null
            ? {}
            : { counterpartyAccountId: requested.counterparty.accountId }),
        });
        if (
          evaluation.decision === "deny" &&
          (evaluation.reason === "matchedDeny" ||
            evaluation.reason === "noMatchingRule")
        ) {
          const content = declineExplanation(
            requested.category,
            requested.counterparty,
            evaluation.reason,
          );
          const agentMessage = await this.persistAgentMessage(input, content);
          log.info("orchestrator.turn.policy_declined", {
            promptId: "policy_gate",
            actionCategory: requested.category,
            reason: evaluation.reason,
          });
          return {
            status: "completed",
            ownerMessage: input.ownerMessage,
            agentMessage,
          };
        }
      }
    }

    const recallMiss =
      recallQuery !== null &&
      !memoryMatchesRecall(context.confirmedMemories, recallQuery);
    const existingThreads =
      intent === "addParticipantProposal"
        ? await loadOwnedThreads(this.db, input.accountId)
        : [];
    const promptId = promptIdForIntent(intent);
    const contextText = buildTurnContext({
      context,
      ownerRequest: input.ownerMessage.body,
      ownerMessageId: input.ownerMessage.id,
      intent,
      maxChars: this.maxContextChars,
      recallMiss,
      eligibleFriends:
        intent === "friendThreadProposal" || intent === "addParticipantProposal"
          ? eligibleFriends
          : [],
      existingThreads,
    });

    let result;
    try {
      result = await this.modelGateway.complete({
        promptId,
        input: contextText,
        context: this.modelStepContext(input),
      });
    } catch (error) {
      log.warn("orchestrator.turn.model_error", {
        promptId,
        errorName: error instanceof Error ? error.name : "UnknownError",
      });
      const agentMessage = await this.persistAgentMessage(
        input,
        TURN_FALLBACK_MESSAGE,
      );
      return this.failedTurn(input, agentMessage);
    }

    if (result.status === "fallback") {
      log.info("orchestrator.turn.fallback", {
        promptId,
        reason: result.reason,
      });
      const message =
        result.message.trim().length > 0 ? result.message : TURN_FALLBACK_MESSAGE;
      const agentMessage = await this.persistAgentMessage(input, message);
      return this.failedTurn(input, agentMessage);
    }

    try {
      switch (intent) {
        case "currentSessionSearch": {
          const parsed = FEAT003_SESSION_SEARCH_OUTPUT_SCHEMA.safeParse(result.output);
          if (!parsed.success) {
            throw new UnusableModelOutputError();
          }
          const searchResults = parseSearchResults(
            context,
            input.ownerMessage.body,
            input.ownerMessage.id,
          );
          const agentMessage = await this.persistAgentMessage(
            input,
            parsed.data.result,
          );
          log.info("orchestrator.turn.completed", {
            promptId,
            promptVersion: result.metadata.promptVersion,
            modelUsageRecordId: result.metadata.modelUsageRecordId,
            proposalKind: "none",
          });
          return {
            status: "completed",
            ownerMessage: input.ownerMessage,
            agentMessage,
            searchResults,
          };
        }

        case "memoryProposal": {
          const parsed = FEAT003_MEMORY_PROPOSAL_OUTPUT_SCHEMA.safeParse(
            result.output,
          );
          if (!parsed.success) {
            throw new UnusableModelOutputError();
          }
          const memoryProposal: MemoryProposal = {
            label: parsed.data.label,
            detailText: parsed.data.detailText,
          };
          // Never saved as ConfirmedMemory before explicit confirmation (FEAT-003, FEAT-010).
          const content = `I can propose remembering this detail: ${memoryProposal.label} — ${memoryProposal.detailText}. Confirm, correct, or dismiss it before anything is saved.`;
          const agentMessage = await this.persistAgentMessage(input, content);
          log.info("orchestrator.turn.completed", {
            promptId,
            promptVersion: result.metadata.promptVersion,
            modelUsageRecordId: result.metadata.modelUsageRecordId,
            proposalKind: "memory",
          });
          return {
            status: "completed",
            ownerMessage: input.ownerMessage,
            agentMessage,
            memoryProposal,
          };
        }

        case "friendThreadProposal": {
          const parsed = FEAT003_FRIEND_THREAD_PROPOSAL_OUTPUT_SCHEMA.safeParse(
            result.output,
          );
          if (!parsed.success || parsed.data.purpose.length > 500) {
            throw new UnusableModelOutputError();
          }
          const participants = resolveProposalParticipants(
            parsed.data.participants,
            eligibleFriends,
          );
          if (participants === null) {
            throw new UnusableModelOutputError();
          }
          // Stable id assigned at proposal presentation and reused by the
          // confirmation path when the FriendThread is created (EVT-006 funnel).
          const friendThreadId = randomUUID();
          const draft = await this.proposalDraftStore.create({
            accountId: input.accountId,
            ownerSessionId: input.ownerSessionId,
            kind: "friendThread",
            payload: {
              friendThreadId,
              purpose: parsed.data.purpose,
              participants: participants.map((participant) => ({
                accountId: participant.accountId,
                personalAgentId: participant.personalAgentId,
                displayName: participant.displayName,
              })),
            },
            now: input.now,
          });
          const proposal: FriendThreadProposal = {
            proposalId: draft.proposalId,
            purpose: parsed.data.purpose,
            participants: participants.map((participant) => ({
              accountId: participant.accountId,
              personalAgentId: participant.personalAgentId,
              displayName: participant.displayName,
            })),
          };
          if (!FriendThreadProposalSchema.safeParse(proposal).success) {
            throw new UnusableModelOutputError();
          }
          const content = `I've drafted a friend-thread proposal: "${proposal.purpose}". Nothing is sent or created until you confirm it.`;
          const agentMessage = await this.persistAgentMessage(input, content);
          await emitFriendThreadProposedEvent(
            this.analytics,
            this.logger,
            {
              correlationId: input.correlationId,
              accountId: input.accountId,
              ownerSessionId: input.ownerSessionId,
              ...(input.sessionId === undefined ? {} : { sessionId: input.sessionId }),
              ...(input.platform === undefined ? {} : { platform: input.platform }),
              ...(input.locale === undefined ? {} : { locale: input.locale }),
              occurredAt: input.now,
            },
            friendThreadId,
          );
          log.info("orchestrator.turn.completed", {
            promptId,
            promptVersion: result.metadata.promptVersion,
            modelUsageRecordId: result.metadata.modelUsageRecordId,
            proposalKind: "friendThread",
          });
          return {
            status: "completed",
            ownerMessage: input.ownerMessage,
            agentMessage,
            friendThreadProposal: proposal,
          };
        }

        case "addParticipantProposal": {
          const parsed = FEAT003_ADD_PARTICIPANT_PROPOSAL_OUTPUT_SCHEMA.safeParse(
            result.output,
          );
          if (!parsed.success) {
            throw new UnusableModelOutputError();
          }
          const target = await resolveAddParticipantTarget(
            this.db,
            {
              friendThreadId: parsed.data.friendThreadId,
              accountId: parsed.data.accountId,
            },
            eligibleFriends,
            existingThreads,
          );
          if (target === null) {
            throw new UnusableModelOutputError();
          }
          const draft = await this.proposalDraftStore.create({
            accountId: input.accountId,
            ownerSessionId: input.ownerSessionId,
            kind: "addParticipant",
            payload: {
              friendThreadId: target.thread.friendThreadId,
              ownerSessionId: input.ownerSessionId,
              accountId: target.friend.accountId,
              personalAgentId: target.friend.personalAgentId,
              displayName: target.friend.displayName,
              purpose: target.thread.purpose,
            },
            now: input.now,
          });
          const proposal: AddParticipantProposal = {
            proposalId: draft.proposalId,
            friendThreadId: target.thread.friendThreadId,
            ownerSessionId: input.ownerSessionId,
            accountId: target.friend.accountId,
            personalAgentId: target.friend.personalAgentId,
            displayName: target.friend.displayName,
            purpose: target.thread.purpose,
          };
          if (!AddParticipantProposalSchema.safeParse(proposal).success) {
            throw new UnusableModelOutputError();
          }
          const content = `I've drafted a proposal to add ${target.friend.displayName} to "${target.thread.purpose}". Nothing is sent or added until you confirm it.`;
          const agentMessage = await this.persistAgentMessage(input, content);
          log.info("orchestrator.turn.completed", {
            promptId,
            promptVersion: result.metadata.promptVersion,
            modelUsageRecordId: result.metadata.modelUsageRecordId,
            proposalKind: "addParticipant",
          });
          return {
            status: "completed",
            ownerMessage: input.ownerMessage,
            agentMessage,
            addParticipantProposal: proposal,
          };
        }

        case "turnAnswer": {
          const parsed = FEAT003_TURN_ANSWER_OUTPUT_SCHEMA.safeParse(result.output);
          if (!parsed.success) {
            throw new UnusableModelOutputError();
          }
          const answer = recallMiss ? UNCONFIRMED_MEMORY_ANSWER : parsed.data.answer;
          const agentMessage = await this.persistAgentMessage(input, answer);
          log.info("orchestrator.turn.completed", {
            promptId,
            promptVersion: result.metadata.promptVersion,
            modelUsageRecordId: result.metadata.modelUsageRecordId,
            proposalKind: "none",
          });
          return {
            status: "completed",
            ownerMessage: input.ownerMessage,
            agentMessage,
          };
        }
      }
    } catch (error) {
      if (!(error instanceof UnusableModelOutputError)) {
        throw error;
      }
      log.warn("orchestrator.turn.unusable_output", { promptId, intent });
      const agentMessage = await this.persistAgentMessage(
        input,
        TURN_FALLBACK_MESSAGE,
      );
      return this.failedTurn(input, agentMessage);
    }
  }
}

export function createOwnerSessionTurnProcessor(
  dependencies: OwnerSessionTurnProcessorDependencies,
): OwnerSessionTurnProcessor {
  return new OwnerSessionTurnProcessorService(dependencies);
}
