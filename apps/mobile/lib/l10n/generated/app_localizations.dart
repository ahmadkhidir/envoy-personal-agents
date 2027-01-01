import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of EnvoyLocalizations
/// returned by `EnvoyLocalizations.of(context)`.
///
/// Applications need to include `EnvoyLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: EnvoyLocalizations.localizationsDelegates,
///   supportedLocales: EnvoyLocalizations.supportedLocales,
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
/// be consistent with the languages listed in the EnvoyLocalizations.supportedLocales
/// property.
abstract class EnvoyLocalizations {
  EnvoyLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static EnvoyLocalizations of(BuildContext context) {
    return Localizations.of<EnvoyLocalizations>(context, EnvoyLocalizations)!;
  }

  static const LocalizationsDelegate<EnvoyLocalizations> delegate =
      _EnvoyLocalizationsDelegate();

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

  /// Product name shown in the navigation drawer header.
  ///
  /// In en, this message translates to:
  /// **'Envoy'**
  String get appName;

  /// No description provided for @navOpenMenu.
  ///
  /// In en, this message translates to:
  /// **'Open navigation menu'**
  String get navOpenMenu;

  /// No description provided for @navCloseMenu.
  ///
  /// In en, this message translates to:
  /// **'Close navigation menu'**
  String get navCloseMenu;

  /// No description provided for @navDestinationsLabel.
  ///
  /// In en, this message translates to:
  /// **'Main destinations'**
  String get navDestinationsLabel;

  /// No description provided for @navOwnerSessions.
  ///
  /// In en, this message translates to:
  /// **'Owner Sessions'**
  String get navOwnerSessions;

  /// No description provided for @navFriendConnections.
  ///
  /// In en, this message translates to:
  /// **'Friend Connections'**
  String get navFriendConnections;

  /// No description provided for @navApprovals.
  ///
  /// In en, this message translates to:
  /// **'Approvals'**
  String get navApprovals;

  /// No description provided for @navActionLog.
  ///
  /// In en, this message translates to:
  /// **'Action Log'**
  String get navActionLog;

  /// No description provided for @navNotifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get navNotifications;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// Accessible label for the Approvals destination badge.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 pending approval} other{{count} pending approvals}}'**
  String navApprovalsBadge(int count);

  /// Accessible label for the Notifications destination badge.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 unread notification} other{{count} unread notifications}}'**
  String navNotificationsBadge(int count);

  /// Badge count shown when more than 99 items are pending or unread.
  ///
  /// In en, this message translates to:
  /// **'99+'**
  String get navBadgeOverflow;

  /// No description provided for @agentPausedTitle.
  ///
  /// In en, this message translates to:
  /// **'Your personal agent is paused'**
  String get agentPausedTitle;

  /// No description provided for @agentPausedMessage.
  ///
  /// In en, this message translates to:
  /// **'Your personal agent will not start new work until you resume it in Settings.'**
  String get agentPausedMessage;

  /// No description provided for @agentSuspendedTitle.
  ///
  /// In en, this message translates to:
  /// **'Your personal agent is suspended'**
  String get agentSuspendedTitle;

  /// No description provided for @agentSuspendedMessage.
  ///
  /// In en, this message translates to:
  /// **'Your personal agent cannot start new work until the suspension is lifted. Open Settings for details.'**
  String get agentSuspendedMessage;

  /// No description provided for @openSettings.
  ///
  /// In en, this message translates to:
  /// **'Open Settings'**
  String get openSettings;

  /// No description provided for @legalReacceptanceTitleSingle.
  ///
  /// In en, this message translates to:
  /// **'Updated legal document'**
  String get legalReacceptanceTitleSingle;

  /// Pending legal re-acceptance notice when one document awaits acceptance.
  ///
  /// In en, this message translates to:
  /// **'The updated {document} needs your acceptance. Review it in Settings to continue.'**
  String legalReacceptanceMessageSingle(String document);

  /// No description provided for @legalReacceptanceTitleMultiple.
  ///
  /// In en, this message translates to:
  /// **'Updated legal documents'**
  String get legalReacceptanceTitleMultiple;

  /// Pending legal re-acceptance notice when more than one document awaits acceptance.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 updated legal document needs your acceptance. Review it in Settings to continue.} other{{count} updated legal documents need your acceptance. Review them in Settings to continue.}}'**
  String legalReacceptanceMessageMultiple(int count);

  /// No description provided for @legalReacceptanceOpen.
  ///
  /// In en, this message translates to:
  /// **'Review in Settings'**
  String get legalReacceptanceOpen;

  /// No description provided for @legalDocumentTypeTerms.
  ///
  /// In en, this message translates to:
  /// **'Terms of Service'**
  String get legalDocumentTypeTerms;

  /// No description provided for @legalDocumentTypePrivacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy Policy'**
  String get legalDocumentTypePrivacy;

  /// No description provided for @legalDocumentTypeAiDisclosure.
  ///
  /// In en, this message translates to:
  /// **'AI Disclosure'**
  String get legalDocumentTypeAiDisclosure;

  /// No description provided for @legalDocumentFallbackTitle.
  ///
  /// In en, this message translates to:
  /// **'Legal document'**
  String get legalDocumentFallbackTitle;

  /// No description provided for @legalDocumentLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading legal document…'**
  String get legalDocumentLoading;

  /// No description provided for @legalDocumentAcceptancePaused.
  ///
  /// In en, this message translates to:
  /// **'Acceptance waits until the document loads.'**
  String get legalDocumentAcceptancePaused;

  /// Document version line in the legal overlay.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String legalDocumentVersion(String version);

  /// Effective date line in the legal overlay; date is formatted through platform locale APIs.
  ///
  /// In en, this message translates to:
  /// **'Effective {date}'**
  String legalDocumentEffective(String date);

  /// No description provided for @legalDocumentErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load this legal document'**
  String get legalDocumentErrorTitle;

  /// No description provided for @legalDocumentErrorMessage.
  ///
  /// In en, this message translates to:
  /// **'The document could not be loaded. Try again.'**
  String get legalDocumentErrorMessage;

  /// No description provided for @legalDocumentOfflineTitle.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline'**
  String get legalDocumentOfflineTitle;

  /// No description provided for @legalDocumentOfflineMessage.
  ///
  /// In en, this message translates to:
  /// **'The full document needs a connection to load. Retry once you are back online.'**
  String get legalDocumentOfflineMessage;

  /// No description provided for @legalDocumentCachedTitleNote.
  ///
  /// In en, this message translates to:
  /// **'Showing the saved title. The full text needs a connection.'**
  String get legalDocumentCachedTitleNote;

  /// No description provided for @legalDocumentClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get legalDocumentClose;

  /// No description provided for @localeOptionEnglishUnitedStates.
  ///
  /// In en, this message translates to:
  /// **'English (United States)'**
  String get localeOptionEnglishUnitedStates;

  /// No description provided for @localeOptionEnglishUnitedKingdom.
  ///
  /// In en, this message translates to:
  /// **'English (United Kingdom)'**
  String get localeOptionEnglishUnitedKingdom;

  /// No description provided for @localeOptionEnglishIreland.
  ///
  /// In en, this message translates to:
  /// **'English (Ireland)'**
  String get localeOptionEnglishIreland;

  /// No description provided for @commonCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get commonCancel;

  /// No description provided for @commonConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get commonConfirm;

  /// No description provided for @commonRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get commonRetry;

  /// No description provided for @commonDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get commonDismiss;

  /// No description provided for @commonLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get commonLoading;

  /// No description provided for @commonWorking.
  ///
  /// In en, this message translates to:
  /// **'Working'**
  String get commonWorking;

  /// No description provided for @commonReconnectToContinue.
  ///
  /// In en, this message translates to:
  /// **'Connect to the internet to continue.'**
  String get commonReconnectToContinue;

  /// No description provided for @commonBack.
  ///
  /// In en, this message translates to:
  /// **'Go back'**
  String get commonBack;

  /// No description provided for @commonOfflineTitle.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline'**
  String get commonOfflineTitle;

  /// No description provided for @commonOfflineMessage.
  ///
  /// In en, this message translates to:
  /// **'You\'re viewing saved content. Reconnect to refresh it and make changes.'**
  String get commonOfflineMessage;

  /// No description provided for @commonOfflineBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Changes are unavailable until you reconnect.'**
  String get commonOfflineBlockedReason;

  /// Accessible state announced while a button action is submitting.
  ///
  /// In en, this message translates to:
  /// **'{label}, in progress'**
  String buttonBusySemantics(String label);

  /// No description provided for @destructiveConfirmationError.
  ///
  /// In en, this message translates to:
  /// **'The action could not be completed. Try again.'**
  String get destructiveConfirmationError;

  /// No description provided for @passwordShow.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get passwordShow;

  /// No description provided for @passwordHide.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get passwordHide;

  /// No description provided for @illustrationFirstPersonalAgentRoute.
  ///
  /// In en, this message translates to:
  /// **'A personal agent acting only inside owner-set rules, pointing toward the continue action.'**
  String get illustrationFirstPersonalAgentRoute;

  /// No description provided for @illustrationFirstOwnerSignUpRoute.
  ///
  /// In en, this message translates to:
  /// **'An owner verifying email and accepting the terms beside a personal agent, pointing toward creating an account.'**
  String get illustrationFirstOwnerSignUpRoute;

  /// No description provided for @illustrationPersonalAgentOnboardingRoute.
  ///
  /// In en, this message translates to:
  /// **'Two personal agents agreeing on a shared route, pointing toward starting setup.'**
  String get illustrationPersonalAgentOnboardingRoute;

  /// No description provided for @illustrationNoNotificationsRoute.
  ///
  /// In en, this message translates to:
  /// **'Open routes between personal agents waiting for the first notification.'**
  String get illustrationNoNotificationsRoute;

  /// No description provided for @illustrationNoPrivacyRequestsRoute.
  ///
  /// In en, this message translates to:
  /// **'A personal agent\'s request routes for export, correction, and erasure, pointing toward requesting a data export.'**
  String get illustrationNoPrivacyRequestsRoute;

  /// No description provided for @illustrationRecoverAccessRoute.
  ///
  /// In en, this message translates to:
  /// **'A recovered route reconnecting a personal agent to its friends, pointing toward sending a recovery email.'**
  String get illustrationRecoverAccessRoute;

  /// No description provided for @illustrationNoFriendConnectionsRoute.
  ///
  /// In en, this message translates to:
  /// **'Two personal agents waiting for mutual consent, pointing toward inviting a friend.'**
  String get illustrationNoFriendConnectionsRoute;

  /// No description provided for @illustrationNoSafetyActivityRoute.
  ///
  /// In en, this message translates to:
  /// **'A calm route between personal agents leading to support, pointing toward contacting support.'**
  String get illustrationNoSafetyActivityRoute;

  /// No description provided for @illustrationNoOwnerSessionsRoute.
  ///
  /// In en, this message translates to:
  /// **'An open route from a personal agent waiting for a first session, pointing toward starting a new session.'**
  String get illustrationNoOwnerSessionsRoute;

  /// No description provided for @illustrationNoConfirmedMemoryRoute.
  ///
  /// In en, this message translates to:
  /// **'A personal agent\'s open route waiting for a first confirmed detail, pointing toward starting an owner session.'**
  String get illustrationNoConfirmedMemoryRoute;

  /// No description provided for @illustrationNoApprovalRequestsRoute.
  ///
  /// In en, this message translates to:
  /// **'An open route through a gate to an empty approval ledger, pointing toward the action log.'**
  String get illustrationNoApprovalRequestsRoute;

  /// No description provided for @illustrationNoOwnerProfileRoute.
  ///
  /// In en, this message translates to:
  /// **'A personal agent\'s route reaching an empty availability field, pointing toward filling in the owner profile.'**
  String get illustrationNoOwnerProfileRoute;

  /// Live status naming the acting personal agent and the work state it is in, shown with and without motion.
  ///
  /// In en, this message translates to:
  /// **'{agentName} is {workState}'**
  String agentActivityStatus(String agentName, String workState);

  /// No description provided for @agentIdentityOwn.
  ///
  /// In en, this message translates to:
  /// **'Your personal agent (AI)'**
  String get agentIdentityOwn;

  /// Visible identity for another owner's personal agent with its AI marker.
  ///
  /// In en, this message translates to:
  /// **'{ownerName}\'s personal agent (AI)'**
  String agentIdentityOther(String ownerName);

  /// Screen-reader identity for the owner's own acting personal agent.
  ///
  /// In en, this message translates to:
  /// **'Acting personal agent (AI), reference {agentId}'**
  String agentIdentityOwnSemantics(String agentId);

  /// Screen-reader identity for another owner's acting personal agent.
  ///
  /// In en, this message translates to:
  /// **'Acting personal agent (AI) for {ownerName}, reference {agentId}'**
  String agentIdentityOtherSemantics(String ownerName, String agentId);

  /// No description provided for @messageDisclosureYou.
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get messageDisclosureYou;

  /// Visible owner identity on a message sent by an owner other than the current owner.
  ///
  /// In en, this message translates to:
  /// **'{ownerName} (owner)'**
  String messageDisclosureOwner(String ownerName);

  /// No description provided for @messageDisclosureYouSemantics.
  ///
  /// In en, this message translates to:
  /// **'Message from you, the account owner'**
  String get messageDisclosureYouSemantics;

  /// Screen-reader identity for a message sent by an owner other than the current owner.
  ///
  /// In en, this message translates to:
  /// **'Message from {ownerName}, the account owner'**
  String messageDisclosureOwnerSemantics(String ownerName);
}

class _EnvoyLocalizationsDelegate
    extends LocalizationsDelegate<EnvoyLocalizations> {
  const _EnvoyLocalizationsDelegate();

  @override
  Future<EnvoyLocalizations> load(Locale locale) {
    return SynchronousFuture<EnvoyLocalizations>(
      lookupEnvoyLocalizations(locale),
    );
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_EnvoyLocalizationsDelegate old) => false;
}

EnvoyLocalizations lookupEnvoyLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return EnvoyLocalizationsEn();
  }

  throw FlutterError(
    'EnvoyLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
