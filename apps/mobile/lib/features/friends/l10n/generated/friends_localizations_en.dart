// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'friends_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class FriendsLocalizationsEn extends FriendsLocalizations {
  FriendsLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get friendsTitle => 'Friend Connections';

  @override
  String get friendsInviteAction => 'Invite a friend';

  @override
  String get friendsCloseInviteAction => 'Close invite';

  @override
  String get friendsSafetyHelpAction => 'Safety & Help';

  @override
  String get friendsTabAll => 'All';

  @override
  String get friendsTabReceived => 'Received';

  @override
  String get friendsTabSent => 'Sent';

  @override
  String get friendsInviteHeading => 'Invite a friend';

  @override
  String get friendsInviteIntro =>
      'Enter the exact email address your friend uses for Envoy. Envoy doesn\'t search for or list accounts.';

  @override
  String get friendsInviteEmailLabel => 'Friend\'s email';

  @override
  String get friendsInviteEmailHelper =>
      'Use the exact address they signed up with.';

  @override
  String get friendsInviteSubmit => 'Send invitation';

  @override
  String get friendsInviteSubmitting => 'Sending invitation…';

  @override
  String get friendsInviteOfflineDraft =>
      'You\'re offline. You can type the email now and send it after you reconnect.';

  @override
  String get friendsInviteOfflineBlocked =>
      'Reconnect to send this invitation.';

  @override
  String get friendsInviteErrorTitle => 'We couldn\'t send that invitation';

  @override
  String get friendsLoading => 'Loading your friend connections…';

  @override
  String get friendsLoadErrorTitle =>
      'We couldn\'t load your friend connections';

  @override
  String get friendsRefreshErrorTitle =>
      'We couldn\'t refresh your friend connections';

  @override
  String get friendsActionErrorTitle => 'We couldn\'t finish that change';

  @override
  String get friendsOfflineTitle => 'You\'re offline';

  @override
  String get friendsOfflineMessage =>
      'Showing saved friendships and friend groups. Reconnect to make changes.';

  @override
  String get friendsOfflineNoCacheMessage =>
      'Reconnect to load your friend connections.';

  @override
  String get friendsOfflineBlockedReason =>
      'Inviting friends, changing consent, blocking, reporting, and managing groups are unavailable until you reconnect.';

  @override
  String get friendsRefreshBlockedReason =>
      'Waiting for your latest friendships before changes can be saved.';

  @override
  String get friendsReconcileFailedBlockedReason =>
      'Your latest friendships couldn\'t be refreshed. Try again before saving.';

  @override
  String get friendsIssueNetwork =>
      'Couldn\'t connect to Envoy. Check your connection and try again.';

  @override
  String get friendsIssueService =>
      'Envoy is having trouble right now. Try again in a moment.';

  @override
  String get friendsIssueUnexpected =>
      'Envoy returned an unexpected response. Try again.';

  @override
  String get friendsIssueUnauthorized =>
      'Your session ended. Sign in again to continue.';

  @override
  String get friendsIssuePermission =>
      'Your account can\'t make that change right now.';

  @override
  String get friendsIssueEmailNotFound =>
      'No account uses that email address. Check the spelling and try again.';

  @override
  String get friendsIssueNotFound => 'That connection is no longer available.';

  @override
  String get friendsIssueConflict => 'That change isn\'t allowed right now.';

  @override
  String get friendsIssueThrottled =>
      'Too many requests. Wait a moment and try again.';

  @override
  String get friendsIssueInvalidEmailRequired =>
      'Enter your friend\'s email address.';

  @override
  String get friendsIssueInvalidEmailFormat => 'Enter a valid email address.';

  @override
  String get friendsIssueGroupNameRequired => 'Enter a group name.';

  @override
  String get friendsIssueGroupNameTooLong =>
      'Group names must be 50 characters or fewer.';

  @override
  String get friendsIssueDescriptionTooLong =>
      'Keep details to 2,000 characters or fewer.';

  @override
  String get friendsIssueBusy =>
      'An action is already in progress. Wait for it to finish.';

  @override
  String get friendsIssueNoConsentChoice =>
      'Choose accept, decline, or withdraw first.';

  @override
  String get friendsIssueOffline => 'Reconnect to continue.';

  @override
  String get friendsIssueAwaitingRefresh =>
      'Waiting for your latest friendships before this can be saved.';

  @override
  String get friendsIssueGeneric => 'We couldn\'t complete that. Try again.';

  @override
  String get friendsEmptyTitle => 'No friend connections yet';

  @override
  String get friendsEmptyMessage =>
      'Personal agents connect only after both owners consent. Invite a friend by the exact email they use for Envoy.';

  @override
  String get friendsFilteredEmptyReceivedTitle => 'No received invitations';

  @override
  String get friendsFilteredEmptyReceivedMessage =>
      'Invitations another owner sends you appear here.';

  @override
  String get friendsFilteredEmptySentTitle => 'No sent invitations waiting';

  @override
  String get friendsFilteredEmptySentMessage =>
      'Pending invitations you send appear here until they\'re answered.';

  @override
  String get friendsViewAllAction => 'View all connections';

  @override
  String get friendsPendingTitle => 'Consent pending';

  @override
  String friendsPendingMessage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count invitations are waiting for the other owner to consent before personal agents can connect.',
      one: '1 invitation is waiting for the other owner to consent before personal agents can connect.',
    );
    return '$_temp0';
  }

  @override
  String friendsActionsFor(String name) {
    return 'Actions for $name';
  }

  @override
  String get friendsStatusActive => 'Active: both consented';

  @override
  String get friendsStatusAwaitingYourResponse => 'Awaiting your response';

  @override
  String friendsStatusWaitingFor(String name) {
    return 'Waiting for $name';
  }

  @override
  String get friendsStatusBlockedByYou => 'Blocked by you';

  @override
  String get friendsStatusBlocked => 'Blocked';

  @override
  String get friendsStatusWithdrawn => 'Withdrawn';

  @override
  String get friendsRelationshipActive => 'Friend connection';

  @override
  String friendsRelationshipInvitationFrom(String name) {
    return 'Invitation from $name';
  }

  @override
  String friendsRelationshipInvitationTo(String name) {
    return 'Invitation to $name';
  }

  @override
  String get friendsRelationshipBlocked => 'Personal agent contact blocked';

  @override
  String get friendsRelationshipEnded => 'Connection ended';

  @override
  String get friendsYourConsent => 'Your consent';

  @override
  String friendsOtherConsent(String name) {
    return '$name\'s consent';
  }

  @override
  String get friendsConsentPending => 'Pending';

  @override
  String get friendsConsentConsented => 'Consented';

  @override
  String get friendsConsentDeclined => 'Declined';

  @override
  String get friendsConsentWithdrawn => 'Withdrawn';

  @override
  String get friendsConsentResponseHeading => 'Consent response';

  @override
  String get friendsConsentAccept => 'Accept';

  @override
  String get friendsConsentDecline => 'Decline';

  @override
  String get friendsConsentWithdraw => 'Withdraw';

  @override
  String get friendsConsentRespondAction => 'Save consent response';

  @override
  String get friendsConsentSaving => 'Saving consent…';

  @override
  String friendsWaitingNoticeTitle(String name) {
    return 'Waiting for $name to consent';
  }

  @override
  String get friendsWaitingNoticeMessage =>
      'Resend the invitation or cancel it while it is pending.';

  @override
  String get friendsResendAction => 'Resend invitation';

  @override
  String get friendsCancelInvitationAction => 'Cancel invitation';

  @override
  String get friendsActiveNote =>
      'Personal agent contact is active under your rules.';

  @override
  String friendsUnblockAction(String name) {
    return 'Unblock $name';
  }

  @override
  String get friendsOnlyBlockerNote =>
      'Only the owner who blocked can unblock this connection.';

  @override
  String friendsWithdrawnNote(String name) {
    return 'This connection ended. Invite $name again by exact email to start over.';
  }

  @override
  String get friendsOverflowRemoveTitle => 'Remove friend';

  @override
  String get friendsOverflowRemoveHelper =>
      'Stops future personal agent contact for this pair.';

  @override
  String get friendsOverflowBlockWithdrawTitle => 'Block or withdraw consent';

  @override
  String get friendsOverflowBlockWithdrawHelper =>
      'Stops personal agent contact now or withdraws consent.';

  @override
  String get friendsOverflowReportTitle => 'Report and block';

  @override
  String get friendsOverflowReportHelper =>
      'File a safety report or block this owner.';

  @override
  String friendsRemoveConfirmTitle(String name) {
    return 'Remove $name?';
  }

  @override
  String friendsRemoveConfirmMessage(String name) {
    return 'This stops future personal agent contact between you and $name.';
  }

  @override
  String get friendsRemoveConfirmConsequence =>
      'To connect again later, you will both need to consent again.';

  @override
  String get friendsRemoveConfirmAction => 'Remove friend';

  @override
  String friendsRemoveConfirmError(String name) {
    return 'We couldn\'t remove $name. Try again.';
  }

  @override
  String get friendsRemoveOfflineReason =>
      'You\'re offline. Reconnect to remove a friend.';

  @override
  String get friendsResendTitle => 'Resend invitation';

  @override
  String friendsResendMessage(String name) {
    return 'Enter the exact email address you invited for $name. Envoy uses it to find the same account and send the invitation again.';
  }

  @override
  String get friendsResendSubmit => 'Resend invitation';

  @override
  String get friendsResendSubmitting => 'Resending invitation…';

  @override
  String get friendsResendOfflineReason =>
      'You\'re offline. Reconnect to resend this invitation.';

  @override
  String get friendsBlockWithdrawTitle => 'Block or withdraw consent';

  @override
  String friendsBlockWithdrawMessage(String name) {
    return 'Blocking stops all personal agent contact with $name right away. Withdrawing consent stops future personal agent contact until you and $name both consent again.';
  }

  @override
  String friendsBlockAction(String name) {
    return 'Block $name';
  }

  @override
  String friendsBlocking(String name) {
    return 'Blocking $name…';
  }

  @override
  String get friendsWithdrawAction => 'Withdraw consent';

  @override
  String get friendsWithdrawing => 'Withdrawing consent…';

  @override
  String get friendsBlockWithdrawWorking => 'Saving your choice…';

  @override
  String get friendsBlockWithdrawOfflineReason =>
      'You\'re offline. Reconnect to block or withdraw consent.';

  @override
  String friendsReportTitle(String name) {
    return 'Report and block $name';
  }

  @override
  String friendsReportMessage(String name) {
    return 'Reports go to Envoy\'s trust and safety team and are handled for this connection only. Blocking stops personal agent contact with $name right away.';
  }

  @override
  String get friendsReportReasonHeading => 'What happened?';

  @override
  String get friendsReportReasonNone => 'No reason given';

  @override
  String get friendsReportReasonImpersonation => 'Impersonation';

  @override
  String get friendsReportReasonUnwantedContact => 'Unwanted contact';

  @override
  String get friendsReportReasonHarmfulContent => 'Harmful content';

  @override
  String get friendsReportReasonSpam => 'Spam';

  @override
  String get friendsReportReasonOther => 'Something else';

  @override
  String get friendsReportDetailsLabel => 'Details (optional)';

  @override
  String get friendsReportDetailsHelper =>
      'Don\'t include passwords or payment details.';

  @override
  String get friendsReportSubmit => 'Submit report';

  @override
  String get friendsReportSubmitting => 'Submitting your report…';

  @override
  String get friendsReportOfflineReason =>
      'You\'re offline. Reconnect to report or block.';

  @override
  String get friendsGroupsHeading => 'Friend groups';

  @override
  String get friendsNewGroupAction => 'New group';

  @override
  String get friendsGroupsEmptyTitle => 'No friend groups yet';

  @override
  String get friendsGroupsEmptyMessage =>
      'Create a first friend group from friends who have both consented to personal agent contact.';

  @override
  String get friendsCreateGroupAction => 'Create a friend group';

  @override
  String get friendsGroupCreateHeading => 'Create friend group';

  @override
  String get friendsGroupEditHeading => 'Edit friend group';

  @override
  String get friendsGroupNameLabel => 'Group name';

  @override
  String get friendsGroupMembersHeading => 'Members';

  @override
  String get friendsGroupNoEligibleMembers =>
      'Friends appear here once both of you consent to personal agent contact. You can save this group now and add members later.';

  @override
  String get friendsGroupSaveAction => 'Save friend group';

  @override
  String get friendsGroupSaving => 'Saving friend group…';

  @override
  String get friendsGroupOfflineReason =>
      'You\'re offline. Reconnect to save friend groups.';

  @override
  String get friendsGroupNoMembers => 'No members yet';

  @override
  String friendsGroupMembers(String names) {
    return 'Members: $names';
  }

  @override
  String get friendsGroupEditAction => 'Edit';

  @override
  String get friendsGroupDeleteAction => 'Delete group';

  @override
  String friendsGroupDeleteConfirmTitle(String name) {
    return 'Delete $name?';
  }

  @override
  String friendsGroupDeleteConfirmMessage(String name) {
    return 'This deletes the friend group \"$name\" and its memberships.';
  }

  @override
  String get friendsGroupDeleteRulesIntro =>
      'These policy rules are scoped to this group:';

  @override
  String friendsGroupDeleteRuleLine(String action, String effect) {
    return '• $action: $effect';
  }

  @override
  String get friendsGroupDeleteNoRules =>
      'No policy rules are scoped to this group.';

  @override
  String get friendsGroupDeleteConsequence =>
      'Actions those rules covered fall back to the next matching rule or deny.';

  @override
  String get friendsGroupDeleteConfirmAction => 'Delete friend group';

  @override
  String friendsGroupDeleteError(String name) {
    return 'We couldn\'t delete $name. Try again.';
  }

  @override
  String get friendsGroupDeleteOfflineReason =>
      'You\'re offline. Reconnect to delete a friend group.';

  @override
  String get friendsGroupActionMessaging => 'Messaging';

  @override
  String get friendsGroupActionScheduling => 'Scheduling';

  @override
  String get friendsGroupActionDataSharing => 'Data sharing';

  @override
  String get friendsGroupActionPurchases => 'Purchases';

  @override
  String get friendsGroupEffectAllow => 'Allow';

  @override
  String get friendsGroupEffectDeny => 'Deny';

  @override
  String get friendsGroupEffectApprovalRequired => 'Approval required';

  @override
  String friendsFeedbackInvitationSent(String name) {
    return 'Invitation sent to $name. They need to consent before personal agents can connect.';
  }

  @override
  String friendsFeedbackInvitationResent(String name) {
    return 'Invitation resent to $name.';
  }

  @override
  String friendsFeedbackAlreadyConnected(String name) {
    return 'You\'re already connected with $name.';
  }

  @override
  String friendsFeedbackConsentRecorded(String name) {
    return 'Consent recorded. $name still needs to consent before personal agents can connect.';
  }

  @override
  String friendsFeedbackBothConsented(String name) {
    return 'You and $name both consented. Personal agents can connect.';
  }

  @override
  String friendsFeedbackInvitationDeclined(String name) {
    return 'Invitation from $name declined.';
  }

  @override
  String friendsFeedbackConsentWithdrawn(String name) {
    return 'Consent withdrawn. Personal agent contact with $name is stopped.';
  }

  @override
  String friendsFeedbackInvitationCanceled(String name) {
    return 'Invitation for $name canceled.';
  }

  @override
  String friendsFeedbackFriendRemoved(String name) {
    return 'Removed $name. Personal agent contact is stopped.';
  }

  @override
  String friendsFeedbackBlocked(String name) {
    return 'Blocked $name. Personal agent contact is stopped.';
  }

  @override
  String friendsFeedbackUnblocked(String name) {
    return 'Unblocked $name. Both of you need to consent again before personal agents can connect.';
  }

  @override
  String get friendsFeedbackReportSubmitted =>
      'Report submitted. Envoy\'s safety team will review it.';

  @override
  String friendsFeedbackGroupSaved(String name) {
    return 'Saved friend group \"$name\".';
  }

  @override
  String friendsFeedbackGroupDeleted(String name) {
    return 'Deleted friend group \"$name\".';
  }
}
