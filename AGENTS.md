# Envoy — build guide

This repository is built from its specification by whichever coding agent is working in it. The rules
live with the code: this file coordinates the build, and the nearest `AGENTS.md` in a folder governs
work in that folder.

## Source of truth

The specification is `docs/Envoy/`, owned through `docs/AGENTS.md`. Coding tasks treat it as
read-only. A build task never edits the specification. A gap in it becomes a `doc-gap` issue, not an
assumption and not a silent change.

### Specification modifications & subagent isolation

The specification is modified only in these situations:
1. **Unsettled requirement (`doc-gap`):** An implementation or verification task discovers an unhandled
   edge case, missing data field, ambiguous behavior, or conflicting requirement. The worker pauses, logs
   the `doc-gap` issue, and halts implementation on that path.
2. **User-directed change:** The user requests a scope adjustment, new feature addition, or requirement revision.
3. **Architectural or platform shift:** Structural, scaling, or environmental changes require updating the
   architecture, data, or quality document the specification map names.

**Mandatory subagent isolation:** Spec modifications must **never** run inside an active coding or
debugging session. Mixing compiler logs, code diffs, and stack traces into specification writing
contaminates the product requirements. The coordinator dispatches a dedicated, isolated subagent
targeting `docs` with a clean context window. That subagent loads the `AGENTS.md` chain from
`docs/AGENTS.md` up to and including the root `AGENTS.md`, aligns with the user, updates the
specification under `docs/Envoy/`, and commits the changes. The implementation session resumes only
after the specification is committed, reading the updated documents as its single source of truth.

## Specification Map

- **Specification:** docs/Envoy
- **Docs root:** docs
- **Product:** Envoy
- **Authoring:** authoring-bprd
- **Validation:** python3 scripts/validate_bprd.py docs/Envoy (run from the installed authoring-bprd skill directory)
- **Anchors:** FEAT-###, NFR-###, EVT-###, screen numbers (Screen N) with routes (/...), schema entity names

| Purpose | Document | Read it for |
|---|---|---|
| scope | docs/Envoy/overview.md | product definition, target audience, scope, non-goals, success metrics, assumptions, dependencies |
| users | docs/Envoy/user-personas.md | owner personas, stakeholder personas, anti-personas |
| design | docs/Envoy/branding.md | brand identity, design character, design system tokens, accessibility, asset style guide |
| assets | docs/Envoy/branding.md | brand mark and logo system, iconography, illustration, and motion direction |
| assets | docs/Envoy/screens.md | shared screen assets |
| behavior | docs/Envoy/features.md | prioritized capabilities and rules |
| behavior | docs/Envoy/features/ | per-feature rules and acceptance criteria (FEAT-001 to FEAT-014) |
| flow | docs/Envoy/user-flow.md | canonical user journeys, states, overlays, and screen names |
| screens | docs/Envoy/screens.md | screen inventory, routes, navigation map, shared assets |
| screens | docs/Envoy/screens/ | per-screen components and states (screens 01 to 17) |
| roadmap | docs/Envoy/roadmap.md | delivery phases, outcomes, build order |
| architecture | docs/Envoy/architecture.md | components, data stores, integrations, deployment topology, cross-cutting concerns |
| interfaces | docs/Envoy/architecture.md | Mobile App to Core Service boundary, authorization flows, protocol guarantees |
| data | docs/Envoy/schema.md | entities, properties, relationships, and data lifecycle |
| quality | docs/Envoy/nfr.md | performance, reliability, security, model quality and cost, privacy and compliance, accessibility, verification |
| analytics | docs/Envoy/analytics.md | event taxonomy, funnels, monitoring, reporting, analytics governance |
| risks | docs/Envoy/risk-log.md | risks, mitigations, contingencies, owners, review cadence |

## Where truth lives

| Question | Source | How to read it |
|---|---|---|
| What to build | the `## Specification Map` | the document its purpose row names |
| Current phase | Lowest open `phase` issue | `gh issue list --label phase --state open` |
| Task scope | Issue body | `gh issue view <n>` |
| Ready work | Blocked-by links | `gh issue list --state open`, then `gh issue view <n> --json blockedBy` |
| Task status | Issue state | `gh issue view <n> --json state` |
| In flight | Pull requests | `gh pr list --state open` |
| Why a choice | `.decisions/` | `ls .decisions/`, `git log -- .decisions/` |
| Interfaces | `.contracts/` | the `C-###` file and its index row |
| Asset paths | `.assets/ASSETS.md` | the family section and its slot table |
| Area rules | `AGENTS.md` chain from `Own` to root | `git ls-files '*AGENTS.md'` |
| Done | this file | Definition of Done and Verification |

State that changes per task or phase lives in GitHub. Decisions that outlive a task live in this
repository. Never copy live state into a file.

## Stack

| Layer | Choice | Version or pin |
|---|---|---|
| Mobile app | Flutter (Dart) for iOS and Android | Flutter stable 3.50.3, Dart 3.14 |
| Backend runtime | Node.js with TypeScript and the Hono HTTP framework | Node.js 22 LTS (>=22.12), TypeScript 5.x, Hono 4.x |
| Data store | PostgreSQL relational store with Drizzle ORM and drizzle-kit migrations | PostgreSQL 16, Drizzle ORM 0.4x |
| Queue and workers | pg-boss Postgres-backed queue; Core Service HTTP process plus worker process | pg-boss 12.x |
| Monorepo packages | npm workspaces for `services/core` and `evaluations`; `apps/mobile` is a Flutter package | npm bundled with Node.js 22 |
| Contracts | OpenAPI 3.1 under `.contracts/`, linted with Redocly CLI | OpenAPI 3.1 |
| Tests | Vitest for server and evaluations; `flutter_test` and `integration_test` for mobile | Vitest 5.x |
| Model access | Server-side Model Gateway to the pinned provider and model the specification names (OpenCode Go, Muse Ember 1.1) | Pinned in `evaluations/config/pinned-model.json` |
| Authentication Service | Provider-neutral boundary; current binding Firebase Authentication (FlutterFire client, Core Service token verification); Core Service owns MFA/legal/reactivation/sessions | ADR-003 |
| Push Notification Service | Current binding Firebase Cloud Messaging + APNs | ADR-003 |
| Email Delivery Service | Current binding Resend Free | ADR-003 |
| Relational Store hosting | Current binding Supabase PostgreSQL 16 Free (upgrade to Pro before market launch) | ADR-003 |
| Compute hosting | Current binding GCP Cloud Run free tier (Core Service) + free e2-micro VM (worker) | ADR-003 |
| Secrets | Google Secret Manager free tier in production; environment configuration from `.env` locally and CI variables | ADR-003 |

Changing a stack choice or service provider is a decision: record it in `.decisions/` and update this
table.

## Repository structure

```
docs/              specification — docs/AGENTS.md; read-only for code tasks
apps/mobile/       Flutter mobile app — screens, design-token theme, navigation (UI area)
services/core/     Core Service monolith plus Policy and Approval Engine, Retrieval and Session
                   Search, Model Gateway, Tool and Integration Layer, Notification Delivery,
                   and queued workers (Agent Orchestrator)
evaluations/       Evaluation Harness — NFR-020 to NFR-022 evaluation sets and deterministic checks
.contracts/        frozen OpenAPI 3.1 contract and entity schemas
.assets/           asset ledger and generated assets
.decisions/        decision records
.github/workflows/ CI workflow (Ubuntu, PostgreSQL 16, Flutter, Android debug APK)
Makefile           Shortcut targets for the commands below
```

## Area rules

To solve each task, the agent MUST load its nearest chain of `AGENTS.md` files — starting at the
nearest `AGENTS.md` at or above each of the issue's `Own` paths, then each parent `AGENTS.md` up to
and including the root `AGENTS.md`. Load the chain nearest-first and do not skip any file in it. When
an issue owns paths in several directories, load the union of their chains with shared ancestors and
root loaded once. A closer file specializes its directory and never relaxes a rule in a parent or
root `AGENTS.md`. List them with `git ls-files '*AGENTS.md'` or `find . -name AGENTS.md`.

## Work classes

Every task is exactly one class:

- `implement` — writes product code, assets, and configuration under the issue's `Own` paths.
- `verify` — writes test files and test configuration only, under the phase gate.
- `spec` — writes only under `docs/Envoy/`, governed by `docs/AGENTS.md`. Always executed in an isolated subagent.
- `asset` — writes asset paths only, governed by `.assets/AGENTS.md` and `.assets/ASSETS.md`.

## Build workflow

1. **Read the specification.** Resolve the `## Specification Map` and read the documents it names at
   plan level: scope, users, behavior, design, roadmap, architecture, data, interfaces, quality,
   risks, and any other purpose the map declares. The docs are the authority; recall is not.
2. **Adopt the roadmap.** Take the phases of the roadmap document the map names, in their order, as
   the build order. Do not re-sequence or re-group them. If the map names no roadmap or it is silent
   on order, raise a doc gap.
3. **Phase 0: Foundation.** Before any roadmap feature phase is implemented, Phase 0 (Foundation) must
   be drafted, executed, and verified. Foundation sets up:
   - Root `package.json` and `package-lock.json` for npm workspaces (`services/core`, `evaluations`), `apps/mobile/pubspec.yaml` and `pubspec.lock`, and a local `.env.example`;
   - Verified Git and GitHub infrastructure (remote repository configured, `phase` label created, `gh` CLI operational with sub-issues and blocked-by dependencies, and default branch protection enabled);
   - Verified commands (build, test, boot, lint in scripts or Makefile);
   - Root `README.md` updated with the verified build, test, lint, and run commands, and a badge only
     when the check it reports exists;
   - CI/CD workflow (`.github/workflows/ci.yml`) ensuring clean build and test runs;
   - Base test harness and verification boot check;
   - The theme and design tokens generated from `branding.md`: every colour family and shade in both modes, the type scale per device class, spacing and sizing, radii, shadows, and component tokens; a token audit proves no screen inlines a value;
   - Base telemetry client and event dispatcher for the `EVT-###` taxonomy in `analytics.md`;
   - Operational and data baseline: health check endpoint (`/healthz` or equivalent), structured logging, and PostgreSQL connection and Drizzle migration harness;
   - Foundational assets: acquire or produce on disk any pending core brand assets (brand mark, icon set) defined in `.assets/ASSETS.md` by each family's recorded origin;
   Roadmap feature phases (Phase 1..N) are strictly blocked by Phase 0.
4. **Confirm frozen contracts.** Verify that every `.contracts/` file a task cites is `frozen` before
   feature tasks dispatch. Any interface modification requires an approved `change-request` issue.
5. **Draft the dispatch plan.** One phase issue for Phase 0 (Foundation) and one phase issue per roadmap
   phase from the phase template, each parented with child task issues from the task template.
   - **Declare the Phase Specification Slice:** In each phase issue, record the complete slice the
     phase delivers, using the purposes the specification map declares: behavior, design, screens,
     data, interfaces, analytics, quality, and any other purpose the phase covers. Cite the anchors
     the map defines; cite `C-###` for contracts.
   - **Decompose features across declared areas for parallel dispatch:** Slice features by area and frozen contract (`C-###`) so workers execute concurrently:
     - *Client & Presentation:* Tasks in `apps/mobile/` map to the screen and design documents the map names, and to theme tokens, wired to frozen contracts (`C-###`).
     - *Services & Data:* Tasks in `services/core/` map to contract files (`.contracts/`), `schema.md`, and `nfr.md`.
     - *Model & Intelligence:* Tasks in `services/core/` map to model behaviors, prompt definitions, and `evaluations/` golden-set bars.
     - *Unused surfaces:* Decompose only across surfaces the specification explicitly defines.
   Every task carries `Depends on` — the issue numbers that must close first, or `none`. Tasks in different areas
   bound to a frozen contract run concurrently. Present the tree — phases, tasks, edges — and create nothing yet.
6. **Create the plan on agreement.** After the user agrees, create the `phase` label if it is missing
   (`gh label create phase`), then the phase issues in order with `gh issue create --label phase`, then
   each task with `gh issue create --parent <phase>`, then every dependency with
   `gh issue edit <n> --add-blocked-by <dep>`. Change the draft when the user asks.
7. **Ask about dispatch.** With the issues in GitHub, ask once whether to dispatch subagents or work
   them in this session. Follow Dispatch below.
8. **Gate each phase.** The gate is a `verify` task, parented to the phase and blocked by every other
   task in it. When those tasks are closed, verify the deliverable against the phase's full Specification
   Slice (contracts, acceptance criteria, screen completeness, schema migrations, telemetry events, and
   NFR budgets) and full regression suite. Close the phase issue only when the gate passes.

## Dispatch

The user decides who does the work. Once the plan exists, ask once whether to dispatch subagents or
work the issues in this session. Either answer is valid, the answer holds for the plan, and the user
can stop it at any point.

- **Draft, approve, then create.** The phase issues, the task issues, and their dependencies are a
  draft. Create them only after the user agrees, and change the draft when they ask.
- **The graph is the schedule.** A task is ready when it is in the lowest open phase and every issue
  blocking it is closed. Tasks with no edge between them may run at the same time and in any order.
  The parent phase groups its tasks; it does not order them.
- **A frozen contract is a precondition.** An issue whose `C-###` is not `frozen` is not ready, even
  with its blockers closed.
- **Subagent dispatch prompt.** When dispatching a subagent for a task, the subagent prompt is strictly
  the issue identifier:
  ```
  Issue: #<number>
  ```
  Never restate the issue description, acceptance criteria, or boundaries in the dispatch prompt. The
  subagent runs `gh issue view <number>` to read the task contract (`Class`, `Own`, `Depends on`,
  `Contract`, `Specification`, `Criteria`).
- **Task execution.** A worker focuses on its assigned issue, loads its full `AGENTS.md` chain
  nearest-first from the nearest file at or above its `Own` paths up to and including root without
  skipping a file, reads the documents that chain names, stays within its owned paths, and reports back
  upon completion.
- **Tasks are leaves.** Only a phase issue has sub-issues. Never nest a task under a task.
- **A phase issue is never dispatched.** It groups its tasks and parents the gate.
- **The coordinating session works too.** When the user keeps the work here, do it under the same
  dependency rule.
- **Spec task isolation.** When dispatching a `spec` task or resolving a `doc-gap`, always run it in an
  isolated subagent targeting `docs/`. Never execute spec tasks in an active implementation session.
- **The phase gate.** Verify the phase with a clean test and boot sweep against the criteria before
  closing the phase issue.

## In-flight feedback and defect triage

When the user points out a defect, missing behavior, or desired change in conversation—whether during an
active phase or after earlier tasks have closed—never jump directly into editing code. Impromptu edits bypass
verification, violate path boundaries, and create fragmented issue churn.

Follow this triage protocol:

1. **Inspect and trace first.** Before proposing a fix or opening an issue, inspect the relevant codebase,
   test suites, and specification. Identify the true root cause and trace all affected surfaces (client UI states,
   service endpoints, data models, contracts).
2. **Conduct a diagnostic interview.** Ask targeted, clarifying questions to establish complete intent:
   - Determine whether the feedback reflects an implementation bug against the existing specification or an
     intentional shift in product requirements.
   - Clarify edge-case behavior and inquire whether adjacent screens, commands, or workflows should follow
     the same pattern.
3. **Consolidate and propose the scope.** Synthesize the findings into a clear diagnosis. Present a single,
   comprehensive plan to the user rather than opening fragmented, symptom-by-symptom issues.
4. **Contract-first execution:**
   - For defects or implementation gaps against existing requirements: draft a `Class: fix` task parented
     to the active phase issue, establish exact `Own` boundaries, confirm with the user, create the issue,
     and dispatch.
   - For requirement shifts or new features: dispatch an isolated subagent under `docs/AGENTS.md`
     to update the specification under `docs/Envoy/` first, commit it separately, and then draft the
     implementation task(s).
   - For a boundary change: file a `change-request` issue for the `C-###` and update its contract file before the application code.
   - For a data model change: update `schema.md` through a `spec` task under `docs/AGENTS.md` first; regenerate `.contracts/schemas/` with `scaffold.mjs entities --emit`; then update any contract that selects the changed property.

## Task contract

Every task is an issue from `.github/ISSUE_TEMPLATE/task.md`, parented to its phase issue, with:

- `Class` — implement, fix, refactor, verify, spec, asset, or chore.
- `Own` — the paths the task may write; everything outside `Own` is read-only. The `AGENTS.md` chain from `Own` up to and including root governs the work.
- `Depends on` — the issue numbers that must close first, or `none`. The issue's blocked-by links
  mirror this line; when they disagree, the issue body is the record and the coordinator fixes the
  links.
- `Contract` — the `C-###` it implements, or `none`.
- `Specification` — the purposes and anchors the specification map defines for this task: behavior, design, screens, data, interfaces, analytics, quality, or another declared purpose.
- `Criteria` — where the acceptance criteria live in the documents the map names.
  A screen task's `Criteria` names the screen's declared focus, its declared states, and the design
  direction the map names.

A task closes when its PR merges and the issue closes. There is no route file and no separate
delivery board.

## Contracts

`.contracts/` holds one file per interface, `C-###-<slug>.<ext>`, with one index row in
`.contracts/README.md`. The file format is the profile for its surface, and only the surfaces this
product ships exist. `.contracts/AGENTS.md` carries the profile table and the conformance command for
each.

A contract is a specification, not code: it states shape, transport, status codes, and guarantees, and
contains no behavior. Generated clients, stubs, types, and mocks are derived output that lives in the
consuming area. Entity properties come from `docs/Envoy/schema.md`; a contract never redefines one.

`frozen` means both sides agree; `implemented` means it shipped and conforms; `frozen-revision-N`
means it changed after freezing. A change after `frozen` is a `change-request` issue and a PR that
updates both sides. Never deviate silently.

## Assets

`.assets/ASSETS.md` is the ledger: one section per asset family. The section records its specification
source, its origin (`existing`, `online`, `image-model`, or `local-deterministic`), license and
attribution when external, the prompt and variants when generated or drawn, and its slot table
(`Slot | File | Status`). `.assets/AGENTS.md` is the asset area's manual, names the prompt skill, and
defines how each origin is produced. The user chooses each family's origin and is the sole authority on
what exists and where; agents read the ledger, never invent a missing asset, and never switch an
origin. Asset work writes only the asset paths its issue owns.

## Definition of Done

A task is done when:

- the tests covering its behavior pass, and coverage percentage is never a gate;
- it conforms to the frozen contract;
- only its owned paths changed;
- all states and specifications assigned to the task are fully implemented;
- when the task renders a visual interface, every declared screen and state was rendered and viewed
  at each declared target, including the narrowest; the screen's declared focus owns the first view,
  and the narrowest target carries only its declared content;
- no placeholder, stub, or `TODO` remains;
- the build and boot still work.

A phase is done when its gate task passes and the phase issue closes.

## Verification

A phase is verified after all its tasks are done.

Inputs: the phase's tasks, `.contracts/`, the acceptance criteria those issues name, the parent phase's
Specification Slice, the quality bar in `docs/Envoy/nfr.md`, the `AGENTS.md` chain for each area the
phase touched up to and including root, and the commands in this file.

1. Build the deliverable the way it ships and boot it. A green suite is not proof it runs; the build
   and the boot are. On failure, report the log.
2. Run the full suite, not the slice.
3. Write the integration, end-to-end, and acceptance tests the criteria require. Unit tests belong to
   the implementers; never duplicate one at another layer.
4. Verify behavior against the criteria and contracts.
5. Verify screen completeness: confirm that all declared screen states (empty, loading, error, submitting, success, offline) are implemented and functional rather than stubbed.
6. Verify appearance: render every declared screen and state at every declared target, including the narrowest. Judge each against the screen's declared focus and declared states, the `apps/mobile/AGENTS.md` target-window, element-fitness, composition and craft rules, and the design direction in `branding.md`. Report what reads wrong — hierarchy, spacing, type, colour, depth, overflow, a missing state treatment, or content that should be dropped at a narrower target — with the screen, state, and target.
7. Verify telemetry: confirm that declared `EVT-###` events fire with schema-valid payloads during user flows.
8. Verify quantitative NFRs from `nfr.md`: test password hashing standards, session TTLs, rate limits, and latency budgets.
9. Run the golden set in `evaluations/` against the pinned model, compute the metric, and compare it to the quality anchors in `nfr.md` (`NFR-020`, `NFR-021`, `NFR-022`). Report the metric, sample size, pass rate, per-feature cost, and failing cases.
10. Treat placeholders, stubs, `TODO`s, and "just for now" shortcuts as Definition-of-Done failures.
11. Report each failure with file/line and expected vs actual. Never fix it.

Write only test files and test configuration; feature code is read-only. Never tune a threshold or
the evaluation set to make a run pass. Never disable the build check to reach a green gate. If a
requirement has no acceptance criterion, report a doc gap; do not invent the test. Behaviour is
verified by tests; appearance is verified by the rendered screen. Judge appearance against the stated
criteria, not taste.

## Git and GitHub

- `main` is protected. Work on a short-lived branch, open a PR, and never push to the default branch.
- A PR carries the issue number, the `C-###` it conforms to, and the checks run.
- A phase issue closes only after its gate task passes.
- Sub-issues and dependencies need GitHub CLI 2.94.0 or newer: `--parent`, `--add-sub-issue`, and `--blocked-by`.
- Specification commits stay in the same repository but on their own `spec/...` branch and PR with `docs(envoy): ...` messages, citing the spec anchors; never mix specification edits with code changes.

## Decisions

`.decisions/ADR-###-<slug>.md`, one decision per file, append-only. A decision records the choice,
the reason, and the consequences. Supersede a decision with a new file; never rewrite an accepted
one.

## Commands

Phase 0 wires and verifies these commands; update this table and `README.md` in the same PR when a
command changes. `make help` lists the equivalent Makefile targets. Copy `.env.example` to `.env`
before booting the server or worker; the Core Service tests and worker need PostgreSQL 16 running
(`npm run db:up`), and if host port 5432 is occupied set `POSTGRES_PORT` for Compose and use the
same port in `DATABASE_URL`.

| Task | Command | Runner |
|---|---|---|
| Install JS workspaces | `npm install` | npm (Node.js 22) |
| Install mobile package | `flutter pub get` (in `apps/mobile/`) | Flutter SDK 3.50.3 |
| Configure local environment | `cp .env.example .env` | shell |
| Start local PostgreSQL 16 | `npm run db:up` | Docker Compose |
| Stop local PostgreSQL 16 | `npm run db:down` | Docker Compose |
| Reset local PostgreSQL 16 | `npm run db:reset` | Docker Compose |
| Apply database migrations | `npm run db:migrate -w services/core` | npm workspace |
| Build server | `npm run build -w services/core` | npm workspace |
| Build evaluations | `npm run build -w evaluations` | npm workspace |
| Build mobile (Android) | `flutter build apk --debug` (in `apps/mobile/`) | Flutter SDK, JDK 17, Android SDK |
| Build mobile (iOS simulator) | `flutter build ios --simulator` (in `apps/mobile/`, macOS with Xcode only; not run in Linux CI) | Flutter SDK, Xcode |
| Lint server | `npm run lint -w services/core` | npm workspace |
| Lint evaluations | `npm run lint -w evaluations` | npm workspace |
| Analyze mobile | `flutter analyze` (in `apps/mobile/`) | Flutter SDK |
| Test server | `npm test -w services/core` (PostgreSQL running) | Vitest |
| Test mobile | `flutter test` (in `apps/mobile/`) | Flutter test |
| Test evaluations | `npm test -w evaluations` | Vitest |
| Run evaluations | `npm run eval -w evaluations` | npm workspace |
| Dev server | `npm run dev -w services/core` | npm workspace |
| Stop dev server | `make dev-stop` | Makefile / shell |
| Dev worker | `npm run worker -w services/core` | npm workspace |
| Dev mobile | `make dev-mobile` (repo root; passes `.env` to `flutter run --dart-define-from-file`, connected device or simulator/emulator) | Makefile / Flutter SDK |

## Boundaries

- Never write under the specification path from an implementation task.
- Never invent a requirement. A missing answer is a doc gap.
- Never log or commit secrets, tokens, or unmasked identity.
- Never tune a test, threshold, or evaluation set to make a run pass.
- Never add a markdown document where inline documentation is enough.
- In durable code comments and tests, cite the anchors the specification map defines, or `C-###` when
  contracts exist. Commits and PRs link the spec and the GitHub issue.
