# Envoy

Your personal agent coordinates with friends' agents, inside rules you set.

## Overview

Envoy is a mobile social app where every person has a personal agent that talks to friends'
personal agents and acts for its owner under rules the owner sets: negotiating plans, answering
routine questions, and carrying out confirmed actions in connected accounts, with approvals and a
complete action log the owner can inspect.

The product launches as a mobile app for iOS and Android in the US and EU markets.

## Project structure

```
docs/Envoy/        specification — product requirements and design (read-only for code tasks)
apps/mobile/       Flutter mobile app
services/core/     Core Service monolith and queued workers
evaluations/       Evaluation Harness for the model quality gate
.contracts/        frozen OpenAPI 3.1 contract and entity schemas
.assets/           asset ledger and generated visual assets
.decisions/        decision records
```

## Specification

The product specification is the source of truth for what to build: [`docs/Envoy`](docs/Envoy).

## Development

This repository is a greenfield scaffold. **Phase 0 (Foundation & Tooling)** creates the workspace
manifests, toolchains, build/test/lint commands, CI workflow, theme tokens, and base database and
telemetry harness before any roadmap feature work begins. The canonical build, test, lint, and run
commands live in [`AGENTS.md`](AGENTS.md) under `## Commands`.

Agent rules live in [`AGENTS.md`](AGENTS.md); read the nearest file at or above the paths you change.
Specification work follows [`docs/AGENTS.md`](docs/AGENTS.md) and the `authoring-bprd` skill.

## Status

Pre-release: specification complete, implementation not started. Roadmap delivery phases are listed in
[`docs/Envoy/roadmap.md`](docs/Envoy/roadmap.md).
