export {
  checkDatabaseConnection,
  createDatabase,
  createDatabasePool,
  databaseErrorCode,
  describeDatabaseTarget,
  type CreateDatabaseOptions,
  type DatabaseConfig,
  type DatabaseHandle,
  type DatabasePoolOptions,
  type DatabaseTarget,
} from "./client.js";
export {
  loadLegalDocumentSeeds,
  legalDocumentSources,
  seedLegalDocuments,
  type LegalDocumentSeed,
  type LegalDocumentSource,
  type LegalDocumentType,
} from "./legal-seed.js";
export {
  runMigrations,
  type AppliedMigration,
  type MigrationResult,
  type RunMigrationsOptions,
} from "./migrate.js";
