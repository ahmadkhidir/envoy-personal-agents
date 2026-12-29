import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';
import 'app_router.dart';
import 'system_ui.dart';

/// Envoy application shell: theme, locale, system chrome, and route table.
class EnvoyApp extends StatelessWidget {
  const EnvoyApp({
    super.key,
    this.router = const AppRouter(),
    this.themeMode = ThemeMode.system,
  });

  final AppRouter router;
  final ThemeMode themeMode;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Envoy',
      debugShowCheckedModeBanner: false,
      theme: EnvoyTheme.light(),
      darkTheme: EnvoyTheme.dark(),
      themeMode: themeMode,
      supportedLocales: const <Locale>[Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      onGenerateRoute: router.onGenerateRoute,
      builder: (context, child) =>
          EnvoySystemUi(child: child ?? const SizedBox.shrink()),
    );
  }
}
