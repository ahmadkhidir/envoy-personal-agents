## Screen 11: Onboarding

**Route:** `/onboarding`
**Device Classes:** All
**Purpose:** Explain how the personal agent is identified and how consent works, then guide the new owner through setup steps before a first owner session.
**Visual Focus:** Setup checklist
**Design note:** The agent and consent explanation leads into the setup checklist; settings detail screens remain separate destinations.
**Entry Points:** [Sign Up](10-sign-up.md), [Settings](13-settings.md)
**Exit Points:** [Owner Sessions](02-owner-sessions.md), [Friend Connections](04-friend-connections.md), [Agent Controls](06-agent-controls.md), [Memory](07-memory.md), [Owner Profile](14-owner-profile.md), [Payment Methods](15-payment-methods.md), [Settings](13-settings.md)

### Declared Assets

| Asset | Purpose | Block |
|---|---|---|
| Personal agent onboarding route | Show a newly verified owner how their personal agent is identified and how mutual consent works, and point to the Start setup action. | [Illustration Direction](../branding.md#illustration-direction) |

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| Onboarding introduction | Content | Introduces the owner's personal agent with the Personal agent onboarding route illustration and states that every personal agent message names the acting agent and that agent contact requires mutual owner consent | All | — | `Static` |
| Setup checklist | Collection | Shows setup steps for Owner Profile, Agent Controls, Memory, Friend Connections, and Payment Methods with completion state, opens Agent Controls as the first step, opens the selected setup destination, and finishes onboarding by recording completion and opening Owner Sessions when setup is complete or when the owner chooses to finish later; the checklist stays reopenable from Settings | All | Primary | `READ[OwnerProfile(updatedAt), PolicyRule(updatedAt), ConfirmedMemory(updatedAt), Friendship(status), PaymentMethod(status)]; WRITE[Account(onboardingCompletedAt)]` |
| Back navigation | Navigation | Returns to [Settings](13-settings.md) when Onboarding is reopened from Settings and shows no back button when Onboarding is opened as first-run from Sign Up or Sign In | All | Tertiary | `READ[Screen state]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Setup checklist state is being fetched | Progress indicator over the checklist region |
| Screen | empty | No setup step has a recorded state yet | Personal agent onboarding route illustration with the Start setup action |
| Screen | error | Setup checklist failed to load | Inline error with retry; Continue to Owner Sessions stays available |
| Screen | offline | No connection | Cached explanation readable; setup navigation and Continue to Owner Sessions disabled until reconnected |
| Setup checklist | complete | Every setup step is complete | Checklist shows all steps complete and Continue to Owner Sessions is the primary forward action |
| Setup checklist | error | A setup step state could not be read | Inline error naming the step with retry; other steps remain usable |
| Back navigation | reopened | Onboarding is opened from Settings | Back button returns to Settings |
| Back navigation | firstRun | Onboarding is opened as first-run from Sign Up or Sign In | No back button is shown |
