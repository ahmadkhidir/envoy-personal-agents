import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'memory_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of MemoryLocalizations
/// returned by `MemoryLocalizations.of(context)`.
///
/// Applications need to include `MemoryLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/memory_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: MemoryLocalizations.localizationsDelegates,
///   supportedLocales: MemoryLocalizations.supportedLocales,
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
/// be consistent with the languages listed in the MemoryLocalizations.supportedLocales
/// property.
abstract class MemoryLocalizations {
  MemoryLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static MemoryLocalizations of(BuildContext context) {
    return Localizations.of<MemoryLocalizations>(context, MemoryLocalizations)!;
  }

  static const LocalizationsDelegate<MemoryLocalizations> delegate =
      _MemoryLocalizationsDelegate();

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

  /// No description provided for @memoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Memory'**
  String get memoryTitle;

  /// No description provided for @memoryListHeading.
  ///
  /// In en, this message translates to:
  /// **'Confirmed memory'**
  String get memoryListHeading;

  /// No description provided for @memoryListDescription.
  ///
  /// In en, this message translates to:
  /// **'Details your personal agent carries into later sessions.'**
  String get memoryListDescription;

  /// No description provided for @memoryLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading confirmed memory…'**
  String get memoryLoading;

  /// No description provided for @memoryLoadErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t load your confirmed memory'**
  String get memoryLoadErrorTitle;

  /// No description provided for @memoryRefreshErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t refresh your confirmed memory'**
  String get memoryRefreshErrorTitle;

  /// No description provided for @memoryOfflineTitle.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline'**
  String get memoryOfflineTitle;

  /// No description provided for @memoryOfflineMessage.
  ///
  /// In en, this message translates to:
  /// **'Showing the confirmed memory saved on this device. Reconnect to add, correct, or delete details.'**
  String get memoryOfflineMessage;

  /// No description provided for @memoryOfflineNoCacheMessage.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to load your confirmed memory.'**
  String get memoryOfflineNoCacheMessage;

  /// No description provided for @memoryOfflineBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Adding, correcting, and deleting details are unavailable until you reconnect.'**
  String get memoryOfflineBlockedReason;

  /// No description provided for @memoryDeleteOfflineReason.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to delete this detail.'**
  String get memoryDeleteOfflineReason;

  /// No description provided for @memoryAddAction.
  ///
  /// In en, this message translates to:
  /// **'Add detail'**
  String get memoryAddAction;

  /// No description provided for @memoryEditAction.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get memoryEditAction;

  /// No description provided for @memoryDeleteAction.
  ///
  /// In en, this message translates to:
  /// **'Delete memory'**
  String get memoryDeleteAction;

  /// No description provided for @memoryEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No confirmed memory yet'**
  String get memoryEmptyTitle;

  /// No description provided for @memoryEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Only details you confirm carry into later sessions. Start an owner session to talk something through.'**
  String get memoryEmptyMessage;

  /// No description provided for @memoryEmptyAction.
  ///
  /// In en, this message translates to:
  /// **'Start an owner session'**
  String get memoryEmptyAction;

  /// Last correction timestamp for one confirmed detail.
  ///
  /// In en, this message translates to:
  /// **'Updated {date}'**
  String memoryUpdatedAt(String date);

  /// No description provided for @memoryEditorNewTitle.
  ///
  /// In en, this message translates to:
  /// **'New detail'**
  String get memoryEditorNewTitle;

  /// No description provided for @memoryEditorEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Correct detail'**
  String get memoryEditorEditTitle;

  /// No description provided for @memoryLabelFieldLabel.
  ///
  /// In en, this message translates to:
  /// **'Label'**
  String get memoryLabelFieldLabel;

  /// No description provided for @memoryLabelFieldHelper.
  ///
  /// In en, this message translates to:
  /// **'A short name for what to remember.'**
  String get memoryLabelFieldHelper;

  /// No description provided for @memoryDetailFieldLabel.
  ///
  /// In en, this message translates to:
  /// **'Detail'**
  String get memoryDetailFieldLabel;

  /// No description provided for @memoryDetailFieldHelper.
  ///
  /// In en, this message translates to:
  /// **'What your personal agent should remember in later sessions.'**
  String get memoryDetailFieldHelper;

  /// No description provided for @memorySaveNewAction.
  ///
  /// In en, this message translates to:
  /// **'Save detail'**
  String get memorySaveNewAction;

  /// No description provided for @memorySaveCorrectionAction.
  ///
  /// In en, this message translates to:
  /// **'Save correction'**
  String get memorySaveCorrectionAction;

  /// No description provided for @memorySavingAction.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get memorySavingAction;

  /// No description provided for @memoryCancelAction.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get memoryCancelAction;

  /// No description provided for @memoryEditorSaveErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t save that detail'**
  String get memoryEditorSaveErrorTitle;

  /// No description provided for @memoryEditorOfflineReason.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to save this detail.'**
  String get memoryEditorOfflineReason;

  /// No description provided for @memoryDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this detail?'**
  String get memoryDeleteTitle;

  /// Delete confirmation naming the selected confirmed detail.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{label}\" from what your personal agent remembers? Later sessions will no longer use it.'**
  String memoryDeleteMessage(String label);

  /// No description provided for @memoryDeleteConsequence.
  ///
  /// In en, this message translates to:
  /// **'The detail stops carrying into later owner sessions.'**
  String get memoryDeleteConsequence;

  /// No description provided for @memoryDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete memory'**
  String get memoryDeleteConfirm;

  /// No description provided for @memoryDeleteErrorMessage.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t delete that detail. It is still active. Try again.'**
  String get memoryDeleteErrorMessage;

  /// No description provided for @memoryFeedbackAdded.
  ///
  /// In en, this message translates to:
  /// **'Detail saved for later sessions.'**
  String get memoryFeedbackAdded;

  /// No description provided for @memoryFeedbackCorrected.
  ///
  /// In en, this message translates to:
  /// **'Detail corrected for later sessions.'**
  String get memoryFeedbackCorrected;

  /// No description provided for @memoryFeedbackDeleted.
  ///
  /// In en, this message translates to:
  /// **'Detail deleted. Later sessions won\'t use it.'**
  String get memoryFeedbackDeleted;

  /// No description provided for @memoryIssueOffline.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to continue.'**
  String get memoryIssueOffline;

  /// No description provided for @memoryIssueAwaitingRefresh.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your latest memory before this can be saved.'**
  String get memoryIssueAwaitingRefresh;

  /// No description provided for @memoryIssueReconciliationFailed.
  ///
  /// In en, this message translates to:
  /// **'Your latest memory couldn\'t be refreshed. Try again before making changes.'**
  String get memoryIssueReconciliationFailed;

  /// No description provided for @memoryIssueNetwork.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t connect to Envoy. Check your connection and try again.'**
  String get memoryIssueNetwork;

  /// No description provided for @memoryIssueService.
  ///
  /// In en, this message translates to:
  /// **'Envoy is having trouble right now. Try again in a moment.'**
  String get memoryIssueService;

  /// No description provided for @memoryIssueUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Envoy returned an unexpected response. Try again.'**
  String get memoryIssueUnexpected;

  /// No description provided for @memoryIssueUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Your session ended. Sign in again to continue.'**
  String get memoryIssueUnauthorized;

  /// No description provided for @memoryIssuePermission.
  ///
  /// In en, this message translates to:
  /// **'Your account can\'t make that change right now.'**
  String get memoryIssuePermission;

  /// No description provided for @memoryIssueNotFound.
  ///
  /// In en, this message translates to:
  /// **'That detail is no longer available.'**
  String get memoryIssueNotFound;

  /// No description provided for @memoryIssueConflict.
  ///
  /// In en, this message translates to:
  /// **'That detail changed in another place. Refresh and try again.'**
  String get memoryIssueConflict;

  /// Throttled memory action with a server-provided retry-after delay.
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Try again in {seconds} seconds.'**
  String memoryIssueThrottled(int seconds);

  /// No description provided for @memoryIssueThrottledNoWait.
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Wait a moment and try again.'**
  String get memoryIssueThrottledNoWait;

  /// No description provided for @memoryIssueValidation.
  ///
  /// In en, this message translates to:
  /// **'Check the label and detail, then try again.'**
  String get memoryIssueValidation;

  /// No description provided for @memoryIssueLabelRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a label for this detail.'**
  String get memoryIssueLabelRequired;

  /// No description provided for @memoryIssueDetailRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter the detail to remember.'**
  String get memoryIssueDetailRequired;

  /// No description provided for @memoryIssueLabelTooLong.
  ///
  /// In en, this message translates to:
  /// **'Label must be 100 characters or fewer.'**
  String get memoryIssueLabelTooLong;

  /// No description provided for @memoryIssueDetailTooLong.
  ///
  /// In en, this message translates to:
  /// **'Detail must be 5000 characters or fewer.'**
  String get memoryIssueDetailTooLong;

  /// No description provided for @memoryIssueBusy.
  ///
  /// In en, this message translates to:
  /// **'An action is already in progress. Wait for it to finish.'**
  String get memoryIssueBusy;

  /// No description provided for @memoryIssueGeneric.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t complete that. Try again.'**
  String get memoryIssueGeneric;
}

class _MemoryLocalizationsDelegate
    extends LocalizationsDelegate<MemoryLocalizations> {
  const _MemoryLocalizationsDelegate();

  @override
  Future<MemoryLocalizations> load(Locale locale) {
    return SynchronousFuture<MemoryLocalizations>(
      lookupMemoryLocalizations(locale),
    );
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_MemoryLocalizationsDelegate old) => false;
}

MemoryLocalizations lookupMemoryLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return MemoryLocalizationsEn();
  }

  throw FlutterError(
    'MemoryLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
