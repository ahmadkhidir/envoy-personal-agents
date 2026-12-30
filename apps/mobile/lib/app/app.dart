import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../theme/theme.dart';
import 'app_localizations.dart';
import 'app_router.dart';
import 'app_shell_controller.dart';
import 'system_ui.dart';

/// Envoy application shell: provider scope, theme, locale, system chrome, and
/// route table.
class EnvoyApp extends StatelessWidget {
  const EnvoyApp({
    super.key,
    this.router,
    this.themeMode = ThemeMode.system,
    this.home,
  });

  /// Optional injected router for tests; otherwise the app reads
  /// [appRouterProvider].
  final GoRouter? router;
  final ThemeMode themeMode;

  /// Optional gated home surface. When omitted, the router's launch surface
  /// remains the root destination.
  final Widget? home;

  @override
  Widget build(BuildContext context) {
    final Widget app = _EnvoyAppScope(
      child: _EnvoyAppView(router: router, themeMode: themeMode, home: home),
    );
    return app;
  }
}

/// Ensures a [ProviderScope] exists, while inheriting an enclosing scope so
/// tests can override providers with deterministic fakes.
class _EnvoyAppScope extends StatelessWidget {
  const _EnvoyAppScope({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    bool hasAncestorScope = true;
    try {
      ProviderScope.containerOf(context, listen: false);
    } on StateError {
      hasAncestorScope = false;
    }
    if (hasAncestorScope) {
      return child;
    }
    return ProviderScope(
      overrides: [
        activeAppShellControllerProvider.overrideWith(
          (Ref ref) => ref.watch(appShellControllerProvider.notifier),
        ),
      ],
      child: child,
    );
  }
}

class _EnvoyAppView extends ConsumerWidget {
  const _EnvoyAppView({
    required this.router,
    required this.themeMode,
    required this.home,
  });

  final GoRouter? router;
  final ThemeMode themeMode;
  final Widget? home;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (home != null) {
      return MaterialApp(
        title: 'Envoy',
        debugShowCheckedModeBanner: false,
        theme: EnvoyTheme.light(),
        darkTheme: EnvoyTheme.dark(),
        themeMode: themeMode,
        supportedLocales: envoySupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: home,
        builder: (BuildContext context, Widget? child) =>
            EnvoySystemUi(child: child ?? const SizedBox.shrink()),
      );
    }
    final GoRouter activeRouter = router ?? ref.watch(appRouterProvider);
    return MaterialApp.router(
      title: 'Envoy',
      debugShowCheckedModeBanner: false,
      theme: EnvoyTheme.light(),
      darkTheme: EnvoyTheme.dark(),
      themeMode: themeMode,
      supportedLocales: envoySupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      routerConfig: activeRouter,
      builder: (BuildContext context, Widget? child) =>
          EnvoySystemUi(child: child ?? const SizedBox.shrink()),
    );
  }
}
