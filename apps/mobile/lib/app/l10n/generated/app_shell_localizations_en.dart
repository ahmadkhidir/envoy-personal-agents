// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_shell_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppShellLocalizationsEn extends AppShellLocalizations {
  AppShellLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appShellLaunchMessage =>
      'Your personal agent will be ready in a moment.';

  @override
  String get appShellLaunchSemantics => 'Opening Envoy';

  @override
  String get appShellRouteErrorTitle => 'This destination isn\'t ready yet';

  @override
  String get appShellRouteErrorMessage =>
      'It arrives in a later update. Continue to a screen that is ready now.';

  @override
  String get appShellRouteErrorAction => 'Continue';
}
