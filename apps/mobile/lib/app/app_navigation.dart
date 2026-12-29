/// Navigation helpers that prefer the app's `go_router` when present and fall
/// back to the ambient [Navigator] for isolated widget tests.
library;

import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Whether the current route can be dismissed back to the previous location.
bool appCanPop(BuildContext context) {
  final GoRouter? router = GoRouter.maybeOf(context);
  if (router != null) {
    return router.canPop();
  }
  return Navigator.of(context).canPop();
}

/// Shows a concise owner feedback message with the shared theme treatment.
void showAppFeedback(BuildContext context, String message) {
  if (message.isEmpty) {
    return;
  }
  final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) {
    return;
  }
  final colors = context.colors;
  final spacing = context.spacing;
  final radii = context.radii;
  final typography = context.typography;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colors.neutral900,
        margin: EdgeInsets.all(spacing.space4),
        shape: RoundedRectangleBorder(borderRadius: radii.md),
        content: Text(
          message,
          style: typography.body.copyWith(color: colors.neutral100),
        ),
      ),
    );
}

Future<T?> appPush<T extends Object?>(
  BuildContext context,
  String location, {
  Object? extra,
}) {
  final GoRouter? router = GoRouter.maybeOf(context);
  if (router != null) {
    return router.push<T>(location, extra: extra);
  }
  return Navigator.of(context).pushNamed<T>(location, arguments: extra);
}

void appGo(BuildContext context, String location, {Object? extra}) {
  final GoRouter? router = GoRouter.maybeOf(context);
  if (router != null) {
    router.go(location, extra: extra);
    return;
  }
  unawaited(
    Navigator.of(context)
        .pushNamedAndRemoveUntil<void>(location, (Route<dynamic> _) => false),
  );
}

void appPop<T extends Object?>(BuildContext context, [T? result]) {
  final GoRouter? router = GoRouter.maybeOf(context);
  if (router != null && router.canPop()) {
    router.pop<T>(result);
    return;
  }
  final NavigatorState navigator = Navigator.of(context);
  if (navigator.canPop()) {
    navigator.pop<T>(result);
  }
}
