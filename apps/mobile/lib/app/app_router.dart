/// Route table built on `go_router` for the declared routes in
/// `docs/Envoy/screens.md` § Screen Inventory (`AppRoutes`).
///
/// Path matching and path-parameter decoding are owned by `go_router`.
/// Authentication, legal re-acceptance, and return-to-destination redirects
/// read the app shell gate (`docs/Envoy/user-flow.md` Authentication and legal
/// re-acceptance gates; `EVT-001`, `EVT-003`).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'app_routes.dart';
import 'app_shell_controller.dart';
import 'launch_surface.dart';

/// Builds a screen for a matched route and its decoded path parameters.
typedef AppRouteWidgetBuilder =
    Widget Function(BuildContext context, Map<String, String> parameters);

/// Public routes available without an authenticated Core session.
const Set<String> publicAppRoutes = <String>{
  AppRoutes.launch,
  AppRoutes.signIn,
  AppRoutes.signUp,
  AppRoutes.recoverAccess,
};

/// Creates the app [GoRouter].
///
/// Feature route wiring supplies [routes] keyed by declared path pattern, for
/// example `/sessions/:id`; `go_router` decodes `:name` parameters into the
/// builder's `parameters` map. The launch surface is always registered at
/// [AppRoutes.launch].
GoRouter createEnvoyRouter({
  required Ref ref,
  Map<String, AppRouteWidgetBuilder> routes =
      const <String, AppRouteWidgetBuilder>{},
  String initialLocation = AppRoutes.launch,
  GlobalKey<NavigatorState>? navigatorKey,
  List<NavigatorObserver> observers = const <NavigatorObserver>[],
}) {
  final List<RouteBase> goRoutes = <RouteBase>[
    GoRoute(
      path: AppRoutes.launch,
      builder: (BuildContext context, GoRouterState state) =>
          const AppLaunchSurface(),
    ),
    for (final MapEntry<String, AppRouteWidgetBuilder> entry in routes.entries)
      if (entry.key != AppRoutes.launch)
        GoRoute(
          path: entry.key,
          builder: (BuildContext context, GoRouterState state) {
            return entry.value(
              context,
              Map<String, String>.unmodifiable(state.pathParameters),
            );
          },
        ),
  ];

  return GoRouter(
    initialLocation: initialLocation,
    navigatorKey: navigatorKey,
    observers: observers,
    routes: goRoutes,
    redirect: (BuildContext context, GoRouterState state) =>
        _gateRedirect(ref, state),
  );
}

String? _gateRedirect(Ref ref, GoRouterState state) {
  final String location = state.matchedLocation.isNotEmpty
      ? state.matchedLocation
      : state.uri.path;
  if (location == AppRoutes.launch) {
    return null;
  }
  final AppShellController shell = ref.read(
    appShellControllerProvider.notifier,
  );
  final bool isPublic = publicAppRoutes.contains(location);

  if (isPublic) {
    final String? from = state.uri.queryParameters['from'];
    if (location == AppRoutes.signIn &&
        !shell.isAuthenticated &&
        from != null &&
        from.isNotEmpty) {
      shell.gateFor(from);
    }
    if (shell.isAuthenticated) {
      return shell.consumeReturnToRoute() ??
          (from != null && from.isNotEmpty
              ? from
              : AppRoutes.ownerSessions);
    }
    return null;
  }

  final String requested = state.uri.hasQuery
      ? state.uri.toString()
      : location;
  final AppGateDecision decision = shell.gateFor(requested);
  if (decision.isLoading) {
    return null;
  }
  if (decision.requiresSignIn) {
    final String from = decision.returnToRoute ?? requested;
    return Uri(
      path: AppRoutes.signIn,
      queryParameters: <String, String>{'from': from},
    ).toString();
  }
  if (shell.legalReacceptanceRequired && location != AppRoutes.settings) {
    return AppRoutes.settings;
  }
  return null;
}

/// Application router provided through Riverpod so tests override shell
/// providers with deterministic fakes.
final appRouterProvider = Provider<GoRouter>((ref) {
  final GoRouter router = createEnvoyRouter(ref: ref);
  ref.onDispose(router.dispose);
  return router;
});
