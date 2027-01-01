## Screens Overview

> This document specifies the product's screens as requirements, not as a build. A screen is a
> navigation destination with one route: it states the components that must be present and the states
> those components must handle. The implementer owns composition, hierarchy, spacing, type, and colour,
> derived from `branding.md`'s Design Character and the screen's `Visual Focus`.

## Screen Inventory

| # | Screen Name | File | Route | Interfaces | Related Features | Placement |
|---|---|---|---|---|---|---|
| 1 | Sign In | [01-sign-in](screens/01-sign-in.md) | `/sign-in` | Mobile (iOS/Android) | `FEAT-001`, `FEAT-012`, `FEAT-014` | Outside shell |
| 2 | Owner Sessions | [02-owner-sessions](screens/02-owner-sessions.md) | `/sessions` | Mobile (iOS/Android) | `FEAT-003` | Main shell |
| 3 | Owner Session | [03-owner-session](screens/03-owner-session.md) | `/sessions/:id` | Mobile (iOS/Android) | `FEAT-003`, `FEAT-004`, `FEAT-010` | Nested |
| 4 | Friend Connections | [04-friend-connections](screens/04-friend-connections.md) | `/friends` | Mobile (iOS/Android) | `FEAT-002`, `FEAT-004`, `FEAT-011` | Main shell |
| 5 | Friend Thread | [05-friend-thread](screens/05-friend-thread.md) | `/threads/:id` | Mobile (iOS/Android) | `FEAT-004`, `FEAT-005`, `FEAT-011` | Nested |
| 6 | Agent Controls | [06-agent-controls](screens/06-agent-controls.md) | `/agent-controls` | Mobile (iOS/Android) | `FEAT-006`, `FEAT-008` | Nested |
| 7 | Memory | [07-memory](screens/07-memory.md) | `/memory` | Mobile (iOS/Android) | `FEAT-010` | Nested |
| 8 | Approvals | [08-approvals](screens/08-approvals.md) | `/approvals` | Mobile (iOS/Android) | `FEAT-007`, `FEAT-008` | Main shell |
| 9 | Action Log | [09-action-log](screens/09-action-log.md) | `/action-log` | Mobile (iOS/Android) | `FEAT-008`, `FEAT-009`, `FEAT-011` | Main shell |
| 10 | Sign Up | [10-sign-up](screens/10-sign-up.md) | `/sign-up` | Mobile (iOS/Android) | `FEAT-012` | Outside shell |
| 11 | Onboarding | [11-onboarding](screens/11-onboarding.md) | `/onboarding` | Mobile (iOS/Android) | `FEAT-012` | Outside shell |
| 12 | Notifications | [12-notifications](screens/12-notifications.md) | `/notifications` | Mobile (iOS/Android) | `FEAT-013` | Main shell |
| 13 | Settings | [13-settings](screens/13-settings.md) | `/settings` | Mobile (iOS/Android) | `FEAT-014` | Main shell |
| 14 | Owner Profile | [14-owner-profile](screens/14-owner-profile.md) | `/profile` | Mobile (iOS/Android) | `FEAT-006` | Nested |
| 15 | Payment Methods | [15-payment-methods](screens/15-payment-methods.md) | `/payments` | Mobile (iOS/Android) | `FEAT-008` | Nested |
| 16 | Safety & Help | [16-safety-help](screens/16-safety-help.md) | `/safety` | Mobile (iOS/Android) | `FEAT-011` | Main shell |
| 17 | Recover Access | [17-recover-access](screens/17-recover-access.md) | `/recover-access` | Mobile (iOS/Android) | `FEAT-014` | Outside shell |

## Navigation Map

The main navigation shell contains [Owner Sessions](screens/02-owner-sessions.md), [Friend Connections](screens/04-friend-connections.md), [Approvals](screens/08-approvals.md), [Action Log](screens/09-action-log.md), [Notifications](screens/12-notifications.md), [Settings](screens/13-settings.md), and [Safety & Help](screens/16-safety-help.md). [Owner Session](screens/03-owner-session.md), [Friend Thread](screens/05-friend-thread.md), [Agent Controls](screens/06-agent-controls.md), [Memory](screens/07-memory.md), [Owner Profile](screens/14-owner-profile.md), and [Payment Methods](screens/15-payment-methods.md) are nested outside the shell and show a nested app bar with back navigation to the previous screen, or to the logical parent when opened directly: Owner Sessions for Owner Session, Friend Connections for Friend Thread, and Settings for Agent Controls, Memory, Owner Profile, and Payment Methods. [Sign In](screens/01-sign-in.md), [Sign Up](screens/10-sign-up.md), [Onboarding](screens/11-onboarding.md), and [Recover Access](screens/17-recover-access.md) sit outside the shell. [Onboarding](screens/11-onboarding.md) has no back button during first-run and returns to [Settings](screens/13-settings.md) when reopened from Settings.

```mermaid
flowchart TD
    S01[Sign In] --> S02[Owner Sessions]
    S01[Sign In] --> S10[Sign Up]
    S01[Sign In] --> S17[Recover Access]
    S02[Owner Sessions] --> S03[Owner Session]
    S02[Owner Sessions] --> S04[Friend Connections]
    S02[Owner Sessions] --> S08[Approvals]
    S02[Owner Sessions] --> S09[Action Log]
    S02[Owner Sessions] --> S12[Notifications]
    S02[Owner Sessions] --> S13[Settings]
    S03[Owner Session] --> S02[Owner Sessions]
    S03[Owner Session] --> S04[Friend Connections]
    S03[Owner Session] --> S05[Friend Thread]
    S04[Friend Connections] --> S02[Owner Sessions]
    S04[Friend Connections] --> S05[Friend Thread]
    S04[Friend Connections] --> S16[Safety & Help]
    S05[Friend Thread] --> S02[Owner Sessions]
    S05[Friend Thread] --> S04[Friend Connections]
    S05[Friend Thread] --> S08[Approvals]
    S05[Friend Thread] --> S09[Action Log]
    S06[Agent Controls] --> S02[Owner Sessions]
    S06[Agent Controls] --> S04[Friend Connections]
    S06[Agent Controls] --> S13[Settings]
    S06[Agent Controls] --> S14[Owner Profile]
    S06[Agent Controls] --> S15[Payment Methods]
    S07[Memory] --> S02[Owner Sessions]
    S07[Memory] --> S13[Settings]
    S08[Approvals] --> S03[Owner Session]
    S08[Approvals] --> S05[Friend Thread]
    S08[Approvals] --> S09[Action Log]
    S09[Action Log] --> S03[Owner Session]
    S09[Action Log] --> S05[Friend Thread]
    S09[Action Log] --> S06[Agent Controls]
    S09[Action Log] --> S08[Approvals]
    S09[Action Log] --> S15[Payment Methods]
    S09[Action Log] --> S16[Safety & Help]
    S10[Sign Up] --> S01[Sign In]
    S10[Sign Up] --> S11[Onboarding]
    S11[Onboarding] --> S02[Owner Sessions]
    S11[Onboarding] --> S13[Settings]
    S11[Onboarding] --> S04[Friend Connections]
    S11[Onboarding] --> S06[Agent Controls]
    S11[Onboarding] --> S07[Memory]
    S11[Onboarding] --> S14[Owner Profile]
    S11[Onboarding] --> S15[Payment Methods]
    S12[Notifications] --> S04[Friend Connections]
    S12[Notifications] --> S05[Friend Thread]
    S12[Notifications] --> S08[Approvals]
    S12[Notifications] --> S09[Action Log]
    S12[Notifications] --> S13[Settings]
    S12[Notifications] --> S16[Safety & Help]
    S13[Settings] --> S01[Sign In]
    S13[Settings] --> S02[Owner Sessions]
    S13[Settings] --> S04[Friend Connections]
    S13[Settings] --> S06[Agent Controls]
    S13[Settings] --> S07[Memory]
    S13[Settings] --> S08[Approvals]
    S13[Settings] --> S09[Action Log]
    S13[Settings] --> S11[Onboarding]
    S13[Settings] --> S12[Notifications]
    S13[Settings] --> S14[Owner Profile]
    S13[Settings] --> S15[Payment Methods]
    S13[Settings] --> S16[Safety & Help]
    S14[Owner Profile] --> S02[Owner Sessions]
    S14[Owner Profile] --> S06[Agent Controls]
    S14[Owner Profile] --> S13[Settings]
    S15[Payment Methods] --> S02[Owner Sessions]
    S15[Payment Methods] --> S06[Agent Controls]
    S15[Payment Methods] --> S09[Action Log]
    S15[Payment Methods] --> S13[Settings]
    S16[Safety & Help] --> S04[Friend Connections]
    S16[Safety & Help] --> S09[Action Log]
    S16[Safety & Help] --> S13[Settings]
    S17[Recover Access] --> S01[Sign In]
```

## Shared Assets

| Asset | Purpose | Block |
|---|---|---|
| Agent activity motion | Show owners in an Owner Session or Friend Thread that a personal agent is working, and point to the message area carrying its next message. | [Motion Direction](branding.md#motion-direction) |
