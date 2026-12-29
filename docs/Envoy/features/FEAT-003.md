## FEAT-003: Owner sessions

**Priority:** P0
**Driver:** Maya
**Effort:** L
**Depends On:** FEAT-001

**User Story:**
As Maya, I want to state goals to my own personal agent in a session so that I can get an answer, search what I said, or propose a friend thread without managing the friend thread myself.

**Description:**
Each new chat with the owner's personal agent starts a fresh session with an owner-visible title defaulted from the first owner message and editable by the owner. The session list shows each session's title, latest-message preview, and activity time. In a session, the personal agent answers the owner, searches only that session's messages, proposes a friend thread for confirmation under FEAT-004, or proposes adding a participant to an existing friend thread. Only confirmed memory, profile, policy, and response design carry across sessions. The owner can rename or delete a session; a deleted session stops appearing in the session list and is removed according to NFR-030.

**Model Behavior:**
- **Input:** The owner's messages in the current session, confirmed memory, profile, policy, and response design, and the current session's messages when the owner asks to search them.
- **Output:** An answer to the owner, a session-scoped search result, a proposed friend thread with its participants and purpose, or a proposed participant addition to an existing thread.
- **Output contract:** Free text for the answer or search result. A friend-thread proposal is structured (participants, purpose) and is shown to the owner for confirmation without sending any message. A proposed remembered detail is structured (label, detailText) and is shown to the owner for confirmation, correction, or dismissal without saving.
- **Fallback:** On refusal, timeout, or no usable output, the owner sees a plain-language explanation and a prompt to rephrase or clarify, and no friend thread is proposed or messaged.

**Acceptance Criteria:**
- **Given** an owner opens a new session, **When** they state a goal their personal agent can answer from confirmed memory, profile, and policy, **Then** the personal agent answers in that session.
- **Given** an owner asks what they said earlier in the same session, **When** the personal agent searches the session, **Then** matching messages from that session only are returned.
- **Given** an owner asks about another session's messages, **When** the personal agent searches, **Then** no message from the other session is returned and the owner is told the search covers the current session only.
- **Given** a stated goal needs a friend, **When** the personal agent proposes a friend thread, **Then** the proposal is shown to the owner and no message is sent before FEAT-004 confirmation.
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
