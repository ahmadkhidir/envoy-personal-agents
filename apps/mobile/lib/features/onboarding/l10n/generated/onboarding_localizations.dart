import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'onboarding_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of OnboardingLocalizations
/// returned by `OnboardingLocalizations.of(context)`.
///
/// Applications need to include `OnboardingLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/onboarding_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: OnboardingLocalizations.localizationsDelegates,
///   supportedLocales: OnboardingLocalizations.supportedLocales,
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
/// be consistent with the languages listed in the OnboardingLocalizations.supportedLocales
/// property.
abstract class OnboardingLocalizations {
  OnboardingLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static OnboardingLocalizations of(BuildContext context) {
    return Localizations.of<OnboardingLocalizations>(
      context,
      OnboardingLocalizations,
    )!;
  }

  static const LocalizationsDelegate<OnboardingLocalizations> delegate =
      _OnboardingLocalizationsDelegate();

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

  /// No description provided for @onboardingTitle.
  ///
  /// In en, this message translates to:
  /// **'Onboarding'**
  String get onboardingTitle;

  /// No description provided for @onboardingIntroHeading.
  ///
  /// In en, this message translates to:
  /// **'Your personal agent is ready'**
  String get onboardingIntroHeading;

  /// No description provided for @onboardingAgentDisclosureTitle.
  ///
  /// In en, this message translates to:
  /// **'Identified in every message'**
  String get onboardingAgentDisclosureTitle;

  /// No description provided for @onboardingAgentDisclosureBody.
  ///
  /// In en, this message translates to:
  /// **'Every message and action from your personal agent names the agent and shows it is AI.'**
  String get onboardingAgentDisclosureBody;

  /// No description provided for @onboardingConsentTitle.
  ///
  /// In en, this message translates to:
  /// **'Contact needs mutual consent'**
  String get onboardingConsentTitle;

  /// No description provided for @onboardingConsentBody.
  ///
  /// In en, this message translates to:
  /// **'Your personal agent can contact a friend\'s agent only after both owners agree to the connection.'**
  String get onboardingConsentBody;

  /// No description provided for @onboardingChecklistHeading.
  ///
  /// In en, this message translates to:
  /// **'Set up your personal agent'**
  String get onboardingChecklistHeading;

  /// Setup checklist completion count.
  ///
  /// In en, this message translates to:
  /// **'{completed} of {total} steps complete'**
  String onboardingChecklistProgress(int completed, int total);

  /// Screen-reader progress label for the setup checklist.
  ///
  /// In en, this message translates to:
  /// **'Setup checklist, {completed} of {total} steps complete'**
  String onboardingChecklistProgressSemantics(int completed, int total);

  /// No description provided for @onboardingStepOwnerProfile.
  ///
  /// In en, this message translates to:
  /// **'Owner Profile'**
  String get onboardingStepOwnerProfile;

  /// No description provided for @onboardingStepAgentControls.
  ///
  /// In en, this message translates to:
  /// **'Agent Controls'**
  String get onboardingStepAgentControls;

  /// No description provided for @onboardingStepMemory.
  ///
  /// In en, this message translates to:
  /// **'Memory'**
  String get onboardingStepMemory;

  /// No description provided for @onboardingStepFriendConnections.
  ///
  /// In en, this message translates to:
  /// **'Friend Connections'**
  String get onboardingStepFriendConnections;

  /// No description provided for @onboardingStepPaymentMethods.
  ///
  /// In en, this message translates to:
  /// **'Payment Methods'**
  String get onboardingStepPaymentMethods;

  /// No description provided for @onboardingStepComplete.
  ///
  /// In en, this message translates to:
  /// **'Complete'**
  String get onboardingStepComplete;

  /// No description provided for @onboardingStepNeedsSetup.
  ///
  /// In en, this message translates to:
  /// **'Needs setup'**
  String get onboardingStepNeedsSetup;

  /// No description provided for @onboardingStepUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This step\'s status couldn\'t be loaded.'**
  String get onboardingStepUnavailable;

  /// Inline checklist error naming the step whose state could not be read.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t load the {step} step'**
  String onboardingStepErrorNamed(String step);

  /// No description provided for @onboardingStepErrorBody.
  ///
  /// In en, this message translates to:
  /// **'Try again to refresh this step. Other steps still work.'**
  String get onboardingStepErrorBody;

  /// No description provided for @onboardingStepRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get onboardingStepRetry;

  /// No description provided for @onboardingStartSetup.
  ///
  /// In en, this message translates to:
  /// **'Start setup'**
  String get onboardingStartSetup;

  /// No description provided for @onboardingEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Start with Agent Controls to choose what your agent can do, or pick any step once you begin.'**
  String get onboardingEmptyMessage;

  /// No description provided for @onboardingContinueAction.
  ///
  /// In en, this message translates to:
  /// **'Continue to Owner Sessions'**
  String get onboardingContinueAction;

  /// No description provided for @onboardingFinishLaterNote.
  ///
  /// In en, this message translates to:
  /// **'You can finish the rest later from Settings.'**
  String get onboardingFinishLaterNote;

  /// No description provided for @onboardingCompleting.
  ///
  /// In en, this message translates to:
  /// **'Recording your onboarding…'**
  String get onboardingCompleting;

  /// No description provided for @onboardingLoadingChecklist.
  ///
  /// In en, this message translates to:
  /// **'Loading your setup checklist…'**
  String get onboardingLoadingChecklist;

  /// No description provided for @onboardingLoadErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t load your setup checklist'**
  String get onboardingLoadErrorTitle;

  /// No description provided for @onboardingLoadErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'Check your connection and try again. You can still continue to Owner Sessions.'**
  String get onboardingLoadErrorNetwork;

  /// No description provided for @onboardingLoadErrorService.
  ///
  /// In en, this message translates to:
  /// **'The service couldn\'t load your checklist. Try again, or continue to Owner Sessions.'**
  String get onboardingLoadErrorService;

  /// No description provided for @onboardingLoadErrorUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Envoy received an unexpected response. Try again, or continue to Owner Sessions.'**
  String get onboardingLoadErrorUnexpected;

  /// No description provided for @onboardingLoadErrorUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Your session ended. Sign in again to load your checklist.'**
  String get onboardingLoadErrorUnauthorized;

  /// No description provided for @onboardingLoadErrorPermission.
  ///
  /// In en, this message translates to:
  /// **'Your account can\'t view the setup checklist right now. You can still continue to Owner Sessions.'**
  String get onboardingLoadErrorPermission;

  /// No description provided for @onboardingLoadErrorThrottled.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Wait a moment and retry, or continue to Owner Sessions.'**
  String get onboardingLoadErrorThrottled;

  /// No description provided for @onboardingLoadErrorGeneric.
  ///
  /// In en, this message translates to:
  /// **'The checklist couldn\'t load. Try again, or continue to Owner Sessions.'**
  String get onboardingLoadErrorGeneric;

  /// No description provided for @onboardingRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get onboardingRetry;

  /// No description provided for @onboardingCompleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Setup complete'**
  String get onboardingCompleteTitle;

  /// No description provided for @onboardingCompleteMessage.
  ///
  /// In en, this message translates to:
  /// **'All five steps are done. Continue to Owner Sessions to begin.'**
  String get onboardingCompleteMessage;

  /// No description provided for @onboardingCompleteErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t record onboarding completion'**
  String get onboardingCompleteErrorTitle;

  /// No description provided for @onboardingCompleteErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'Check your connection and try again. Onboarding wasn\'t marked complete yet.'**
  String get onboardingCompleteErrorNetwork;

  /// No description provided for @onboardingCompleteErrorService.
  ///
  /// In en, this message translates to:
  /// **'The service couldn\'t record onboarding completion. Try again. Onboarding wasn\'t marked complete yet.'**
  String get onboardingCompleteErrorService;

  /// No description provided for @onboardingCompleteErrorUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Envoy received an unexpected response. Try again. Onboarding wasn\'t marked complete yet.'**
  String get onboardingCompleteErrorUnexpected;

  /// No description provided for @onboardingCompleteErrorUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Your session ended. Sign in again to continue. Onboarding wasn\'t marked complete yet.'**
  String get onboardingCompleteErrorUnauthorized;

  /// No description provided for @onboardingCompleteErrorPermission.
  ///
  /// In en, this message translates to:
  /// **'Your account can\'t record onboarding right now. Try again or contact support.'**
  String get onboardingCompleteErrorPermission;

  /// No description provided for @onboardingCompleteErrorThrottled.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Wait a moment and try again. Onboarding wasn\'t marked complete yet.'**
  String get onboardingCompleteErrorThrottled;

  /// No description provided for @onboardingCompleteErrorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Onboarding completion couldn\'t be recorded. Try again.'**
  String get onboardingCompleteErrorGeneric;

  /// No description provided for @onboardingOfflineTitle.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline'**
  String get onboardingOfflineTitle;

  /// No description provided for @onboardingOfflineMessage.
  ///
  /// In en, this message translates to:
  /// **'Your personal agent explanation stays readable. Changes need a connection.'**
  String get onboardingOfflineMessage;

  /// No description provided for @onboardingOfflineBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Setup steps and Continue to Owner Sessions are unavailable until you reconnect.'**
  String get onboardingOfflineBlockedReason;

  /// No description provided for @onboardingCachedChecklistNote.
  ///
  /// In en, this message translates to:
  /// **'Showing the checklist saved on this device.'**
  String get onboardingCachedChecklistNote;

  /// No description provided for @onboardingChecklistOfflineUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Your setup checklist needs a connection to load.'**
  String get onboardingChecklistOfflineUnavailable;
}

class _OnboardingLocalizationsDelegate
    extends LocalizationsDelegate<OnboardingLocalizations> {
  const _OnboardingLocalizationsDelegate();

  @override
  Future<OnboardingLocalizations> load(Locale locale) {
    return SynchronousFuture<OnboardingLocalizations>(
      lookupOnboardingLocalizations(locale),
    );
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_OnboardingLocalizationsDelegate old) => false;
}

OnboardingLocalizations lookupOnboardingLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return OnboardingLocalizationsEn();
  }

  throw FlutterError(
    'OnboardingLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
