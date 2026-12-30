# .assets

This file is authoritative for area rules in this directory and its subdirectories, and never relaxes
a root or parent rule. Root `AGENTS.md` is the coordinator's manual: read it for repository-wide
workflow, dispatch, and verification gates.

## Scope

The canonical source for every visual asset the product ships. Files here are acquired or produced from
`ASSETS.md`, and the application copies or imports them from here; no path in this directory is served
directly.

Prompt blocks are compiled with `generating-asset-prompts` when it is installed. When it is not, ask the
user for the block.

## Structure

- `AGENTS.md` — this manual.
- `ASSETS.md` — the ledger: one section per asset family. The section carries the family's `Source`,
  `Origin`, license and attribution when external, prompt and variants when generated or drawn, and its
  slot table `Slot | File | Status`.
- `<family>/<slot>.<ext>` — asset output, written at the path its slot's `File` cell names, relative
  to this directory.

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
- Packages and dependencies belong strictly in this area's coordinating manifest, never in `AGENTS.md`.
- If blocked, state the assumption or ask for clarification before proceeding.
- When a fact resists you, verify it with evidence before falling back on recall.
- User-facing copy reads as human-written.

## Authoring the ledger

`.assets/ASSETS.md` is one section per asset family. The family is the asset; a slot is a variant
inside it. Write one section per family:

````markdown
## brand — Brand Mark

**Source:** branding.md → Brand Mark & Logo System
**Origin:** image-model — gemini/browser

**Prompt:**
```text
...
```

**Variants:**
- **dark:** recolor to the dark tokens; keep the form.

| Slot | File | Status |
|---|---|---|
| master | brand/master.svg | Pending |
| dark | brand/dark.svg | Pending |
````

- The heading is `## <family> — <category>`. The family is a unique asset slug, not a category:
  `empty-pantry` is a family; `illustrations` is a category.
- `**Source:**` names the specification document the values came from; omit it when there is none.
- `**Origin:**` names where files come from, one of four values:
  - `existing — <path>` — the user's existing file; mark its slots `Done`.
  - `online — <url>` — a file from an online source; add `**License:**` and `**Attribution:**`.
  - `image-model — <provider>/<channel>` — the channel is `browser`, `mcp`, or `api`; requires a
    prompt block.
  - `local-deterministic — <tool>` — drawn locally with a deterministic tool; requires a prompt
    block.
- `**License:**` and `**Attribution:**` record the terms for `existing` and `online` origins, including
  slot overrides. Write `unknown` only when the user confirms the unknown terms; never assume an online
  file is usable.
- `**Prompt:**` is the family block compiled with the prompt skill named above when the family or any
  slot uses `image-model` or `local-deterministic`. It carries the frame, size, palette, and output
  hygiene; do not add separate Palette, Settings, or Invariants fields. Omit it when every slot is
  `existing` or `online`.
- `**Variants:**` lists the follow-up prompts for generated or drawn families. The master is the prompt
  itself; each variant states only its delta.
- The slot table follows the variants: `master` plus every variant named above, one row per file.
- `File` is relative to `.assets/`: `<family>/<slot>.<ext>`. `Status` is `Pending` until the file
  exists, then `Done`. When a slot uses a different origin from its family, add an `Origin` column and
  fill that slot's override; leave the cell empty for slots that inherit the family origin.

The user chooses each family's origin from the four options, with per-slot overrides where needed. The
user is the sole authority on what exists and where. Ask before writing, and record what they point to
as `Done`. No placeholder tokens, no unpopulated rows.

## Producing an asset

1. Read the family section in `ASSETS.md`: `**Origin:**` gives the method, the slot table gives the
   file path and status, and `**License:**` and `**Attribution:**` apply to external sources.
2. Follow the recorded origin:
   - `existing` — verify the file at the recorded path, place it at the slot's `File` path when the
     path differs, and mark the slot `Done`; generate nothing.
   - `online` — fetch the file from the recorded URL, place it at the slot's `File` path, keep the
     recorded license and attribution, and mark the slot `Done`.
   - `image-model` — confirm the recorded provider and channel (`browser`, `mcp`, or `api`) are
     available with their credentials; take the prompt from the family block, compile or confirm it
     with the installed prompt skill (`generating-asset-prompts` where available), render through that
     channel, write the file at the extension produced, and mark the slot `Done`.
   - `local-deterministic` — take the prompt from the family block, render with the recorded local
     tool, write the file at the extension produced, and mark the slot `Done`.
3. Keep the prompt block as the source; a rewrite belongs in the ledger, not in a one-off session.
   When the prompt cannot be reconciled with the origin or tool, stop and report rather than
   improvising.
4. If the recorded channel, credential, or tool is unavailable, stop and report the blocker; never
   switch channels or origins. Change only the slot's `Status` to `Done`; leave the origin and the rest
   of `ASSETS.md` unchanged.

## Discipline

- **The ledger is the specification; the file is output.** Never invent a palette, composition, or
  variant the family block does not carry.
- **Origin is user-chosen.** Never change a family's or slot's origin, provider, channel, or local tool.
- **One slot, one file.** Do not add slots or families. A new asset is a new family; a new variant is a
  new slot; both are authored upstream in the specification.
- **Never edit a family block to match a render.** If the prompt cannot be satisfied, report it; the
  block changes only through the specification.
- **No application code.** SVG components, markup, and styles belong to the app area that renders them.
- **Regeneration is a design change.** Overwriting a file marked `Done` changes the product's
  appearance; confirm before replacing it.
- **Respect the brand.** The mark and its forms come from the branding document through the ledger;
  never redesign them here.
- **External files carry their rights.** Record license and attribution for existing and online origins
  and never ship an online file with unknown terms without the user's confirmation.

## Definition of Done

- Every touched slot's file exists at its recorded path and follows its recorded origin.
- The slot reads `Done`; untouched slots are unchanged.
- No placeholder tokens remain in `ASSETS.md`.
