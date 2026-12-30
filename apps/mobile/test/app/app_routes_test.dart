import 'package:envoy/app/app.dart';
import 'package:envoy/app/app_deep_links.dart';
import 'package:envoy/app/app_router.dart';
import 'package:envoy/app/app_routes.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'shell_test_harness.dart';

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

  test('route builders produce encoded concrete paths for declared '
      'parameters', () {
    final String sessionPath = AppRoutes.ownerSession('a/b c');
    expect(sessionPath, '/sessions/a%2Fb%20c');
    expect(Uri.parse(sessionPath).pathSegments.last, 'a/b c');

    final String threadPath = AppRoutes.friendThread('thread-7');
    expect(threadPath, '/threads/thread-7');
    expect(Uri.parse(threadPath).pathSegments.last, 'thread-7');
  });

  test('notification deep links build and parse the declared route query '
      '(FEAT-013)', () {
    expect(
      AppDeepLinks.notification('n_1'),
      '/notifications?notificationId=n_1',
    );
    expect(
      AppDeepLinks.notification(' n_2 '),
      '/notifications?notificationId=n_2',
    );
    expect(
      AppDeepLinks.notificationIdFrom(
        Uri.parse(AppDeepLinks.notification('n_1')),
      ),
      'n_1',
    );
    expect(
      AppDeepLinks.notificationIdFrom(
        Uri.parse('/notifications?notificationId=%20%20'),
      ),
      isNull,
    );
    expect(
      AppDeepLinks.notificationIdFrom(
        Uri.parse('/settings?notificationId=n_1'),
      ),
      isNull,
    );
    expect(
      AppDeepLinks.notificationIdFrom(Uri.parse('/notifications')),
      isNull,
    );
    expect(() => AppDeepLinks.notification('   '), throwsArgumentError);
  });

  testWidgets('go_router resolves declared path parameters and decodes '
      'them for the route builder', (WidgetTester tester) async {
    final ShellHarness harness = ShellHarness();
    addTearDown(harness.dispose);
    await harness.initialize();
    await harness.authenticate();
    Map<String, String>? captured;

    final Provider<GoRouter> routerProvider = Provider<GoRouter>((Ref ref) {
      return createEnvoyRouter(
        ref: ref,
        routes: <String, AppRouteWidgetBuilder>{
          AppRoutes.ownerSessionPattern:
              (BuildContext context, Map<String, String> parameters) {
                captured = parameters;
                return Text('session ${parameters['id']}');
              },
        },
      );
    });
    final GoRouter router = harness.container.read(routerProvider);
    addTearDown(router.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: harness.container,
        child: EnvoyApp(router: router),
      ),
    );
    await tester.pumpAndSettle();

    router.go(AppRoutes.ownerSession('a/b c'));
    await tester.pumpAndSettle();

    expect(captured, <String, String>{'id': 'a/b c'});
    expect(find.text('session a/b c'), findsOneWidget);
  });

  testWidgets('auth gate redirects protected routes to Sign In and returns '
      'to the requested destination after authentication', (tester) async {
    final ShellHarness harness = ShellHarness();
    addTearDown(harness.dispose);

    final Provider<GoRouter> routerProvider = Provider<GoRouter>((Ref ref) {
      return createEnvoyRouter(
        ref: ref,
        routes: <String, AppRouteWidgetBuilder>{
          AppRoutes.signIn: (BuildContext context, Map<String, String> _) =>
              const Text('Sign In screen'),
          AppRoutes.settings: (BuildContext context, Map<String, String> _) =>
              const Text('Settings screen'),
        },
      );
    });
    final GoRouter router = harness.container.read(routerProvider);
    addTearDown(router.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: harness.container,
        child: EnvoyApp(router: router),
      ),
    );
    await tester.pumpAndSettle();

    router.go(AppRoutes.settings);
    await tester.pumpAndSettle();
    expect(find.text('Sign In screen'), findsOneWidget);
    expect(harness.controller.returnToRoute, AppRoutes.settings);

    await harness.authenticate();
    router.go('/sign-in?from=%2Fsettings');
    await tester.pumpAndSettle();
    expect(find.text('Settings screen'), findsOneWidget);
  });

  testWidgets('legal re-acceptance gate redirects authenticated routes to '
      'Settings until pending legal documents are accepted', (tester) async {
    final ShellHarness harness = ShellHarness()
      ..legalStatuses = <Map<String, Object?>>[
        legalStatusJson(documentType: 'terms', requiresAcceptance: true),
        legalStatusJson(documentType: 'privacy'),
        legalStatusJson(documentType: 'aiDisclosure'),
      ];
    addTearDown(harness.dispose);
    await harness.initialize();
    await harness.authenticate();

    final Provider<GoRouter> routerProvider = Provider<GoRouter>((Ref ref) {
      return createEnvoyRouter(
        ref: ref,
        routes: <String, AppRouteWidgetBuilder>{
          AppRoutes.friendConnections: (
            BuildContext context,
            Map<String, String> _,
          ) => const Text('Friends screen'),
          AppRoutes.settings: (BuildContext context, Map<String, String> _) =>
              const Text('Settings screen'),
        },
      );
    });
    final GoRouter router = harness.container.read(routerProvider);
    addTearDown(router.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: harness.container,
        child: EnvoyApp(router: router),
      ),
    );
    await tester.pumpAndSettle();

    router.go(AppRoutes.friendConnections);
    await tester.pumpAndSettle();
    expect(find.text('Settings screen'), findsOneWidget);
    expect(find.text('Friends screen'), findsNothing);
  });
}
