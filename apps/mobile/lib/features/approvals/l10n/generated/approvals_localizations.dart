import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'approvals_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of ApprovalsLocalizations
/// returned by `ApprovalsLocalizations.of(context)`.
///
/// Applications need to include `ApprovalsLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/approvals_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: ApprovalsLocalizations.localizationsDelegates,
///   supportedLocales: ApprovalsLocalizations.supportedLocales,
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
/// be consistent with the languages listed in the ApprovalsLocalizations.supportedLocales
/// property.
abstract class ApprovalsLocalizations {
  ApprovalsLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static ApprovalsLocalizations of(BuildContext context) {
    return Localizations.of<ApprovalsLocalizations>(
      context,
      ApprovalsLocalizations,
    )!;
  }

  static const LocalizationsDelegate<ApprovalsLocalizations> delegate =
      _ApprovalsLocalizationsDelegate();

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

  /// No description provided for @approvalsTitle.
  ///
  /// In en, this message translates to:
  /// **'Approvals'**
  String get approvalsTitle;

  /// No description provided for @approvalsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading approval requests…'**
  String get approvalsLoading;

  /// No description provided for @approvalsLoadErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t load your approval requests'**
  String get approvalsLoadErrorTitle;

  /// No description provided for @approvalsRefreshErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t refresh your approval requests'**
  String get approvalsRefreshErrorTitle;

  /// No description provided for @approvalsOfflineTitle.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline'**
  String get approvalsOfflineTitle;

  /// No description provided for @approvalsOfflineMessage.
  ///
  /// In en, this message translates to:
  /// **'Showing approval requests saved on this device. Reconnect to record a decision.'**
  String get approvalsOfflineMessage;

  /// No description provided for @approvalsOfflineNoCacheMessage.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to load your approval requests.'**
  String get approvalsOfflineNoCacheMessage;

  /// No description provided for @approvalsOfflineBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Approving or denying is unavailable until you reconnect.'**
  String get approvalsOfflineBlockedReason;

  /// No description provided for @approvalsRefreshBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your latest approval requests before a decision can be saved.'**
  String get approvalsRefreshBlockedReason;

  /// No description provided for @approvalsReconcileFailedBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Your latest approval requests couldn\'t be refreshed. Try again before recording a decision.'**
  String get approvalsReconcileFailedBlockedReason;

  /// No description provided for @approvalsIssueOffline.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to continue.'**
  String get approvalsIssueOffline;

  /// No description provided for @approvalsIssueAwaitingRefresh.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your latest approval requests before this can continue.'**
  String get approvalsIssueAwaitingRefresh;

  /// No description provided for @approvalsIssueReconciliationFailed.
  ///
  /// In en, this message translates to:
  /// **'Your latest approval requests couldn\'t be refreshed. Try again before continuing.'**
  String get approvalsIssueReconciliationFailed;

  /// No description provided for @approvalsIssueNetwork.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t connect to Envoy. Check your connection and try again.'**
  String get approvalsIssueNetwork;

  /// No description provided for @approvalsIssueService.
  ///
  /// In en, this message translates to:
  /// **'Envoy is having trouble right now. Try again in a moment.'**
  String get approvalsIssueService;

  /// No description provided for @approvalsIssueUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Envoy returned an unexpected response. Try again.'**
  String get approvalsIssueUnexpected;

  /// No description provided for @approvalsIssueUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Your session ended. Sign in again to continue.'**
  String get approvalsIssueUnauthorized;

  /// No description provided for @approvalsIssuePermission.
  ///
  /// In en, this message translates to:
  /// **'Your account can\'t view or decide approval requests right now.'**
  String get approvalsIssuePermission;

  /// No description provided for @approvalsIssueNotFound.
  ///
  /// In en, this message translates to:
  /// **'That approval request is no longer available.'**
  String get approvalsIssueNotFound;

  /// No description provided for @approvalsIssueAlreadyDecided.
  ///
  /// In en, this message translates to:
  /// **'This request was already decided. The latest decision is shown.'**
  String get approvalsIssueAlreadyDecided;

  /// No description provided for @approvalsIssueThrottled.
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Wait a moment and try again.'**
  String get approvalsIssueThrottled;

  /// No description provided for @approvalsIssueBusy.
  ///
  /// In en, this message translates to:
  /// **'An action is already in progress. Wait for it to finish.'**
  String get approvalsIssueBusy;

  /// No description provided for @approvalsIssueGeneric.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t complete that. Try again.'**
  String get approvalsIssueGeneric;

  /// No description provided for @approvalsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No approval requests'**
  String get approvalsEmptyTitle;

  /// No description provided for @approvalsEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'High-risk actions from your personal agent will appear here before they proceed.'**
  String get approvalsEmptyMessage;

  /// No description provided for @approvalsOpenActionLogAction.
  ///
  /// In en, this message translates to:
  /// **'Open Action Log'**
  String get approvalsOpenActionLogAction;

  /// No description provided for @approvalsTabPending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get approvalsTabPending;

  /// No description provided for @approvalsTabDecided.
  ///
  /// In en, this message translates to:
  /// **'Decided'**
  String get approvalsTabDecided;

  /// No description provided for @approvalsTabEmptyPendingTitle.
  ///
  /// In en, this message translates to:
  /// **'Nothing is waiting for approval'**
  String get approvalsTabEmptyPendingTitle;

  /// No description provided for @approvalsTabEmptyPendingMessage.
  ///
  /// In en, this message translates to:
  /// **'High-risk actions from your personal agent will appear here before they proceed.'**
  String get approvalsTabEmptyPendingMessage;

  /// No description provided for @approvalsTabEmptyPendingAction.
  ///
  /// In en, this message translates to:
  /// **'View decided requests'**
  String get approvalsTabEmptyPendingAction;

  /// No description provided for @approvalsTabEmptyDecidedTitle.
  ///
  /// In en, this message translates to:
  /// **'No decided requests'**
  String get approvalsTabEmptyDecidedTitle;

  /// No description provided for @approvalsTabEmptyDecidedMessage.
  ///
  /// In en, this message translates to:
  /// **'Approvals and denials you record will show here with the decision time.'**
  String get approvalsTabEmptyDecidedMessage;

  /// No description provided for @approvalsTabEmptyDecidedAction.
  ///
  /// In en, this message translates to:
  /// **'View pending requests'**
  String get approvalsTabEmptyDecidedAction;

  /// Decision time shown on a decided approval request.
  ///
  /// In en, this message translates to:
  /// **'Decided {dateTime}'**
  String approvalsDecidedAt(String dateTime);

  /// Request time shown on an approval request.
  ///
  /// In en, this message translates to:
  /// **'Requested {dateTime}'**
  String approvalsRequestedAt(String dateTime);

  /// No description provided for @approvalsStatusPending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get approvalsStatusPending;

  /// No description provided for @approvalsStatusApproved.
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get approvalsStatusApproved;

  /// No description provided for @approvalsStatusDenied.
  ///
  /// In en, this message translates to:
  /// **'Denied'**
  String get approvalsStatusDenied;

  /// No description provided for @approvalsOverlayTitle.
  ///
  /// In en, this message translates to:
  /// **'Approval request'**
  String get approvalsOverlayTitle;

  /// No description provided for @approvalsOverlayLoading.
  ///
  /// In en, this message translates to:
  /// **'Preparing this approval request…'**
  String get approvalsOverlayLoading;

  /// No description provided for @approvalsOverlayLoadErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t load this approval request'**
  String get approvalsOverlayLoadErrorTitle;

  /// No description provided for @approvalsOverlayDetailRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry loading request'**
  String get approvalsOverlayDetailRetry;

  /// No description provided for @approvalsOverlayCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get approvalsOverlayCancel;

  /// No description provided for @approvalsOverlayClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get approvalsOverlayClose;

  /// No description provided for @approvalsApproveAction.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get approvalsApproveAction;

  /// No description provided for @approvalsDenyAction.
  ///
  /// In en, this message translates to:
  /// **'Deny'**
  String get approvalsDenyAction;

  /// No description provided for @approvalsDecisionErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t record your decision'**
  String get approvalsDecisionErrorTitle;

  /// No description provided for @approvalsDecisionOfflineBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to approve or deny this request.'**
  String get approvalsDecisionOfflineBlockedReason;

  /// No description provided for @approvalsDecisionAwaitingBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your latest approval requests before a decision can be saved.'**
  String get approvalsDecisionAwaitingBlockedReason;

  /// No description provided for @approvalsDecisionReconcileFailedBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Your latest approval requests couldn\'t be refreshed. Try again before recording a decision.'**
  String get approvalsDecisionReconcileFailedBlockedReason;

  /// No description provided for @approvalsDecisionAlreadyDecidedBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'This request was already decided. The latest decision is shown.'**
  String get approvalsDecisionAlreadyDecidedBlockedReason;

  /// No description provided for @approvalsDecisionNotPendingBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'This request is no longer pending.'**
  String get approvalsDecisionNotPendingBlockedReason;

  /// No description provided for @approvalsFieldAction.
  ///
  /// In en, this message translates to:
  /// **'Exact action'**
  String get approvalsFieldAction;

  /// No description provided for @approvalsFieldCounterparty.
  ///
  /// In en, this message translates to:
  /// **'Counterparty'**
  String get approvalsFieldCounterparty;

  /// No description provided for @approvalsFieldRequester.
  ///
  /// In en, this message translates to:
  /// **'Requested by'**
  String get approvalsFieldRequester;

  /// No description provided for @approvalsFieldGateReason.
  ///
  /// In en, this message translates to:
  /// **'Gate reason'**
  String get approvalsFieldGateReason;

  /// No description provided for @approvalsFieldAmount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get approvalsFieldAmount;

  /// No description provided for @approvalsFieldSource.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get approvalsFieldSource;

  /// No description provided for @approvalsFieldOutcome.
  ///
  /// In en, this message translates to:
  /// **'Action outcome'**
  String get approvalsFieldOutcome;

  /// No description provided for @approvalsFieldRequested.
  ///
  /// In en, this message translates to:
  /// **'Requested'**
  String get approvalsFieldRequested;

  /// No description provided for @approvalsFieldDecided.
  ///
  /// In en, this message translates to:
  /// **'Decided'**
  String get approvalsFieldDecided;

  /// No description provided for @approvalsGateReasonHighRisk.
  ///
  /// In en, this message translates to:
  /// **'Flagged as a high-risk action'**
  String get approvalsGateReasonHighRisk;

  /// No description provided for @approvalsGateReasonOverSpendLimit.
  ///
  /// In en, this message translates to:
  /// **'Over the spend limit you set'**
  String get approvalsGateReasonOverSpendLimit;

  /// No description provided for @approvalsGateReasonContract.
  ///
  /// In en, this message translates to:
  /// **'Commits you to a contract'**
  String get approvalsGateReasonContract;

  /// No description provided for @approvalsGateReasonFallback.
  ///
  /// In en, this message translates to:
  /// **'Your rules require a recorded decision before this can proceed'**
  String get approvalsGateReasonFallback;

  /// No description provided for @approvalsSourceOwnerSessionAction.
  ///
  /// In en, this message translates to:
  /// **'Open owner session'**
  String get approvalsSourceOwnerSessionAction;

  /// No description provided for @approvalsSourceFriendThreadAction.
  ///
  /// In en, this message translates to:
  /// **'Open friend thread'**
  String get approvalsSourceFriendThreadAction;

  /// No description provided for @approvalsSourceUnavailableTitle.
  ///
  /// In en, this message translates to:
  /// **'Source no longer available'**
  String get approvalsSourceUnavailableTitle;

  /// No description provided for @approvalsSourceUnavailableMessage.
  ///
  /// In en, this message translates to:
  /// **'The owner session or friend thread this request came from was deleted. This request can still be decided.'**
  String get approvalsSourceUnavailableMessage;

  /// No description provided for @approvalsSourceNone.
  ///
  /// In en, this message translates to:
  /// **'No owner session or friend thread is linked to this request.'**
  String get approvalsSourceNone;

  /// No description provided for @approvalsOutcomeProposed.
  ///
  /// In en, this message translates to:
  /// **'Proposed'**
  String get approvalsOutcomeProposed;

  /// No description provided for @approvalsOutcomeExecuted.
  ///
  /// In en, this message translates to:
  /// **'Executed'**
  String get approvalsOutcomeExecuted;

  /// No description provided for @approvalsOutcomeFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get approvalsOutcomeFailed;

  /// No description provided for @approvalsOutcomeDenied.
  ///
  /// In en, this message translates to:
  /// **'Denied'**
  String get approvalsOutcomeDenied;

  /// No description provided for @approvalsOutcomeUnknown.
  ///
  /// In en, this message translates to:
  /// **'Outcome unknown'**
  String get approvalsOutcomeUnknown;

  /// No description provided for @approvalsOutcomeUnknownDetail.
  ///
  /// In en, this message translates to:
  /// **'The outcome couldn\'t be confirmed. It won\'t be retried automatically.'**
  String get approvalsOutcomeUnknownDetail;

  /// No description provided for @approvalsFeedbackApproved.
  ///
  /// In en, this message translates to:
  /// **'Approval recorded.'**
  String get approvalsFeedbackApproved;

  /// No description provided for @approvalsFeedbackDenied.
  ///
  /// In en, this message translates to:
  /// **'Denied. No action was taken.'**
  String get approvalsFeedbackDenied;
}

class _ApprovalsLocalizationsDelegate
    extends LocalizationsDelegate<ApprovalsLocalizations> {
  const _ApprovalsLocalizationsDelegate();

  @override
  Future<ApprovalsLocalizations> load(Locale locale) {
    return SynchronousFuture<ApprovalsLocalizations>(
      lookupApprovalsLocalizations(locale),
    );
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_ApprovalsLocalizationsDelegate old) => false;
}

ApprovalsLocalizations lookupApprovalsLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return ApprovalsLocalizationsEn();
  }

  throw FlutterError(
    'ApprovalsLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
