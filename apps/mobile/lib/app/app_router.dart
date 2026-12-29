import 'package:material_ui/material_ui.dart';

import 'app_routes.dart';
import 'launch_surface.dart';

/// Builds a screen for a matched route and its decoded path parameters.
typedef AppRouteWidgetBuilder = Widget Function(
  BuildContext context,
  Map<String, String> parameters,
);

/// Resolves named routes against the declared path patterns.
///
/// Feature phases add their screen builders to [routes]; the launch surface is
/// the only root destination until the authentication gate lands.
class AppRouter {
  const AppRouter({this.routes = const <String, AppRouteWidgetBuilder>{}});

  /// Route pattern to screen builder, for example `/sessions/:id`.
  final Map<String, AppRouteWidgetBuilder> routes;

  Route<dynamic>? onGenerateRoute(RouteSettings settings) {
    final name = settings.name ?? AppRoutes.launch;
    if (name == AppRoutes.launch) {
      return MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => const AppLaunchSurface(),
      );
    }
    for (final entry in routes.entries) {
      final parameters = matchRoute(entry.key, name);
      if (parameters != null) {
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (context) => entry.value(context, parameters),
        );
      }
    }
    return null;
  }

  /// Matches [path] against a route [pattern] with `:name` segments.
  ///
  /// Returns decoded path parameters on a match, or null otherwise.
  static Map<String, String>? matchRoute(String pattern, String path) {
    if (!pattern.contains(':')) {
      return pattern == path ? const <String, String>{} : null;
    }
    final names = <String>[];
    final buffer = StringBuffer('^');
    var lastIndex = 0;
    for (final match in RegExp(
      r':([A-Za-z_][A-Za-z0-9_]*)',
    ).allMatches(pattern)) {
      buffer
        ..write(RegExp.escape(pattern.substring(lastIndex, match.start)))
        ..write('([^/]+)');
      names.add(match.group(1)!);
      lastIndex = match.end;
    }
    buffer
      ..write(RegExp.escape(pattern.substring(lastIndex)))
      ..write(r'$');
    final match = RegExp(buffer.toString()).firstMatch(path);
    if (match == null) {
      return null;
    }
    try {
      return <String, String>{
        for (var index = 0; index < names.length; index++)
          names[index]: Uri.decodeComponent(match.group(index + 1)!),
      };
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    }
  }
}
