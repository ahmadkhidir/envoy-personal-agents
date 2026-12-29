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
  runMigrations,
  type AppliedMigration,
  type MigrationResult,
  type RunMigrationsOptions,
} from "./migrate.js";
