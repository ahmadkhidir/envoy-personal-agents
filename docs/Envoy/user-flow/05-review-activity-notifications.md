## Flow 5: Review activity notifications

**Persona:** Maya
**Entry Point:** Notifications
**Outcome:** Maya opens a notification, lands on the source screen, handles the pending item or outcome, and the notification is marked read.

### Diagram

```mermaid
flowchart TD
    Start([Screen: Notifications]) --> PushAllowed{Inline: Device push permission granted?}
    PushAllowed -- No --> PushPrompt[Inline: Show push permission action and keep the in-app list complete]
    PushPrompt --> List[Inline: Open the notification list]
    PushAllowed -- Yes --> List
    List --> HasUnread{Inline: Unread notification exists?}
    HasUnread -- No --> Empty[Inline: Show empty notification state and mark-all-read unchanged]
    Empty --> DoneEmpty([Screen: Notifications])
    HasUnread -- Yes --> Open[Inline: Open a notification]
    Open --> Mark[API: Mark notification read and resolve source destination]
    Mark --> SourceExists{API: Source record still available?}
    SourceExists -- No --> Missing[Inline: Show source unavailable message]
    Missing --> DoneMissing([Screen: Notifications])
    SourceExists -- Yes --> Kind{Inline: Notification kind?}
    Kind -- Approval request --> Approvals[Screen: Approvals]
    Kind -- Friend invitation or join request --> Friends[Screen: Friend Connections]
    Kind -- Negotiation outcome --> Thread[Screen: Friend Thread]
    Kind -- Action result --> Log[Screen: Action Log]
    Kind -- Safety update --> Safety[Screen: Safety & Help]
    Kind -- System --> Settings[Screen: Settings]
    Approvals --> Resolved{Inline: Owner resolves the source item?}
    Resolved -- No --> Defer[Inline: Leave item pending and return to notifications]
    Defer --> List
    Resolved -- Yes --> DoneApproval([Screen: Approvals])
    Friends --> DoneFriends([Screen: Friend Connections])
    Thread --> DoneThread([Screen: Friend Thread])
    Log --> DoneLog([Screen: Action Log])
    Safety --> DoneSafety([Screen: Safety & Help])
    Settings --> DoneSettings([Screen: Settings])
```

### Walkthrough

**Happy path:**

1. `Notifications` shows push permission state and notification rows with unread indicator, kind, summary, and time.
2. User opens an unread approval notification.
3. System marks it read, updates the unread badge, and opens `Approvals`.
4. User approves or denies the request under FEAT-007.
5. User sees the decision recorded and the notification stays read.

**Alternate path A: No unread notification exists.** At step 1, `Notifications` shows the empty state and marking all read leaves the list unchanged.

**Alternate path B: Source record was deleted.** At step 3, the notification is marked read and a message states the source is no longer available; the list stays shown.

**Alternate path C: Owner does not resolve the source item.** At step 4, the item stays pending and the owner returns to `Notifications`; the notification remains read while the source screen still shows the pending item.

**Alternate path D: Push permission is denied or push fails.** At step 1, the in-app list still contains every notification and the push permission action opens the device setting path.

**Alternate path E: Notification targets another source screen.** At step 2, the owner opens an unread notification of another kind: a friend invitation or join request opens `Friend Connections`, a negotiation outcome opens `Friend Thread`, an action result opens `Action Log`, a safety update opens `Safety & Help` for the related SafetyReport using Notification.safetyReportId so the owner reviews report status and blocked owners, and a system notification opens `Settings`.

**Offline and server error:** Opening and marking a notification read requires connectivity. Cached notifications remain readable, the source screen does not open offline, and server errors show an inline retry without opening the source twice.
