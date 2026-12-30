import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'friends_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of FriendsLocalizations
/// returned by `FriendsLocalizations.of(context)`.
///
/// Applications need to include `FriendsLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/friends_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: FriendsLocalizations.localizationsDelegates,
///   supportedLocales: FriendsLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the FriendsLocalizations.supportedLocales
/// property.
abstract class FriendsLocalizations {
  FriendsLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static FriendsLocalizations of(BuildContext context) {
    return Localizations.of<FriendsLocalizations>(
      context,
      FriendsLocalizations,
    )!;
  }

  static const LocalizationsDelegate<FriendsLocalizations> delegate =
      _FriendsLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// No description provided for @friendsTitle.
  ///
  /// In en, this message translates to:
  /// **'Friend Connections'**
  String get friendsTitle;

  /// No description provided for @friendsInviteAction.
  ///
  /// In en, this message translates to:
  /// **'Invite a friend'**
  String get friendsInviteAction;

  /// No description provided for @friendsCloseInviteAction.
  ///
  /// In en, this message translates to:
  /// **'Close invite'**
  String get friendsCloseInviteAction;

  /// No description provided for @friendsSafetyHelpAction.
  ///
  /// In en, this message translates to:
  /// **'Safety & Help'**
  String get friendsSafetyHelpAction;

  /// No description provided for @friendsTabAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get friendsTabAll;

  /// No description provided for @friendsTabReceived.
  ///
  /// In en, this message translates to:
  /// **'Received'**
  String get friendsTabReceived;

  /// No description provided for @friendsTabSent.
  ///
  /// In en, this message translates to:
  /// **'Sent'**
  String get friendsTabSent;

  /// No description provided for @friendsInviteHeading.
  ///
  /// In en, this message translates to:
  /// **'Invite a friend'**
  String get friendsInviteHeading;

  /// No description provided for @friendsInviteIntro.
  ///
  /// In en, this message translates to:
  /// **'Enter the exact email address your friend uses for Envoy. Envoy doesn\'t search for or list accounts.'**
  String get friendsInviteIntro;

  /// No description provided for @friendsInviteEmailLabel.
  ///
  /// In en, this message translates to:
  /// **'Friend\'s email'**
  String get friendsInviteEmailLabel;

  /// No description provided for @friendsInviteEmailHelper.
  ///
  /// In en, this message translates to:
  /// **'Use the exact address they signed up with.'**
  String get friendsInviteEmailHelper;

  /// No description provided for @friendsInviteSubmit.
  ///
  /// In en, this message translates to:
  /// **'Send invitation'**
  String get friendsInviteSubmit;

  /// No description provided for @friendsInviteSubmitting.
  ///
  /// In en, this message translates to:
  /// **'Sending invitation…'**
  String get friendsInviteSubmitting;

  /// No description provided for @friendsInviteOfflineDraft.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline. You can type the email now and send it after you reconnect.'**
  String get friendsInviteOfflineDraft;

  /// No description provided for @friendsInviteOfflineBlocked.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to send this invitation.'**
  String get friendsInviteOfflineBlocked;

  /// No description provided for @friendsInviteErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t send that invitation'**
  String get friendsInviteErrorTitle;

  /// No description provided for @friendsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading your friend connections…'**
  String get friendsLoading;

  /// No description provided for @friendsLoadErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t load your friend connections'**
  String get friendsLoadErrorTitle;

  /// No description provided for @friendsRefreshErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t refresh your friend connections'**
  String get friendsRefreshErrorTitle;

  /// No description provided for @friendsActionErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t finish that change'**
  String get friendsActionErrorTitle;

  /// No description provided for @friendsOfflineTitle.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline'**
  String get friendsOfflineTitle;

  /// No description provided for @friendsOfflineMessage.
  ///
  /// In en, this message translates to:
  /// **'Showing saved friendships and friend groups. Reconnect to make changes.'**
  String get friendsOfflineMessage;

  /// No description provided for @friendsOfflineNoCacheMessage.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to load your friend connections.'**
  String get friendsOfflineNoCacheMessage;

  /// No description provided for @friendsOfflineBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Inviting friends, changing consent, blocking, reporting, and managing groups are unavailable until you reconnect.'**
  String get friendsOfflineBlockedReason;

  /// No description provided for @friendsRefreshBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your latest friendships before changes can be saved.'**
  String get friendsRefreshBlockedReason;

  /// No description provided for @friendsReconcileFailedBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Your latest friendships couldn\'t be refreshed. Try again before saving.'**
  String get friendsReconcileFailedBlockedReason;

  /// No description provided for @friendsIssueNetwork.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t connect to Envoy. Check your connection and try again.'**
  String get friendsIssueNetwork;

  /// No description provided for @friendsIssueService.
  ///
  /// In en, this message translates to:
  /// **'Envoy is having trouble right now. Try again in a moment.'**
  String get friendsIssueService;

  /// No description provided for @friendsIssueUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Envoy returned an unexpected response. Try again.'**
  String get friendsIssueUnexpected;

  /// No description provided for @friendsIssueUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Your session ended. Sign in again to continue.'**
  String get friendsIssueUnauthorized;

  /// No description provided for @friendsIssuePermission.
  ///
  /// In en, this message translates to:
  /// **'Your account can\'t make that change right now.'**
  String get friendsIssuePermission;

  /// No description provided for @friendsIssueEmailNotFound.
  ///
  /// In en, this message translates to:
  /// **'No account uses that email address. Check the spelling and try again.'**
  String get friendsIssueEmailNotFound;

  /// No description provided for @friendsIssueNotFound.
  ///
  /// In en, this message translates to:
  /// **'That connection is no longer available.'**
  String get friendsIssueNotFound;

  /// No description provided for @friendsIssueConflict.
  ///
  /// In en, this message translates to:
  /// **'That change isn\'t allowed right now.'**
  String get friendsIssueConflict;

  /// No description provided for @friendsIssueThrottled.
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Wait a moment and try again.'**
  String get friendsIssueThrottled;

  /// No description provided for @friendsIssueInvalidEmailRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter your friend\'s email address.'**
  String get friendsIssueInvalidEmailRequired;

  /// No description provided for @friendsIssueInvalidEmailFormat.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address.'**
  String get friendsIssueInvalidEmailFormat;

  /// No description provided for @friendsIssueGroupNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a group name.'**
  String get friendsIssueGroupNameRequired;

  /// No description provided for @friendsIssueGroupNameTooLong.
  ///
  /// In en, this message translates to:
  /// **'Group names must be 50 characters or fewer.'**
  String get friendsIssueGroupNameTooLong;

  /// No description provided for @friendsIssueDescriptionTooLong.
  ///
  /// In en, this message translates to:
  /// **'Keep details to 2,000 characters or fewer.'**
  String get friendsIssueDescriptionTooLong;

  /// No description provided for @friendsIssueBusy.
  ///
  /// In en, this message translates to:
  /// **'An action is already in progress. Wait for it to finish.'**
  String get friendsIssueBusy;

  /// No description provided for @friendsIssueNoConsentChoice.
  ///
  /// In en, this message translates to:
  /// **'Choose accept, decline, or withdraw first.'**
  String get friendsIssueNoConsentChoice;

  /// No description provided for @friendsIssueOffline.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to continue.'**
  String get friendsIssueOffline;

  /// No description provided for @friendsIssueAwaitingRefresh.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your latest friendships before this can be saved.'**
  String get friendsIssueAwaitingRefresh;

  /// No description provided for @friendsIssueGeneric.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t complete that. Try again.'**
  String get friendsIssueGeneric;

  /// No description provided for @friendsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No friend connections yet'**
  String get friendsEmptyTitle;

  /// No description provided for @friendsEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Personal agents connect only after both owners consent. Invite a friend by the exact email they use for Envoy.'**
  String get friendsEmptyMessage;

  /// No description provided for @friendsFilteredEmptyReceivedTitle.
  ///
  /// In en, this message translates to:
  /// **'No received invitations'**
  String get friendsFilteredEmptyReceivedTitle;

  /// No description provided for @friendsFilteredEmptyReceivedMessage.
  ///
  /// In en, this message translates to:
  /// **'Invitations another owner sends you appear here.'**
  String get friendsFilteredEmptyReceivedMessage;

  /// No description provided for @friendsFilteredEmptySentTitle.
  ///
  /// In en, this message translates to:
  /// **'No sent invitations waiting'**
  String get friendsFilteredEmptySentTitle;

  /// No description provided for @friendsFilteredEmptySentMessage.
  ///
  /// In en, this message translates to:
  /// **'Pending invitations you send appear here until they\'re answered.'**
  String get friendsFilteredEmptySentMessage;

  /// No description provided for @friendsViewAllAction.
  ///
  /// In en, this message translates to:
  /// **'View all connections'**
  String get friendsViewAllAction;

  /// No description provided for @friendsPendingTitle.
  ///
  /// In en, this message translates to:
  /// **'Consent pending'**
  String get friendsPendingTitle;

  /// Count of sent invitations still waiting for the other owner.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 invitation is waiting for the other owner to consent before personal agents can connect.} other{{count} invitations are waiting for the other owner to consent before personal agents can connect.}}'**
  String friendsPendingMessage(int count);

  /// Accessible label for a friendship row overflow button.
  ///
  /// In en, this message translates to:
  /// **'Actions for {name}'**
  String friendsActionsFor(String name);

  /// No description provided for @friendsStatusActive.
  ///
  /// In en, this message translates to:
  /// **'Active: both consented'**
  String get friendsStatusActive;

  /// No description provided for @friendsStatusAwaitingYourResponse.
  ///
  /// In en, this message translates to:
  /// **'Awaiting your response'**
  String get friendsStatusAwaitingYourResponse;

  /// Status pill when waiting for the other owner to consent.
  ///
  /// In en, this message translates to:
  /// **'Waiting for {name}'**
  String friendsStatusWaitingFor(String name);

  /// No description provided for @friendsStatusBlockedByYou.
  ///
  /// In en, this message translates to:
  /// **'Blocked by you'**
  String get friendsStatusBlockedByYou;

  /// No description provided for @friendsStatusBlocked.
  ///
  /// In en, this message translates to:
  /// **'Blocked'**
  String get friendsStatusBlocked;

  /// No description provided for @friendsStatusWithdrawn.
  ///
  /// In en, this message translates to:
  /// **'Withdrawn'**
  String get friendsStatusWithdrawn;

  /// No description provided for @friendsRelationshipActive.
  ///
  /// In en, this message translates to:
  /// **'Friend connection'**
  String get friendsRelationshipActive;

  /// Relationship line for a received invitation.
  ///
  /// In en, this message translates to:
  /// **'Invitation from {name}'**
  String friendsRelationshipInvitationFrom(String name);

  /// Relationship line for a sent invitation.
  ///
  /// In en, this message translates to:
  /// **'Invitation to {name}'**
  String friendsRelationshipInvitationTo(String name);

  /// No description provided for @friendsRelationshipBlocked.
  ///
  /// In en, this message translates to:
  /// **'Personal agent contact blocked'**
  String get friendsRelationshipBlocked;

  /// No description provided for @friendsRelationshipEnded.
  ///
  /// In en, this message translates to:
  /// **'Connection ended'**
  String get friendsRelationshipEnded;

  /// No description provided for @friendsYourConsent.
  ///
  /// In en, this message translates to:
  /// **'Your consent'**
  String get friendsYourConsent;

  /// The other owner's consent line in a friendship row.
  ///
  /// In en, this message translates to:
  /// **'{name}\'s consent'**
  String friendsOtherConsent(String name);

  /// No description provided for @friendsConsentPending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get friendsConsentPending;

  /// No description provided for @friendsConsentConsented.
  ///
  /// In en, this message translates to:
  /// **'Consented'**
  String get friendsConsentConsented;

  /// No description provided for @friendsConsentDeclined.
  ///
  /// In en, this message translates to:
  /// **'Declined'**
  String get friendsConsentDeclined;

  /// No description provided for @friendsConsentWithdrawn.
  ///
  /// In en, this message translates to:
  /// **'Withdrawn'**
  String get friendsConsentWithdrawn;

  /// No description provided for @friendsConsentResponseHeading.
  ///
  /// In en, this message translates to:
  /// **'Consent response'**
  String get friendsConsentResponseHeading;

  /// No description provided for @friendsConsentAccept.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get friendsConsentAccept;

  /// No description provided for @friendsConsentDecline.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get friendsConsentDecline;

  /// No description provided for @friendsConsentWithdraw.
  ///
  /// In en, this message translates to:
  /// **'Withdraw'**
  String get friendsConsentWithdraw;

  /// No description provided for @friendsConsentRespondAction.
  ///
  /// In en, this message translates to:
  /// **'Save consent response'**
  String get friendsConsentRespondAction;

  /// No description provided for @friendsConsentSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving consent…'**
  String get friendsConsentSaving;

  /// Pending sent invitation notice naming the other owner.
  ///
  /// In en, this message translates to:
  /// **'Waiting for {name} to consent'**
  String friendsWaitingNoticeTitle(String name);

  /// No description provided for @friendsWaitingNoticeMessage.
  ///
  /// In en, this message translates to:
  /// **'Resend the invitation or cancel it while it is pending.'**
  String get friendsWaitingNoticeMessage;

  /// No description provided for @friendsResendAction.
  ///
  /// In en, this message translates to:
  /// **'Resend invitation'**
  String get friendsResendAction;

  /// No description provided for @friendsCancelInvitationAction.
  ///
  /// In en, this message translates to:
  /// **'Cancel invitation'**
  String get friendsCancelInvitationAction;

  /// No description provided for @friendsActiveNote.
  ///
  /// In en, this message translates to:
  /// **'Personal agent contact is active under your rules.'**
  String get friendsActiveNote;

  /// Unblock button naming the blocked owner.
  ///
  /// In en, this message translates to:
  /// **'Unblock {name}'**
  String friendsUnblockAction(String name);

  /// No description provided for @friendsOnlyBlockerNote.
  ///
  /// In en, this message translates to:
  /// **'Only the owner who blocked can unblock this connection.'**
  String get friendsOnlyBlockerNote;

  /// Ended connection note naming the other owner.
  ///
  /// In en, this message translates to:
  /// **'This connection ended. Invite {name} again by exact email to start over.'**
  String friendsWithdrawnNote(String name);

  /// No description provided for @friendsOverflowRemoveTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove friend'**
  String get friendsOverflowRemoveTitle;

  /// No description provided for @friendsOverflowRemoveHelper.
  ///
  /// In en, this message translates to:
  /// **'Stops future personal agent contact for this pair.'**
  String get friendsOverflowRemoveHelper;

  /// No description provided for @friendsOverflowBlockWithdrawTitle.
  ///
  /// In en, this message translates to:
  /// **'Block or withdraw consent'**
  String get friendsOverflowBlockWithdrawTitle;

  /// No description provided for @friendsOverflowBlockWithdrawHelper.
  ///
  /// In en, this message translates to:
  /// **'Stops personal agent contact now or withdraws consent.'**
  String get friendsOverflowBlockWithdrawHelper;

  /// No description provided for @friendsOverflowReportTitle.
  ///
  /// In en, this message translates to:
  /// **'Report and block'**
  String get friendsOverflowReportTitle;

  /// No description provided for @friendsOverflowReportHelper.
  ///
  /// In en, this message translates to:
  /// **'File a safety report or block this owner.'**
  String get friendsOverflowReportHelper;

  /// Delete friend confirmation title naming the selected friend.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}?'**
  String friendsRemoveConfirmTitle(String name);

  /// Delete friend confirmation message naming the selected friend.
  ///
  /// In en, this message translates to:
  /// **'This stops future personal agent contact between you and {name}.'**
  String friendsRemoveConfirmMessage(String name);

  /// No description provided for @friendsRemoveConfirmConsequence.
  ///
  /// In en, this message translates to:
  /// **'To connect again later, you will both need to consent again.'**
  String get friendsRemoveConfirmConsequence;

  /// No description provided for @friendsRemoveConfirmAction.
  ///
  /// In en, this message translates to:
  /// **'Remove friend'**
  String get friendsRemoveConfirmAction;

  /// Inline retry error when removing a friend fails.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t remove {name}. Try again.'**
  String friendsRemoveConfirmError(String name);

  /// No description provided for @friendsRemoveOfflineReason.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline. Reconnect to remove a friend.'**
  String get friendsRemoveOfflineReason;

  /// No description provided for @friendsResendTitle.
  ///
  /// In en, this message translates to:
  /// **'Resend invitation'**
  String get friendsResendTitle;

  /// Resend invitation sheet explanation naming the other owner.
  ///
  /// In en, this message translates to:
  /// **'Enter the exact email address you invited for {name}. Envoy uses it to find the same account and send the invitation again.'**
  String friendsResendMessage(String name);

  /// No description provided for @friendsResendSubmit.
  ///
  /// In en, this message translates to:
  /// **'Resend invitation'**
  String get friendsResendSubmit;

  /// No description provided for @friendsResendSubmitting.
  ///
  /// In en, this message translates to:
  /// **'Resending invitation…'**
  String get friendsResendSubmitting;

  /// No description provided for @friendsResendOfflineReason.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline. Reconnect to resend this invitation.'**
  String get friendsResendOfflineReason;

  /// No description provided for @friendsBlockWithdrawTitle.
  ///
  /// In en, this message translates to:
  /// **'Block or withdraw consent'**
  String get friendsBlockWithdrawTitle;

  /// Block or withdraw consent sheet explanation naming the other owner.
  ///
  /// In en, this message translates to:
  /// **'Blocking stops all personal agent contact with {name} right away. Withdrawing consent stops future personal agent contact until you and {name} both consent again.'**
  String friendsBlockWithdrawMessage(String name);

  /// Block owner action naming the other owner.
  ///
  /// In en, this message translates to:
  /// **'Block {name}'**
  String friendsBlockAction(String name);

  /// Progress label while blocking an owner.
  ///
  /// In en, this message translates to:
  /// **'Blocking {name}…'**
  String friendsBlocking(String name);

  /// No description provided for @friendsWithdrawAction.
  ///
  /// In en, this message translates to:
  /// **'Withdraw consent'**
  String get friendsWithdrawAction;

  /// No description provided for @friendsWithdrawing.
  ///
  /// In en, this message translates to:
  /// **'Withdrawing consent…'**
  String get friendsWithdrawing;

  /// No description provided for @friendsBlockWithdrawWorking.
  ///
  /// In en, this message translates to:
  /// **'Saving your choice…'**
  String get friendsBlockWithdrawWorking;

  /// No description provided for @friendsBlockWithdrawOfflineReason.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline. Reconnect to block or withdraw consent.'**
  String get friendsBlockWithdrawOfflineReason;

  /// Report and block sheet title naming the other owner.
  ///
  /// In en, this message translates to:
  /// **'Report and block {name}'**
  String friendsReportTitle(String name);

  /// Report and block sheet explanation naming the other owner.
  ///
  /// In en, this message translates to:
  /// **'Reports go to Envoy\'s trust and safety team and are handled for this connection only. Blocking stops personal agent contact with {name} right away.'**
  String friendsReportMessage(String name);

  /// No description provided for @friendsReportReasonHeading.
  ///
  /// In en, this message translates to:
  /// **'What happened?'**
  String get friendsReportReasonHeading;

  /// No description provided for @friendsReportReasonNone.
  ///
  /// In en, this message translates to:
  /// **'No reason given'**
  String get friendsReportReasonNone;

  /// No description provided for @friendsReportReasonImpersonation.
  ///
  /// In en, this message translates to:
  /// **'Impersonation'**
  String get friendsReportReasonImpersonation;

  /// No description provided for @friendsReportReasonUnwantedContact.
  ///
  /// In en, this message translates to:
  /// **'Unwanted contact'**
  String get friendsReportReasonUnwantedContact;

  /// No description provided for @friendsReportReasonHarmfulContent.
  ///
  /// In en, this message translates to:
  /// **'Harmful content'**
  String get friendsReportReasonHarmfulContent;

  /// No description provided for @friendsReportReasonSpam.
  ///
  /// In en, this message translates to:
  /// **'Spam'**
  String get friendsReportReasonSpam;

  /// No description provided for @friendsReportReasonOther.
  ///
  /// In en, this message translates to:
  /// **'Something else'**
  String get friendsReportReasonOther;

  /// No description provided for @friendsReportDetailsLabel.
  ///
  /// In en, this message translates to:
  /// **'Details (optional)'**
  String get friendsReportDetailsLabel;

  /// No description provided for @friendsReportDetailsHelper.
  ///
  /// In en, this message translates to:
  /// **'Don\'t include passwords or payment details.'**
  String get friendsReportDetailsHelper;

  /// No description provided for @friendsReportSubmit.
  ///
  /// In en, this message translates to:
  /// **'Submit report'**
  String get friendsReportSubmit;

  /// No description provided for @friendsReportSubmitting.
  ///
  /// In en, this message translates to:
  /// **'Submitting your report…'**
  String get friendsReportSubmitting;

  /// No description provided for @friendsReportOfflineReason.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline. Reconnect to report or block.'**
  String get friendsReportOfflineReason;

  /// No description provided for @friendsGroupsHeading.
  ///
  /// In en, this message translates to:
  /// **'Friend groups'**
  String get friendsGroupsHeading;

  /// No description provided for @friendsNewGroupAction.
  ///
  /// In en, this message translates to:
  /// **'New group'**
  String get friendsNewGroupAction;

  /// No description provided for @friendsGroupsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No friend groups yet'**
  String get friendsGroupsEmptyTitle;

  /// No description provided for @friendsGroupsEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Create a first friend group from friends who have both consented to personal agent contact.'**
  String get friendsGroupsEmptyMessage;

  /// No description provided for @friendsCreateGroupAction.
  ///
  /// In en, this message translates to:
  /// **'Create a friend group'**
  String get friendsCreateGroupAction;

  /// No description provided for @friendsGroupCreateHeading.
  ///
  /// In en, this message translates to:
  /// **'Create friend group'**
  String get friendsGroupCreateHeading;

  /// No description provided for @friendsGroupEditHeading.
  ///
  /// In en, this message translates to:
  /// **'Edit friend group'**
  String get friendsGroupEditHeading;

  /// No description provided for @friendsGroupNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Group name'**
  String get friendsGroupNameLabel;

  /// No description provided for @friendsGroupMembersHeading.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get friendsGroupMembersHeading;

  /// No description provided for @friendsGroupNoEligibleMembers.
  ///
  /// In en, this message translates to:
  /// **'Friends appear here once both of you consent to personal agent contact. You can save this group now and add members later.'**
  String get friendsGroupNoEligibleMembers;

  /// No description provided for @friendsGroupSaveAction.
  ///
  /// In en, this message translates to:
  /// **'Save friend group'**
  String get friendsGroupSaveAction;

  /// No description provided for @friendsGroupSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving friend group…'**
  String get friendsGroupSaving;

  /// No description provided for @friendsGroupOfflineReason.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline. Reconnect to save friend groups.'**
  String get friendsGroupOfflineReason;

  /// No description provided for @friendsGroupNoMembers.
  ///
  /// In en, this message translates to:
  /// **'No members yet'**
  String get friendsGroupNoMembers;

  /// Member names shown on a friend group card.
  ///
  /// In en, this message translates to:
  /// **'Members: {names}'**
  String friendsGroupMembers(String names);

  /// No description provided for @friendsGroupEditAction.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get friendsGroupEditAction;

  /// No description provided for @friendsGroupDeleteAction.
  ///
  /// In en, this message translates to:
  /// **'Delete group'**
  String get friendsGroupDeleteAction;

  /// Delete friend group confirmation title naming the group.
  ///
  /// In en, this message translates to:
  /// **'Delete {name}?'**
  String friendsGroupDeleteConfirmTitle(String name);

  /// Delete friend group confirmation message naming the group.
  ///
  /// In en, this message translates to:
  /// **'This deletes the friend group \"{name}\" and its memberships.'**
  String friendsGroupDeleteConfirmMessage(String name);

  /// No description provided for @friendsGroupDeleteRulesIntro.
  ///
  /// In en, this message translates to:
  /// **'These policy rules are scoped to this group:'**
  String get friendsGroupDeleteRulesIntro;

  /// One scoped policy rule line naming the action category and effect.
  ///
  /// In en, this message translates to:
  /// **'• {action}: {effect}'**
  String friendsGroupDeleteRuleLine(String action, String effect);

  /// No description provided for @friendsGroupDeleteNoRules.
  ///
  /// In en, this message translates to:
  /// **'No policy rules are scoped to this group.'**
  String get friendsGroupDeleteNoRules;

  /// No description provided for @friendsGroupDeleteConsequence.
  ///
  /// In en, this message translates to:
  /// **'Actions those rules covered fall back to the next matching rule or deny.'**
  String get friendsGroupDeleteConsequence;

  /// No description provided for @friendsGroupDeleteConfirmAction.
  ///
  /// In en, this message translates to:
  /// **'Delete friend group'**
  String get friendsGroupDeleteConfirmAction;

  /// Inline retry error when deleting a friend group fails.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t delete {name}. Try again.'**
  String friendsGroupDeleteError(String name);

  /// No description provided for @friendsGroupDeleteOfflineReason.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline. Reconnect to delete a friend group.'**
  String get friendsGroupDeleteOfflineReason;

  /// No description provided for @friendsGroupActionMessaging.
  ///
  /// In en, this message translates to:
  /// **'Messaging'**
  String get friendsGroupActionMessaging;

  /// No description provided for @friendsGroupActionScheduling.
  ///
  /// In en, this message translates to:
  /// **'Scheduling'**
  String get friendsGroupActionScheduling;

  /// No description provided for @friendsGroupActionDataSharing.
  ///
  /// In en, this message translates to:
  /// **'Data sharing'**
  String get friendsGroupActionDataSharing;

  /// No description provided for @friendsGroupActionPurchases.
  ///
  /// In en, this message translates to:
  /// **'Purchases'**
  String get friendsGroupActionPurchases;

  /// No description provided for @friendsGroupEffectAllow.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get friendsGroupEffectAllow;

  /// No description provided for @friendsGroupEffectDeny.
  ///
  /// In en, this message translates to:
  /// **'Deny'**
  String get friendsGroupEffectDeny;

  /// No description provided for @friendsGroupEffectApprovalRequired.
  ///
  /// In en, this message translates to:
  /// **'Approval required'**
  String get friendsGroupEffectApprovalRequired;

  /// Success feedback after inviting a friend.
  ///
  /// In en, this message translates to:
  /// **'Invitation sent to {name}. They need to consent before personal agents can connect.'**
  String friendsFeedbackInvitationSent(String name);

  /// Success feedback after resending an invitation.
  ///
  /// In en, this message translates to:
  /// **'Invitation resent to {name}.'**
  String friendsFeedbackInvitationResent(String name);

  /// Feedback when an invite resolves to an already active friend.
  ///
  /// In en, this message translates to:
  /// **'You\'re already connected with {name}.'**
  String friendsFeedbackAlreadyConnected(String name);

  /// Feedback after recording consent while the other owner still needs to consent.
  ///
  /// In en, this message translates to:
  /// **'Consent recorded. {name} still needs to consent before personal agents can connect.'**
  String friendsFeedbackConsentRecorded(String name);

  /// Feedback when both owners have consented.
  ///
  /// In en, this message translates to:
  /// **'You and {name} both consented. Personal agents can connect.'**
  String friendsFeedbackBothConsented(String name);

  /// Feedback after declining an invitation.
  ///
  /// In en, this message translates to:
  /// **'Invitation from {name} declined.'**
  String friendsFeedbackInvitationDeclined(String name);

  /// Feedback after withdrawing consent.
  ///
  /// In en, this message translates to:
  /// **'Consent withdrawn. Personal agent contact with {name} is stopped.'**
  String friendsFeedbackConsentWithdrawn(String name);

  /// Feedback after canceling a sent invitation.
  ///
  /// In en, this message translates to:
  /// **'Invitation for {name} canceled.'**
  String friendsFeedbackInvitationCanceled(String name);

  /// Feedback after removing a friend.
  ///
  /// In en, this message translates to:
  /// **'Removed {name}. Personal agent contact is stopped.'**
  String friendsFeedbackFriendRemoved(String name);

  /// Feedback after blocking an owner.
  ///
  /// In en, this message translates to:
  /// **'Blocked {name}. Personal agent contact is stopped.'**
  String friendsFeedbackBlocked(String name);

  /// Feedback after unblocking an owner.
  ///
  /// In en, this message translates to:
  /// **'Unblocked {name}. Both of you need to consent again before personal agents can connect.'**
  String friendsFeedbackUnblocked(String name);

  /// No description provided for @friendsFeedbackReportSubmitted.
  ///
  /// In en, this message translates to:
  /// **'Report submitted. Envoy\'s safety team will review it.'**
  String get friendsFeedbackReportSubmitted;

  /// Feedback after saving a friend group.
  ///
  /// In en, this message translates to:
  /// **'Saved friend group \"{name}\".'**
  String friendsFeedbackGroupSaved(String name);

  /// Feedback after deleting a friend group.
  ///
  /// In en, this message translates to:
  /// **'Deleted friend group \"{name}\".'**
  String friendsFeedbackGroupDeleted(String name);
}

class _FriendsLocalizationsDelegate
    extends LocalizationsDelegate<FriendsLocalizations> {
  const _FriendsLocalizationsDelegate();

  @override
  Future<FriendsLocalizations> load(Locale locale) {
    return SynchronousFuture<FriendsLocalizations>(
      lookupFriendsLocalizations(locale),
    );
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_FriendsLocalizationsDelegate old) => false;
}

FriendsLocalizations lookupFriendsLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return FriendsLocalizationsEn();
  }

  throw FlutterError(
    'FriendsLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
