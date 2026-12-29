/// Declared in-app deep links that coordinate with the authentication gate
/// (`docs/Envoy/user-flow.md` § Global Flows: Authentication gate; `FEAT-013`).
///
/// A notification link targets the Notifications route and carries the
/// notification identifier to open once the owner is authenticated and the
/// list has loaded. It is a location inside the declared screen inventory, so
/// the router's authentication gate preserves it across Sign In.
library;

import 'app_routes.dart';

abstract final class AppDeepLinks {
  /// Query parameter naming the notification to open on `/notifications`.
  static const String notificationIdParameter = 'notificationId';

  /// Builds the notification deep link for [notificationId].
  static String notification(String notificationId) {
    final String id = notificationId.trim();
    if (id.isEmpty) {
      throw ArgumentError.value(
        notificationId,
        'notificationId',
        'Must not be empty.',
      );
    }
    return Uri(
      path: AppRoutes.notifications,
      queryParameters: <String, String>{notificationIdParameter: id},
    ).toString();
  }

  /// Reads the notification identifier from a `/notifications` deep link, or
  /// returns null when the URI does not carry one.
  static String? notificationIdFrom(Uri uri) {
    if (uri.path != AppRoutes.notifications) {
      return null;
    }
    final String? raw = uri.queryParameters[notificationIdParameter];
    if (raw == null) {
      return null;
    }
    final String id = raw.trim();
    return id.isEmpty ? null : id;
  }
}
