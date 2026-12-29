/// Navigation helpers that prefer the app's `go_router` when present and fall
/// back to the ambient [Navigator] for isolated widget tests.
library;

import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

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
    Navigator.of(
      context,
    ).pushNamedAndRemoveUntil<void>(location, (Route<dynamic> _) => false),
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
