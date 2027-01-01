# Envoy

[![CI](https://github.com/ahmadkhidir/envoy-personal-agents/actions/workflows/ci.yml/badge.svg)](https://github.com/ahmadkhidir/envoy-personal-agents/actions/workflows/ci.yml)

Your personal agent coordinates with friends' agents, inside rules you set.

## Overview

Envoy is a mobile social app where every person has a personal agent that talks to friends'
personal agents and acts for its owner under rules the owner sets: negotiating plans, answering
routine questions, and carrying out confirmed actions in connected accounts, with approvals and a
complete action log the owner can inspect.

The product launches as a mobile app for iOS and Android in the US and EU markets.

## Status

Pre-release. The Phase 0 foundation is implemented: the npm and Flutter workspaces, the Core
Service health baseline, the PostgreSQL 16 migration and pg-boss worker baseline, structured
logging, the analytics event dispatchers, the mobile theme tokens and app shell, the Evaluation
Harness scaffold, and the CI workflow. Roadmap feature phases 1–4 (Consented connections, Owner
control, Confirmed coordination, Real-world execution) have not started; see
[`docs/Envoy/roadmap.md`](docs/Envoy/roadmap.md).

## Requirements

- Node.js 22 LTS with npm 10 or newer
- Flutter stable 3.50.3 (Dart 3.14) for the mobile app
- PostgreSQL 16 for the Core Service database, tests, and worker; Docker Compose provides it locally
- JDK 17 and the Android SDK for Android builds; iOS simulator builds require macOS with Xcode

## Project structure

```
docs/Envoy/        specification — product requirements and design (read-only for code tasks)
apps/mobile/       Flutter mobile app
services/core/     Core Service monolith and queued workers
evaluations/       Evaluation Harness for the model quality gate
.contracts/        frozen OpenAPI 3.1 contract and entity schemas
.assets/           asset ledger and generated visual assets
.decisions/        decision records
.github/workflows/ CI workflow
```

## Quick start

```bash
cp .env.example .env
npm install
npm run db:up
npm run db:migrate -w services/core
npm run dev -w services/core
```

The server listens on `http://localhost:3000` with the values from `.env`. Health requests carry a
correlation ID per the `C-055` contract:

```bash
curl -H 'X-Correlation-Id: 11111111-1111-1111-1111-111111111111' http://localhost:3000/healthz
# {"status":"ok"}
```

For the mobile app:

```bash
make install-mobile
make dev-mobile
```

`make dev-mobile` runs `flutter run --dart-define-from-file=../../.env` in `apps/mobile/` so the
mobile build sees the values in `.env`.

## Environment setup

Copy [`.env.example`](.env.example) to `.env` and replace the placeholders with your provider
credentials. The template documents every environment variable the Core Service and local tooling
read:

| Variable | Purpose |
|---|---|
| `NODE_ENV` | Runtime mode: `development`, `test`, or `production` |
| `HOST` | Bind address for the HTTP server |
| `PORT` | Port for the HTTP server |
| `LOG_LEVEL` | Minimum structured log level: `debug`, `info`, `warn`, or `error` |
| `POSTGRES_PORT` | Local Docker Compose PostgreSQL port (default `5432`); keep `DATABASE_URL` in sync |
| `DATABASE_URL` | PostgreSQL 16 connection URL used by the Core Service, worker, and migrations |
| `TEST_DATABASE_URL` | Optional test-database override; tests fall back to `DATABASE_URL` |
| `RESEND_API_KEY` | Resend Free API key for the Email Delivery Service (MFA and account-security codes) |
| `EMAIL_FROM_ADDRESS` | Sender mailbox for Resend; `EMAIL_FROM` is accepted as an alias |
| `FIREBASE_PROJECT_ID` | Firebase project ID used by the Core Service Authentication Service verifier |
| `FIREBASE_CLIENT_EMAIL` | Firebase service-account client email for identity-assertion verification |
| `FIREBASE_PRIVATE_KEY` | Firebase service-account private key (escaped `\n` accepted); server-side only |
| `FCM_PROJECT_ID` | Optional FCM project ID; falls back to `FIREBASE_PROJECT_ID` |
| `FCM_CLIENT_EMAIL` | Optional FCM service-account email; falls back to `FIREBASE_CLIENT_EMAIL` |
| `FCM_PRIVATE_KEY` | Optional FCM service-account private key; falls back to `FIREBASE_PRIVATE_KEY` |
| `CORE_SERVICE_BASE_URI` | Mobile Core Service base URI; `make dev-mobile` passes `.env` via `--dart-define-from-file`, and the URI must be an `https://` origin (default `https://api.envoy.example`) |

The template's database credentials are synthetic local development values that match
[`docker-compose.yml`](docker-compose.yml). Provider credentials (Resend/Firebase) are placeholders
you must replace for full Core Service startup; current provider bindings are recorded in
[`.decisions/ADR-003-provider-bindings.md`](.decisions/ADR-003-provider-bindings.md). `.env` is
gitignored; never commit it or real credentials. If port 5432 is already in use, set `POSTGRES_PORT`
for Compose and use the same port in `DATABASE_URL`. `npm run db:down` stops PostgreSQL while keeping
its data volume; `npm run db:reset` recreates an empty volume.

## Development commands

Run these from the repository root unless a working directory is noted. `make help` lists the
equivalent Makefile shortcuts.

| Task | Command |
|---|---|
| Install JS workspaces | `npm install` |
| Install mobile package | `flutter pub get` (in `apps/mobile/`) |
| Start local PostgreSQL 16 | `npm run db:up` |
| Stop local PostgreSQL 16 | `npm run db:down` |
| Reset local PostgreSQL 16 | `npm run db:reset` |
| Apply database migrations | `npm run db:migrate -w services/core` |
| Build server | `npm run build -w services/core` |
| Build evaluations | `npm run build -w evaluations` |
| Build Android debug APK | `flutter build apk --debug` (in `apps/mobile/`) |
| Build iOS simulator app | `flutter build ios --simulator` (in `apps/mobile/`, macOS with Xcode only) |
| Lint server | `npm run lint -w services/core` |
| Lint evaluations | `npm run lint -w evaluations` |
| Analyze mobile | `flutter analyze` (in `apps/mobile/`) |
| Test server | `npm test -w services/core` |
| Test mobile | `flutter test` (in `apps/mobile/`) |
| Test evaluations | `npm test -w evaluations` |
| Run evaluations | `npm run eval -w evaluations` |
| Dev server | `npm run dev -w services/core` |
| Stop dev server | `make dev-stop` |
| Dev worker | `npm run worker -w services/core` |
| Dev mobile | `make dev-mobile` (runs `flutter run --dart-define-from-file=../../.env` in `apps/mobile/`) |

The Core Service test suite needs PostgreSQL running (`npm run db:up`); it creates and drops its
own temporary databases. `npm test` runs both npm workspace suites, `npm run build` and
`npm run lint` run both workspaces, and `npm run eval` runs the Evaluation Harness gate, which
currently holds the Phase 0 harness scaffold until feature datasets and deterministic checks are
added. `make dev-mobile` and the simulator build need a connected device, Android emulator, or iOS
simulator.

## Continuous integration

[`.github/workflows/ci.yml`](.github/workflows/ci.yml) runs on every push and pull request on
`ubuntu-latest` with PostgreSQL 16 and Flutter 3.50.3. It installs the npm workspaces with
`npm ci`, builds, lints, and tests both npm workspaces against PostgreSQL, then runs
`flutter pub get`, `flutter analyze`, `flutter test`, and `flutter build apk --debug`. The iOS
simulator build is not part of the workflow because it requires macOS with Xcode; run it on a Mac
when changing iOS-specific code.

## Specification and agent rules

The product specification is the source of truth for what to build:
[`docs/Envoy`](docs/Envoy).

Agent rules live in [`AGENTS.md`](AGENTS.md); read the nearest file at or above the paths you
change:

- [`AGENTS.md`](AGENTS.md) — build guide, workflow, stack, and verified commands
- [`docs/AGENTS.md`](docs/AGENTS.md) — specification ownership and validation
- [`services/core/AGENTS.md`](services/core/AGENTS.md) — Core Service rules
- [`apps/mobile/AGENTS.md`](apps/mobile/AGENTS.md) — mobile app rules
- [`evaluations/AGENTS.md`](evaluations/AGENTS.md) — Evaluation Harness rules
- [`.contracts/AGENTS.md`](.contracts/AGENTS.md) — contract profiles and conformance
- [`.assets/AGENTS.md`](.assets/AGENTS.md) — asset ledger and generation rules
