## FEAT-004: Agent joining confirmation

**Priority:** P0
**Driver:** Jonas
**Effort:** M
**Depends On:** FEAT-002, FEAT-003

**User Story:**
As Jonas, I want to confirm only my own personal agent joining a friend thread so that no personal agent messages my friends before I approve its entry.

**Description:**
Each owner confirms their own personal agent joining a friend thread before that personal agent sends its first message in the thread. An owner cannot confirm another owner's personal agent. A proposal from FEAT-003 names the participants and purpose each owner is confirming. For a thread proposed from an owner session, the initiating owner's confirmation of that proposal in the session is that owner's joining confirmation and sends the invitations; the confirmation action in that proposal is labeled to state both effects. Each other invited owner confirms joining through the join-confirmation sheet after receiving a notification under FEAT-013. An existing active thread may also invite another consenting mutual friend through the inviting owner's personal agent, after the inviting owner confirms the agent's add-participant proposal in an owner session. The Friend Thread Add participant button is a shortcut into that same proposal and sends no invitation by itself. Every friend-thread proposal and add-participant proposal is an ephemeral draft referenced by `proposalId`, not a saved product record. A draft expires after 24 hours, when its source session closes or is deleted, or when the owner confirms or cancels it; confirming an expired, cancelled, or session-closed proposal returns not found or conflict, and no invitation, message, or thread is created before confirmation.

**Acceptance Criteria:**
- **Given** a proposed friend thread with three owners, **When** one owner confirms, **Then** only that owner's personal agent may send its first message in the thread.
- **Given** a proposed friend thread, **When** an owner declines, **Then** that owner's personal agent does not join and sends no message in the thread.
- **Given** an owner confirms twice, **When** the second confirmation arrives, **Then** the second confirmation returns not found or conflict, the personal agent joins once, and no duplicate entry is created.
- **Given** an owner states a goal in an owner session and the personal agent proposes a friend thread, **When** the owner confirms the proposal, **Then** invitations are sent to the named invited owners, the proposal draft is deleted immediately, and the initiating owner's personal agent may send its first message.
- **Given** a proposal is confirmed after 24 hours, after cancellation, or after its source session closes or is deleted, **When** the confirmation is submitted, **Then** it returns not found or conflict and creates no invitation, message, or thread.
- **Given** an existing active friend thread invites a consenting mutual friend, **When** that friend's owner confirms, **Then** that personal agent is added as a participant and receives only messages created after its joining confirmation.
- **Given** an owner taps Add participant or states an addition in an owner session, **When** the personal agent presents the add-participant proposal, **Then** no invitation is sent until the owner confirms that proposal.

**Edge Cases & Failure States:**
- No owner confirms → no invitation, message, or thread is created before confirmation and the proposal does not become a conversation.
- An owner is asked to confirm another owner's personal agent → the confirmation is refused.
- A participant's consent was withdrawn after the proposal → that personal agent does not join even if its owner previously confirmed.
- The invitation send fails while the initiating owner confirms → the proposal stays an unconfirmed draft with a retry and no personal agent sends a message.
- A confirmation arrives after 24 hours, after cancellation, or after the source session closes or is deleted → the confirmation returns not found or conflict, no invitation, message, or thread is created, and the owner sees that the proposal is no longer available.
- The owner confirms a valid proposal → the ephemeral draft is deleted immediately and a repeated confirmation returns not found or conflict.
