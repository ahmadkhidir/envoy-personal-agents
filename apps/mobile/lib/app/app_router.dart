/// Route table built on `go_router` for the declared routes in
/// `docs/Envoy/screens.md` § Screen Inventory (`AppRoutes`).
///
/// Path matching and path-parameter decoding are owned by `go_router`.
/// Authentication, onboarding, legal re-acceptance, and return-to-destination
/// redirects read the app shell gate (`docs/Envoy/user-flow.md` Authentication,
/// legal re-acceptance, and account recovery gates; `EVT-001`, `EVT-003`,
/// `EVT-016`).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'app_route_table.dart';
import 'app_routes.dart';
import 'app_shell_controller.dart';
import 'app_shell_status.dart';
import 'launch_surface.dart';

/// Builds a screen for a matched route and its decoded path parameters.
typedef AppRouteWidgetBuilder = Widget Function(
  BuildContext context,
  Map<String, String> parameters,
);

/// Public routes available without an authenticated Core session.
const Set<String> publicAppRoutes = <String>{
  AppRoutes.launch,
  AppRoutes.signIn,
  AppRoutes.signUp,
  AppRoutes.recoverAccess,
};

/// Creates the app [GoRouter].
///
/// When [routes] is omitted, the eight Phase 1 screen routes are registered.
/// Feature route wiring may pass [routes] keyed by declared path pattern, for
/// example `/sessions/:id`; `go_router` decodes `:name` parameters into the
/// builder's `parameters` map. The launch surface is always registered at
/// [AppRoutes.launch].
GoRouter createEnvoyRouter({
  required Ref ref,
  Map<String, AppRouteWidgetBuilder>? routes,
  String initialLocation = AppRoutes.launch,
  GlobalKey<NavigatorState>? navigatorKey,
  List<NavigatorObserver> observers = const <NavigatorObserver>[],
}) {
  final Map<String, AppRouteWidgetBuilder> activeRoutes =
      routes ?? buildPhase1Routes();
  final List<RouteBase> goRoutes = <RouteBase>[
    GoRoute(
      path: AppRoutes.launch,
      builder: (BuildContext context, GoRouterState state) =>
          const AppLaunchSurface(),
    ),
    for (final MapEntry<String, AppRouteWidgetBuilder> entry
        in activeRoutes.entries)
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

  final _RouterRefreshBridge refreshBridge = _RouterRefreshBridge();
  ref.listen<int>(appShellControllerProvider, (int? previous, int next) {
    refreshBridge.refresh();
  });
  ref.onDispose(refreshBridge.dispose);

  return GoRouter(
    initialLocation: initialLocation,
    navigatorKey: navigatorKey,
    observers: observers,
    refreshListenable: refreshBridge,
    routes: goRoutes,
    redirect: (BuildContext context, GoRouterState state) =>
        _gateRedirect(ref, state),
    errorBuilder: (BuildContext context, GoRouterState state) =>
        buildRouteErrorView(context, state.uri.toString()),
  );
}

class _RouterRefreshBridge extends ChangeNotifier {
  void refresh() => notifyListeners();
}

String? _launchRedirect(Ref ref) {
  final AppShellController shell = ref.read(
    appShellControllerProvider.notifier,
  );
  if (shell.isInitializing) {
    return null;
  }
  if (!shell.isAuthenticated) {
    return AppRoutes.signIn;
  }
  if (shell.legalReacceptanceRequired) {
    return AppRoutes.settings;
  }
  if (shell.onboardingCompleted == false) {
    return AppRoutes.onboarding;
  }
  if (shell.onboardingCompleted == null &&
      (shell.loadStatus == AppShellLoadStatus.idle ||
          shell.loadStatus == AppShellLoadStatus.loading)) {
    return null;
  }
  return AppRoutes.ownerSessions;
}

String? _gateRedirect(Ref ref, GoRouterState state) {
  final String location = state.matchedLocation.isNotEmpty
      ? state.matchedLocation
      : state.uri.path;
  if (location == AppRoutes.launch) {
    return _launchRedirect(ref);
  }
  final AppShellController shell = ref.read(
    appShellControllerProvider.notifier,
  );
  final bool isPublic = publicAppRoutes.contains(location);

  if (isPublic) {
    return _publicRedirect(shell, state, location);
  }

  final String requested = state.uri.hasQuery ? state.uri.toString() : location;
  final AppGateDecision decision = shell.gateFor(requested);
  if (decision.isLoading) {
    return null;
  }
  if (decision.requiresSignIn) {
    final bool suppressed = shell.takeReturnToRouteSuppression();
    final String? from = suppressed ? null : decision.returnToRoute;
    if (from != null && from.isNotEmpty) {
      return Uri(
        path: AppRoutes.signIn,
        queryParameters: <String, String>{'from': from},
      ).toString();
    }
    return AppRoutes.signIn;
  }
  if (shell.legalReacceptanceRequired && location != AppRoutes.settings) {
    return AppRoutes.settings;
  }
  if (shell.onboardingCompleted == false &&
      location != AppRoutes.onboarding &&
      location != AppRoutes.settings) {
    return AppRoutes.onboarding;
  }
  return null;
}

String? _publicRedirect(
  AppShellController shell,
  GoRouterState state,
  String location,
) {
  if (location == AppRoutes.signIn) {
    final String? from = state.uri.queryParameters['from'];
    if (!shell.isAuthenticated) {
      if (from == null || from.isEmpty) {
        shell.takeReturnToRouteSuppression();
      } else {
        shell.gateFor(from);
      }
      return null;
    }
    if (shell.legalReacceptanceRequired) {
      return AppRoutes.settings;
    }
    if (shell.onboardingCompleted == false) {
      shell.clearReturnToRoute();
      return AppRoutes.onboarding;
    }
    if (shell.onboardingCompleted == null &&
        (shell.loadStatus == AppShellLoadStatus.idle ||
            shell.loadStatus == AppShellLoadStatus.loading)) {
      return null;
    }
    final String? target = from != null && from.isNotEmpty
        ? from
        : shell.consumeReturnToRoute();
    if (target != null && target.isNotEmpty && target != location) {
      shell.clearReturnToRoute();
      return target;
    }
    return null;
  }
  if (location == AppRoutes.signUp && shell.isAuthenticated) {
    if (shell.legalReacceptanceRequired) {
      return AppRoutes.settings;
    }
    if (shell.onboardingCompleted == false) {
      return AppRoutes.onboarding;
    }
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
