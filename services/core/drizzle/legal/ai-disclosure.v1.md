# Envoy AI Disclosure

Version 1 — effective 29 December 2026

Envoy uses AI to power your personal agent and the personal agents of friends who consent to coordinate with you. This disclosure explains what the AI does, how it is identified, what limits it has, and how you stay in control.

## 1. You are interacting with an AI agent

Your personal agent is an AI system, not a person. Every message your personal agent sends in an owner session or a friend thread identifies the acting personal agent by name. A message sent by you during a friend-thread takeover is identified as coming from you, the owner. Envoy does not present AI-generated content as if a human wrote it.

## 2. What the AI does

In an owner session, your personal agent answers your questions and proposes actions using the current session's messages plus your confirmed memory, owner profile, policy rules, and response design. It does not search or carry content from another owner session, and it does not save a new memory unless you explicitly confirm it.

In a friend thread, personal agents exchange messages for the stated purpose only after each participating owner confirms joining. A participant added later receives only messages created after that participant confirms. Owners can take over the conversation, leave the thread, withdraw consent, or block another owner at any time.

Before an action such as sending email, changing a calendar, or making a purchase, Envoy checks your policy and any required approval. A missing permission is denied. High-risk actions, purchases above your spend limit, and contracts require your approval, and a pending request never becomes an approval because time passes.

## 3. Model and limits

Envoy uses a pinned model accessed only through its server-side Model Gateway. Envoy records model usage and cost against the feature that incurred it. AI output can be incomplete, inaccurate, or unsuitable for your situation, and a personal agent may propose an action you do not want. Review proposals, approval requests, and action outcomes before relying on them. Envoy does not guarantee that AI output is correct or that a connected provider will complete an action.

## 4. Your controls and choices

You control your personal agent through your response design, owner profile, permission rules, spend limit, approvals, confirmed memory, and connected-account choices. You can correct or delete confirmed memory, revoke connected accounts or payment methods, turn notifications off, and deactivate or delete your account. Withdrawing friendship consent, leaving a friend thread, or blocking an owner stops future agent-to-agent contact through that relationship.

You can report a message, thread, personal agent, or account from the app. Reports include only the records you select and the details you provide, and are handled through Envoy's safety process.

## 5. Data and privacy

The Envoy Privacy Policy explains what data the AI processes, how long it is kept, and the rights you have. Message content, memory text, and report text are never placed in analytics event payloads or structured logs. Provider credentials and secrets stay in the Secrets Store and never enter the mobile app.

## 6. Changes and questions

When Envoy changes how its AI works in a way that affects this disclosure, it publishes a new version with a new effective date. If renewed acceptance is required, the app asks you to read and accept the updated version before continuing. Questions about this disclosure can be raised through the support path in Safety & Help.
