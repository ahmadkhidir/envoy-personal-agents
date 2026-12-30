import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'recover_access_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of RecoverAccessLocalizations
/// returned by `RecoverAccessLocalizations.of(context)`.
///
/// Applications need to include `RecoverAccessLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/recover_access_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: RecoverAccessLocalizations.localizationsDelegates,
///   supportedLocales: RecoverAccessLocalizations.supportedLocales,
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
/// be consistent with the languages listed in the RecoverAccessLocalizations.supportedLocales
/// property.
abstract class RecoverAccessLocalizations {
  RecoverAccessLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static RecoverAccessLocalizations of(BuildContext context) {
    return Localizations.of<RecoverAccessLocalizations>(
      context,
      RecoverAccessLocalizations,
    )!;
  }

  static const LocalizationsDelegate<RecoverAccessLocalizations> delegate =
      _RecoverAccessLocalizationsDelegate();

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

  /// No description provided for @recoverAccessTitle.
  ///
  /// In en, this message translates to:
  /// **'Recover access'**
  String get recoverAccessTitle;

  /// No description provided for @recoverAccessHeading.
  ///
  /// In en, this message translates to:
  /// **'Reset your password'**
  String get recoverAccessHeading;

  /// No description provided for @recoverAccessIntro.
  ///
  /// In en, this message translates to:
  /// **'Enter the email address you use for Envoy. If an account exists for it, we\'ll send a password reset link.'**
  String get recoverAccessIntro;

  /// No description provided for @recoverAccessEmailLabel.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get recoverAccessEmailLabel;

  /// No description provided for @recoverAccessEmailHint.
  ///
  /// In en, this message translates to:
  /// **'you@example.com'**
  String get recoverAccessEmailHint;

  /// No description provided for @recoverAccessEmailRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter your email address.'**
  String get recoverAccessEmailRequired;

  /// No description provided for @recoverAccessEmailInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address.'**
  String get recoverAccessEmailInvalid;

  /// No description provided for @recoverAccessSendAction.
  ///
  /// In en, this message translates to:
  /// **'Send recovery email'**
  String get recoverAccessSendAction;

  /// No description provided for @recoverAccessSending.
  ///
  /// In en, this message translates to:
  /// **'Sending recovery email…'**
  String get recoverAccessSending;

  /// No description provided for @recoverAccessRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get recoverAccessRetry;

  /// No description provided for @recoverAccessSentTitle.
  ///
  /// In en, this message translates to:
  /// **'Check your email'**
  String get recoverAccessSentTitle;

  /// Non-enumerating recovery confirmation naming the submitted email address.
  ///
  /// In en, this message translates to:
  /// **'If an account exists for {email}, a password reset message is on its way. Open it to choose a new password.'**
  String recoverAccessSentMessage(String email);

  /// No description provided for @recoverAccessSentGuidance.
  ///
  /// In en, this message translates to:
  /// **'After you set a new password, complete recovery to sign out your other sessions, then return to Sign In.'**
  String get recoverAccessSentGuidance;

  /// No description provided for @recoverAccessResendAction.
  ///
  /// In en, this message translates to:
  /// **'Resend recovery email'**
  String get recoverAccessResendAction;

  /// No description provided for @recoverAccessResending.
  ///
  /// In en, this message translates to:
  /// **'Resending recovery email…'**
  String get recoverAccessResending;

  /// Remaining resend cooldown shown after a recovery email is sent or throttled.
  ///
  /// In en, this message translates to:
  /// **'{seconds, plural, =1{You can resend in 1 second.} other{You can resend in {seconds} seconds.}}'**
  String recoverAccessResendCooldown(int seconds);

  /// No description provided for @recoverAccessCompleteAction.
  ///
  /// In en, this message translates to:
  /// **'Complete recovery'**
  String get recoverAccessCompleteAction;

  /// No description provided for @recoverAccessCompleting.
  ///
  /// In en, this message translates to:
  /// **'Completing recovery…'**
  String get recoverAccessCompleting;

  /// No description provided for @recoverAccessCompletedFeedback.
  ///
  /// In en, this message translates to:
  /// **'Recovery complete. Your other sessions were signed out. Sign in with your new password.'**
  String get recoverAccessCompletedFeedback;

  /// No description provided for @recoverAccessThrottledTitle.
  ///
  /// In en, this message translates to:
  /// **'Too many requests'**
  String get recoverAccessThrottledTitle;

  /// Retry-after message shown while a recovery action is throttled.
  ///
  /// In en, this message translates to:
  /// **'{seconds, plural, =1{Try again in 1 second.} other{Try again in {seconds} seconds.}}'**
  String recoverAccessThrottledMessage(int seconds);

  /// No description provided for @recoverAccessSendErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t send the recovery email'**
  String get recoverAccessSendErrorTitle;

  /// No description provided for @recoverAccessResendErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t resend the recovery email'**
  String get recoverAccessResendErrorTitle;

  /// No description provided for @recoverAccessCompletionErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t complete recovery'**
  String get recoverAccessCompletionErrorTitle;

  /// No description provided for @recoverAccessErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'Check your internet connection and try again.'**
  String get recoverAccessErrorNetwork;

  /// No description provided for @recoverAccessErrorService.
  ///
  /// In en, this message translates to:
  /// **'The service couldn\'t complete that request. Try again.'**
  String get recoverAccessErrorService;

  /// No description provided for @recoverAccessErrorUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Envoy received an unexpected response. Try again.'**
  String get recoverAccessErrorUnexpected;

  /// No description provided for @recoverAccessErrorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Recovery couldn\'t be completed. Please try again.'**
  String get recoverAccessErrorGeneric;

  /// No description provided for @recoverAccessResendErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'Check your internet connection, then resend. The earlier reset link is no longer valid.'**
  String get recoverAccessResendErrorNetwork;

  /// No description provided for @recoverAccessResendErrorService.
  ///
  /// In en, this message translates to:
  /// **'The service couldn\'t resend the email. Try again. The earlier reset link is no longer valid.'**
  String get recoverAccessResendErrorService;

  /// No description provided for @recoverAccessResendErrorUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Envoy received an unexpected response. Resend the email again. The earlier reset link is no longer valid.'**
  String get recoverAccessResendErrorUnexpected;

  /// No description provided for @recoverAccessResendErrorGeneric.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t resend the email. Try again. The earlier reset link is no longer valid.'**
  String get recoverAccessResendErrorGeneric;

  /// No description provided for @recoverAccessCompletionErrorIdentity.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t confirm that your password reset is finished. Reset your password from the email, then try again.'**
  String get recoverAccessCompletionErrorIdentity;

  /// No description provided for @recoverAccessCompletionErrorService.
  ///
  /// In en, this message translates to:
  /// **'The service couldn\'t revoke your other sessions. Try again.'**
  String get recoverAccessCompletionErrorService;

  /// No description provided for @recoverAccessCompletionErrorUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Envoy received an unexpected response. Try again.'**
  String get recoverAccessCompletionErrorUnexpected;

  /// No description provided for @recoverAccessCompletionErrorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Recovery couldn\'t be completed. Please try again.'**
  String get recoverAccessCompletionErrorGeneric;

  /// No description provided for @recoverAccessOfflineTitle.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline'**
  String get recoverAccessOfflineTitle;

  /// No description provided for @recoverAccessOfflineMessage.
  ///
  /// In en, this message translates to:
  /// **'Recovery needs a connection. Your email stays on this screen.'**
  String get recoverAccessOfflineMessage;

  /// No description provided for @recoverAccessOfflineBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Sending recovery emails and completing recovery are unavailable until you reconnect.'**
  String get recoverAccessOfflineBlockedReason;

  /// No description provided for @recoverAccessSignInNote.
  ///
  /// In en, this message translates to:
  /// **'Remembered your password?'**
  String get recoverAccessSignInNote;

  /// No description provided for @recoverAccessBackToSignIn.
  ///
  /// In en, this message translates to:
  /// **'Back to Sign In'**
  String get recoverAccessBackToSignIn;
}

class _RecoverAccessLocalizationsDelegate
    extends LocalizationsDelegate<RecoverAccessLocalizations> {
  const _RecoverAccessLocalizationsDelegate();

  @override
  Future<RecoverAccessLocalizations> load(Locale locale) {
    return SynchronousFuture<RecoverAccessLocalizations>(
      lookupRecoverAccessLocalizations(locale),
    );
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_RecoverAccessLocalizationsDelegate old) => false;
}

RecoverAccessLocalizations lookupRecoverAccessLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return RecoverAccessLocalizationsEn();
  }

  throw FlutterError(
    'RecoverAccessLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
