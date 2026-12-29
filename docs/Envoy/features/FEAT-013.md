## FEAT-013: Notifications

**Priority:** P0
**Driver:** Maya
**Effort:** M
**Depends On:** FEAT-001

**User Story:**
As Maya, I want my personal agent to notify me when something needs my attention so that I do not miss an invitation, a joining request, an approval, or an action outcome.

**Description:**
The owner receives a push notification where the device permits it and an in-app notification in the Notifications screen for every event that needs owner awareness: a received friend invitation, a friend-thread joining request, a negotiation outcome that needs owner approval or is blocked, a new approval request, a completed, failed, or unknown connected-action result, and a safety case update. Every notification names the acting personal agent when one acted, carries a short summary, marks read or unread, and opens the source screen when opened; a system notification opens Settings and marks read. Push delivery is optional; the in-app notification list is the complete record of notifications. Enabling notifications registers the push registration token from the Push Notification Service as an active DeviceRegistration through the Core Service; signing out, revoking device permission, or deleting the account revokes the registration so no further push is delivered to that device.

**Acceptance Criteria:**
- **Given** an owner invites a mutual friend by exact email, **When** the friendship becomes pending, **Then** the invited owner receives a notification that opens Friend Connections.
- **Given** a personal agent is invited to join a friend thread, **When** the joining confirmation is pending, **Then** the invited owner receives a notification that opens Friend Connections to review joining.
- **Given** a personal agent creates an approval request, **When** the request is pending, **Then** the owner receives a notification that opens Approvals.
- **Given** a personal agent negotiation ends as needs owner approval or blocked, **When** the outcome is recorded, **Then** each affected owner receives a notification that opens the Friend Thread.
- **Given** a connected action finishes as executed, failed, or unknown, **When** the result is recorded, **Then** the owner receives a notification that opens the Action Log.
- **Given** a personal agent performs an action that creates a notification, **When** the notification is recorded, **Then** the notification names the acting personal agent.
- **Given** the owner opens an unread notification, **When** the source screen opens, **Then** the notification is marked read and the unread count decreases.
- **Given** device push permission is denied or push delivery fails, **When** an event occurs, **Then** the notification still appears in the in-app Notifications list.
- **Given** an owner opens a system notification, **When** it is opened, **Then** the notification is marked read and Settings opens.
- **Given** the Notifications list has more entries than the first page or the owner selects the unread filter, **When** the owner loads more or applies the filter, **Then** older notifications append without duplicates and only unread rows show under the filter.
- **Given** an owner enables notifications on a device, **When** push permission is granted and the Core Service saves the Push Notification Service registration token, **Then** an active DeviceRegistration exists for that account and device; if registration fails, no registration is active and the in-app list stays complete.
- **Given** an owner signs out, revokes push permission, or deletes the account, **When** the action completes, **Then** the device registration is revoked and no further push is delivered to that device.

**Edge Cases & Failure States:**
- The same event is recorded twice → one notification exists for that event and the source screen opens once.
- The source record was deleted before the notification is opened → the notification opens its list with a message that the source is no longer available and is marked read.
- A system notification has no source record → the notification opens Settings and is marked read.
- A notification is recorded for an event with no acting personal agent → the notification names no acting personal agent.
- The owner marks all notifications read with none unread → the list is unchanged and no error is shown.
- The notification summary exceeds the readable length → the summary is truncated in the list and stays readable in the source screen.
- A push registration token from the Push Notification Service cannot be registered → no DeviceRegistration is created and the in-app list stays complete.
