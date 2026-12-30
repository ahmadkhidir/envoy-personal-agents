## Screen 4: Friend Connections

**Route:** `/friends`
**Device Classes:** All
**Purpose:** Let the owner invite mutual friends, respond to and manage personal agent contact invitations, organize consenting friends into friend groups, review or open friend threads, and stop unwanted contact.
**Visual Focus:** Friendship and consent list
**Design note:** Consent state owns each row; safety actions stay inside the row overflow sheet.
**Entry Points:** [Owner Sessions](02-owner-sessions.md), [Owner Session](03-owner-session.md), [Friend Thread](05-friend-thread.md), [Agent Controls](06-agent-controls.md), [Onboarding](11-onboarding.md), [Notifications](12-notifications.md), [Settings](13-settings.md), [Safety & Help](16-safety-help.md)
**Exit Points:** [Owner Sessions](02-owner-sessions.md), [Friend Thread](05-friend-thread.md), [Safety & Help](16-safety-help.md)

### Declared Assets

| Asset | Purpose | Block |
|---|---|---|
| No friend connections route | Show an owner with no mutual friend yet that personal agents connect only after both owners consent, and point to the invite action. | [Illustration Direction](../branding.md#illustration-direction) |

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| App navigation shell | Navigation | Gives persistent access to Owner Sessions, Friend Connections, Approvals with the pending request badge, Action Log, Notifications with the unread badge, and Settings; shows paused or suspended personal agent status and pending legal re-acceptance notice; opens Settings from the agent status notice | All | — | `READ[ApprovalRequest(status), Notification(readAt), PersonalAgent(status), LegalAcceptance(documentType, documentVersion, acceptedAt)]` |
| Friendship list | Collection | Shows mutual friendships and invitations by received, sent, and all views with the other owner's display name, direction, per-owner consent, and block states; collects an invite email for server resolution to the holding account, records only the acting owner's consent accept, decline, or withdraw, cancels or resends pending invitations, opens Remove friend confirmation, unblocks an account, opens Safety & Help, opens Report and block or Block or withdraw consent; empty state shows the No friend connections route illustration | All | Primary | `READ[Friendship(accountAId, accountBId, accountAConsentStatus, accountBConsentStatus, blockedByAccountId, status), Account(displayName, email), SafetyReport(status)]; WRITE[Friendship(accountAId, accountBId, accountAConsentStatus, accountBConsentStatus, blockedByAccountId, status)]` |
| Friend threads list | Collection | Shows every friend thread where the acting owner's personal agent is invited or joined with purpose, joining state, and negotiation state, opens Join confirmation for an invited thread, and opens a joined Friend Thread | All | Secondary | `READ[ThreadParticipant(joiningStatus)]; READ[FriendThread(purpose, status, negotiationStatus)]` |
| Friend groups | Collection | Shows owner-created friend groups and their consenting mutual-friend members, creates or updates a named group and its members for Agent Controls policy scope, and opens Delete friend group confirmation for the selected group | All | Secondary | `READ[FriendGroup(name), FriendGroupMember(memberAccountId), Friendship(status)]; WRITE[FriendGroup(ownerAccountId, name)]; WRITE[FriendGroupMember(friendGroupId, memberAccountId)]` |
| Remove friend confirmation | Overlay | Opens from Friendship list; blocks until confirmed or cancelled; shows the selected friend, removes the friendship, and stops future personal agent contact for that pair | All | Tertiary | `READ[Account(displayName)]; WRITE[Friendship]` |
| Join confirmation | Overlay | Opens from Review joining in Friend threads list; blocks until the acting owner confirms or declines only their own personal agent joining and shows the proposed thread participants and purpose | All | Secondary | `READ[FriendThread(purpose)]; READ[ThreadParticipant(personalAgentId)]` |
| Delete friend group confirmation | Overlay | Opens from Friend groups; blocks until confirmed or cancelled; shows the selected group and each scoped policy rule, and confirms deleting the group, its memberships, and every rule scoped to it, after which covered actions fall back to the next matching rule or deny | All | Tertiary | `READ[FriendGroup(name), PolicyRule(actionCategory, scopeType, scopeFriendGroupId, effect)]; WRITE[FriendGroup]; WRITE[FriendGroupMember]; WRITE[PolicyRule]` |
| Block or withdraw consent | Overlay | Opens from a friendship row; blocks until the owner blocks, withdraws consent, or cancels; shows the selected friendship and confirms blocking the owner or withdrawing personal agent contact consent | All | Tertiary | `WRITE[Friendship(accountAConsentStatus, accountBConsentStatus, blockedByAccountId, status)]` |
| Report and block | Overlay | Opens from a friendship row; blocks until the owner submits a report, blocks, or cancels; shows the selected friendship with report reason and description entry and confirms reporting and blocking | All | Tertiary | `WRITE[SafetyReport(reporterAccountId, reportedAccountId, reportedFriendshipId, reasonCode, descriptionText, status)]; WRITE[Friendship(blockedByAccountId, status)]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Friendships are being fetched | Progress indicator over the list region |
| Screen | empty | The owner has no mutual friend yet | No friend connections route illustration with the invite action |
| Screen | error | Friendships failed to load | Inline error with retry |
| Screen | offline | No connection | Cached friendships readable; invite and consent actions disabled |
| Friendship list | invite error | Entered email matches no account or invite failed | Inline error with retry; no friendship is created when the entered email matches no account |
| Friendship list | consent error | Consent change failed | Inline error with retry; no consent state changes |
| Friend threads list | empty | No invited or joined friend thread exists yet | Prompt to state a goal in Owner Session to propose a first friend thread |
| Friend groups | empty | No friend group exists yet | Prompt to create a first friend group from consenting mutual friendships |
| Remove friend confirmation | error | Friend removal failed | Inline error with retry; the friendship stays active |
| Remove friend confirmation | offline | No connection when confirming removal | Confirm action disabled until reconnected |
| Join confirmation | loading | Joining confirmation is being prepared | Progress indicator inside the overlay; confirm and decline stay disabled |
| Join confirmation | error | Joining confirmation failed to save | Inline error with retry; the personal agent has not joined |
| Join confirmation | offline | No connection when confirming joining | Confirm action disabled until reconnected |
| Delete friend group confirmation | error | Friend group deletion failed | Inline error with retry; the friend group, its memberships, and its scoped policy rules stay unchanged |
| Delete friend group confirmation | offline | No connection when confirming friend group deletion | Confirm action disabled until reconnected |
| Block or withdraw consent | loading | Block or withdrawal submission is in progress | Progress indicator inside the overlay; actions disabled until resolved |
| Block or withdraw consent | error | Block or withdrawal submission failed | Inline error with retry inside the overlay |
| Block or withdraw consent | offline | No connection when blocking or withdrawing consent | Actions disabled until reconnected |
| Report and block | loading | Report or block submission is in progress | Progress indicator inside the overlay; actions disabled until resolved |
| Report and block | error | Report or block failed to save | Inline error with retry inside the overlay |
| Report and block | offline | No connection when submitting a report or block | Actions disabled until reconnected |
