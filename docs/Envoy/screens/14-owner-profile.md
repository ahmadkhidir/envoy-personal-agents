## Screen 14: Owner Profile

**Route:** `/profile`
**Device Classes:** All
**Purpose:** Let the owner set the availability, preferences, and boundaries their personal agent carries and uses within policy.
**Visual Focus:** Owner profile form
**Design note:** The profile form owns the screen; policy limits remain on Agent Controls and are linked from a short note.
**Entry Points:** [Agent Controls](06-agent-controls.md), [Onboarding](11-onboarding.md), [Settings](13-settings.md)
**Exit Points:** [Owner Sessions](02-owner-sessions.md), [Agent Controls](06-agent-controls.md), [Settings](13-settings.md)

### Declared Assets

| Asset | Purpose | Block |
|---|---|---|
| No owner profile route | Show an owner with no profile detail yet that availability, preferences, and boundaries shape how their personal agent coordinates, and point to filling the availability field. | [Illustration Direction](../branding.md#illustration-direction) |

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| App navigation shell | Navigation | Gives persistent access to Owner Sessions, Friend Connections, Approvals with the pending request badge, Action Log, Notifications with the unread badge, and Settings; shows paused or suspended personal agent status and pending legal re-acceptance notice; opens Settings from the agent status notice | All | — | `READ[ApprovalRequest(status), Notification(readAt), PersonalAgent(status), LegalAcceptance(documentType, documentVersion, acceptedAt)]` |
| Owner profile form | Form | Edits availability, preferences, and boundaries, saves them for later personal agent steps, and links to Agent Controls for policy limits that apply to the profile | All | Primary | `READ[OwnerProfile(availabilityText, preferencesText, boundariesText), PolicyRule(effect)]; WRITE[OwnerProfile(availabilityText, preferencesText, boundariesText, updatedAt)]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Owner profile is being fetched | Progress indicator over the form |
| Screen | empty | No owner profile detail is saved yet | No owner profile route illustration with the availability field |
| Screen | error | Owner profile failed to load | Inline error with retry; unsaved edits stay in the form |
| Screen | offline | No connection | Cached profile readable; save disabled |
| Owner profile form | error | Profile save failed | Inline error with retry; previous values stay |
