# services/core

This file is authoritative for area rules in this directory and its subdirectories, and never relaxes
a root or parent rule. Root `AGENTS.md` is the coordinator's manual: read it for repository-wide
workflow, dispatch, and verification gates.

## Scope

This file covers `services/core/` and its subdirectories: the Hono HTTP API in `src/`, the in-process domain modules under `src/`, and the pg-boss worker entrypoint. The issue's `Own` paths are binding; everything outside `Own` is read-only.

## Structure

Existing layout:

- `src/server.ts` — Hono HTTP entrypoint: config validation, runtime assembly, provider wiring, graceful shutdown.
- `src/worker.ts` — pg-boss worker entrypoint: database and queue startup, queue registration, graceful shutdown.
- `src/app.ts` — `createApp` and `createCoreServices`: middleware chain, health route, router mounting, shared domain-service construction.
- `src/config/` — Zod-validated environment and provider configuration; the only module that reads `process.env`; fails closed at boot.
- `src/http/` — Hono request context, `HttpError` mapping, health check, structured redacting logger, correlation and request-logging middleware.
- `src/contracts/` — shared transport contract schemas and types derived from frozen `.contracts/` (Error envelope, health response); never edit `.contracts/`.
- `src/db/` — Drizzle PostgreSQL schema (`schema.ts`), pool/client helpers, migration runner and CLI, legal document seed loader.
- `src/queue/` — pg-boss client construction and queue registration over the Core Service pool.
- `src/delivery/` — provider-neutral Email Delivery and Push Notification interfaces with Resend and FCM adapters, HTTP helpers, and delivery errors.
- `src/accounts/` — owner account module split into submodules: `auth/` (identity verification, sessions, sign-out, auth artifacts, auth analytics), `legal/` (legal acceptance), `onboarding/`, `provisioning/` (personal-agent provisioning), `self-service/` (account settings, email change, owner profile).
- `src/friends/` — friendships, consent, friend groups, and blocks.
- `src/notifications/` — in-app notifications, device registrations, and push dispatch.
- `src/privacy/` — privacy requests, export builder, and retention handling.
- `src/safety/` — safety reports and blocks.
- `src/audit/` — append-only action log and tamper-evident audit record stores.
- `src/analytics/` — typed event taxonomy, content-exclusion validation, and dispatcher; colocated tests and `vitest.config.mjs`.
- `drizzle/` — drizzle-kit SQL migrations, metadata snapshots, and legal document seed sources under `drizzle/legal/`; configured by `drizzle.config.ts`.
- `test/` — Vitest suites grouped by area (`accounts/`, `app/`, `audit/`, `delivery/`, `friends/`, `notifications/`, `privacy/`, `safety/`, plus root boot, config, database, health, logging, correlation, and gate tests); configured by `vitest.config.ts`.

Placement conventions:

- Add a new domain as `src/<domain>/` containing `<domain>-router.ts`, `<domain>-service.ts`, `contracts.ts` (Zod request/response validators), `projections.ts`, `types.ts`, `analytics.ts` when the module emits events, and an `index.ts` barrel. Register the service in `createCoreServices` and mount the router in `mountPhase1Routers` inside `src/app.ts`.
- Shared infrastructure belongs only in the existing cross-cutting folders (`src/http/`, `src/contracts/`, `src/config/`, `src/db/`, `src/delivery/`, `src/queue/`, `src/audit/`, `src/analytics/`); do not duplicate it inside a domain module.
- Put a module's database tables in `src/db/schema.ts` and generate migrations into `drizzle/`; never create a second schema file or edit migration snapshots by hand.
- Put behavior tests in `test/<domain>/<behavior>.test.ts`; analytics tests stay colocated as `src/analytics/*.test.mts`. Use `.js` extensions on relative ESM imports.

## Task rules

- Work only inside the issue's `Own` paths; everything outside `Own` is read-only.
- Code tasks never write under `docs/`. A doc gap becomes a `doc-gap` issue.
- Commit only your owned paths. Conventional Commits linking spec and issue: cite the anchor the specification map defines, and `Fixes #<n>`. Never `git add -A`.
- Branch from `main` with `<class>/<issue-number>-<slug>` (e.g. `implement/12-feat-001-auth`), open a PR, never push to `main`.
- In code and tests, cite the durable anchors the specification map defines (`FEAT-###, NFR-###, EVT-###, screen numbers (Screen N) with routes (/...), schema entity names`), or `C-###`. Commits and PRs link the spec and the GitHub issue.
- Implement all states, schemas, and events assigned to your area; never leave stubbed states or skip declared non-happy paths.
- Never log or commit secrets, tokens, or unmasked identity; credentials live in the secret store.
- Document code inline with docstrings and comments on non-obvious logic; skip trivial comments. Never create ad-hoc markdown documentation files.
- Write a test only for behavior that can break: a branch, a boundary, an error path, a contract, a security or money rule, or a defect you are fixing.
- Do not test framework wiring, one-line delegation, static markup, configuration, private internals, or third-party code; delete a test that cannot fail for a real defect.
- If a contract is wrong or incomplete, report a change request; never deviate.
- Execute strictly against the assigned issue contract. Never modify files outside your owned paths. If feedback or findings uncover defects outside your scope, report back to the coordinator for triage rather than performing out-of-scope edits.
- Do not reinvent the wheel: prefer established, battle-tested ecosystem packages over bespoke implementations. Research standard libraries and agree with the user before adding or changing external dependencies.
- Check the harness for capabilities that fit the task — installed skills, MCP servers, and tools — and use the ones that apply. They add capability and never replace these rules; when none applies, proceed from them.
- Packages and dependencies belong strictly in this area's manifest (package.json), never in `AGENTS.md`.
- If blocked, state the assumption or ask for clarification before proceeding.
- When a fact resists you, verify it with evidence before falling back on recall.
- User-facing copy reads as human-written.

## Discipline

- **Contract conformance and error envelope:** Implement the frozen `.contracts/` `C-###` definitions exactly — request and response shapes, headers, status codes, and error payloads. Export each schema and type under a domain-meaningful name with its `C-###` anchor in the docstring; never name a code symbol after a `C-###` ID. Keep shared transport validators in `src/contracts/` and validate every response and error through them; never hand-copy or edit `.contracts/`.
- **Configuration and adapter boundaries:** Read `process.env` only in `src/config/`. Validate configuration with Zod at boot and fail closed with variable names only — never configured values or credentials. Validate provider config at adapter construction too. Route all external provider calls through `src/delivery/` interfaces; domain modules and routes import those interfaces, never provider SDKs directly.
- **Boundary validation and owner scope:** Validate every HTTP body, query, path parameter, and external provider payload at the route or adapter entry point with strict Zod schemas before domain logic runs; reject unknown fields and unvalidated enum values. Resolve the authenticated owner from the session, scope every read, write, and secret fetch to that owner's `accountId`, and return not-found for another owner's record IDs. Enforce authorization, policy, approval, spend-limit, and admin/support MFA gates server-side in route middleware and the Policy and Approval Engine; never trust a client-supplied permission or approval flag.
- **Policy and approval enforcement:** Apply the Policy and Approval Engine decision rules from the feature and schema documents the specification map names: deny-by-default when no rule permits an action, narrower-scope precedence on conflict, approval-required for gated actions, and execution-time re-evaluation before a connected action runs. Persist the owner's approval for the exact presented action before execution; one approval authorizes only that presented action, and a pending request never resolves to approved by timeout. A personal agent can never widen its own policy, approval, spend, or data-sharing permissions.
- **Session isolation and memory confirmation:** Retrieval and Session Search reads only the current `OwnerSession` plus the owner's confirmed memory, profile, policy, and response design; no message from another `OwnerSession` or another owner crosses that boundary. Friend-thread context includes only content created after a participant's confirmed participation and excludes removed participants. Persist memory only after explicit owner confirmation; an unconfirmed proposed detail is never stored or carried into later sessions.
- **Secret and privacy hygiene:** Never write provider tokens, payment-method references, push tokens, signing secrets, passwords, credential values, or unmasked personal data to logs, monitoring payloads, analytics events, error responses, or client responses. Use the `Logger` redaction path; reference records by stable IDs, and never log message content, memory text, report text, email, or name. Read Secrets Store values only inside the owning owner's action execution path, never cache them beyond that action, and revoke them on disconnect, sign-out, or account deletion. Keep short-lived auth artifacts (MFA challenges, email-change codes, session token material, failed-attempt throttles) in private stores outside product tables and product exports.
- **Transactional and queued state safety:** Wrap multi-record writes in one Drizzle transaction and guard state transitions with a conditional update or row lock so concurrent requests cannot double-apply. Every pg-boss job carries a stable idempotency key or step ID so duplicate delivery produces exactly one domain effect. Bound retries with backoff for retryable steps, persist the step outcome before acknowledging the job, and never automatically retry a purchase whose outcome is unknown — record it as unknown and expose the manual path. Handle rejections explicitly; no unhandled rejection leaves a row, request, or job half-written. Shut down both entrypoints through their drain-and-close handles.
- **Database migrations:** Change the Drizzle schema only in `src/db/schema.ts`, generate migrations with `db:generate` into `drizzle/`, validate them with `db:check`, and apply them through the migration runner. Every schema change ships with its migration and snapshot in the same task.
- **Model gateway discipline:** No route, worker, or domain module calls a model provider directly; all model access goes through the Model Gateway consuming pinned provider, model, version, temperature, top_p, and seed configuration. Keep prompts, system instructions, and structured-output schemas as versioned code artifacts. Handle provider timeouts, rate limits, refusals, and malformed output deterministically before returning to callers, returning the feature fallback the specification names. Record a `ModelUsageRecord` per model step and emit its event with `correlation_id`. Unit tests mock or record provider responses with zero live network calls; evaluation code and golden cases stay separate from generation paths and read-only to them.
- **Notification and analytics guarantees:** Commit the in-app `Notification` record before any push attempt, deduplicate by source event so a repeated event yields one notification, and keep the in-app record when push fails or is denied. Notifications reference stable source IDs, never message bodies, and a revoked `DeviceRegistration` receives no further push. Emit analytics only through `src/analytics/` with schema-valid payloads and `correlation_id`; analytics validation failures are rejected before dispatch and sink failures return `delivered: false`, never blocking or rolling back a domain write. Audit via `src/audit/` is append-only and tamper-evident, and `correlation_id` propagates through requests, queued steps, provider calls, and structured logs.

## Checks

Copy `.env.example` to `.env`; `npm test -w services/core` requires PostgreSQL 16 running (`npm run db:up`). Run from the repository root:

```bash
npm install
npm run db:up
npm run db:migrate -w services/core
npm run build -w services/core
npm run lint -w services/core
npm test -w services/core
npm run db:generate -w services/core
npm run db:check -w services/core
npm run dev -w services/core
npm run worker -w services/core
```

## Definition of Done

- The tests this area owns pass; every test can fail for a real defect.
- Checks run cleanly with no unresolved stubs or TODOs.

## Report

- Report the issue number, the files changed, and the commands run with their results.
