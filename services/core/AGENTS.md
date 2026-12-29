# services/core

This file is authoritative for work in this directory and its subdirectories. Root
`AGENTS.md` is the coordinator's manual: read it for repository-wide workflow, dispatch,
and verification gates.

## Scope

This file covers `services/core/` and its subdirectories: the Core Service HTTP API, its in-process modules (Policy and Approval Engine, Retrieval and Session Search, Model Gateway, Tool and Integration Layer, Notification Delivery), and its queued pg-boss workers (Agent Orchestrator, connected-action steps, notification dispatch, evaluation runs). The issue's `Own` paths are binding; everything outside `Own` is read-only.

## Structure

The area is greenfield; Phase 0 creates the directory layout, the `services/core` workspace manifest, and the commands below. Keep this planned layout.

- `src/server.ts` — Hono HTTP entrypoint: app assembly, middleware chain, route registration, error-to-contract mapping.
- `src/worker.ts` — pg-boss worker entrypoint: queue registration, step handlers, graceful shutdown.
- `src/config/` — environment and runtime configuration module; parses and validates required settings at boot and fails fast when a required value is absent. Never read `process.env` outside this module.
- `src/accounts/` — registration, sign-in sessions, legal acceptance, account lifecycle, owner self-service.
- `src/friends/` — mutual-friendship consent, friend groups, blocks.
- `src/policy/` — owner controls and Policy and Approval Engine evaluation (deny, allow, approval-required).
- `src/approvals/` — approval requests and recorded owner decisions.
- `src/retrieval/` — Retrieval and Session Search: session-scoped context and current-session search.
- `src/model-gateway/` — Model Gateway: pinned model calls, context and retry limits, versioned prompts and schemas, usage recording.
- `src/integrations/` — Tool and Integration Layer: provider authorization-code exchange, connected email/calendar/purchase actions, payment-method references.
- `src/notifications/` — Notification Delivery: in-app notification writes, push dispatch, device registrations.
- `src/orchestrator/` — Agent Orchestrator: owner-session turns, friend-thread joining and negotiation steps, takeover pauses.
- `src/safety/` — safety reports, blocks, consent withdrawal handling.
- `src/action-log/` — append-only action log entries and audit records.
- `src/memory/` — confirmed memory view, correction, deletion.
- `src/privacy/` — privacy requests, export/erasure handling, device registration revocation.
- `src/analytics/` — typed event emission for the analytics taxonomy and `correlation_id` propagation.
- `src/contracts/` — derived request/response types and validators generated or compiled from the frozen `.contracts/` definitions. Never edit `.contracts/`; keep derived output here.
- `src/db/` — Drizzle schema definitions and query modules; `src/db/migrations/` holds drizzle-kit SQL migrations. Every schema change ships with a migration.
- Colocated `*.test.ts` files or `test/` — Vitest suites for the module they cover.

The specification map in root `AGENTS.md` names the documents to read for behavior, data, interfaces, NFRs, analytics, and screens; this file governs how code consumes them.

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

- **Contract conformance:** Implement the frozen `.contracts/` `C-###` definitions exactly — request and response shapes, headers, status codes, and error payloads. Export each schema and type under a domain-meaningful name (for example `CreateFriendshipInvitationRequest`) with the `C-###` anchor in its docstring; never name a code symbol after a `C-###` ID. Derive validators from `src/contracts/` only; never hand-copy or edit `.contracts/`. A missing or conflicting contract is a change request, not a local deviation.
- **Boundary and owner enforcement:** Validate every HTTP body, query, path parameter, and external provider payload at the entry point before domain logic runs; reject unknown fields and unvalidated enum values. Resolve the authenticated owner from the session, scope every read, write, and secret fetch to that owner's `accountId`, and return not-found for another owner's record IDs. Enforce authorization, policy, approval, spend-limit, and admin/support MFA gates server-side in the Policy and Approval Engine and route middleware; a client-supplied permission flag or approval flag is never trusted.
- **Policy and approval gates:** The Policy and Approval Engine is deny-by-default: a missing permission rule for an action category and relationship denies the action, and the narrower scope wins a rule conflict. High-risk actions, purchases above the owner's spend limit, and contracts return approval-required; a personal agent can never widen its own policy, approval, spend, or data-sharing permission. Record the owner's approval for the exact presented action in the database before any connected action executes; one approval covers only that action, and a pending request never resolves to approval by timeout. Re-check policy and approval at execution time, not only at proposal time.
- **Session isolation and retrieval scope:** Retrieval and Session Search returns only the current `OwnerSession` messages plus the owner's confirmed memory, profile, policy, and response design; no message from another `OwnerSession` or any other owner crosses the boundary. Friend-thread context includes only messages created after a participant's `confirmedAt`, excludes deleted or left participants' content, and never widens access to unconfirmed details. Save memory only after explicit owner confirmation; an unconfirmed proposed detail is never persisted or carried into later sessions.
- **Secret and privacy hygiene:** Never place provider tokens, payment-method references, push tokens, signing secrets, passwords, credential values, or unmasked personal data in logs, monitoring payloads, analytics events, error responses, or mobile-facing responses. Read Secrets Store values only inside the owning owner's action execution path, never cache them beyond that action, and delete or revoke them on disconnect, sign-out, or account deletion. Reference records by stable IDs; log message content, memory text, report text, email, and name never enters a log line or analytics payload.
- **Transactional and queued state safety:** Wrap multi-record writes (approval decision plus action state, invitation plus notification, account provisioning plus personal agent) in one database transaction and guard state transitions with a conditional update or row lock so concurrent requests cannot double-apply. Every queued pg-boss job carries a stable idempotency key or step ID; a duplicate delivery produces exactly one domain effect. Bound retries with backoff for retryable steps, persist step outcome before acknowledging the job, and never automatically retry a purchase whose outcome is unknown — mark it unknown and surface the manual path. Handle rejections explicitly; no unhandled rejection leaves a job or request half-written.
- **Model Gateway discipline:** Pin the provider, model, version, temperature, top_p, and seed in configuration consumed by the Model Gateway; no route, worker, or module calls the provider directly or substitutes an unpinned model for production traffic. Keep system instructions, prompts, and structured output schemas as versioned code artifacts, not handler strings. Handle provider timeouts, rate limits, refusals, and malformed output deterministically before returning to callers, and return the feature fallback from the feature document the spec map names. Record a `ModelUsageRecord` per model step and emit the model-step analytics event with its `correlation_id`; unit tests mock or record provider responses and make zero live network calls. Evaluation Harness code and golden cases stay separate from generation paths and read-only to them.
- **Notification and analytics guarantees:** Commit the in-app `Notification` record for a triggering event before any push attempt; deduplicate by source event so a repeated event yields one notification; a failed or denied push leaves the in-app record intact. A notification references stable source record IDs and never carries message bodies, and a revoked `DeviceRegistration` receives no further push. Emit analytics events with schema-valid payloads matching the analytics taxonomy and its content-exclusion rule, never blocking or rolling back a domain write when event emission fails. Action log entries are append-only, and audit records are tamper-evident and emitted for agent actions, approvals, purchases, exports, and admin/support access; carry `correlation_id` through requests, queued steps, provider calls, and structured logs.

## Checks

Run from the repository root (Phase 0 wires and verifies these workspace scripts):

```bash
npm install
npm run build -w services/core
npm run lint -w services/core
npm test -w services/core
npm run dev -w services/core
```

## Definition of Done

- The tests this area owns pass; every test can fail for a real defect.
- Checks run cleanly with no unresolved stubs or TODOs.

## Report

- Report the issue number, the files changed, and the commands run with their results.
