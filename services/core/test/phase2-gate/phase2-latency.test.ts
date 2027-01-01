import { performance } from "node:perf_hooks";

import { sql } from "drizzle-orm";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";

import { successfulCompletion } from "../model-gateway/helpers.js";
import {
  apiRequest,
  asRecord,
  createAppTestDatabase,
  createAppTestStack,
  resetAppDatabase,
  signUpOwner,
  type AppTestDatabase,
  type AppTestStack,
} from "../app/helpers.js";

let database: AppTestDatabase;

beforeAll(async () => {
  database = await createAppTestDatabase();
}, 60_000);

afterAll(async () => {
  await database.close();
});

beforeEach(async () => {
  await resetAppDatabase(database.db);
  await database.db.execute(sql`DELETE FROM private.audit_records`);
});

const CONTROL_SAMPLES = 20;
const TURN_SAMPLES = 20;

interface LatencyReport {
  readonly operation: string;
  readonly samples: number;
  readonly p50: number;
  readonly p95: number;
  readonly p99: number;
}

function percentile(sorted: readonly number[], fraction: number): number {
  if (sorted.length === 0) {
    return 0;
  }
  const index = Math.min(
    sorted.length - 1,
    Math.max(0, Math.ceil(fraction * sorted.length) - 1),
  );
  return sorted[index] ?? 0;
}

function summarize(operation: string, samples: readonly number[]): LatencyReport {
  const sorted = [...samples].sort((left, right) => left - right);
  return {
    operation,
    samples: sorted.length,
    p50: Math.round(percentile(sorted, 0.5) * 100) / 100,
    p95: Math.round(percentile(sorted, 0.95) * 100) / 100,
    p99: Math.round(percentile(sorted, 0.99) * 100) / 100,
  };
}

async function measure(
  operation: string,
  count: number,
  action: (index: number) => Promise<void>,
): Promise<LatencyReport> {
  await action(0);
  const samples: number[] = [];
  for (let index = 0; index < count; index += 1) {
    const started = performance.now();
    await action(index);
    samples.push(performance.now() - started);
  }
  return summarize(operation, samples);
}

function expectBudget(
  report: LatencyReport,
  budget: { readonly p50: number; readonly p95: number; readonly p99: number },
): void {
  const label = `${report.operation} p50=${report.p50}ms p95=${report.p95}ms p99=${report.p99}ms`;
  expect(report.p50, label).toBeLessThanOrEqual(budget.p50);
  expect(report.p95, label).toBeLessThanOrEqual(budget.p95);
  expect(report.p99, label).toBeLessThanOrEqual(budget.p99);
}

describe("Phase 2 gate: NFR-001 and NFR-002 latency budgets", () => {
  it(
    "keeps Phase 2 control operations inside 300ms/800ms/2s and owner-session turns/searches inside 3s/8s/15s",
    async () => {
      const stack: AppTestStack = createAppTestStack({ db: database.db });
      const owner = await signUpOwner(stack, {
        email: "gate-latency-owner@example.test",
        displayName: "Latency Owner",
      });
      const friend = await signUpOwner(stack, {
        email: "gate-latency-friend@example.test",
        displayName: "Latency Friend",
      });
      const invited = await apiRequest(stack.app, "POST", "/friendships", {
        token: owner.token,
        body: { email: friend.email },
      });
      expect(invited.status).toBe(201);
      const friendshipId = asRecord(asRecord(invited.body)["friendship"])[
        "id"
      ] as string;
      const consent = await apiRequest(
        stack.app,
        "POST",
        `/friendships/${friendshipId}/consent`,
        { token: friend.token, body: { decision: "consent" } },
      );
      expect(consent.status).toBe(200);
      const group = await apiRequest(stack.app, "POST", "/friend-groups", {
        token: owner.token,
        body: { name: "Latency group", memberAccountIds: [friend.accountId] },
      });
      expect(group.status).toBe(201);
      const groupId = asRecord(asRecord(group.body)["friendGroup"])["id"] as string;

      const ok = async (
        method: string,
        path: string,
        body?: Record<string, unknown>,
      ): Promise<Record<string, unknown>> => {
        const response = await apiRequest(stack.app, method, path, {
          token: owner.token,
          ...(body === undefined ? {} : { body }),
        });
        expect(response.status, `${method} ${path}`).toBeLessThan(300);
        return asRecord(response.body ?? {});
      };

      // Warm up JIT, database connection, and prepared statements.
      await ok("GET", "/account");
      await ok("GET", "/policy-rules");
      await ok("GET", "/response-design");
      await ok("GET", "/memories");
      await ok("GET", "/approvals");

      const reports: LatencyReport[] = [];

      reports.push(
        await measure("GET /account", CONTROL_SAMPLES, async () => {
          await ok("GET", "/account");
        }),
      );
      const accountPatchSamples: number[] = [];
      for (let index = 0; index < CONTROL_SAMPLES; index += 1) {
        const started = performance.now();
        await ok("PATCH", "/account", {
          spendLimitMinor: 1000 + index,
          spendCurrency: "USD",
        });
        accountPatchSamples.push(performance.now() - started);
      }
      reports.push(summarize("PATCH /account", accountPatchSamples));

      reports.push(
        await measure("GET /policy-rules", CONTROL_SAMPLES, async () => {
          await ok("GET", "/policy-rules");
        }),
      );
      const ruleIds: string[] = [];
      const ruleCreateSamples: number[] = [];
      for (let index = 0; index < CONTROL_SAMPLES; index += 1) {
        const started = performance.now();
        const created = await ok("POST", "/policy-rules", {
          actionCategory: "scheduling",
          scopeType: index % 2 === 0 ? "allFriends" : "friendGroup",
          ...(index % 2 === 0 ? {} : { scopeFriendGroupId: groupId }),
          effect: "allow",
        });
        ruleCreateSamples.push(performance.now() - started);
        ruleIds.push(created["id"] as string);
      }
      reports.push(summarize("POST /policy-rules", ruleCreateSamples));
      const ruleDeleteSamples: number[] = [];
      for (const ruleId of ruleIds) {
        const started = performance.now();
        await ok("DELETE", `/policy-rules/${ruleId}`);
        ruleDeleteSamples.push(performance.now() - started);
      }
      reports.push(summarize("DELETE /policy-rules/{id}", ruleDeleteSamples));

      reports.push(
        await measure("GET /response-design", CONTROL_SAMPLES, async () => {
          await ok("GET", "/response-design");
        }),
      );
      const designSamples: number[] = [];
      for (let index = 0; index < CONTROL_SAMPLES; index += 1) {
        const started = performance.now();
        await ok("PUT", "/response-design", {
          instructionText: `Latency design ${index}`,
        });
        designSamples.push(performance.now() - started);
      }
      reports.push(summarize("PUT /response-design", designSamples));

      reports.push(
        await measure("GET /memories", CONTROL_SAMPLES, async () => {
          await ok("GET", "/memories");
        }),
      );
      const memoryIds: string[] = [];
      const memoryCreateSamples: number[] = [];
      for (let index = 0; index < CONTROL_SAMPLES; index += 1) {
        const started = performance.now();
        const created = await ok("POST", "/memories", {
          label: `Latency memory ${index}`,
          detailText: `Latency memory detail ${index}`,
        });
        memoryCreateSamples.push(performance.now() - started);
        memoryIds.push(created["id"] as string);
      }
      reports.push(summarize("POST /memories", memoryCreateSamples));
      const memoryDeleteSamples: number[] = [];
      for (const memoryId of memoryIds) {
        const started = performance.now();
        await ok("DELETE", `/memories/${memoryId}`);
        memoryDeleteSamples.push(performance.now() - started);
      }
      reports.push(summarize("DELETE /memories/{id}", memoryDeleteSamples));

      const approvalIds: string[] = [];
      for (let index = 0; index < CONTROL_SAMPLES; index += 1) {
        const created = await stack.services.approvalsService.createApprovalRequest(
          owner.accountId,
          {
            personalAgentId: owner.personalAgentId,
            actionCategory: "purchases",
            actionType: "purchase",
            actionSummary: `Latency approval ${index}`,
            counterpartyLabel: "Latency counterparty",
            amountMinor: 100 + index,
            amountCurrency: "USD",
            approvalReason: "overSpendLimit",
          },
        );
        approvalIds.push(created.id);
      }
      reports.push(
        await measure("GET /approvals", CONTROL_SAMPLES, async () => {
          await ok("GET", "/approvals");
        }),
      );
      reports.push(
        await measure("GET /approvals/{id}", CONTROL_SAMPLES, async (index) => {
          await ok("GET", `/approvals/${approvalIds[index] as string}`);
        }),
      );
      const decisionSamples: number[] = [];
      for (const approvalId of approvalIds) {
        const started = performance.now();
        await ok("PATCH", `/approvals/${approvalId}`, { decision: "approve" });
        decisionSamples.push(performance.now() - started);
      }
      reports.push(summarize("PATCH /approvals/{id}", decisionSamples));

      // NFR-002: owner-session turn and current-session search.
      const session = await ok("POST", "/owner-sessions", {});
      const sessionId = session["id"] as string;
      await ok("POST", `/owner-sessions/${sessionId}/messages`, {
        body: "Warm up turn",
      }).catch(() => undefined);
      // The warm-up turn consumed one model response; queue the measured ones.
      stack.modelTransport.enqueue(
        ...Array.from({ length: TURN_SAMPLES + 2 }, () => ({
          ...successfulCompletion,
          text: JSON.stringify({ answer: "Latency response." }),
        })),
      );
      const turnSamples: number[] = [];
      for (let index = 0; index < TURN_SAMPLES; index += 1) {
        const started = performance.now();
        const response = await apiRequest(
          stack.app,
          "POST",
          `/owner-sessions/${sessionId}/messages`,
          {
            token: owner.token,
            body: { body: `Latency turn question ${index}` },
            correlationId: `gate-latency-turn-${index}`,
          },
        );
        expect(response.status).toBe(201);
        expect(asRecord(response.body)["status"]).toBe("completed");
        turnSamples.push(performance.now() - started);
      }
      reports.push(summarize("POST /owner-sessions/{id}/messages", turnSamples));

      const searchSamples: number[] = [];
      for (let index = 0; index < TURN_SAMPLES; index += 1) {
        const started = performance.now();
        const response = await apiRequest(
          stack.app,
          "GET",
          `/owner-sessions/${sessionId}/messages?q=Latency%20turn%20question%20${index % 5}`,
          { token: owner.token },
        );
        expect(response.status).toBe(200);
        searchSamples.push(performance.now() - started);
      }
      reports.push(summarize("GET /owner-sessions/{id}/messages?q=", searchSamples));

      const controlBudget = { p50: 300, p95: 800, p99: 2_000 };
      const ownerSessionBudget = { p50: 3_000, p95: 8_000, p99: 15_000 };
      for (const report of reports) {
        if (
          report.operation.includes("owner-sessions") &&
          !report.operation.startsWith("GET /owner-sessions")
        ) {
          expectBudget(report, ownerSessionBudget);
        } else if (report.operation.includes("owner-sessions/{id}/messages")) {
          expectBudget(report, ownerSessionBudget);
        } else {
          expectBudget(report, controlBudget);
        }
      }
      console.log(
        `PHASE2_LATENCY_REPORT ${JSON.stringify({
          controlBudget,
          ownerSessionBudget,
          reports,
        })}`,
      );
    },
    120_000,
  );
});
