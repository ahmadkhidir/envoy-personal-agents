import 'package:envoy/l10n/l10n.dart';
import 'package:envoy/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Wraps a shared widget with the Envoy theme, shared localizations, and
/// optional text scaling and reduced motion for deterministic widget tests.
Widget wrapEnvoyWidget(
  Widget child, {
  ThemeMode themeMode = ThemeMode.light,
  double textScale = 1.0,
  bool disableAnimations = false,
  Locale locale = const Locale('en'),
  bool withScaffold = true,
}) {
  return MaterialApp(
    theme: EnvoyTheme.light(),
    darkTheme: EnvoyTheme.dark(),
    themeMode: themeMode,
    locale: locale,
    supportedLocales: envoySupportedLocales,
    localizationsDelegates: envoyLocalizationsDelegates,
    builder: (BuildContext context, Widget? inner) {
      return MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: disableAnimations,
        ),
        child: inner ?? const SizedBox.shrink(),
      );
    },
    home: withScaffold ? Scaffold(body: child) : child,
  );
}
