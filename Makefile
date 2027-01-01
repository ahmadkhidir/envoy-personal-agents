SHELL := /bin/bash
.DEFAULT_GOAL := help

.PHONY: help install install-mobile db-up db-down db-reset build build-mobile \
	lint analyze-mobile test test-mobile eval dev dev-stop dev-mobile

help: ## Show available targets
	@awk 'BEGIN {FS = ":.*## "} /^[a-zA-Z0-9_-]+:.*## / {printf "  %-16s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

install: ## Install npm workspace dependencies
	npm install

install-mobile: ## Install Flutter package dependencies
	cd apps/mobile && flutter pub get

db-up: ## Start local PostgreSQL 16 with synthetic development credentials
	docker compose up -d --wait postgres

db-down: ## Stop local PostgreSQL and keep its data volume
	docker compose down

db-reset: ## Recreate local PostgreSQL with an empty data volume
	docker compose down -v
	docker compose up -d --wait postgres

build: ## Build every npm workspace that defines a build script
	npm run build --workspaces --if-present

build-mobile: ## Build the Android debug APK
	cd apps/mobile && flutter build apk --debug

lint: ## Lint every npm workspace that defines a lint script
	npm run lint --workspaces --if-present

analyze-mobile: ## Analyze the Flutter app
	cd apps/mobile && flutter analyze

test: ## Test every npm workspace that defines a test script
	npm test --workspaces --if-present

test-mobile: ## Run the Flutter tests
	cd apps/mobile && flutter test

eval: ## Run the evaluation suite
	npm run eval -w evaluations

dev: ## Start the Core Service development server
	npm run dev -w services/core

dev-stop: ## Stop the Core Service development server on PORT
	@port="$${PORT:-$$(sed -n 's/^PORT=//p' .env 2>/dev/null | head -n1)}"; port="$${port:-3000}"; \
	pids="$$(lsof -t -iTCP:"$$port" -sTCP:LISTEN 2>/dev/null || true)"; \
	if [ -z "$$pids" ]; then \
		echo "No Core Service dev server listening on port $$port."; \
		exit 0; \
	fi; \
	for pid in $$pids; do \
		args="$$(ps -p "$$pid" -o args= 2>/dev/null || true)"; \
		case "$$args" in \
			*"src/server.ts"*|*"dist/server.js"*) ;; \
			*) echo "Port $$port is held by PID $$pid ($$args), not the Envoy Core Service; refusing to stop it." >&2; exit 1 ;; \
		esac; \
	done; \
	for pid in $$pids; do kill -TERM "$$pid"; done; \
	for _ in $$(seq 1 50); do \
		if ! lsof -t -iTCP:"$$port" -sTCP:LISTEN >/dev/null 2>&1; then \
			echo "Stopped Core Service dev server on port $$port."; \
			exit 0; \
		fi; \
		sleep 0.1; \
	done; \
	echo "Core Service dev server did not stop within 5s on port $$port." >&2; \
	exit 1

dev-mobile: ## Run the Flutter app on a connected device or simulator with .env defines
	cd apps/mobile && flutter run --dart-define-from-file=../../.env
