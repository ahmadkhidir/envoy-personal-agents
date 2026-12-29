import 'package:envoy/app/app_router.dart';
import 'package:envoy/app/app_routes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('route catalog declares every screen route from screens.md', () {
    expect(AppRoutes.declaredScreenRoutes, <String>[
      '/sign-in',
      '/sessions',
      '/sessions/:id',
      '/friends',
      '/threads/:id',
      '/agent-controls',
      '/memory',
      '/approvals',
      '/action-log',
      '/sign-up',
      '/onboarding',
      '/notifications',
      '/settings',
      '/profile',
      '/payments',
      '/safety',
      '/recover-access',
    ]);
    expect(AppRoutes.declaredScreenRoutes, hasLength(17));
  });

  test('route builders match their declared patterns and encode segments', () {
    final sessionPath = AppRoutes.ownerSession('a/b c');
    expect(sessionPath, '/sessions/a%2Fb%20c');
    expect(
      AppRouter.matchRoute(AppRoutes.ownerSessionPattern, sessionPath),
      <String, String>{'id': 'a/b c'},
    );

    final threadPath = AppRoutes.friendThread('thread-7');
    expect(threadPath, '/threads/thread-7');
    expect(
      AppRouter.matchRoute(AppRoutes.friendThreadPattern, threadPath),
      <String, String>{'id': 'thread-7'},
    );
  });

  test(
    'route matching is exact for static paths and rejects malformed paths',
    () {
      expect(
        AppRouter.matchRoute(AppRoutes.ownerSessions, AppRoutes.ownerSessions),
        isEmpty,
      );
      expect(
        AppRouter.matchRoute(AppRoutes.ownerSessions, '/sessions/abc'),
        isNull,
      );
      expect(
        AppRouter.matchRoute(AppRoutes.ownerSessionPattern, '/sessions/'),
        isNull,
      );
      expect(
        AppRouter.matchRoute(AppRoutes.friendThreadPattern, '/threads/%ZZ'),
        isNull,
      );
      expect(AppRouter.matchRoute(AppRoutes.signIn, '/missing'), isNull);
    },
  );
}
