# ADR-002: Dependency security upgrades after Phase 0

- Status: Accepted
- Date: 2026-12-29

## Context

The Phase 0 gate recorded a non-blocking NFR-018 finding: `npm audit` reported 2 critical
and 7 moderate advisories in development and worker dependency chains. The critical
findings were in Vitest 3.x / `tinypool` / `@vitest/mocker`; moderate findings were in
`pg-boss` 10.x's `cron-parser` dependency and `drizzle-kit`'s transitive
`@esbuild-kit/core-utils` → `esbuild` 0.18.20 chain. NFR-018 requires zero known critical
vulnerabilities at release, and the advisories should be cleared before feature work
builds on these toolchains.

## Decision

- Upgrade **Vitest** from 3.x to **5.1.2** in `services/core` and `evaluations`.
- Upgrade **pg-boss** from 10.x to **12.43.0** and adapt the queue adapter to the named
  `PgBoss` export; pg-boss 12 requires Node.js 22.12 or later.
- Keep **drizzle-kit** at 0.31.11 and add a root `overrides` entry forcing
  `@esbuild-kit/core-utils`'s transitive `esbuild` to `^0.28.2`, matching the current
  esbuild already used by `tsx` and Vitest.
- Update the root stack table to Vitest 5.x and pg-boss 12.x.

This supersedes the Vitest and pg-boss versions recorded in ADR-001; all other stack
choices remain unchanged.

## Consequences

- `npm audit` reports 0 vulnerabilities across production and development dependencies.
- Core Service tests (112) and Evaluation Harness tests (32) pass under Vitest 5.1.2;
  the baseline worker registers its queue and shuts down cleanly under pg-boss 12.43.0.
- Any environment running the dependencies must provide Node.js 22.12 or newer.
- Future dependency upgrades keep the same bar: clear audit findings and re-verify the
  full Phase 0 suite before adding new layers.
