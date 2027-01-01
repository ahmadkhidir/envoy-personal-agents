import { eq } from "drizzle-orm";
import { afterAll, beforeAll, describe, expect, it } from "vitest";

import { createDatabase, type DatabaseHandle } from "../../src/db/client.js";
import { runMigrations } from "../../src/db/migrate.js";
import { modelUsageRecords } from "../../src/db/schema.js";
import { createModelGateway } from "../../src/model-gateway/gateway.js";
import {
  createTemporaryDatabase,
  withDatabaseClient,
  type TemporaryDatabase,
} from "../database-helpers.js";
import { captureLogs } from "../helpers.js";
import {
  createAnalyticsCapture,
  FakeModelTransport,
  MutableClock,
  successfulCompletion,
  testModelGatewayConfig,
} from "./helpers.js";

describe("Model Gateway ModelUsageRecord persistence (schema.md ModelUsageRecord)", () => {
  let temporary: TemporaryDatabase | undefined;
  let handle: DatabaseHandle | undefined;

  beforeAll(async () => {
    temporary = await createTemporaryDatabase();
    await withDatabaseClient(temporary.url, async (client) => {
      await client.query(`ALTER DATABASE ${temporary.name} SET synchronous_commit TO off`);
    });
    await runMigrations({ databaseUrl: temporary.url });
    handle = createDatabase({ databaseUrl: temporary.url });
  });

  afterAll(async () => {
    await handle?.close();
    await temporary?.drop();
  });

  it("persists one ModelUsageRecord row and emits EVT-015 with its id", async () => {
    const analytics = createAnalyticsCapture();
    const logs = captureLogs();
    const transport = new FakeModelTransport();
    transport.enqueue(successfulCompletion);
    const clock = new MutableClock();
    const gateway = createModelGateway({
      config: testModelGatewayConfig(),
      analytics: analytics.dispatcher,
      db: handle.db,
      transport,
      logger: logs.logger,
      clock: clock.now,
      sleep: async () => undefined,
    });

    const correlationId = "88888888-8888-4888-8888-888888888888";
    const result = await gateway.complete({
      promptId: "feat003.turnAnswer",
      input: "Synthetic owner request.",
      context: {
        correlationId,
        sessionId: "99999999-9999-4999-8999-999999999999",
      },
    });

    expect(result.status).toBe("completed");
    const rows = await handle.db.select().from(modelUsageRecords);
    expect(rows).toHaveLength(1);
    const row = rows[0];
    expect(row).toMatchObject({
      featureId: "FEAT-003",
      accountId: null,
      personalAgentId: null,
      ownerSessionId: null,
      friendThreadId: null,
      provider: "OpenCode Go",
      modelVersion: "1.1",
      inputTokens: 42,
      outputTokens: 17,
      costMinor: 3,
      costCurrency: "USD",
    });
    expect(row?.createdAt.toISOString()).toBe("2027-01-01T12:00:00.000Z");

    const record = analytics.records[0];
    expect(record?.event.event_name).toBe("model_step_completed");
    const event = record?.event;
    if (event?.event_name === "model_step_completed") {
      expect(event.properties.modelUsageRecordId).toBe(row?.id);
      expect(event.properties.correlation_id).toBe(correlationId);
    }

    if (row !== undefined && result.status === "completed") {
      const selected = await handle.db
        .select()
        .from(modelUsageRecords)
        .where(eq(modelUsageRecords.id, result.metadata.modelUsageRecordId));
      expect(selected).toHaveLength(1);
    }
  });
});
