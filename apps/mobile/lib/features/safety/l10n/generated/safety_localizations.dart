import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'safety_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of SafetyLocalizations
/// returned by `SafetyLocalizations.of(context)`.
///
/// Applications need to include `SafetyLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/safety_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: SafetyLocalizations.localizationsDelegates,
///   supportedLocales: SafetyLocalizations.supportedLocales,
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
/// be consistent with the languages listed in the SafetyLocalizations.supportedLocales
/// property.
abstract class SafetyLocalizations {
  SafetyLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static SafetyLocalizations of(BuildContext context) {
    return Localizations.of<SafetyLocalizations>(context, SafetyLocalizations)!;
  }

  static const LocalizationsDelegate<SafetyLocalizations> delegate =
      _SafetyLocalizationsDelegate();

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

  /// Screen 16 title shown in the app bar and navigation shell.
  ///
  /// In en, this message translates to:
  /// **'Safety & Help'**
  String get safetyTitle;

  /// No description provided for @safetyLoadingActivity.
  ///
  /// In en, this message translates to:
  /// **'Loading your safety activity…'**
  String get safetyLoadingActivity;

  /// No description provided for @safetyActivityLoadErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t load your safety activity'**
  String get safetyActivityLoadErrorTitle;

  /// No description provided for @safetyActivityRefreshErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t refresh your safety activity'**
  String get safetyActivityRefreshErrorTitle;

  /// No description provided for @safetyOfflineTitle.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline'**
  String get safetyOfflineTitle;

  /// No description provided for @safetyOfflineMessageCached.
  ///
  /// In en, this message translates to:
  /// **'Showing your saved blocked accounts and report history. Reconnect to unblock someone.'**
  String get safetyOfflineMessageCached;

  /// No description provided for @safetyOfflineMessageNoCache.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to load your blocked accounts and report history. Crisis resources and Contact support are still available.'**
  String get safetyOfflineMessageNoCache;

  /// No description provided for @safetyOfflineNoCacheTitle.
  ///
  /// In en, this message translates to:
  /// **'Safety activity isn\'t saved on this device'**
  String get safetyOfflineNoCacheTitle;

  /// No description provided for @safetyOfflineNoCacheMessage.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to load your blocked accounts and report history. Crisis resources and Contact support are still available below.'**
  String get safetyOfflineNoCacheMessage;

  /// No description provided for @safetyOfflineBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Unblocking is unavailable until you reconnect.'**
  String get safetyOfflineBlockedReason;

  /// No description provided for @safetyRefreshBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your latest safety activity before you can unblock someone.'**
  String get safetyRefreshBlockedReason;

  /// No description provided for @safetyReconcileFailedBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Your latest safety activity couldn\'t be refreshed. Try again before unblocking someone.'**
  String get safetyReconcileFailedBlockedReason;

  /// No description provided for @safetyIssueNetwork.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t connect to Envoy. Check your connection and try again.'**
  String get safetyIssueNetwork;

  /// No description provided for @safetyIssueService.
  ///
  /// In en, this message translates to:
  /// **'Envoy is having trouble right now. Try again in a moment.'**
  String get safetyIssueService;

  /// No description provided for @safetyIssueUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Envoy returned an unexpected response. Try again.'**
  String get safetyIssueUnexpected;

  /// No description provided for @safetyIssueUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Your session ended. Sign in again to continue.'**
  String get safetyIssueUnauthorized;

  /// No description provided for @safetyIssuePermission.
  ///
  /// In en, this message translates to:
  /// **'Your account can\'t change this block right now.'**
  String get safetyIssuePermission;

  /// No description provided for @safetyIssueNotFound.
  ///
  /// In en, this message translates to:
  /// **'That account is no longer blocked.'**
  String get safetyIssueNotFound;

  /// No description provided for @safetyIssueConflict.
  ///
  /// In en, this message translates to:
  /// **'That account is already unblocked.'**
  String get safetyIssueConflict;

  /// Throttled failure with a server-provided retry after delay.
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Try again in {seconds} seconds.'**
  String safetyIssueThrottled(int seconds);

  /// No description provided for @safetyIssueThrottledNoWait.
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Wait a moment and try again.'**
  String get safetyIssueThrottledNoWait;

  /// No description provided for @safetyIssueBusy.
  ///
  /// In en, this message translates to:
  /// **'An action is already in progress. Wait for it to finish.'**
  String get safetyIssueBusy;

  /// No description provided for @safetyIssueOffline.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to continue.'**
  String get safetyIssueOffline;

  /// No description provided for @safetyIssueAwaitingRefresh.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your latest safety activity before this change can be saved.'**
  String get safetyIssueAwaitingRefresh;

  /// No description provided for @safetyIssueReconciliationFailed.
  ///
  /// In en, this message translates to:
  /// **'Your latest safety activity couldn\'t be refreshed. Try again before making changes.'**
  String get safetyIssueReconciliationFailed;

  /// Copy failure fallback naming the support email address.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t copy the support address. Write to {address} from your email app instead.'**
  String safetyIssueClipboardUnavailable(String address);

  /// No description provided for @safetyIssueGeneric.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t complete that. Try again.'**
  String get safetyIssueGeneric;

  /// No description provided for @safetyBlockedHeading.
  ///
  /// In en, this message translates to:
  /// **'Blocked accounts'**
  String get safetyBlockedHeading;

  /// No description provided for @safetyBlockedDescription.
  ///
  /// In en, this message translates to:
  /// **'Blocked owners can\'t contact your personal agent. Unblocking clears the block, and both owners must consent again before agent contact resumes.'**
  String get safetyBlockedDescription;

  /// No description provided for @safetyBlockedEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No safety activity yet'**
  String get safetyBlockedEmptyTitle;

  /// No description provided for @safetyBlockedEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'When you block an owner or file a report, it appears here alongside ways to reach support and crisis resources.'**
  String get safetyBlockedEmptyMessage;

  /// No description provided for @safetyBlockedStateByYou.
  ///
  /// In en, this message translates to:
  /// **'Blocked by you'**
  String get safetyBlockedStateByYou;

  /// No description provided for @safetyBlockedStateByThem.
  ///
  /// In en, this message translates to:
  /// **'Blocked by them'**
  String get safetyBlockedStateByThem;

  /// No description provided for @safetyBlockedUnblockAction.
  ///
  /// In en, this message translates to:
  /// **'Unblock'**
  String get safetyBlockedUnblockAction;

  /// No description provided for @safetyBlockedUnblocking.
  ///
  /// In en, this message translates to:
  /// **'Unblocking…'**
  String get safetyBlockedUnblocking;

  /// Accessible label for the unblock button on one blocked owner row.
  ///
  /// In en, this message translates to:
  /// **'Unblock {name}'**
  String safetyBlockedUnblockSemantics(String name);

  /// No description provided for @safetyBlockedOtherCannotUnblock.
  ///
  /// In en, this message translates to:
  /// **'Only the owner who blocked can unblock this account.'**
  String get safetyBlockedOtherCannotUnblock;

  /// Inline error title when unblocking one owner failed to save.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t unblock {name}'**
  String safetyUnblockErrorTitle(String name);

  /// Confirmation feedback after the server clears a block.
  ///
  /// In en, this message translates to:
  /// **'{name} is unblocked. Both owners must consent again before personal agent contact can resume.'**
  String safetyFeedbackUnblocked(String name);

  /// No description provided for @safetyReportsHeading.
  ///
  /// In en, this message translates to:
  /// **'Report history'**
  String get safetyReportsHeading;

  /// No description provided for @safetyReportsDescription.
  ///
  /// In en, this message translates to:
  /// **'Reports you\'ve filed and how they were handled.'**
  String get safetyReportsDescription;

  /// No description provided for @safetyReportsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No reports yet'**
  String get safetyReportsEmptyTitle;

  /// No description provided for @safetyReportsEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Filed reports appear here with their status.'**
  String get safetyReportsEmptyMessage;

  /// No description provided for @safetyReportReasonImpersonation.
  ///
  /// In en, this message translates to:
  /// **'Impersonation'**
  String get safetyReportReasonImpersonation;

  /// No description provided for @safetyReportReasonUnwantedContact.
  ///
  /// In en, this message translates to:
  /// **'Unwanted contact'**
  String get safetyReportReasonUnwantedContact;

  /// No description provided for @safetyReportReasonHarmfulContent.
  ///
  /// In en, this message translates to:
  /// **'Harmful content'**
  String get safetyReportReasonHarmfulContent;

  /// No description provided for @safetyReportReasonSpam.
  ///
  /// In en, this message translates to:
  /// **'Spam'**
  String get safetyReportReasonSpam;

  /// No description provided for @safetyReportReasonOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get safetyReportReasonOther;

  /// No description provided for @safetyReportReasonNotProvided.
  ///
  /// In en, this message translates to:
  /// **'No reason provided'**
  String get safetyReportReasonNotProvided;

  /// No description provided for @safetyReportStatusOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get safetyReportStatusOpen;

  /// No description provided for @safetyReportStatusActioned.
  ///
  /// In en, this message translates to:
  /// **'Actioned'**
  String get safetyReportStatusActioned;

  /// No description provided for @safetyReportStatusDismissed.
  ///
  /// In en, this message translates to:
  /// **'Dismissed'**
  String get safetyReportStatusDismissed;

  /// Filing timestamp line on a report history row.
  ///
  /// In en, this message translates to:
  /// **'Filed {date}'**
  String safetyReportFiledAt(String date);

  /// Closure timestamp line on a report history row.
  ///
  /// In en, this message translates to:
  /// **'Closed {date}'**
  String safetyReportClosedAt(String date);

  /// No description provided for @safetySupportHeading.
  ///
  /// In en, this message translates to:
  /// **'Support resources'**
  String get safetySupportHeading;

  /// No description provided for @safetySupportDescription.
  ///
  /// In en, this message translates to:
  /// **'How Envoy keeps agent contact clear, consensual, and safe, with crisis resources and a way to reach our team.'**
  String get safetySupportDescription;

  /// No description provided for @safetyGuidanceDisclosureTitle.
  ///
  /// In en, this message translates to:
  /// **'Agent disclosure'**
  String get safetyGuidanceDisclosureTitle;

  /// No description provided for @safetyGuidanceDisclosureBody.
  ///
  /// In en, this message translates to:
  /// **'Every personal agent message, approval, and action shows that your agent (AI) is acting. Messages you send show the owner.'**
  String get safetyGuidanceDisclosureBody;

  /// No description provided for @safetyGuidanceConsentTitle.
  ///
  /// In en, this message translates to:
  /// **'Consent'**
  String get safetyGuidanceConsentTitle;

  /// No description provided for @safetyGuidanceConsentBody.
  ///
  /// In en, this message translates to:
  /// **'Your personal agent contacts another owner\'s agent only after both owners consent. Either owner can withdraw consent at any time, and contact stops.'**
  String get safetyGuidanceConsentBody;

  /// No description provided for @safetyGuidanceBlockingTitle.
  ///
  /// In en, this message translates to:
  /// **'Blocking'**
  String get safetyGuidanceBlockingTitle;

  /// No description provided for @safetyGuidanceBlockingBody.
  ///
  /// In en, this message translates to:
  /// **'Blocking stops personal agent contact with that owner right away. Unblocking clears the block, but both owners must consent again before contact can resume.'**
  String get safetyGuidanceBlockingBody;

  /// No description provided for @safetyGuidanceReportingTitle.
  ///
  /// In en, this message translates to:
  /// **'Reporting'**
  String get safetyGuidanceReportingTitle;

  /// No description provided for @safetyGuidanceReportingBody.
  ///
  /// In en, this message translates to:
  /// **'Report a message, thread, connection, or logged action from where it appears. A report covers only what you reported, and its status appears in Report history.'**
  String get safetyGuidanceReportingBody;

  /// No description provided for @safetyCrisisHeading.
  ///
  /// In en, this message translates to:
  /// **'Crisis resources'**
  String get safetyCrisisHeading;

  /// No description provided for @safetyCrisisDescription.
  ///
  /// In en, this message translates to:
  /// **'If you are in crisis or thinking about self-harm, reach out to a service below now.'**
  String get safetyCrisisDescription;

  /// No description provided for @safetyCrisisDefaultTitle.
  ///
  /// In en, this message translates to:
  /// **'Showing default crisis resources'**
  String get safetyCrisisDefaultTitle;

  /// No description provided for @safetyCrisisDefaultMessage.
  ///
  /// In en, this message translates to:
  /// **'Your account locale doesn\'t match a regional list, so United States and European Union resources are shown.'**
  String get safetyCrisisDefaultMessage;

  /// No description provided for @safetyCrisisRegionUnitedStates.
  ///
  /// In en, this message translates to:
  /// **'United States'**
  String get safetyCrisisRegionUnitedStates;

  /// No description provided for @safetyCrisisRegionEuropeanUnion.
  ///
  /// In en, this message translates to:
  /// **'European Union'**
  String get safetyCrisisRegionEuropeanUnion;

  /// No description provided for @safetyCrisisUsLifelineName.
  ///
  /// In en, this message translates to:
  /// **'988 Suicide & Crisis Lifeline'**
  String get safetyCrisisUsLifelineName;

  /// No description provided for @safetyCrisisUsLifelineContact.
  ///
  /// In en, this message translates to:
  /// **'Call or text 988, 24 hours a day'**
  String get safetyCrisisUsLifelineContact;

  /// No description provided for @safetyCrisisUsTextLineName.
  ///
  /// In en, this message translates to:
  /// **'Crisis Text Line'**
  String get safetyCrisisUsTextLineName;

  /// No description provided for @safetyCrisisUsTextLineContact.
  ///
  /// In en, this message translates to:
  /// **'Text HOME to 741741'**
  String get safetyCrisisUsTextLineContact;

  /// No description provided for @safetyCrisisEuEmergencyName.
  ///
  /// In en, this message translates to:
  /// **'Emergency services'**
  String get safetyCrisisEuEmergencyName;

  /// No description provided for @safetyCrisisEuEmergencyContact.
  ///
  /// In en, this message translates to:
  /// **'Call 112 for immediate danger'**
  String get safetyCrisisEuEmergencyContact;

  /// No description provided for @safetyCrisisEuSupportName.
  ///
  /// In en, this message translates to:
  /// **'Emotional support helpline'**
  String get safetyCrisisEuSupportName;

  /// No description provided for @safetyCrisisEuSupportContact.
  ///
  /// In en, this message translates to:
  /// **'Call 116 123 where available'**
  String get safetyCrisisEuSupportContact;

  /// No description provided for @safetyContactSupportHeading.
  ///
  /// In en, this message translates to:
  /// **'Contact support'**
  String get safetyContactSupportHeading;

  /// Helper copy naming the support email address.
  ///
  /// In en, this message translates to:
  /// **'Email {address} about safety, blocking, a report, or anything else on your mind.'**
  String safetyContactSupportHelper(String address);

  /// No description provided for @safetyContactSupportAction.
  ///
  /// In en, this message translates to:
  /// **'Contact support'**
  String get safetyContactSupportAction;

  /// No description provided for @safetyContactSupportOpening.
  ///
  /// In en, this message translates to:
  /// **'Opening mail…'**
  String get safetyContactSupportOpening;

  /// No description provided for @safetyContactSupportCopiedTitle.
  ///
  /// In en, this message translates to:
  /// **'Support address copied'**
  String get safetyContactSupportCopiedTitle;

  /// Feedback shown when no mail handler exists and the support address was copied.
  ///
  /// In en, this message translates to:
  /// **'{address} is on your clipboard. Open your email app and paste it into a new message.'**
  String safetyContactSupportCopiedMessage(String address);

  /// No description provided for @safetyContactSupportErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t contact support'**
  String get safetyContactSupportErrorTitle;

  /// Fallback instruction when copying the support address failed.
  ///
  /// In en, this message translates to:
  /// **'Write to {address} from your email app instead.'**
  String safetyContactSupportCopyFailure(String address);
}

class _SafetyLocalizationsDelegate
    extends LocalizationsDelegate<SafetyLocalizations> {
  const _SafetyLocalizationsDelegate();

  @override
  Future<SafetyLocalizations> load(Locale locale) {
    return SynchronousFuture<SafetyLocalizations>(
      lookupSafetyLocalizations(locale),
    );
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_SafetyLocalizationsDelegate old) => false;
}

SafetyLocalizations lookupSafetyLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return SafetyLocalizationsEn();
  }

  throw FlutterError(
    'SafetyLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
