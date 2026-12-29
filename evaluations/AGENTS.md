# evaluations

This file is authoritative for work in this directory and its subdirectories. Root
`AGENTS.md` is the coordinator's manual: read it for repository-wide workflow, dispatch,
and verification gates.

## Scope

The `evaluations/` directory and its subdirectories. The issue's `Own` paths are binding; everything outside `Own` is read-only.

## Structure

The area is a TypeScript/Node workspace package. Phase 0 creates these directories, the area manifest, and the workspace commands named under Checks:

- `src/` — the Evaluation Harness entry points, suite runners and scoring modules per NFR evaluation set (`NFR-020`, `NFR-021`, `NFR-022`), and deterministic check modules for policy, approval, agent message header/disclosure, and cost recording. Keep case loading, scoring, and report assembly separate from the runner so each is testable offline. Call the model only through the server-side Model Gateway path with the pinned provider and model the specification names.
- `datasets/` — golden sets and scripted scenarios grouped by evaluation set, with a manifest naming each set, its NFR anchor, and its version. Golden datasets and harness fixtures are read-only to generation and product tasks; a case change is a reviewed change in this area, never a side effect of a run.
- `results/` — run reports and per-run artifacts holding the metric, sample size, pass rate, per-feature cost, and failing case identifiers. Keep generated output untracked unless a report is explicitly committed.
- `test/` — offline unit tests for scoring rules, deterministic checks, dataset manifest validation, and report assembly, with provider responses mocked or recorded.
- Add an evaluation set by adding its runner under `src/`, its versioned dataset under `datasets/` with an updated manifest, and the deterministic checks it requires; cite its NFR anchor in code comments and test names.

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

- **Verifier separation.** Product and generation code never imports the Evaluation Harness, its scoring modules, or its golden datasets to grade its own output, and evaluation tasks never edit product source. Read golden fixtures only; a failing case is reported, not weakened in place.
- **Pinned model and decoding.** Pin provider, model version, temperature, top_p, and seed in the evaluation run configuration and check them against the Model Gateway configuration before a run starts. Refuse to start or report the run as failed when a pin is missing or differs; never fall back to an unpinned substitute model.
- **Versioned prompts and schemas.** Load model prompts, system instructions, and output schemas from versioned artifacts, record their versions in each run record, and repeat every evaluation set with its pinned seed so two runs of the same configuration compare directly.
- **Gate composition.** Run the deterministic policy, approval, agent message header/disclosure, and cost-recording checks alongside the golden-set evaluations in the release and change gate, which runs before release and before model or prompt changes outside the production user path. A deterministic-check failure blocks the gate regardless of a rubric pass rate, and a gate result covers all three NFR-020, NFR-021, and NFR-022 sets.
- **Offline tests, gated live runs.** Unit tests for scoring, deterministic checks, and harness logic run offline and fast with mocked or recorded provider responses and make no live API calls. Live model calls happen only in the evaluation gate command, and a run short-circuits before any call when configuration, manifest, or fixture validation fails.
- **No tuning to green.** Never lower a threshold, reword or shrink a golden case, or skip, mute, or disable a check to make a run pass. Report the failing cases with their case identifiers, expected versus observed outcome, and the gate result.
- **Evidence and governance.** Each run persists evaluation cases and results and per-feature cost from Model Gateway usage records the schema defines, and reports the metric, sample size, pass rate, per-feature cost, and failing cases for each NFR anchor, compared against the thresholds in `docs/Envoy/nfr.md` and the disclosure duties in `docs/Envoy/analytics.md`. Use synthetic or anonymized data only outside production, and carry no message bodies or personal data in reports or logs beyond the identifiers the schema permits.

## Checks

Run from the repository root; each command targets the `evaluations` workspace package.

| Command | Purpose |
|---|---|
| `npm install` | Install workspace dependencies after a manifest change. |
| `npm run lint -w evaluations` | Lint and type-check this area. |
| `npm test -w evaluations` | Offline Vitest unit tests for the harness, scoring, and deterministic checks; no live model calls. |
| `npm run eval -w evaluations` | Release and change gate: NFR-020, NFR-021, and NFR-022 evaluation sets plus deterministic policy, approval, header/disclosure, and cost checks. |

## Definition of Done

- The tests this area owns pass; every test can fail for a real defect.
- Checks run cleanly with no unresolved stubs or TODOs.

## Report

- Report the issue number, the files changed, and the commands run with their results.
