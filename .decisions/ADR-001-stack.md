# ADR-001: Technology stack and platform choices

- Status: Accepted
- Date: 2026-12-29

## Context

The specification defines the architectural, functional, and performance requirements for Envoy. The
technology stack, runtime, frameworks, and tooling were selected to fulfill these constraints and
quality targets: a mobile app for iOS and Android, a single-deployable Core Service monolith with
queued asynchronous workers, one relational store, one secrets store, a server-side Model Gateway
with a pinned model, HTTP/JSON contracts, and an evaluation harness outside the production user path.

## Decision

The following stack and platform choices are adopted:

| Layer | Choice | Version or pin |
|---|---|---|
| Mobile app | Flutter (Dart) for iOS and Android | Flutter stable 3.50, Dart 3.x |
| Backend runtime | Node.js with TypeScript and the Hono HTTP framework | Node.js 22 LTS, TypeScript 5.x, Hono 4.x |
| Data store | PostgreSQL relational store with Drizzle ORM and drizzle-kit migrations | PostgreSQL 16, Drizzle ORM 0.4x |
| Queue and workers | pg-boss Postgres-backed queue; Core Service HTTP process plus worker process | pg-boss 10.x |
| Monorepo packages | npm workspaces for `services/core` and `evaluations`; `apps/mobile` is a Flutter package | npm bundled with Node.js 22 |
| Contracts | OpenAPI 3.1 under `.contracts/`, linted with Redocly CLI | OpenAPI 3.1 |
| Tests | Vitest for server and evaluations; `flutter_test` and `integration_test` for mobile | Vitest 3.x |
| Model access | Server-side Model Gateway to the pinned provider and model the specification names | Pinned in configuration |
| Secrets | Cloud Secrets Store; provider selected in Phase 0 | — |

## Consequences

- Toolchains and package manifests are bootstrapped and pinned during Phase 0 (Foundation).
- Commands defined for build, test, and verification are wired into repo scripts/Makefile and CI/CD.
- Code written in subsequent roadmap phases must conform to these platform choices.
- The Mobile App and Core Service communicate over the frozen OpenAPI 3.1 contract in `.contracts/`.
- Model calls flow only through the server-side Model Gateway; the mobile app holds no model
  credentials, connected-account secrets, or payment-method references.
