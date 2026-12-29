## Screens Overview

> This document specifies the product's screens as requirements, not as a build. A screen is a
> navigation destination with one route: it states the components that must be present and the states
> those components must handle. The implementer owns composition, hierarchy, spacing, type, and colour,
> derived from `branding.md`'s Design Character and the screen's `Visual Focus`.

## Screen Inventory

| # | Screen Name | File | Route | Interfaces | Related Features |
|---|---|---|---|---|---|
| 1 | Sign In | [01-sign-in](screens/01-sign-in.md) | `/sign-in` | Mobile (iOS/Android) | `FEAT-001`, `FEAT-012`, `FEAT-014` |
| 2 | Owner Sessions | [02-owner-sessions](screens/02-owner-sessions.md) | `/sessions` | Mobile (iOS/Android) | `FEAT-003` |
| 3 | Owner Session | [03-owner-session](screens/03-owner-session.md) | `/sessions/:id` | Mobile (iOS/Android) | `FEAT-003`, `FEAT-004`, `FEAT-010` |
| 4 | Friend Connections | [04-friend-connections](screens/04-friend-connections.md) | `/friends` | Mobile (iOS/Android) | `FEAT-002`, `FEAT-004`, `FEAT-011` |
| 5 | Friend Thread | [05-friend-thread](screens/05-friend-thread.md) | `/threads/:id` | Mobile (iOS/Android) | `FEAT-004`, `FEAT-005`, `FEAT-011` |
| 6 | Agent Controls | [06-agent-controls](screens/06-agent-controls.md) | `/agent-controls` | Mobile (iOS/Android) | `FEAT-006`, `FEAT-008` |
| 7 | Memory | [07-memory](screens/07-memory.md) | `/memory` | Mobile (iOS/Android) | `FEAT-010` |
| 8 | Approvals | [08-approvals](screens/08-approvals.md) | `/approvals` | Mobile (iOS/Android) | `FEAT-007`, `FEAT-008` |
| 9 | Action Log | [09-action-log](screens/09-action-log.md) | `/action-log` | Mobile (iOS/Android) | `FEAT-008`, `FEAT-009`, `FEAT-011` |
| 10 | Sign Up | [10-sign-up](screens/10-sign-up.md) | `/sign-up` | Mobile (iOS/Android) | `FEAT-012` |
| 11 | Onboarding | [11-onboarding](screens/11-onboarding.md) | `/onboarding` | Mobile (iOS/Android) | `FEAT-012` |
| 12 | Notifications | [12-notifications](screens/12-notifications.md) | `/notifications` | Mobile (iOS/Android) | `FEAT-013` |
| 13 | Settings | [13-settings](screens/13-settings.md) | `/settings` | Mobile (iOS/Android) | `FEAT-014` |
| 14 | Owner Profile | [14-owner-profile](screens/14-owner-profile.md) | `/profile` | Mobile (iOS/Android) | `FEAT-006` |
| 15 | Payment Methods | [15-payment-methods](screens/15-payment-methods.md) | `/payments` | Mobile (iOS/Android) | `FEAT-008` |
| 16 | Safety & Help | [16-safety-help](screens/16-safety-help.md) | `/safety` | Mobile (iOS/Android) | `FEAT-011` |
| 17 | Recover Access | [17-recover-access](screens/17-recover-access.md) | `/recover-access` | Mobile (iOS/Android) | `FEAT-014` |

## Navigation Map

```mermaid
flowchart TD
    S01[Sign In] --> S02[Owner Sessions]
    S01 --> S10[Sign Up]
    S01 --> S17[Recover Access]
    S17 --> S01
    S10 --> S11[Onboarding]
    S10 --> S01
    S11 --> S02
    S11 --> S06
    S11 --> S14[Owner Profile]
    S11 --> S07[Memory]
    S11 --> S15[Payment Methods]
    S11 --> S04[Friend Connections]
    S02 --> S03[Owner Session]
    S02 --> S04
    S02 --> S08[Approvals]
    S02 --> S09[Action Log]
    S02 --> S12[Notifications]
    S02 --> S13[Settings]
    S03 --> S02
    S03 --> S04
    S03 --> S05[Friend Thread]
    S04 --> S05
    S04 --> S16[Safety & Help]
    S05 --> S08
    S05 --> S04
    S05 --> S09
    S06 --> S04
    S06 --> S13
    S06 --> S14
    S06 --> S15
    S07 --> S13
    S08 --> S09
    S08 --> S05
    S08 --> S03
    S09 --> S05
    S09 --> S03
    S09 --> S06
    S09 --> S15
    S09 --> S16
    S12 --> S04
    S12 --> S05
    S12 --> S08
    S12 --> S09
    S12 --> S13
    S12 --> S16
    S13 --> S06
    S13 --> S07
    S13 --> S11
    S13 --> S14
    S13 --> S15
    S13 --> S16
    S13 --> S01
    S14 --> S06
    S14 --> S02
    S14 --> S13
    S15 --> S06
    S15 --> S09
    S15 --> S13
    S15 --> S02
    S16 --> S04
    S16 --> S09
    S16 --> S13
```

## Shared Assets

| Asset | Purpose | Block |
|---|---|---|
| Agent activity motion | Show owners in an Owner Session or Friend Thread that a personal agent is working, and point to the message area carrying its next message. | [Motion Direction](branding.md#motion-direction) |

## Component Library

### Join confirmation (Bottom sheet)

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| Confirmation heading | Display | Names the joining decision in this sheet | All | — | Static |
| Thread purpose | Display | Shows the FriendThread purpose each owner is confirming | All | — | Slot.purpose |
| Participants | Display | Summarizes the personal agents invited to this thread | All | — | Slot.participants |
| Confirm joining | Action | Confirms only the acting owner's own personal agent joining | All | Primary | Static |
| Cancel joining | Action | Closes without the acting owner's personal agent joining | All | Secondary | Static |

### App navigation shell

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| Sessions destination | Navigation | Opens Owner Sessions | All | — | Static |
| Friend Connections destination | Navigation | Opens Friend Connections | All | — | Static |
| Approvals destination | Navigation | Opens Approvals with the pending request badge | All | — | Slot.approvals |
| Action Log destination | Navigation | Opens Action Log | All | — | Static |
| Notifications destination | Navigation | Opens Notifications with the unread notification badge | All | — | Slot.notifications |
| Settings destination | Navigation | Opens Settings | All | — | Static |
| Agent status notice | Display | Shows when the owner's personal agent is paused or suspended and names the state | All | — | Slot.agent-status |
| Pending legal document type | Display | Names the legal document type that requires re-acceptance before further agent actions | All | — | Slot.legal-document |
| Pending legal version | Display | Shows the accepted version that is no longer current and points to Settings for re-acceptance | All | — | Slot.legal-version |
| Open Settings | Action | Opens Settings from the agent status notice | All | Secondary | Static |

### Destructive confirmation (Modal)

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| Confirmation heading | Display | Names the destructive action and states its consequence for the selected record | All | — | Slot.title |
| Confirm destructive action | Action | Applies the destructive change to the selected record | All | Primary | Static |
| Cancel | Action | Closes without changing anything | All | Secondary | Static |
