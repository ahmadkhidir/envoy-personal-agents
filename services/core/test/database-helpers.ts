import { randomUUID } from "node:crypto";

import { Client } from "pg";

import { validEnvironment } from "./helpers.js";

export interface TemporaryDatabase {
  readonly name: string;
  readonly url: string;
  drop(): Promise<void>;
}

/** Database URL used to create isolated test databases (NFR-014, NFR-015). */
export function adminDatabaseUrl(): string {
  return (
    process.env["TEST_DATABASE_URL"] ??
    process.env["DATABASE_URL"] ??
    validEnvironment["DATABASE_URL"]
  );
}

export async function withDatabaseClient<T>(
  url: string,
  callback: (client: Client) => Promise<T>,
): Promise<T> {
  const client = new Client({ connectionString: url });
  await client.connect();
  try {
    return await callback(client);
  } finally {
    await client.end();
  }
}

/**
 * Create an empty PostgreSQL 16 database so migration and worker tests never
 * touch the development schema.
 */
export async function createTemporaryDatabase(): Promise<TemporaryDatabase> {
  const adminUrl = adminDatabaseUrl();
  const name = `envoy_test_${randomUUID().replaceAll("-", "")}`;

  await withDatabaseClient(adminUrl, async (client) => {
    await client.query(`CREATE DATABASE ${name}`);
  });

  const url = new URL(adminUrl);
  url.pathname = `/${name}`;
  let dropped = false;

  return {
    name,
    url: url.toString(),
    async drop(): Promise<void> {
      if (dropped) {
        return;
      }
      dropped = true;
      await withDatabaseClient(adminUrl, async (client) => {
        await client.query(`DROP DATABASE IF EXISTS ${name} WITH (FORCE)`);
      });
    },
  };
}
