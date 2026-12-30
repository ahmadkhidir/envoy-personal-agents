# evaluations

This file is authoritative for area rules in this directory and its subdirectories, and never relaxes
a root or parent rule. Root `AGENTS.md` is the coordinator's manual: read it for repository-wide
workflow, dispatch, and verification gates.

## Scope

The `evaluations/` workspace package and its subdirectories. The area is the Evaluation Harness for the `NFR-020`, `NFR-021`, and `NFR-022` model-quality and cost anchors. The issue's `Own` paths are binding; everything outside `Own` is read-only.

## Structure

The area is a TypeScript ESM workspace package (`@envoy/evaluations`). Existing layout:

- `src/anchors.ts` — NFR anchors, their feature mapping, and requirement values read from `docs/Envoy/nfr.md`.
- `src/config.ts` — loads and validates `config/pinned-model.json` (provider, model version, decoding) against strict Zod schemas.
- `src/manifest.ts` — loads and validates `datasets/manifest.json`, each set file, and case envelopes before any run.
- `src/scoring.ts` — scores case outcomes and assembles per-set reports (metric, sample size, pass rate, per-feature cost, failing cases).
- `src/deterministic.ts` — deterministic check definitions and runner for policy, approval, agent message header/disclosure, and cost-recording checks.
- `src/gate.ts` — validates config and manifest, runs registered deterministic checks, and assembles the gate report; refuses golden-set execution until a Model Gateway client is wired.
- `src/cli.ts` — entry point for `npm run eval -w evaluations`; writes `results/gate-report.json` and exits non-zero when the gate fails.
- `config/pinned-model.json` — pinned provider, model, model version, temperature, top_p, and seed checked by `src/config.ts` before a run.
- `datasets/manifest.json` — manifest naming each evaluation set, its NFR anchor, version, and JSON file; sets live beside it as versioned JSON files under `datasets/`.
- `test/` — offline Vitest tests for config, manifest, scoring, deterministic checks, and the gate.
- `results/` — generated run reports such as `results/gate-report.json`; gitignored, never tracked or edited by hand.
- `dist/` — `tsc` build output; gitignored generated output, never edited or tracked.

Add a new evaluation set by adding its versioned JSON file under `datasets/`, registering it in `datasets/manifest.json`, adding its runner or scoring support under `src/` following the existing module seams, and adding `test/` coverage; cite its NFR anchor in code and tests. Add a deterministic check by defining a `DeterministicCheckDefinition` in `src/deterministic.ts`, registering it with the gate, and testing it under `test/`. Golden datasets and `config/pinned-model.json` are read-only to product and generation tasks; a change to either is a reviewed change in this area, never a side effect of a run.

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
- **Pinned model and decoding.** Pin provider, model version, temperature, top_p, and seed in `config/pinned-model.json`; `src/config.ts` validates the pin and `src/gate.ts` checks it before a run starts. Refuse to start or report the run as failed when a pin is missing or differs from the Model Gateway configuration; never fall back to an unpinned substitute model.
- **Versioned prompts and schemas.** Load model prompts, system instructions, and output schemas from versioned artifacts, record their versions in each run record, and repeat every evaluation set with its pinned seed so two runs of the same configuration compare directly.
- **Gate composition.** Run the deterministic policy, approval, agent message header/disclosure, and cost-recording checks alongside the golden-set evaluations in the gate, which runs before release and before model or prompt changes outside the production user path. A deterministic-check failure blocks the gate regardless of rubric pass rate, and a gate result covers all three NFR anchors.
- **Offline tests, gated live runs.** Unit tests for scoring, deterministic checks, and harness logic run offline and fast with mocked or recorded provider responses and make no live API calls. Live model calls happen only in the evaluation gate command, and a run short-circuits before any call when configuration, manifest, or fixture validation fails.
- **No tuning to green.** Never lower a threshold, reword or shrink a golden case, or skip, mute, or disable a check to make a run pass. Report the failing cases with their case identifiers, expected versus observed outcome, and the gate result.
- **Evidence and governance.** Each run persists evaluation cases, results, and per-feature cost derived from Model Gateway usage records, and reports the metric, sample size, pass rate, per-feature cost, and failing cases for each NFR anchor, compared against the thresholds in `docs/Envoy/nfr.md` and the disclosure duties in `docs/Envoy/analytics.md`. Use synthetic or anonymized data only outside production, and carry no message bodies or personal data in reports or logs beyond the identifiers the schema permits.

## Checks

Run from the repository root; each command targets the `evaluations` workspace package.

| Command | Make target | Purpose |
|---|---|---|
| `npm install` | `make install` | Install workspace dependencies after a manifest change. |
| `npm run build -w evaluations` | `make build` | Compile the area with `tsc` into `dist/`. |
| `npm run lint -w evaluations` | `make lint` | Type-check this area with `tsc --noEmit`. |
| `npm test -w evaluations` | `make test` | Offline Vitest unit tests for config, manifest, scoring, deterministic checks, and the gate; no live model calls. |
| `npm run eval -w evaluations` | `make eval` | Evaluation gate: validates pinned config and manifest, runs deterministic checks, writes `results/gate-report.json`. |

## Definition of Done

- The tests this area owns pass; every test can fail for a real defect.
- Checks run cleanly with no unresolved stubs or TODOs.

## Report

- Report the issue number, the files changed, and the commands run with their results.
