import { afterAll, beforeAll, beforeEach, vi } from "vitest";

import { registerAccountSettingsTests } from "./account-settings.cases.js";
import { registerEmailChangeAndProfileTests } from "./email-change-profile.cases.js";
import { registerFirebaseAccountManagerTests } from "./firebase-account-manager.cases.js";
import {
  createSelfServiceTestDatabase,
  createSelfServiceTestStack,
  resetSelfServiceDatabase,
  type SelfServiceTestContext,
  type SelfServiceTestDatabase,
  type SelfServiceStackOptions,
} from "./helpers.js";
import { registerPostgresAuditLogTests } from "../../audit/postgres-audit-log.cases.js";
import { registerPrivacyRequestAndExportTests } from "../../privacy/privacy-requests.cases.js";
import { registerAccountDeletionRetentionTests } from "../../privacy/retention.cases.js";

vi.setConfig({ testTimeout: 30_000, hookTimeout: 30_000 });

let testDatabase: SelfServiceTestDatabase | undefined;

const context: SelfServiceTestContext = {
  get db() {
    if (testDatabase === undefined) {
      throw new Error("Self-service test database has not been initialized.");
    }
    return testDatabase;
  },
  createStack(options: SelfServiceStackOptions = {}) {
    return createSelfServiceTestStack({ ...options, db: context.db.db });
  },
};

beforeAll(async () => {
  testDatabase = await createSelfServiceTestDatabase();
});

afterAll(async () => {
  await testDatabase?.close();
});

beforeEach(async () => {
  await resetSelfServiceDatabase(context.db.db);
});

registerAccountSettingsTests(context);
registerEmailChangeAndProfileTests(context);
registerFirebaseAccountManagerTests();
registerPrivacyRequestAndExportTests(context);
registerAccountDeletionRetentionTests(context);
registerPostgresAuditLogTests(context);
