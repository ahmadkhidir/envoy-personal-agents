## Flow Inventory

All flows are consumer mobile flows.

| # | Flow Name | File | Persona | Entry Point | Outcome | Related Features |
|---|---|---|---|---|---|---|
| 1 | Prepare personal agent | [01-prepare-personal-agent](user-flow/01-prepare-personal-agent.md) | Maya | Sign Up | New owner account verified, legal documents accepted, onboarding completed, personal agent provisioned, profile, controls, memory, payment methods, and chosen connected accounts reviewed, and at least one consenting friend eligible | `FEAT-012`, `FEAT-001`, `FEAT-002`, `FEAT-006`, `FEAT-008`, `FEAT-010`, `FEAT-014` |
| 2 | Direct personal agent | [02-direct-personal-agent](user-flow/02-direct-personal-agent.md) | Maya | Owner Sessions | Friend-thread proposal sent for each invited owner's joining confirmation | `FEAT-003`, `FEAT-004`, `FEAT-010` |
| 3 | Coordinate confirmed friend thread | [03-coordinate-confirmed-friend-thread](user-flow/03-coordinate-confirmed-friend-thread.md) | Jonas | Friend Connections | Plan confirmed, escalated, or taken over by its owner | `FEAT-004`, `FEAT-005`, `FEAT-011` |
| 4 | Approve and inspect connected action | [04-approve-and-inspect-connected-action](user-flow/04-approve-and-inspect-connected-action.md) | Elena | Approvals | Connected action completed, denied, failed, or undone, with the outcome in the action log | `FEAT-007`, `FEAT-008`, `FEAT-009` |
| 5 | Review activity notifications | [05-review-activity-notifications](user-flow/05-review-activity-notifications.md) | Maya | Notifications | Notification opened, its source screen handled, and the notification marked read | `FEAT-013` |
| 6 | Manage account and safety | [06-manage-account-and-safety](user-flow/06-manage-account-and-safety.md) | Elena | Settings | Owner profile, privacy request, payment method, blocked list, or account lifecycle updated | `FEAT-014`, `FEAT-006`, `FEAT-008`, `FEAT-011` |
| 7 | Recover account access | [07-recover-account-access](user-flow/07-recover-account-access.md) | Maya | Sign In | Owner requests a password reset through the Authentication Service and returns to Sign In after reset completes | `FEAT-014` |

## Global Flows

- **Authentication gate.** A deep link while unauthenticated routes to `Sign In`, then back to the requested screen; a first-time visitor can open `Sign Up`. An expired session routes to `Sign In` and, after re-authentication, returns the owner to the same mobile screen and unsent draft without losing screen state. A push notification deep link while unauthenticated routes to `Sign In` first and opens the notification source after authentication.
- **Legal re-acceptance gate.** When a current Terms, Privacy, or AI disclosure version differs from the owner's latest acceptance, authentication pauses at `Sign In` with the legal re-acceptance notice until the owner views and accepts the current version, then continues to the requested destination. A signed-in owner sees the pending legal notice on authenticated screens and in `Settings` until the updated document is viewed and accepted.
- **Error recovery.** A 5xx shows an inline error with retry, a 401 starts re-authentication, and a 403 shows an inline permission message. On a lost connection, cached screens remain readable and unsent owner text stays a local draft; no confirmation, approval, agent message, notification state change, payment-method change, or connected action executes until reconnected and reconciled.
