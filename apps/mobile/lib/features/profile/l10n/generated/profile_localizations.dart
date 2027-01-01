import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'profile_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of ProfileLocalizations
/// returned by `ProfileLocalizations.of(context)`.
///
/// Applications need to include `ProfileLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/profile_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: ProfileLocalizations.localizationsDelegates,
///   supportedLocales: ProfileLocalizations.supportedLocales,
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
/// be consistent with the languages listed in the ProfileLocalizations.supportedLocales
/// property.
abstract class ProfileLocalizations {
  ProfileLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static ProfileLocalizations of(BuildContext context) {
    return Localizations.of<ProfileLocalizations>(
      context,
      ProfileLocalizations,
    )!;
  }

  static const LocalizationsDelegate<ProfileLocalizations> delegate =
      _ProfileLocalizationsDelegate();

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

  /// No description provided for @profileTitle.
  ///
  /// In en, this message translates to:
  /// **'Owner profile'**
  String get profileTitle;

  /// No description provided for @profileLead.
  ///
  /// In en, this message translates to:
  /// **'Tell your personal agent when you\'re free, what you prefer, and where your boundaries are.'**
  String get profileLead;

  /// No description provided for @profileLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading your owner profile…'**
  String get profileLoading;

  /// No description provided for @profileLoadErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t load your owner profile'**
  String get profileLoadErrorTitle;

  /// No description provided for @profileRefreshErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t refresh your owner profile'**
  String get profileRefreshErrorTitle;

  /// No description provided for @profileOfflineTitle.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline'**
  String get profileOfflineTitle;

  /// No description provided for @profileOfflineMessage.
  ///
  /// In en, this message translates to:
  /// **'Showing the owner profile saved on this device. Reconnect to save changes.'**
  String get profileOfflineMessage;

  /// No description provided for @profileOfflineNoCacheMessage.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to load and edit your owner profile.'**
  String get profileOfflineNoCacheMessage;

  /// No description provided for @profileOfflineBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Saving your owner profile is unavailable until you reconnect.'**
  String get profileOfflineBlockedReason;

  /// No description provided for @profileIssueNetwork.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t connect to Envoy. Check your connection and try again.'**
  String get profileIssueNetwork;

  /// No description provided for @profileIssueService.
  ///
  /// In en, this message translates to:
  /// **'Envoy is having trouble right now. Try again in a moment.'**
  String get profileIssueService;

  /// No description provided for @profileIssueUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Envoy returned an unexpected response. Try again.'**
  String get profileIssueUnexpected;

  /// No description provided for @profileIssueUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Your session ended. Sign in again to continue.'**
  String get profileIssueUnauthorized;

  /// No description provided for @profileIssuePermission.
  ///
  /// In en, this message translates to:
  /// **'Your account can\'t make that change right now.'**
  String get profileIssuePermission;

  /// No description provided for @profileIssueNotFound.
  ///
  /// In en, this message translates to:
  /// **'That owner profile is no longer available.'**
  String get profileIssueNotFound;

  /// No description provided for @profileIssueConflict.
  ///
  /// In en, this message translates to:
  /// **'That change conflicts with your latest owner profile. Refresh and try again.'**
  String get profileIssueConflict;

  /// Owner profile save or load throttled with a server retry-after delay.
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Try again in {seconds} seconds.'**
  String profileIssueThrottled(int seconds);

  /// No description provided for @profileIssueThrottledNoWait.
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Wait a moment and try again.'**
  String get profileIssueThrottledNoWait;

  /// No description provided for @profileIssueBusy.
  ///
  /// In en, this message translates to:
  /// **'An action is already in progress. Wait for it to finish.'**
  String get profileIssueBusy;

  /// No description provided for @profileIssueOffline.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to save your owner profile.'**
  String get profileIssueOffline;

  /// No description provided for @profileIssueAwaitingRefresh.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your latest owner profile before this can be saved.'**
  String get profileIssueAwaitingRefresh;

  /// No description provided for @profileIssueReconciliationFailed.
  ///
  /// In en, this message translates to:
  /// **'Your latest owner profile couldn\'t be refreshed. Try again before saving.'**
  String get profileIssueReconciliationFailed;

  /// No description provided for @profileIssueAvailabilityTooLong.
  ///
  /// In en, this message translates to:
  /// **'Availability must be 2,000 characters or fewer.'**
  String get profileIssueAvailabilityTooLong;

  /// No description provided for @profileIssuePreferencesTooLong.
  ///
  /// In en, this message translates to:
  /// **'Preferences must be 2,000 characters or fewer.'**
  String get profileIssuePreferencesTooLong;

  /// No description provided for @profileIssueBoundariesTooLong.
  ///
  /// In en, this message translates to:
  /// **'Boundaries must be 2,000 characters or fewer.'**
  String get profileIssueBoundariesTooLong;

  /// No description provided for @profileIssueNotLoaded.
  ///
  /// In en, this message translates to:
  /// **'Reload your owner profile before saving.'**
  String get profileIssueNotLoaded;

  /// No description provided for @profileIssueGeneric.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t complete that. Try again.'**
  String get profileIssueGeneric;

  /// No description provided for @profileAvailabilityLabel.
  ///
  /// In en, this message translates to:
  /// **'Availability'**
  String get profileAvailabilityLabel;

  /// No description provided for @profileAvailabilityHelper.
  ///
  /// In en, this message translates to:
  /// **'When you\'re generally free, and how your personal agent should schedule around it.'**
  String get profileAvailabilityHelper;

  /// No description provided for @profilePreferencesLabel.
  ///
  /// In en, this message translates to:
  /// **'Preferences'**
  String get profilePreferencesLabel;

  /// No description provided for @profilePreferencesHelper.
  ///
  /// In en, this message translates to:
  /// **'How you like plans, messages, and suggestions handled.'**
  String get profilePreferencesHelper;

  /// No description provided for @profileBoundariesLabel.
  ///
  /// In en, this message translates to:
  /// **'Boundaries'**
  String get profileBoundariesLabel;

  /// No description provided for @profileBoundariesHelper.
  ///
  /// In en, this message translates to:
  /// **'What your personal agent should never decide or share on your behalf.'**
  String get profileBoundariesHelper;

  /// No description provided for @profileSaveAction.
  ///
  /// In en, this message translates to:
  /// **'Save profile'**
  String get profileSaveAction;

  /// No description provided for @profileSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving profile…'**
  String get profileSaving;

  /// No description provided for @profileSaved.
  ///
  /// In en, this message translates to:
  /// **'Owner profile saved.'**
  String get profileSaved;

  /// No description provided for @profileSaveErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t save your owner profile'**
  String get profileSaveErrorTitle;

  /// No description provided for @profileEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No profile details yet'**
  String get profileEmptyTitle;

  /// No description provided for @profileEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Availability, preferences, and boundaries shape how your personal agent coordinates. Start with when you\'re available.'**
  String get profileEmptyMessage;

  /// No description provided for @profileEmptyAction.
  ///
  /// In en, this message translates to:
  /// **'Fill in availability'**
  String get profileEmptyAction;

  /// No description provided for @profilePolicyNote.
  ///
  /// In en, this message translates to:
  /// **'Saved details stay available to your personal agent only inside the policy you set.'**
  String get profilePolicyNote;

  /// No description provided for @profilePolicyLink.
  ///
  /// In en, this message translates to:
  /// **'Review policy limits'**
  String get profilePolicyLink;
}

class _ProfileLocalizationsDelegate
    extends LocalizationsDelegate<ProfileLocalizations> {
  const _ProfileLocalizationsDelegate();

  @override
  Future<ProfileLocalizations> load(Locale locale) {
    return SynchronousFuture<ProfileLocalizations>(
      lookupProfileLocalizations(locale),
    );
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_ProfileLocalizationsDelegate old) => false;
}

ProfileLocalizations lookupProfileLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return ProfileLocalizationsEn();
  }

  throw FlutterError(
    'ProfileLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
