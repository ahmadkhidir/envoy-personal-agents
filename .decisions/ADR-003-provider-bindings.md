# ADR-003: External service provider bindings

- Status: Accepted
- Date: 2026-12-29

## Context

The specification models Authentication Service, Push Notification Service, Email Delivery Service, Relational Store, Secrets Store, and Cloud hosting as provider-neutral external services. The beta must target the lowest reliable operating cost while keeping feature code, contracts, and specification text free of vendor names so that provider choices can change without rewriting product requirements.

The owner selected a zero-monthly-fixed-cost beta stack, with Supabase upgraded before market launch.

## Decision

The current provider bindings are:

| External service | Provider binding | Beta plan and limits |
|---|---|---|
| Authentication Service | **Firebase Authentication** | FlutterFire client SDK configured with `flutterfire configure` for iOS/Android app `com.envoy.app`; Core Service verifies identity assertions with Firebase Admin SDK. Free up to 50k MAU; no phone/SMS sign-in. Core Service retains MFA, legal re-acceptance, reactivation, and rotating AccountSession ownership. |
| Push Notification Service | **Firebase Cloud Messaging** (with APNs for iOS) | Free. Mobile obtains the registration token through FlutterFire Messaging and stores it through Core Service `C-052`. |
| Email Delivery Service | **Resend Free** | 3,000 emails/month, 100/day cap; server-side adapter only. Used for Core Service MFA codes and account-security messages. |
| Relational Store | **Supabase PostgreSQL 16 Free** | 500 MB database, shared compute, pauses after 7 days of inactivity, no automatic backups, 1-day logs. Server-side connection only; Supabase credentials never enter the mobile app. Upgrade to Supabase Pro (or migrate) before market launch; NFR-047 launch gate covers this. |
| Secrets Store | **Google Secret Manager** (free tier) | Free up to 6 active secret versions and 10k access operations/month. Local development and CI use environment variables; server-side provider credentials never enter the mobile app. |
| Compute hosting | **Google Cloud Run** (request-based free tier) for the Core Service HTTP process and **Google Compute Engine e2-micro free tier** VM for the pg-boss worker | Cloud Run free tier: 2M requests, 180k vCPU-seconds, 360k GiB-seconds/month. Free e2-micro is limited to US free-tier regions and includes a 30 GB disk; the worker needs no public IP. Exact beta region is selected and recorded before staging, aligned with the Supabase project region. |
| Foundation model provider | **OpenCode Go / Muse Ember 1.1** | Spec-fixed in `architecture.md`; excluded from beta infrastructure cost (usage governed by NFR-020–NFR-022 ceilings). |

Contracted external providers already fixed by the specification remain unchanged: Google email/calendar, Microsoft email/calendar, and Stripe payments.

## Consequences

- Feature documents, screens, and HTTP contracts use provider-neutral service names; provider bindings live in this ADR and in server/mobile adapter configuration only.
- Authentication adapters isolate provider SDK usage: mobile calls an internal auth gateway (FlutterFire adapter); Core Service calls a token-verifier/auth adapter (Firebase Admin adapter). Changing provider later updates the adapter and this ADR; credential migration across providers may still require password-reset flows for existing owners.
- Email, push, relational-store, and secret-store clients stay behind adapters/configuration; tests use deterministic fake transports and never call live providers.
- Beta fixed monthly infrastructure cost is approximately $0 provided usage stays within free tiers. Supabase Free limits (idle pause, no backups, 500 MB) are accepted only for pre-market beta; the NFR-047 launch gate requires upgrading to a backed-up plan before market release.
- Firebase Authentication, Supabase, Resend, and Google Cloud are data processors; DPA and regional review under NFR-047 is required before market launch.
- The Firebase dev/staging project and Supabase region are configuration values chosen during provider setup; production project and region are recorded before staging.
