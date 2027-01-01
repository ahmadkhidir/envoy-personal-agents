/// App route roles and navigation helpers for the persistent shell and nested
/// screens (`docs/Envoy/screens.md` § Navigation Map; NFR-027).
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../features/safety/l10n/safety_l10n.dart';
import '../l10n/l10n.dart';
import 'app_routes.dart';

/// Screens that live inside the persistent main navigation shell.
const Set<String> shellDestinationRoutes = <String>{
  AppRoutes.ownerSessions,
  AppRoutes.friendConnections,
  AppRoutes.approvals,
  AppRoutes.actionLog,
  AppRoutes.notifications,
  AppRoutes.settings,
  AppRoutes.safetyHelp,
};

/// Localized app bar title for one main-shell destination.
String shellDestinationTitle(BuildContext context, String path) {
  final EnvoyLocalizations l10n = context.l10n;
  return switch (path) {
    AppRoutes.ownerSessions => l10n.navOwnerSessions,
    AppRoutes.friendConnections => l10n.navFriendConnections,
    AppRoutes.approvals => l10n.navApprovals,
    AppRoutes.actionLog => l10n.navActionLog,
    AppRoutes.notifications => l10n.navNotifications,
    AppRoutes.settings => l10n.navSettings,
    AppRoutes.safetyHelp => context.safetyL10n.safetyTitle,
    _ => l10n.navOwnerSessions,
  };
}

/// True when [route] is a nested destination rendered outside the main shell.
bool isNestedAppRoute(String route) {
  final String path = Uri.tryParse(route)?.path ?? route;
  return (path.startsWith('${AppRoutes.ownerSessions}/') &&
          path.length > AppRoutes.ownerSessions.length + 1) ||
      (path.startsWith('/threads/') && path.length > '/threads/'.length) ||
      path == AppRoutes.agentControls ||
      path == AppRoutes.memory ||
      path == AppRoutes.ownerProfile ||
      path == AppRoutes.paymentMethods;
}

/// Logical parent route used when a nested screen has no previous page to pop.
String nestedFallbackRoute(String route) {
  final String path = Uri.tryParse(route)?.path ?? route;
  if (path.startsWith('${AppRoutes.ownerSessions}/')) {
    return AppRoutes.ownerSessions;
  }
  if (path.startsWith('/threads/')) {
    return AppRoutes.friendConnections;
  }
  if (path == AppRoutes.agentControls ||
      path == AppRoutes.memory ||
      path == AppRoutes.ownerProfile ||
      path == AppRoutes.paymentMethods ||
      path == AppRoutes.onboarding) {
    return AppRoutes.settings;
  }
  return AppRoutes.ownerSessions;
}

/// Opens [route]: nested destinations push above the shell; shell/public
/// destinations replace the current route stack.
void openAppRoute(BuildContext context, String route) {
  final GoRouter? router = GoRouter.maybeOf(context);
  if (router == null) {
    return;
  }
  if (isNestedAppRoute(route)) {
    unawaited(router.push(route));
    return;
  }
  router.go(route);
}

/// Pushes [route] above the current page, used for Settings -> Onboarding.
Future<void> pushAppRoute(BuildContext context, String route) async {
  await GoRouter.maybeOf(context)?.push(route);
}

/// Pops when there is a previous page; otherwise navigates to [fallbackRoute].
void navigateBackOrFallback(BuildContext context, String fallbackRoute) {
  final NavigatorState? navigator = Navigator.maybeOf(context);
  if (navigator != null && navigator.canPop()) {
    unawaited(navigator.maybePop());
    return;
  }
  final GoRouter? router = GoRouter.maybeOf(context);
  if (router != null) {
    router.go(fallbackRoute);
  }
}
