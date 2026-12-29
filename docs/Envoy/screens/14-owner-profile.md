## Screen 14: Owner Profile

**Route:** `/profile`
**Device Classes:** All
**Purpose:** Let the owner set the availability, preferences, and boundaries their personal agent carries and uses within policy.
**Visual Focus:** Owner profile form
**Design note:** The profile form owns the screen; policy limits remain on Agent Controls and are linked from a short note.
**Entry Points:** [Onboarding](11-onboarding.md), [Owner Sessions](02-owner-sessions.md), [Agent Controls](06-agent-controls.md), [Settings](13-settings.md)
**Exit Points:** [Agent Controls](06-agent-controls.md), [Owner Sessions](02-owner-sessions.md), [Settings](13-settings.md)

### Declared Assets

| Asset | Purpose | Block |
|---|---|---|
| No owner profile route | Show an owner with no profile detail yet that availability, preferences, and boundaries shape how their personal agent coordinates, and point to filling the availability field. | [Illustration Direction](../branding.md#illustration-direction) |

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| App navigation shell | Library: App navigation shell | Gives persistent access to authenticated destinations and shows approval, notification, and agent status indicators | All | — | `READ[ApprovalRequest(status -> Slot.approvals), Notification(readAt -> Slot.notifications), PersonalAgent(status -> Slot.agent-status), LegalAcceptance(documentType -> Slot.legal-document, documentVersion -> Slot.legal-version, acceptedAt)]` |
| Availability field (Text field) | Input | Edits the times and constraints when the owner is available | All | Secondary | `READ[OwnerProfile(availabilityText)]; WRITE[OwnerProfile(availabilityText)]` |
| Preferences field (Text field) | Input | Edits the owner's coordination preferences | All | Secondary | `READ[OwnerProfile(preferencesText)]; WRITE[OwnerProfile(preferencesText)]` |
| Boundaries field (Text field) | Input | Edits the owner's boundaries for personal agent coordination | All | Secondary | `READ[OwnerProfile(boundariesText)]; WRITE[OwnerProfile(boundariesText)]` |
| Save profile | Action | Saves availability, preferences, and boundaries for later personal agent steps | All | Primary | `WRITE[OwnerProfile(availabilityText, preferencesText, boundariesText, updatedAt)]` |
| Open agent controls | Action | Opens Agent Controls for policy limits that apply to the profile | All | Secondary | `READ[PolicyRule(effect)]` |
| Owner profile feedback (Snackbar) | Feedback | Shows load, save, offline, and server-error outcomes inline | All | — | `READ[Screen state]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Owner profile is being fetched | Progress indicator over the form |
| Screen | empty | Owner profile has no saved detail yet | No owner profile route illustration with the availability field |
| Screen | error | Owner profile failed to load or save | Inline error with retry; unsaved edits stay in the form |
| Screen | offline | No connection | Cached profile readable; save disabled |
| Availability field (Text field) | error | Save failed while writing availability | Inline error with retry; previous availability stays |
