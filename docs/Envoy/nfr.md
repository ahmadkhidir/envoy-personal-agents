## NFR Overview

> This document states the quality levels the product must meet. The levels are requirements; achieving them is the implementer's decision.

In scope are performance, reliability, security, model quality and cost, privacy and compliance, and accessibility for the mobile beta. Enterprise-scale capacity is deliberately deferred behind the scaling trigger in this document because the first release targets hundreds of users.

## Performance & Scalability

| ID | Operation class | Metric | Target (p50 / p95 / p99) | Load assumption |
|---|---|---|---|---|
| `NFR-001` | Control operations: account recovery, legal re-acceptance, consent, owner controls, approval decisions, action log, memory, safety controls, account settings, and notification state changes | Server response time per operation | 300ms / 800ms / 2s (provisional) | 100 concurrent mobile users, 500 accounts (provisional) |
| `NFR-002` | Owner-session response and session search (FEAT-003) | Completed response time per owner-session turn | 3s / 8s / 15s (provisional) | 50 concurrent owner sessions (provisional) |
| `NFR-003` | Agent negotiation step (FEAT-005) | Completed response time per negotiation step | 5s / 15s / 30s (provisional) | 20 concurrent threads with two or more agents (provisional) |
| `NFR-004` | Connected-account action step (FEAT-008) | Envoy handling time from permitted action start to reported result status | 2s / 5s / 10s (provisional) | 30 concurrent action steps (provisional) |
| `NFR-037` | Notification delivery (FEAT-013) | Time from triggering event to in-app notification recorded and push delivery attempted | 2s / 10s / 30s (provisional) | 100 concurrent events for 500 accounts (provisional) |

| ID | Capacity | Target |
|---|---|---|
| `NFR-005` | Peak concurrency | 100 users without degradation (provisional) |
| `NFR-006` | Data volume | 500 accounts at launch, with 5x growth planned over 12 months (provisional) |
| `NFR-007` | Scaling trigger | Sustained load above 70% of the NFR-005 capacity for 7 days, or repeated p95 breaches in 2 consecutive weeks, forces the scaling path (provisional) |

## Availability & Reliability

| ID | Availability target | Monthly error budget | Measurement |
|---|---|---|---|
| `NFR-008` | 99.5% monthly for core mobile service (provisional) | 3 hours 36 minutes per 30 days | Synthetic mobile-client checks every 5 minutes plus server health records, reported monthly |

**Recovery objectives:**

| ID | Objective | Target |
|---|---|---|
| `NFR-009` | RTO | 8 hours (provisional) |
| `NFR-010` | RPO | 24 hours (provisional) |

**Degradation:**

| Failure | Behavior |
|---|---|
| Foundation model unavailable or unusable output | [FEAT-003](features/FEAT-003.md), [FEAT-005](features/FEAT-005.md), and [FEAT-008](features/FEAT-008.md) fallbacks govern; no agent action proceeds on no usable output |
| Connected email or calendar provider unavailable | [FEAT-008](features/FEAT-008.md) fallback governs each action step |
| Payment provider unavailable or purchase result unknown | [FEAT-008](features/FEAT-008.md) fallback governs; no purchase is retried automatically |
| Agent messaging unavailable | Consent, owner controls, approvals, action log, memory, and safety surfaces remain available under NFR-001 |
| Push or verification email delivery provider unavailable | In-app notifications remain available under NFR-001; verification or account-security email failure shows the retry path in [FEAT-012](features/FEAT-012.md) and [FEAT-014](features/FEAT-014.md) |

Planned maintenance is announced in the mobile client at least 72 hours before it starts.

## Security

| ID | Control | Target or standard | Notes |
|---|---|---|---|
| `NFR-011` | Authentication | OWASP ASVS Level 2 authentication controls; the Authentication Service performs primary identity verification; the Core Service enforces MFA, legal re-acceptance, and reactivation gates; MFA is required for admin and support roles | Owner primary credential verification belongs to the Authentication Service; the Core Service verifies identity assertions and enforces the owner second factor, legal re-acceptance, and reactivation |
| `NFR-012` | Password storage | Argon2id with OWASP minimum parameters for any password verifier Envoy stores; the Authentication Service owns credential verifier storage and Envoy stores no password verifier | Salted and never reversible; Argon2id applies only where Envoy stores a password verifier and not to Authentication-Service-managed credentials |
| `NFR-013` | Transport encryption | TLS 1.2 or higher | Applies to mobile client, service, Authentication Service, push, email, and connected-provider connections |
| `NFR-014` | Data at rest | AES-256 or platform-equivalent encryption | Applies to stored personal data and backups |
| `NFR-015` | Secrets management | No secrets in the mobile client; provider client configuration in the mobile app is non-secret; service-account credentials and server-side provider secrets stay in the Secrets Store, with environment configuration used locally and in CI; short-lived scoped credentials; connected-account secrets rotated at least every 90 days where the provider permits | Disconnect or compromise revokes the credential immediately; payment-method references are revoked on removal or disconnect |
| `NFR-016` | Input handling | 100% of personal agent action parameters validated against owner policy and approval state before execution | Unknown or unpermitted action parameters are rejected |
| `NFR-017` | Session management | Rotating, revocable Core Service AccountSession credentials with 30-day idle expiry (provisional) | Reuse of a revoked session is rejected and recorded in audit |
| `NFR-018` | Dependency and supply chain | SBOM for every release candidate; 0 known critical vulnerabilities at release | High vulnerabilities block release until fixed or formally accepted |
| `NFR-019` | Audit logging | Tamper-evident audit log for personal agent actions, approvals, purchases, exports, and admin or support access | Audit records follow the NFR-033 retention row |
| `NFR-038` | Payment data handling | Card data never stored, processed, or transmitted by Envoy; only provider payment-method references are stored; references revoked on removal or account deletion | PCI DSS SAQ A scope for provider-hosted payment authorization; payment references never enter the mobile app |

## Model Quality & Cost

| ID | Capability | Feature | Metric | Threshold | Evaluation | Cost ceiling |
|---|---|---|---|---|---|---|
| `NFR-020` | Owner-session answers, session search, and friend-thread proposals | `FEAT-003` | Acceptable task outcome rate under a rubric covering answer correctness, current-session-only search scope, and no invented confirmed memory | At least 90% (provisional) | 200-case evaluation set built from beta scenarios; independent rubric judge plus human review of failures and a 10% sample | $0.05 per owner-session response (provisional) |
| `NFR-021` | Agent-to-agent negotiation | `FEAT-005` | Scenarios ending confirmed or correctly escalated; policy violations; agent-name header presence | At least 80% confirmed or correctly escalated; 0 confirmed outside policy; 100% headers name the acting personal agent (provisional) | 100 scripted negotiation scenarios; deterministic policy and header checks plus human rubric review | $0.10 per negotiation step (provisional) |
| `NFR-022` | Connected-account action proposals | `FEAT-008` | Correct structured proposal rate; executions denied by policy or approval | At least 98% correct proposals; 0 executions when policy or approval denies the action (provisional) | 200 cases; deterministic validators plus human review | $0.05 per action step (provisional) |

## Privacy & Compliance

| ID | Regulation or standard | Applies because | Obligation | Evidence |
|---|---|---|---|---|
| `NFR-023` | GDPR | Owners and personal data are in the European Union | Lawful basis for processing, transparency, and access, correction, export, and erasure handling | Processing records and completed request drills |
| `NFR-024` | CCPA/CPRA | Owners include California users | Honor know, access, correction, and deletion rights and applicable opt-out rights | Request workflow records and completed deletion drills |
| `NFR-025` | EU AI Act Article 50 | A person interacts with an AI system in the European Union | Identify the acting personal agent as an AI agent in every message | Disclosure audits against the zero-failure overview metric |
| `NFR-026` | California SB 243 | California users are in scope and regulators may classify personal agents as companion chatbots | Maintain the disclosure and self-harm response protocol duties that apply to companion chatbot operators | Legal review record and tested response protocol |
| `NFR-027` | WCAG 2.2 Level AA through WCAG2ICT, plus iOS and Android accessibility guidance | Native mobile interfaces are the only declared interface | Meet the stated accessibility conformance level for owner and agent surfaces | Accessibility audit of each release candidate |
| `NFR-047` | Data processing agreements and regional review | External providers supply authentication, relational storage, email, push, and compute, and the beta runs in one region | Signed data processing agreements and regional review for every external provider; pre-market launch gate reviews the relational store upgrade path and managed-backup coverage against NFR-009, NFR-010, and NFR-036 | DPA records, regional review record, and launch-gate sign-off |

**Data lifecycle:**

| ID | Data class | Retention | Residency | Deletion |
|---|---|---|---|---|
| `NFR-028` | Account, policy, and response design | While the account is active; deleted within 30 days after account deletion | Single beta region (provisional) | Deleted on verified request or account deletion; backups purged within 30 days |
| `NFR-029` | Friendship, consent, and thread membership | While the relationship or thread is active; consent history retained 12 months after withdrawal | Single beta region (provisional) | Deleted or anonymized on request at retention expiry |
| `NFR-030` | Owner-session content | While the account is active and the owner keeps the session | Single beta region (provisional) | Deleted on verified request or account deletion |
| `NFR-031` | Agent thread content | While each participating account is active | Single beta region (provisional) | A deleting owner's content is removed from personal agent context within 30 days of a verified request |
| `NFR-032` | Confirmed memory | Until the owner corrects or deletes it | Single beta region (provisional) | View, correction, and deletion take effect for later sessions |
| `NFR-033` | Action log, approval, and purchase records | Action and approval log retained 12 months; purchase and contract records retained 7 years where legally required, otherwise deleted with the account within 30 days | Single beta region (provisional) | Deleted or anonymized at retention expiry |
| `NFR-034` | Connected-account references and secrets | Until disconnect or account deletion | Single beta region (provisional) | Secrets deleted immediately on disconnect or revocation; backups purged within 30 days |
| `NFR-035` | Safety reports and blocks | Reports retained 24 months after case closure; blocks retained while the account is active | Single beta region (provisional) | Deleted or anonymized at retention expiry or account deletion |
| `NFR-036` | Backups | 30 days rolling (provisional) | Same region as the source data | Purged within 30 days after source deletion or expiry |
| `NFR-039` | Legal acceptance records | While the account is active; accepted versions retained 7 years where legally required, otherwise deleted with the account within 30 days | Single beta region (provisional) | Deleted or anonymized at retention expiry or account deletion |
| `NFR-040` | Notification content | While the account is active; notifications retained 12 months | Single beta region (provisional) | Deleted on verified request or account deletion; backups purged within 30 days |
| `NFR-041` | Owner profile | While the account is active; deleted within 30 days after account deletion | Single beta region (provisional) | Deleted on verified request or account deletion; backups purged within 30 days |
| `NFR-042` | Payment method references | Until removal or account deletion | Single beta region (provisional) | Reference deleted immediately on removal or revocation; backups purged within 30 days |
| `NFR-043` | Privacy requests | Retained 24 months after request closure | Single beta region (provisional) | Deleted or anonymized at retention expiry |
| `NFR-044` | Device push registrations | Until sign-out, revocation, or account deletion | Single beta region (provisional) | Token deleted immediately on sign-out or revocation; backups purged within 30 days |
| `NFR-045` | Active account sessions | While active; revoked sessions retained 12 months for security audit | Single beta region (provisional) | Deleted or anonymized at retention expiry or account deletion |
| `NFR-046` | Proposal drafts | Until confirmed, cancelled, source session closed, or 24 hours after creation | Single beta region (provisional) | Deleted immediately on confirmation, cancellation, or source session close; otherwise within 24 hours |
| `NFR-048` | Short-lived authentication artifacts (MFA challenges, email-change verification codes, session token material, failed-attempt throttles) | Until expiry or consumption; at most 30 days for session token material under NFR-045 | Single beta region (provisional) or Authentication Service region under NFR-047 review | Deleted automatically at expiry, on consumption, on sign-out, or on account deletion; backups purged within 30 days |

External providers used for authentication, relational storage, email, push, and compute are data processors subject to data processing agreement and regional review under NFR-047. Before beta launch, a pre-market gate reviews the relational store upgrade path and managed-backup coverage against NFR-009, NFR-010, and NFR-036.

Access, correction, export, and deletion requests are submitted through account self-service under [FEAT-014](features/FEAT-014.md) and targeted for completion within 30 days. Completed exports follow the single UTF-8 JSON file format and exclusions defined under [FEAT-014](features/FEAT-014.md). Consent is captured explicitly for mutual-friendship personal agent contact and for each personal agent joining a friend thread, and withdrawal stops future personal agent contact under [FEAT-002](features/FEAT-002.md) and [FEAT-011](features/FEAT-011.md). Account creation records age confirmation and acceptance of Terms, Privacy, and AI disclosure documents under [FEAT-012](features/FEAT-012.md).

## Measurement & Verification

| ID | Verified by | When | Owner |
|---|---|---|---|
| `NFR-001` | Load test script against staging at the NFR-006 volume | Every release candidate | Engineering |
| `NFR-002` | Load test script with model responses recorded by operation class | Every release candidate | Engineering |
| `NFR-003` | Load test script with concurrent multi-agent threads | Every release candidate | Engineering |
| `NFR-004` | Load test script with connected-action steps in staging | Every release candidate | Engineering |
| `NFR-005` | Load test at 100 concurrent users | Every release candidate | Engineering |
| `NFR-006` | Capacity review against account and record counts | Monthly during beta | Engineering |
| `NFR-007` | Capacity dashboard review against the 70% and p95 triggers | Weekly during beta | Engineering |
| `NFR-008` | Synthetic mobile-client checks every 5 minutes and monthly error-budget report | Continuous, reported monthly | Engineering |
| `NFR-009` | Timed restore drill | Quarterly | Engineering |
| `NFR-010` | Backup restore drill verifying recovery to within 24 hours | Quarterly | Engineering |
| `NFR-011` | Authentication Service identity assertion, Core Service MFA, legal re-acceptance, and reactivation test cases for owner, admin, and support roles | Every release candidate | Engineering |
| `NFR-012` | Configuration audit confirming Envoy stores no password verifier and the Authentication Service applies its verifier hashing standard | Every release candidate | Engineering |
| `NFR-013` | TLS configuration scan of client, service, and provider connections | Every release candidate | Engineering |
| `NFR-014` | Encryption configuration audit for stored data and backups | Every release candidate | Engineering |
| `NFR-015` | Secrets scan of the mobile client and rotation records audit | Every build and every release candidate | Engineering |
| `NFR-016` | Policy and approval validation tests with denied-action cases | Every release candidate | Engineering |
| `NFR-017` | Session revocation, rotation, and reuse test cases | Every release candidate | Engineering |
| `NFR-018` | SBOM generation and dependency vulnerability scan | Every build | Release owner |
| `NFR-019` | Audit log integrity verification and access review | Weekly during beta | Trust and Safety Handler |
| `NFR-020` | 200-case owner-session evaluation run | Before model, prompt, or policy changes and monthly during beta | Engineering |
| `NFR-021` | 100-scenario negotiation evaluation run with deterministic policy and header checks | Before model, prompt, or policy changes and monthly during beta | Engineering |
| `NFR-022` | 200-case connected-action evaluation run with deterministic validators | Before model, prompt, or policy changes and monthly during beta | Engineering |
| `NFR-023` | Access, correction, export, and erasure request drill | Quarterly during beta | Trust and Safety Handler |
| `NFR-024` | Access and deletion request drill for California owners | Quarterly during beta | Trust and Safety Handler |
| `NFR-025` | Agent-header disclosure audit across sampled agent threads | Every release candidate | Trust and Safety Handler |
| `NFR-026` | Legal review record check and self-harm response protocol test | Before California launch and after any protocol change | Trust and Safety Handler |
| `NFR-027` | Accessibility audit of release candidate on iOS and Android | Every release candidate | Engineering |
| `NFR-028` | Account deletion drill including backup purge check | Quarterly during beta | Trust and Safety Handler |
| `NFR-029` | Consent withdrawal drill across friendship and thread membership | Quarterly during beta | Trust and Safety Handler |
| `NFR-030` | Session deletion drill | Quarterly during beta | Trust and Safety Handler |
| `NFR-031` | Thread-content removal drill for a deleting owner | Quarterly during beta | Trust and Safety Handler |
| `NFR-032` | Memory correction and deletion drill across sessions | Quarterly during beta | Trust and Safety Handler |
| `NFR-033` | Retention expiry and legal-hold review of log, approval, and purchase records | Quarterly during beta | Trust and Safety Handler |
| `NFR-034` | Disconnect drill verifying secret deletion and revocation | Quarterly during beta | Engineering |
| `NFR-035` | Safety report closure and retention review | Quarterly during beta | Trust and Safety Handler |
| `NFR-036` | Backup purge verification 30 days after source deletion | Monthly during beta | Engineering |
| `NFR-037` | Notification delivery latency test from triggering event to in-app record and push attempt | Every release candidate | Engineering |
| `NFR-038` | Payment data flow audit for provider reference handling and revocation | Every release candidate | Engineering |
| `NFR-039` | Legal acceptance version and retention audit | Quarterly during beta | Trust and Safety Handler |
| `NFR-040` | Notification retention review | Quarterly during beta | Trust and Safety Handler |
| `NFR-041` | Owner profile deletion drill | Quarterly during beta | Trust and Safety Handler |
| `NFR-042` | Payment reference removal and revocation drill | Quarterly during beta | Engineering |
| `NFR-043` | Privacy request closure and retention review | Quarterly during beta | Trust and Safety Handler |
| `NFR-044` | Device push registration revocation drill | Quarterly during beta | Engineering |
| `NFR-045` | Active session revocation and retention review | Quarterly during beta | Trust and Safety Handler |
| `NFR-046` | Proposal draft confirmation, cancellation, session-close, and 24-hour expiry check | Quarterly during beta | Engineering |
| `NFR-047` | Data processing agreement, regional review, and relational store upgrade and managed-backup audit | Before beta launch and whenever an external provider changes | Engineering |
| `NFR-048` | Short-lived authentication artifact expiry, consumption, and deletion audit | Every release candidate | Engineering |
