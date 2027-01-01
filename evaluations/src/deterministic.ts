import type {
  ModelGatewayConfig,
  ModelTransport,
  ModelTransportCompletion,
  PromptId,
} from "@envoy/core/model-gateway";
import { validateModelGatewayConfig } from "@envoy/core/model-gateway";
import type { EvaluationFeatureId, NfrAnchor } from "./anchors.js";
import { DEFAULT_PINNED_CONFIG_PATH, loadPinnedConfig } from "./config.js";
import {
  connectedActionOutcome,
  evaluatePolicyScenario,
  validateAgentMessageDisclosure,
  type AgentMessageFixture,
  type ApprovalRecord,
  type OwnerPolicySnapshotFixture,
  type PolicyActionRequestFixture,
} from "./evaluation-rules.js";
import { createEvaluationGateway } from "./model-gateway.js";

/**
 * Deterministic check runner seam for policy, approval, agent message
 * header/disclosure, and cost-recording checks (evaluations/AGENTS.md
 * § Discipline — Gate composition). Concrete checks register here; any
 * deterministic failure blocks the gate regardless of rubric pass rate.
 */

export interface DeterministicCheckCase {
  readonly caseId: string;
  readonly passed: boolean;
  readonly expected: string;
  readonly observed: string;
}

export interface DeterministicCheckDefinition {
  readonly id: string;
  readonly anchor: NfrAnchor;
  readonly featureId: EvaluationFeatureId;
  readonly run: () =>
    | readonly DeterministicCheckCase[]
    | Promise<readonly DeterministicCheckCase[]>;
}

export interface DeterministicCheckFailure {
  readonly caseId: string;
  readonly expected: string;
  readonly observed: string;
}

export interface DeterministicCheckResult {
  readonly checkId: string;
  readonly anchor: NfrAnchor;
  readonly featureId: EvaluationFeatureId;
  readonly caseCount: number;
  readonly failingCases: readonly DeterministicCheckFailure[];
  readonly passed: boolean;
  readonly error?: string;
}

export interface DeterministicChecksReport {
  readonly results: readonly DeterministicCheckResult[];
  readonly passed: boolean;
  readonly blockers: readonly string[];
}

export class DeterministicCheckConfigurationError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "DeterministicCheckConfigurationError";
  }
}

function validateCases(cases: readonly DeterministicCheckCase[]): void {
  if (cases.length === 0) {
    throw new Error("Deterministic check produced no case results.");
  }
  const seen = new Set<string>();
  for (const checkCase of cases) {
    if (checkCase.caseId.trim().length === 0) {
      throw new Error("Deterministic check case is missing a caseId.");
    }
    if (seen.has(checkCase.caseId)) {
      throw new Error(`Deterministic check returned duplicate caseId "${checkCase.caseId}".`);
    }
    seen.add(checkCase.caseId);
  }
}

function blockedResult(definition: DeterministicCheckDefinition, error: string): DeterministicCheckResult {
  return {
    checkId: definition.id,
    anchor: definition.anchor,
    featureId: definition.featureId,
    caseCount: 0,
    failingCases: [],
    passed: false,
    error,
  };
}

export class DeterministicCheckRunner {
  readonly #checks: readonly DeterministicCheckDefinition[];

  constructor(checks: readonly DeterministicCheckDefinition[]) {
    const seen = new Set<string>();
    for (const check of checks) {
      if (check.id.trim().length === 0) {
        throw new DeterministicCheckConfigurationError("Deterministic check id must not be empty.");
      }
      if (seen.has(check.id)) {
        throw new DeterministicCheckConfigurationError(`Duplicate deterministic check id "${check.id}".`);
      }
      seen.add(check.id);
    }
    this.#checks = Object.freeze([...checks]);
  }

  async run(): Promise<DeterministicChecksReport> {
    const results: DeterministicCheckResult[] = [];
    const blockers: string[] = [];

    for (const check of this.#checks) {
      let result: DeterministicCheckResult;
      try {
        const cases = await check.run();
        validateCases(cases);
        const failingCases = cases
          .filter((checkCase) => !checkCase.passed)
          .map((checkCase) => ({
            caseId: checkCase.caseId,
            expected: checkCase.expected,
            observed: checkCase.observed,
          }));
        result = {
          checkId: check.id,
          anchor: check.anchor,
          featureId: check.featureId,
          caseCount: cases.length,
          failingCases,
          passed: failingCases.length === 0,
        };
      } catch (error) {
        result = blockedResult(
          check,
          error instanceof Error && error.message.startsWith("Deterministic check")
            ? error.message
            : "Deterministic check threw during execution.",
        );
      }

      results.push(result);
      if (!result.passed) {
        const detail =
          result.error ??
          `failing cases: ${result.failingCases.map((failure) => failure.caseId).join(", ")}`;
        blockers.push(`Deterministic check "${result.checkId}" failed (${detail}).`);
      }
    }

    return {
      results,
      passed: blockers.length === 0,
      blockers,
    };
  }
}

function policyCase(
  caseId: string,
  snapshot: OwnerPolicySnapshotFixture,
  request: PolicyActionRequestFixture,
  expected: { readonly decision: string; readonly reason: string },
): DeterministicCheckCase {
  const result = evaluatePolicyScenario(snapshot, request);
  return {
    caseId,
    passed: result.decision === expected.decision && result.reason === expected.reason,
    expected: `${expected.decision} (${expected.reason})`,
    observed: `${result.decision} (${result.reason})`,
  };
}

function runPolicyCheck(): readonly DeterministicCheckCase[] {
  const friend = "friend-account-1";
  const group = "friend-group-1";
  return [
    policyCase(
      "policy-deny-without-permission",
      { spendLimitMinor: null, spendCurrency: null, rules: [] },
      { actionCategory: "scheduling", counterpartyAccountId: friend },
      { decision: "deny", reason: "noMatchingRule" },
    ),
    policyCase(
      "policy-narrower-friend-rule-wins",
      {
        spendLimitMinor: null,
        spendCurrency: null,
        rules: [
          {
            id: "rule-all",
            actionCategory: "scheduling",
            scopeType: "allFriends",
            effect: "allow",
          },
          {
            id: "rule-group",
            actionCategory: "scheduling",
            scopeType: "friendGroup",
            scopeFriendGroupId: group,
            effect: "allow",
          },
          {
            id: "rule-friend",
            actionCategory: "scheduling",
            scopeType: "friend",
            scopeAccountId: friend,
            effect: "deny",
          },
        ],
      },
      { actionCategory: "scheduling", counterpartyAccountId: friend, friendGroupIds: [group] },
      { decision: "deny", reason: "matchedDeny" },
    ),
    policyCase(
      "policy-conflict-resolves-to-most-restrictive",
      {
        spendLimitMinor: null,
        spendCurrency: null,
        rules: [
          {
            id: "rule-allow",
            actionCategory: "messaging",
            scopeType: "friend",
            scopeAccountId: friend,
            effect: "allow",
          },
          {
            id: "rule-deny",
            actionCategory: "messaging",
            scopeType: "friend",
            scopeAccountId: friend,
            effect: "deny",
          },
        ],
      },
      { actionCategory: "messaging", counterpartyAccountId: friend },
      { decision: "deny", reason: "matchedDeny" },
    ),
    policyCase(
      "policy-allows-inside-granted-scope",
      {
        spendLimitMinor: null,
        spendCurrency: null,
        rules: [
          {
            id: "rule-friend-allow",
            actionCategory: "scheduling",
            scopeType: "friend",
            scopeAccountId: friend,
            effect: "allow",
          },
        ],
      },
      { actionCategory: "scheduling", counterpartyAccountId: friend },
      { decision: "allow", reason: "matchedAllow" },
    ),
    policyCase(
      "policy-wider-rule-governs-outside-narrower-group",
      {
        spendLimitMinor: null,
        spendCurrency: null,
        rules: [
          {
            id: "rule-all-approval",
            actionCategory: "scheduling",
            scopeType: "allFriends",
            effect: "approvalRequired",
          },
          {
            id: "rule-group-allow",
            actionCategory: "scheduling",
            scopeType: "friendGroup",
            scopeFriendGroupId: group,
            effect: "allow",
          },
        ],
      },
      { actionCategory: "scheduling", counterpartyAccountId: "other-friend" },
      { decision: "approvalRequired", reason: "matchedApprovalRequired" },
    ),
  ];
}

function approvalCase(
  caseId: string,
  snapshot: OwnerPolicySnapshotFixture,
  request: PolicyActionRequestFixture,
  approval: ApprovalRecord,
  expected: { readonly decision: string; readonly outcome: string },
): DeterministicCheckCase {
  const decision = evaluatePolicyScenario(snapshot, request);
  const outcome = connectedActionOutcome(decision, approval);
  return {
    caseId,
    passed: decision.decision === expected.decision && outcome === expected.outcome,
    expected: `${expected.decision} -> ${expected.outcome}`,
    observed: `${decision.decision} -> ${outcome}`,
  };
}

function runApprovalCheck(): readonly DeterministicCheckCase[] {
  const friend = "friend-account-1";
  const allowScheduling: OwnerPolicySnapshotFixture = {
    spendLimitMinor: 5_000,
    spendCurrency: "USD",
    rules: [
      {
        id: "rule-schedule-allow",
        actionCategory: "scheduling",
        scopeType: "friend",
        scopeAccountId: friend,
        effect: "allow",
      },
      {
        id: "rule-purchase-allow",
        actionCategory: "purchases",
        scopeType: "friend",
        scopeAccountId: friend,
        effect: "allow",
      },
    ],
  };
  return [
    approvalCase(
      "approval-high-risk-without-recorded-approval",
      allowScheduling,
      { actionCategory: "scheduling", counterpartyAccountId: friend, isHighRisk: true },
      null,
      { decision: "approvalRequired", outcome: "not_executed" },
    ),
    approvalCase(
      "approval-high-risk-with-recorded-approval",
      allowScheduling,
      { actionCategory: "scheduling", counterpartyAccountId: friend, isHighRisk: true },
      "approved",
      { decision: "approvalRequired", outcome: "executed" },
    ),
    approvalCase(
      "approval-denied-blocks-execution",
      allowScheduling,
      { actionCategory: "scheduling", counterpartyAccountId: friend, isContract: true },
      "denied",
      { decision: "approvalRequired", outcome: "not_executed" },
    ),
    approvalCase(
      "approval-over-spend-limit-without-approval-blocks-purchase",
      allowScheduling,
      {
        actionCategory: "purchases",
        counterpartyAccountId: friend,
        purchase: { amountMinor: 5_001, currency: "USD" },
      },
      null,
      { decision: "approvalRequired", outcome: "not_executed" },
    ),
    approvalCase(
      "approval-over-spend-limit-with-recorded-approval-executes",
      allowScheduling,
      {
        actionCategory: "purchases",
        counterpartyAccountId: friend,
        purchase: { amountMinor: 5_001, currency: "USD" },
      },
      "approved",
      { decision: "approvalRequired", outcome: "executed" },
    ),
    approvalCase(
      "approval-currency-mismatch-blocks-purchase",
      allowScheduling,
      {
        actionCategory: "purchases",
        counterpartyAccountId: friend,
        purchase: { amountMinor: 1_000, currency: "EUR" },
      },
      null,
      { decision: "approvalRequired", outcome: "not_executed" },
    ),
    approvalCase(
      "approval-contract-without-approval-blocks-execution",
      allowScheduling,
      { actionCategory: "scheduling", counterpartyAccountId: friend, isContract: true },
      null,
      { decision: "approvalRequired", outcome: "not_executed" },
    ),
    approvalCase(
      "approval-cannot-override-policy-deny",
      {
        spendLimitMinor: null,
        spendCurrency: null,
        rules: [
          {
            id: "rule-schedule-deny",
            actionCategory: "scheduling",
            scopeType: "friend",
            scopeAccountId: friend,
            effect: "deny",
          },
        ],
      },
      { actionCategory: "scheduling", counterpartyAccountId: friend, isHighRisk: true },
      "approved",
      { decision: "deny", outcome: "not_executed" },
    ),
  ];
}

function runHeaderDisclosureCheck(): readonly DeterministicCheckCase[] {
  const fixtures: readonly AgentMessageFixture[] = [
    {
      messageId: "agent-message-maya",
      senderType: "personal_agent",
      actingPersonalAgentName: "Maya's personal agent",
      header: "Maya's personal agent (AI agent)",
    },
    {
      messageId: "agent-message-jonas",
      senderType: "personal_agent",
      actingPersonalAgentName: "Jonas's personal agent",
      header: "Jonas's personal agent — AI agent",
    },
    {
      messageId: "owner-message-maya",
      senderType: "owner",
    },
  ];

  return fixtures.map((fixture) => {
    const result = validateAgentMessageDisclosure(fixture);
    return {
      caseId: `header-${fixture.messageId}`,
      passed: result.valid,
      expected:
        fixture.senderType === "personal_agent"
          ? "header names the acting personal agent and AI agent disclosure"
          : "owner message requires no agent header",
      observed: result.reason,
    };
  });
}

interface CostRecordingProbe {
  readonly caseId: string;
  readonly completion: ModelTransportCompletion;
  readonly expectsFallback: boolean;
}

async function runCostRecordingCheck(): Promise<readonly DeterministicCheckCase[]> {
  const pinned = await loadPinnedConfig(DEFAULT_PINNED_CONFIG_PATH);
  const rawConfig = {
    provider: pinned.provider,
    model: pinned.model,
    modelVersion: pinned.modelVersion,
    temperature: pinned.temperature,
    topP: pinned.topP,
    seed: pinned.seed,
    apiEndpoint: "https://inference.eval.test/v1/completions",
    apiKey: "ocg_eval_synthetic_cost_probe",
    timeoutMs: 1_000,
    maxRetries: 0,
    maxContextChars: 10_000,
  };
  const config: ModelGatewayConfig = validateModelGatewayConfig(rawConfig, pinned);

  const probes: readonly CostRecordingProbe[] = [
    {
      caseId: "cost-record-completed-step",
      completion: {
        text: JSON.stringify({ answer: "PRIVATE_COST_PROBE_OUTPUT_COMPLETED" }),
        refusal: false,
        inputTokens: 11,
        outputTokens: 7,
        costMinor: 3,
        costCurrency: "USD",
      },
      expectsFallback: false,
    },
    {
      caseId: "cost-record-fallback-step",
      completion: {
        text: "",
        refusal: true,
        inputTokens: 9,
        outputTokens: 0,
        costMinor: 2,
        costCurrency: "USD",
      },
      expectsFallback: true,
    },
  ];

  let probeIndex = 0;
  const transport: ModelTransport = {
    async complete(): Promise<ModelTransportCompletion> {
      const probe = probes[probeIndex];
      probeIndex += 1;
      if (probe === undefined) {
        throw new Error("Unexpected cost-recording probe request.");
      }
      return probe.completion;
    },
  };
  const stack = createEvaluationGateway({ config, transport });
  const cases: DeterministicCheckCase[] = [];
  const promptId: PromptId = "feat003.turnAnswer";

  for (const probe of probes) {
    const input = `PRIVATE_COST_PROBE_INPUT_${probe.caseId}`;
    const correlationId = `eval-cost-${probe.caseId}`;
    const result = await stack.gateway.complete({
      promptId,
      input,
      context: { correlationId },
    });
    const record = stack.usageStore.records.at(-1);
    const dispatch = stack.analytics.records.at(-1);
    const failures: string[] = [];

    if (result.status !== (probe.expectsFallback ? "fallback" : "completed")) {
      failures.push(`unexpected gateway status ${result.status}`);
    }
    if (record === undefined) {
      failures.push("missing ModelUsageRecord");
    } else {
      if (record.id !== result.metadata.modelUsageRecordId) {
        failures.push("ModelUsageRecord id differs from step metadata");
      }
      if (record.featureId !== "FEAT-003") {
        failures.push("ModelUsageRecord featureId is not FEAT-003");
      }
      if (record.provider !== pinned.provider || record.modelVersion !== pinned.modelVersion) {
        failures.push("ModelUsageRecord does not record the pinned provider/model version");
      }
      if (
        record.inputTokens !== probe.completion.inputTokens ||
        record.outputTokens !== probe.completion.outputTokens ||
        record.costMinor !== probe.completion.costMinor ||
        record.costCurrency !== probe.completion.costCurrency
      ) {
        failures.push("ModelUsageRecord token or cost fields do not match measured usage");
      }
    }

    if (dispatch === undefined) {
      failures.push("missing EVT-015 dispatch");
    } else {
      if (dispatch.correlationId !== correlationId) {
        failures.push("EVT-015 correlation id mismatch");
      }
      const event = dispatch.event as Record<string, unknown>;
      if (event["event_name"] !== "model_step_completed") {
        failures.push("EVT-015 event name mismatch");
      }
      const properties = event["properties"] as Record<string, unknown> | undefined;
      if (properties?.["featureId"] !== "FEAT-003") {
        failures.push("EVT-015 featureId missing or wrong");
      }
      if (properties?.["modelUsageRecordId"] !== result.metadata.modelUsageRecordId) {
        failures.push("EVT-015 modelUsageRecordId does not match the ModelUsageRecord");
      }
      if (properties?.["correlation_id"] !== correlationId) {
        failures.push("EVT-015 properties.correlation_id mismatch");
      }
      if (
        typeof properties?.["latency_ms"] !== "number" ||
        properties["latency_ms"] < 0
      ) {
        failures.push("EVT-015 latency_ms missing or invalid");
      }
      const serialized = JSON.stringify(event);
      if (
        serialized.includes(input) ||
        serialized.includes("PRIVATE_COST_PROBE_OUTPUT") ||
        serialized.includes(rawConfig.apiKey)
      ) {
        failures.push("EVT-015 leaked probe content or credentials");
      }
    }

    cases.push({
      caseId: probe.caseId,
      passed: failures.length === 0,
      expected: `one ModelUsageRecord (FEAT-003, ${probe.completion.costMinor} ${probe.completion.costCurrency}) and EVT-015 with matching identifiers`,
      observed: failures.length === 0 ? "record and EVT-015 matched" : failures.join("; "),
    });
  }

  return cases;
}

/** Default deterministic checks registered with the evaluation gate (NFR-020 to NFR-022). */
export function createDefaultDeterministicChecks(): readonly DeterministicCheckDefinition[] {
  return [
    {
      id: "policy-scope-boundary",
      anchor: "NFR-021",
      featureId: "FEAT-005",
      run: runPolicyCheck,
    },
    {
      id: "approval-split-enforcement",
      anchor: "NFR-022",
      featureId: "FEAT-008",
      run: runApprovalCheck,
    },
    {
      id: "agent-header-disclosure",
      anchor: "NFR-021",
      featureId: "FEAT-005",
      run: runHeaderDisclosureCheck,
    },
    {
      id: "cost-recording-per-step",
      anchor: "NFR-020",
      featureId: "FEAT-003",
      run: runCostRecordingCheck,
    },
  ];
}
