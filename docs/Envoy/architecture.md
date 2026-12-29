## Architecture Overview

**Interfaces:** Mobile (iOS/Android)
**Architecture Style:** Monolith
**Primary Client:** Mobile App
**Hosting Model:** Cloud

The Mobile App authenticates through an external Authentication Service and registers for push through an external Push Notification Service; it talks to the Core Service for all product data, consent, controls, memory, safety, and action log traffic. The Core Service verifies identity assertions issued by the Authentication Service and owns accounts, rotating AccountSession credentials, MFA gates, legal re-acceptance, reactivation, onboarding, and provisioning. The Agent Orchestrator runs owner-session proposals and confirmed agent threads asynchronously, and every model or tool action passes the Policy and Approval Engine before execution. One Relational Store and one Secrets Store in a single beta region hold all product data, keeping the first release to one deployable core plus worker capacity.

## System Components

### Component: Mobile App

**Responsibility:** Presents onboarding, owner sessions, agent threads, notifications, controls, approvals, action log, memory, settings, profile, payments, and safety surfaces on iOS and Android.
**Provides:** Owner commands and confirmations to the Core Service.
**Consumes:** Core Service, Push Notification Service, Authentication Service.
**Platform Notes:** Every agent message shows the acting personal agent name. The app holds no model provider credentials, connected-account secrets, or payment-method references. Provider client configuration in the mobile app is non-secret, and service credentials never enter the app. The app signs up, signs in, verifies email, and resets a password through the Authentication Service, then exchanges the identity assertion with the Core Service for a rotating Core Service session. Push notification permission is requested from the device, the Push Notification Service registration token is sent to the Core Service, and the device registration is stored by the Core Service.

### Component: Core Service

**Responsibility:** Owns account registration completion after a verified identity assertion, authorization, MFA gates, legal acceptance and re-acceptance, reactivation, onboarding, owner self-service, mutual friendship consent, owner controls, owner profile, confirmed memory, payment-method records, safety controls, notifications state, and the action log.
**Provides:** Owner-scoped domain operations to the Mobile App, notification events to Notification Delivery, and agent state to the Agent Orchestrator.
**Consumes:** Relational Store, Secrets Store, Policy and Approval Engine, Agent Orchestrator, Notification Delivery, Email Delivery Service, Authentication Service.
**Platform Notes:** Admin and support access requires MFA under NFR-011. Every read and write is scoped to the owning owner. Account registration completes after the Core Service verifies an identity assertion from the Authentication Service, records age and legal acceptance, and provisions one PersonalAgent. The Core Service verifies identity assertions, issues rotating AccountSession credentials, enforces MFA as a second factor, legal re-acceptance, and reactivation gates, and syncs email and credential changes to the Authentication Service. Account security and email-change verification messages are delivered through the Email Delivery Service.

### Component: Agent Orchestrator

**Responsibility:** Runs owner-session answers and proposals and confirmed personal agent threads, including joining state and owner takeover pauses.
**Provides:** Session answers, friend-thread proposals, negotiation steps, and thread states to the Core Service.
**Consumes:** Relational Store, Retrieval and Session Search, Policy and Approval Engine, Model Gateway, Tool and Integration Layer.
**Platform Notes:** Runs as queued asynchronous work so mobile clients never wait for a full negotiation. Duplicate steps are idempotent.

### Component: Policy and Approval Engine

**Responsibility:** Decides whether an agent action is permitted by owner policy and, where required, recorded approval.
**Provides:** Allow, deny, and approval-required decisions to the Agent Orchestrator, Core Service, and Tool and Integration Layer.
**Consumes:** Relational Store.
**Platform Notes:** A missing permission is a deny. High-risk actions, purchases above the spend limit, and contracts return approval-required.

### Component: Retrieval and Session Search

**Responsibility:** Returns current-session messages and confirmed memory, profile, policy, and response design for one owner.
**Provides:** Session-scoped context to the Agent Orchestrator and search results to the Core Service.
**Consumes:** Relational Store.
**Platform Notes:** Retrieval is bounded to the current session plus confirmed carried data. No other session's messages are returned.

### Component: Tool and Integration Layer

**Responsibility:** Executes permitted connected email, calendar, and purchase actions and reports each outcome.
**Provides:** Action results and failures to the Agent Orchestrator and Core Service.
**Consumes:** Relational Store, Secrets Store, Policy and Approval Engine, Google email and calendar, Microsoft email and calendar, Stripe payments.
**Platform Notes:** Provider credentials are read only for the owning owner's action. Unknown purchase outcomes are not retried automatically under NFR-022. Connected-account authorization uses an authorization-code flow: the owner authorizes the provider in a system browser session, the app returns the authorization code to the Core Service, and the Core Service exchanges it and stores provider tokens in the Secrets Store. Payment-method connection uses the provider-hosted authorization flow and stores only the provider payment-method reference under NFR-038. Provider tokens, payment-method references, and secret references never enter the mobile app.

### Component: Model Gateway

**Responsibility:** Owns the pinned economical model selection, model calls, context limits, retry limits, and per-feature cost recording.
**Provides:** Model completions and structured proposals to the Agent Orchestrator and Evaluation Harness.
**Consumes:** Relational Store, Foundation model provider.
**Platform Notes:** The selected provider and model, OpenCode Go and Muse Ember 1.1, are accessed through the Go inference API from the Model Gateway only, under the model gate in Cross-Cutting Concerns. No production model substitution bypasses that gate.

### Component: Evaluation Harness

**Responsibility:** Runs the NFR-020, NFR-021, and NFR-022 evaluation sets and deterministic policy, approval, and header checks.
**Provides:** Pass or fail results and measured cost per feature to the release gate.
**Consumes:** Relational Store, Model Gateway.
**Platform Notes:** Runs before release and before model or prompt changes, outside the production user path.

### Component: Notification Delivery

**Responsibility:** Records in-app notifications and attempts push delivery for owner-relevant events.
**Provides:** Notification records and unread state to the Core Service and push delivery attempts through the Push Notification Service to registered mobile devices.
**Consumes:** Relational Store, Push Notification Service, Mobile App.
**Platform Notes:** Push delivery uses the Push Notification Service, and DeviceRegistration stores the push registration token. Every triggering event creates the in-app notification before any push attempt under NFR-037. A failed or denied push leaves the in-app notification intact. Sign-out, revoked device permission, or account deletion revokes the device registration and stops push to that device. Notifications link to stable source record identifiers and never carry message bodies.

## Data Architecture

### Data Stores

| Store | Type | What It Holds | Access Pattern |
|---|---|---|---|
| Relational Store | Relational | Accounts, account sessions, legal documents and acceptances, personal agents, friendships and consent, friend groups, notifications, owner profile, privacy requests, device registrations, threads, sessions and messages, confirmed memory, owner policy and response design, approvals, action log and audit records, safety reports, connected-account and payment-method records, model usage, and evaluation cases and results | Owner-scoped transactional reads and writes; session-boundary queries for retrieval; notification dispatch queries |
| Secrets Store | Key-Value | Connected provider credentials and tokens, server-side provider and Authentication Service credentials, signing secrets, and credential references | Written on connect and rotation; read only by the Core Service and Tool and Integration Layer for the owning owner |

### Data Flow Patterns

- **Synchronous:** Mobile App to Core Service domain operations, and Core Service or Agent Orchestrator to Policy and Approval Engine permission checks before any agent or tool action.
- **Asynchronous:** Queued owner-session proposals, agent negotiation steps, connected-action steps, notification dispatch, and evaluation runs, consumed by the Agent Orchestrator, Tool and Integration Layer, Notification Delivery, and Evaluation Harness with idempotent step handling.
- **Offline:** The Mobile App may cache read views for display; approvals, confirmations, sends, and connected actions require connectivity and reconciled server state.

## External Integrations

| Service | Purpose | Direction | Criticality |
|---|---|---|---|
| Authentication Service | Primary credential verification, email verification, password-recovery handoff, and signed identity assertions | Outbound | High |
| Foundation model provider | Economical pinned model completions through the Model Gateway | Outbound | High |
| Google email and calendar | Owner-authorized email and calendar actions and data | Outbound | High |
| Microsoft email and calendar | Owner-authorized email and calendar actions and data | Outbound | High |
| Stripe payments | Payment-method authorization, purchases, and payment outcomes inside policy, spend limit, and approval gates | Outbound | High |
| Push Notification Service | Delivers push notifications to registered mobile devices | Outbound | Medium |
| Email Delivery Service | Delivers account security and verification email messages | Outbound | High |

Connection authorization for the Google and Microsoft rows follows the authorization-code flow stated under Tool and Integration Layer. Payment-method authorization follows the provider-hosted flow stated under Tool and Integration Layer.

## Deployment Topology

### Environments

| Environment | Purpose | Data |
|---|---|---|
| Development | Daily feature development | Synthetic only |
| Staging | Integrated verification and NFR evaluation | Synthetic and anonymized test data; no production personal data |
| Production | Beta release to hundreds of users | Live personal data in the single beta region |

### Regions

Production, backups, secrets, and logs live in one beta cloud region selected and recorded before staging is created. EU/US regional split is revisited at the NFR-007 scaling trigger or when legal review requires it.

### Scaling Strategy

Vertical sizing first for the Core Service and Relational Store. Add worker capacity for the Agent Orchestrator and Tool and Integration Layer only when NFR-007 fires. No separate search, vector, analytics, or microservice tier is deployed for the beta.

## Cross-Cutting Concerns

Primary credential verification belongs to the Authentication Service, and Envoy stores no credential verifier. The Core Service verifies identity assertions, issues rotating AccountSession credentials, and enforces MFA as a second factor, legal re-acceptance, and reactivation gates. Authentication and authorization are owner-scoped in every component, admin and support roles require MFA under NFR-011, and a personal agent can never widen its own policy, approval, spend, or data-sharing permission. Errors propagate with the feature fallbacks in [FEAT-003](features/FEAT-003.md), [FEAT-005](features/FEAT-005.md), and [FEAT-008](features/FEAT-008.md); retries are bounded, external action steps carry idempotency keys, and unknown purchase outcomes are never retried automatically. Logging records operational events, audit actions under NFR-019, and model usage against the NFR-020, NFR-021, and NFR-022 ceilings, with cost alerts before a ceiling is breached. Backup and restore meet NFR-009 and NFR-010 and are proven by the drills in [nfr](nfr.md).

Model governance uses one economical model tier for FEAT-003, FEAT-005, and FEAT-008. The selected provider is OpenCode Go and the selected model is Muse Ember 1.1, accessed through the Go inference API from the server-side Model Gateway only. The NFR-020, NFR-021, and NFR-022 evaluations run before production use. Any later provider, model, or version substitution requires rerunning those evaluations. If the selected provider is unavailable or the model is retired, agent actions pause under the feature fallbacks and no unpinned substitute model serves production traffic.

NFR coverage by component:

| NFR range | Components |
|---|---|
| NFR-001 to NFR-007 | Core Service, Agent Orchestrator, Tool and Integration Layer, Notification Delivery, Relational Store |
| NFR-008 to NFR-010 | Mobile App, Core Service, Agent Orchestrator, Tool and Integration Layer, Notification Delivery, deployment topology |
| NFR-011 to NFR-019, NFR-038 | Authentication Service, Core Service, Policy and Approval Engine, Tool and Integration Layer, Secrets Store |
| NFR-020 to NFR-022 | Model Gateway, Agent Orchestrator, Tool and Integration Layer, Evaluation Harness |
| NFR-023 to NFR-036, NFR-039 to NFR-046 | Core Service, Relational Store, Secrets Store, Retrieval and Session Search, Tool and Integration Layer, Notification Delivery |
| NFR-037 | Notification Delivery, Mobile App, Relational Store |
| NFR-047 to NFR-048 | Authentication Service, Core Service, Secrets Store, Relational Store, deployment topology |

## Architecture Diagram

```mermaid
C4Container
    title Container diagram - Envoy

    Person(owner, "Owner", "Directs a personal agent and confirms agent actions")

    System_Boundary(envoy, "Envoy") {
        Container(mobile, "Mobile App", "iOS/Android mobile app", "Owner sessions, threads, controls, approvals, log, memory, safety")
        Container(core, "Core Service", "Monolith backend", "Accounts, consent, controls, memory, safety, action log, authorization, MFA gates")
        Container(orchestrator, "Agent Orchestrator", "Queued worker", "Session proposals, agent threads, negotiation steps, takeover pauses")
        Container(policy, "Policy and Approval Engine", "Monolith module", "Policy and recorded-approval decisions")
        Container(retrieval, "Retrieval and Session Search", "Monolith module", "Current-session messages and confirmed carried context")
        Container(tools, "Tool and Integration Layer", "Monolith module and worker", "Email, calendar, and purchase actions")
        Container(modelGateway, "Model Gateway", "Monolith module", "Pinned model calls, context limits, retries, cost recording")
        Container(notification, "Notification Delivery", "Monolith module and worker", "In-app notifications and push delivery")
        Container(eval, "Evaluation Harness", "Release tooling", "NFR evaluation sets and deterministic checks")
        ContainerDb(relational, "Relational Store", "Relational database", "Product data, agent state, logs, approvals, evaluation records")
        ContainerDb(secrets, "Secrets Store", "Managed key-value secrets store", "Provider and service credentials and signing secrets")
    }

    System_Ext(authService, "Authentication Service", "Primary credential verification, email verification, password recovery, signed identity assertions")
    System_Ext(modelProvider, "Foundation model provider", "Economical pinned model completions")
    System_Ext(google, "Google email and calendar", "Owner-authorized email and calendar")
    System_Ext(microsoft, "Microsoft email and calendar", "Owner-authorized email and calendar")
    System_Ext(stripe, "Stripe payments", "Payment-method authorization, purchases, and payment outcomes")
    System_Ext(pushService, "Push Notification Service", "Delivers push notifications to registered mobile devices")
    System_Ext(emailService, "Email Delivery Service", "Delivers account security and verification email messages")

    Rel(owner, mobile, "Uses", "HTTPS")
    Rel(mobile, authService, "Signs up, signs in, verifies email, resets password", "HTTPS")
    Rel(mobile, core, "Synchronous domain operations", "HTTPS")
    Rel(core, authService, "Verifies identity assertions and syncs auth state", "HTTPS")
    Rel(core, relational, "Reads and writes", "SQL")
    Rel(core, secrets, "Stores and revokes credentials", "HTTPS")
    Rel(core, policy, "Requests permission decisions", "Internal calls")
    Rel(core, orchestrator, "Submits queued agent work", "Managed queue")
    Rel(core, notification, "Submits notification events", "Managed queue")
    Rel(core, emailService, "Sends account security emails", "HTTPS")
    Rel(notification, relational, "Reads and writes notifications", "SQL")
    Rel(notification, pushService, "Sends push notifications", "HTTPS")
    Rel(pushService, mobile, "Delivers push notifications", "HTTPS")
    Rel(orchestrator, retrieval, "Requests session-scoped context", "Internal calls")
    Rel(orchestrator, policy, "Requests permission before agent actions", "Internal calls")
    Rel(orchestrator, modelGateway, "Requests model completions", "Internal calls")
    Rel(orchestrator, tools, "Requests permitted connected actions", "Internal calls")
    Rel(orchestrator, relational, "Reads and writes agent state", "SQL")
    Rel(policy, relational, "Reads policies and approvals", "SQL")
    Rel(retrieval, relational, "Reads session memory and settings", "SQL")
    Rel(tools, policy, "Requests permission before execution", "Internal calls")
    Rel(tools, relational, "Reads actions and writes outcomes", "SQL")
    Rel(tools, secrets, "Reads credentials for the owning owner", "HTTPS")
    Rel(tools, google, "Email and calendar actions", "HTTPS")
    Rel(tools, microsoft, "Email and calendar actions", "HTTPS")
    Rel(tools, stripe, "Purchases", "HTTPS")
    Rel(modelGateway, relational, "Writes usage and cost records", "SQL")
    Rel(modelGateway, modelProvider, "Model completions", "HTTPS")
    Rel(eval, modelGateway, "Evaluation model calls", "Internal calls")
    Rel(eval, relational, "Reads and writes evaluation records", "SQL")
```
