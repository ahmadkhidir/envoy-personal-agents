# apps/mobile

This file is authoritative for area rules in this directory and its subdirectories, and never relaxes
a root or parent rule. Root `AGENTS.md` is the coordinator's manual: read it for repository-wide
workflow, dispatch, and verification gates.

## Scope

`apps/mobile/` and its subdirectories. The issue's `Own` paths are binding; everything outside `Own` is read-only.

## Structure

`apps/mobile/` is the Flutter (Dart) iOS and Android client. `pubspec.yaml` is the area manifest and the only place dependencies and asset paths are declared; `analysis_options.yaml` holds lint configuration.

- `lib/main.dart` — app entry point; initializes platform services and boots the app shell with its providers.
- `lib/firebase_options.dart` — platform client configuration options.
- `lib/app/` — app shell, root router and route table matching the navigation map in `docs/Envoy/screens.md`, deep links, authentication/legal/agent-work gates, localization delegate registration, launch surface, route error view, and shell status.
- `lib/theme/` — generated theme and extensions implementing the design tokens in `docs/Envoy/branding.md` for light and dark modes: colour, typography, spacing, sizing, radii, elevation, and motion.
- `lib/core/` — cross-feature infrastructure: `auth/` session and auth gateway, `contracts/` typed models and validation for `.contracts/` (`C-###`), `network/` single Core Service client with session, transport, and `correlation_id`, `offline/` connectivity, display-only cache, and reconnect reconciliation, `platform/` provider-neutral device gateways for the mail composer, notification settings, and export file delivery, `push/` messaging registration, `state/` shared notifier base, `telemetry/` event and error dispatch, and `providers.dart` shared state wiring.
- `lib/features/` — one folder per screen or cohesive flow, grouped by domain (`auth/` with `sign_in/`, `sign_up/`, and `recover_access/`; `friends/`, `notifications/`, `onboarding/`, `safety/`, `settings/`); each holds its screen widgets, controller, validation, data access, and its own `l10n/` ARB catalog and generated delegate, and feature-private code stays inside its folder.
- `l10n.yaml` and `lib/l10n/` — shared localization foundation: `l10n.yaml` configures gen-l10n, and `lib/l10n/` holds the shared English catalog, generated delegate, formatters, and the feature-catalog generator.
- `lib/widgets/` — the shared UI layer: reusable lower-level controls, field wrappers, cards and list rows, status pills, notice banners, dialog and overlay shells (including the destructive confirmation and C-007 legal document overlay), navigation shell, route illustrations, screen scaffold, and shared state treatments (`state_views.dart` for loading, empty, error, and offline); general-purpose components and state presentations live here on first use and are composed by screens; screen- or view-specific composition stays in its feature folder.
- `assets/` — copies of the files generated under `.assets/` at the paths `.assets/ASSETS.md` names; never read them from `.assets/` directly.
- `test/` — unit and widget tests mirroring `lib/` paths, plus theme token/contrast audits and phase gate tests; logic tests only, never appearance snapshots.
- `android/` and `ios/` — platform projects and configuration.

Place a new screen in its own folder under `lib/features/` with its route registered in `lib/app/`; place a general-purpose or reused lower-level component, control, or state presentation in `lib/widgets/` on first use and keep screen-specific composition in its feature folder; place a token in `lib/theme/` only, never at a call site. Screen requirements live in `docs/Envoy/screens/`; there is no shared screen specification.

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
- Packages and dependencies belong strictly in this area's manifest (pubspec.yaml), never in `AGENTS.md`.
- If blocked, state the assumption or ask for clarification before proceeding.
- When a fact resists you, verify it with evidence before falling back on recall.
- User-facing copy reads as human-written.

## Discipline

- **Token and theme fidelity:** Build every widget through `lib/theme/` only. The theme implements every colour family and shade in both modes, every typography role, spacing and sizing, radii, shadows, motion, and component tokens declared in `docs/Envoy/branding.md`. No raw colour, text style, spacing, radius, duration, or elevation literal at a call site; a missing token is reported, never inlined. A token audit proves no screen inlines a value.
- **Target window and density:** Compose only for the mobile target window and one-column task layout named in `docs/Envoy/branding.md`, with a readable maximum content width and comfortable touch targets. The narrowest width keeps the screen's declared Visual Focus and its primary action; secondary content drops first. Never scale a wide layout down, and never remove a required action at any width.
- **Composition and screen focus:** Each screen file under `docs/Envoy/screens/` states requirements, not a layout. Read its Visual Focus and Design note, then compose the arrangement, hierarchy, spacing, type, and colour so the declared focus owns the first view and every other component is quieter. Never stack the screen's Components table in order.
- **Design direction and craft:** Read the Design Character, Design note, and Visual Focus of each screen before composing. Take the qualities `docs/Envoy/branding.md` asks for and refuse the ones it rules out: agent sender identity is never decorative, and platform-only material glass and blur stay off Android. One dominant element; space and type from the theme scales; shade tokens and token elevation; fewer borders; no element stretched to fill.
- **Every state is composed:** Implement every state the screen's States table declares — loading, empty, error, offline, validation, submitting/working, closed, blocked, disabled, filtered-empty, unavailable — with a designed treatment: progress over the owning region, the declared route illustration and action for empty states, inline error with retry, offline notice with cached content read-only and blocked actions disabled with a stated reason, submitting state that disables the action and prevents a duplicate submit. Never a bare text message.
- **Reusable UI components and state patterns:** A screen is a composition of shared UI, not a private component bundle. Keep screen-specific composition in its feature folder under `lib/features/`; extract reusable lower-level pieces — controls, field wrappers, list rows, cards, dialog or overlay shells, validation, loading, empty, error, and feedback treatments — into `lib/widgets/` when they are general-purpose or reused by another screen; a general-purpose primitive goes there on first use. Variants and visual states — hover, focus, disabled, loading, error, selected — live on the shared component. Never copy the same control, card, dialog shell, or state treatment across screens; never force screen-specific composition into `lib/widgets/`.
- **Platform craft, element fitness, and accessibility:** Follow the iOS and Android platform kits before custom drawing. Use the theme's minimum touch target, meet WCAG 2.2 AA contrast, expose focus order and visible focus ring, label every control and image for screen readers, announce dynamic regions and the acting-agent identity of agent messages, and support platform dynamic type without clipping. Use the control that fits the decision: bottom sheet for a contextual detail or confirmation that keeps context, modal confirmation before destruction, visible options for a few choices, search for long lists. Never pick a dialog, table, or card grid for build ease; when no platform control fits, state the case before composing.
- **Navigation and lifecycle:** Follow the navigation map in `docs/Envoy/screens.md`: drill-down pushes, destinations select, return-to-landing resets, and a modal or sheet is dismissed by the scope that opened it. Honor the authentication gate, legal re-acceptance gate, expired-session return to the same screen and unsent draft, and notification deep-link flow in `docs/Envoy/user-flow.md`. Dispose controllers, listeners, timers, and stream subscriptions in `dispose()`; never act on a disposed widget.
- **Look at the rendered result:** Run the app on iOS simulator and Android emulator and view every declared state at the narrowest and widest mobile widths, in both light and dark modes and with enlarged text. Fix what reads weak — hierarchy, spacing, contrast, overflow, a broken layout, content that should drop at a narrower width — and look again. A green build and passing tests are the floor, not the bar.

Before composing, answer:
1. What is the one job this screen does, and what owns the first view?
2. Which target does the specification name, and what did I leave out for the narrowest one?
3. For each control, what decision does the user make here, and what does it show for none, one, and many?
4. Where does the eye go second and third, and is that the intended order?
5. What does this screen look like with the longest label, a missing image, an error, and a slow network?

### Operational invariants

- **Credential and payment-data boundary:** The app holds no model provider credentials, connected-account secrets or tokens, or payment-method references. Connected-account authorization returns only the authorization code to the Core Service through the system browser; payment-method connection uses the provider-hosted flow and keeps only display metadata. Never persist, log, or route these values through the app.
- **Agent disclosure:** Every personal agent message and agent-attributed approval, thread, notification, and action-log row renders the acting personal agent identity and AI marker in the format the screen document names; an owner takeover message renders as the owner's. Never render an agent message anonymously, and expose the acting agent to screen readers.
- **Offline and reconciliation:** The offline cache is display-only. Approvals, confirmations, sends, consent and legal acceptance, connected actions, payments, account and safety mutations, and recovery require connectivity and reconciled server state. Offline shows cached content read-only, disables those actions with a stated reason, and keeps owner-typed text as a local draft. On reconnect, refresh and reconcile before enabling writes; never optimistically confirm a server-owned state change, never auto-retry a purchase or an unknown outcome, and surface 5xx as inline retry, 401 as re-authentication, and 403 as an inline permission message.
- **Contract conformance:** All Core Service traffic goes through the single client in `lib/core/` generated from or typed against `.contracts/` (`C-###`), with request and response models named for their domain action and citing `C-###`. Validate responses and error payloads against the contract before rendering; the server is the authority for policy, approval, and gate decisions, so UI gating only reflects server state. Never call an external provider directly. A wrong or missing contract is a change request, never a local workaround.
- **Correlation and telemetry:** Attach a `correlation_id` to every Core Service request and include it in client error reports with release, route, and stack; record client performance by screen. Never send message bodies, output text, credentials, or unmasked identity to logs, crash reports, or analytics.
- **State boundaries:** Keep feature state inside its feature folder; share only session, account, agent status, legal status, and unread/pending badge state from a single app-level source refreshed from the server. Cache DTOs stay separate from live server state, and mutations refresh affected reads before the screen reports success.
- **Localization:** Externalize every user-facing string, never concatenate sentences, allow the text-growth headroom `docs/Envoy/branding.md` names over English, and format dates, numbers, currency, and names through platform locale APIs; fall back to the English source string.
- **Reduced motion:** When platform reduce-motion is on, replace the shared route motif, agent activity motion, and looping illustrations with a static indicator that still names the acting agent or working state; never gate information on motion.
- **Test scope:** Unit tests cover state transitions, validation, formatting, contract parsing, draft/flow logic, and error paths with stubbed responses; widget tests cover only logic a widget owns. Verify appearance by viewing the rendered screen, never by DOM, class, or snapshot assertions. Tests run offline and deterministically without live services, and cite the `FEAT-###`, `NFR-###`, `EVT-###`, screen, or `C-###` anchor they protect.

## Checks

Run from `apps/mobile/` with the Flutter SDK:

- `flutter pub get`
- `flutter analyze`
- `flutter test`
- `flutter run --dart-define-from-file=../../.env`
- `flutter build apk --debug`
- `flutter build ios --simulator`

## Definition of Done

- The tests this area owns pass; every test can fail for a real defect.
- Checks run cleanly with no unresolved stubs or TODOs.
- Every declared state was rendered and viewed at every declared target, including the narrowest; the screen's declared focus owns the first view, the narrowest target carries only its declared content, and the result reads the design direction the map names.

## Report

- Report the issue number, the files changed, and the commands run with their results.
