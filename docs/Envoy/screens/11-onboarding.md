## Screen 11: Onboarding

**Route:** `/onboarding`
**Device Classes:** All
**Purpose:** Explain how the personal agent is identified and how consent works, then guide the new owner through setup steps before a first owner session.
**Visual Focus:** Setup checklist
**Design note:** The agent and consent explanation leads into the setup checklist; settings detail screens remain separate destinations.
**Entry Points:** [Sign Up](10-sign-up.md)
**Exit Points:** [Owner Sessions](02-owner-sessions.md), [Agent Controls](06-agent-controls.md), [Owner Profile](14-owner-profile.md), [Memory](07-memory.md), [Friend Connections](04-friend-connections.md), [Payment Methods](15-payment-methods.md)

### Declared Assets

| Asset | Purpose | Block |
|---|---|---|
| Personal agent onboarding route | Show a newly verified owner how their personal agent is identified and how mutual consent works, and point to the Start setup action. | [Illustration Direction](../branding.md#illustration-direction) |

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| Welcome card (Card) | Container | Introduces the owner's personal agent and the Personal agent onboarding route illustration | All | Secondary | `Static` |
| Disclosure notice (Card) | Display | States that every personal agent message names the acting agent and that agent contact requires mutual owner consent | All | — | `Static` |
| Setup checklist (List) | Data | Shows setup steps for Owner Profile, Agent Controls, Memory, Friend Connections, and Payment Methods with completion state | All | — | `READ[OwnerProfile(updatedAt)]; READ[PolicyRule(updatedAt)]; READ[ConfirmedMemory(updatedAt)]; READ[Friendship(status)]; READ[PaymentMethod(status)]` |
| Start setup | Action | Opens Agent Controls as the first setup step | All | Secondary | `Static` |
| Open setup step | Action | Opens the selected setup destination | All | Secondary | `READ[Screen state]` |
| Continue to Owner Sessions | Action | Finishes onboarding, records completion, and opens Owner Sessions when setup is complete or when the owner chooses to finish setup later; the checklist stays reopenable from Settings | All | Primary | `WRITE[Account(onboardingCompletedAt)]` |
| Onboarding feedback (Snackbar) | Feedback | Shows load, setup-navigation, offline, and server-error outcomes inline | All | — | `READ[Screen state]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Setup checklist state is being fetched | Progress indicator over the checklist region |
| Screen | empty | No setup checklist state is available yet | Personal agent onboarding route illustration with the Start setup action |
| Screen | error | Setup checklist failed to load | Inline error with retry; Continue to Owner Sessions stays available |
| Screen | offline | No connection | Cached explanation readable; setup navigation and Continue to Owner Sessions disabled until reconnected |
| Setup checklist (List) | complete | Every setup step is complete | Checklist shows all steps complete and Continue to Owner Sessions is the primary forward action |
| Setup checklist (List) | error | A setup step state could not be read | Inline error naming the step with retry; other steps remain usable |
