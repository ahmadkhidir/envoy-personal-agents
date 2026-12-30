import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_shell_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppShellLocalizations
/// returned by `AppShellLocalizations.of(context)`.
///
/// Applications need to include `AppShellLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_shell_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppShellLocalizations.localizationsDelegates,
///   supportedLocales: AppShellLocalizations.supportedLocales,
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
/// be consistent with the languages listed in the AppShellLocalizations.supportedLocales
/// property.
abstract class AppShellLocalizations {
  AppShellLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppShellLocalizations of(BuildContext context) {
    return Localizations.of<AppShellLocalizations>(
      context,
      AppShellLocalizations,
    )!;
  }

  static const LocalizationsDelegate<AppShellLocalizations> delegate =
      _AppShellLocalizationsDelegate();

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

  /// Short status line on the launch surface while app session state loads.
  ///
  /// In en, this message translates to:
  /// **'Your personal agent will be ready in a moment.'**
  String get appShellLaunchMessage;

  /// Screen-reader announcement while the launch surface is shown.
  ///
  /// In en, this message translates to:
  /// **'Opening Envoy'**
  String get appShellLaunchSemantics;

  /// Title for the router error view shown for later-phase destinations and unknown routes.
  ///
  /// In en, this message translates to:
  /// **'This destination isn\'t ready yet'**
  String get appShellRouteErrorTitle;

  /// Explanation on the router error view; the primary action returns to an available Phase 1 screen.
  ///
  /// In en, this message translates to:
  /// **'It arrives in a later update. Continue to a screen that is ready now.'**
  String get appShellRouteErrorMessage;

  /// Action on the router error view that returns the owner to an available Phase 1 screen.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get appShellRouteErrorAction;
}

class _AppShellLocalizationsDelegate
    extends LocalizationsDelegate<AppShellLocalizations> {
  const _AppShellLocalizationsDelegate();

  @override
  Future<AppShellLocalizations> load(Locale locale) {
    return SynchronousFuture<AppShellLocalizations>(
      lookupAppShellLocalizations(locale),
    );
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppShellLocalizationsDelegate old) => false;
}

AppShellLocalizations lookupAppShellLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppShellLocalizationsEn();
  }

  throw FlutterError(
    'AppShellLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
