## FEAT-003: Owner sessions

**Priority:** P0
**Driver:** Maya
**Effort:** L
**Depends On:** FEAT-001

**User Story:**
As Maya, I want to state goals to my own personal agent in a session so that I can get an answer, search what I said, or propose a friend thread without managing the friend thread myself.

**Description:**
Each new chat with the owner's personal agent starts a fresh session with an owner-visible title defaulted from the first owner message and editable by the owner. The session list shows each session's title, latest-message preview, and activity time. In a session, the personal agent answers the owner, searches only that session's messages, proposes a friend thread for confirmation under FEAT-004, or proposes adding a participant to an existing friend thread. A friend-thread proposal and an add-participant proposal are ephemeral drafts referenced by `proposalId`, not saved product records. Each draft expires after 24 hours, when its source session closes or is deleted, or when the owner confirms or cancels it; no invitation, message, or thread is created before confirmation, and a confirmation after expiry or cancellation, or after the source session closes or is deleted, is refused as not found or conflict. Only confirmed memory, profile, policy, and response design carry across sessions. The owner can rename or delete a session; a deleted session stops appearing in the session list and is removed according to NFR-030.

**Model Behavior:**
- **Input:** The owner's messages in the current session, confirmed memory, profile, policy, and response design, and the current session's messages when the owner asks to search them.
- **Output:** An answer to the owner, a session-scoped search result, a proposed friend thread with its participants and purpose, or a proposed participant addition to an existing thread.
- **Output contract:** Free text for the answer or search result. A friend-thread proposal is structured (proposalId, participants, purpose) and is shown to the owner for confirmation without sending any message. An add-participant proposal is structured (proposalId, friendThreadId, accountId) and is shown in the same way. A proposed remembered detail is structured (label, detailText) and is shown to the owner for confirmation, correction, or dismissal without saving.
- **Fallback:** On refusal, timeout, or no usable output, the owner sees a plain-language explanation and a prompt to rephrase or clarify, and no friend thread is proposed or messaged.

**Acceptance Criteria:**
- **Given** an owner opens a new session, **When** they state a goal their personal agent can answer from confirmed memory, profile, and policy, **Then** the personal agent answers in that session.
- **Given** an owner asks what they said earlier in the same session, **When** the personal agent searches the session, **Then** matching messages from that session only are returned.
- **Given** an owner asks about another session's messages, **When** the personal agent searches, **Then** no message from the other session is returned and the owner is told the search covers the current session only.
- **Given** a stated goal needs a friend, **When** the personal agent proposes a friend thread, **Then** the proposal is shown to the owner and no invitation, message, or thread is created before FEAT-004 confirmation.
- **Given** an add-participant proposal is shown in a session, **When** the owner has not confirmed it, **Then** no invitation, message, or added participant is created before FEAT-004 confirmation.
- **Given** an unconfirmed proposal is older than 24 hours, **When** the owner tries to confirm it, **Then** the confirmation is refused as not found or conflict and no invitation, message, or thread is created.
- **Given** the owner cancels a proposal or its source session closes or is deleted, **When** the owner later tries to confirm it, **Then** the draft is already deleted under NFR-046 and the confirmation is refused as not found or conflict.
- **Given** an owner sends the first message in a new session, **When** the session is saved, **Then** the session title defaults from that message and the owner can rename it.
- **Given** a proposed remembered detail is shown, **When** the owner confirms it, **Then** the detail is saved as ConfirmedMemory with the confirmed or corrected text.
- **Given** a proposed remembered detail is shown, **When** the owner dismisses it, **Then** no ConfirmedMemory is saved.
- **Given** an owner deletes a session, **When** the deletion is confirmed, **Then** it disappears from Owner Sessions and its messages are not returned by later session search.

**Edge Cases & Failure States:**
- The session is empty → the personal agent asks what the owner wants done.
- The owner's request conflicts with their policy → the personal agent declines that part and explains the conflict.
- Confirmed memory is absent for a topic → the personal agent answers without inventing a memory and says the detail is not confirmed.
- A session title is cleared by rename → the rename is refused and the previous title stays.
- A remembered-detail correction is empty → the correction is refused and the proposed detail remains editable.
- The owner confirms a proposal after 24 hours, after cancellation, or after the source session closes or is deleted → the confirmation returns not found or conflict and no invitation, message, or thread is created.
- A proposal is unconfirmed when its source session closes or is deleted → the ephemeral draft is deleted immediately under NFR-046.
