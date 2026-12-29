import 'package:envoy/app/app.dart';
import 'package:envoy/app/app_deep_links.dart';
import 'package:envoy/app/app_route_error.dart';
import 'package:envoy/app/app_route_table.dart';
import 'package:envoy/app/app_router.dart';
import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/auth/auth.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/features/auth/recover_access/recover_access.dart';
import 'package:envoy/features/auth/sign_in/sign_in.dart';
import 'package:envoy/features/auth/sign_up/sign_up.dart';
import 'package:envoy/features/friends/connections/friends_connections.dart';
import 'package:envoy/features/notifications/notifications.dart';
import 'package:envoy/features/onboarding/onboarding.dart';
import 'package:envoy/features/safety/safety.dart';
import 'package:envoy/features/settings/settings.dart';
import 'package:envoy/widgets/envoy_app_navigation_shell.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' hide Notification;

import '../core/network/fake_core_transport.dart';
import 'shell_test_harness.dart';

Future<GoRouter> _pumpApp(WidgetTester tester, ShellHarness harness) async {
  final GoRouter router = harness.container.read(appRouterProvider);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: harness.container,
      child: EnvoyApp(router: router, themeMode: ThemeMode.light),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.pump();
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _pumpAsyncFrames(WidgetTester tester) async {
  for (var index = 0; index < 6; index++) {
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

List<Map<String, Object?>> _legalDocuments() {
  return <Map<String, Object?>>[
    legalDocumentJson(id: 'doc_terms', documentType: 'terms'),
    legalDocumentJson(id: 'doc_privacy', documentType: 'privacy'),
    legalDocumentJson(id: 'doc_aiDisclosure', documentType: 'aiDisclosure'),
  ];
}

Map<String, Object?> _signUpSuccessJson() {
  return <String, Object?>{
    'account': accountJson(onboardingCompletedAt: null),
    'personalAgent': personalAgentJson(),
    'legalAcceptances': <Map<String, Object?>>[
      legalAcceptanceJson(documentType: 'terms'),
      legalAcceptanceJson(id: 'la_2', documentType: 'privacy'),
      legalAcceptanceJson(id: 'la_3', documentType: 'aiDisclosure'),
    ],
    'accessToken': 'access-1',
    'refreshToken': 'refresh-1',
    'expiresAt': '2026-12-30T09:00:00.000Z',
    'session': sessionJson(),
  };
}

Map<String, Object?> _friendInvitationNotification({bool read = false}) {
  return <String, Object?>{
    'id': 'n_1',
    'accountId': 'acc_1',
    'kind': 'friendInvitation',
    'summary': 'Maya invited you to connect.',
    'actingPersonalAgentId': 'pa_1',
    'friendshipId': 'fr_1',
    if (read) 'readAt': '2026-12-29T10:00:00.000Z',
    'createdAt': '2026-12-29T09:30:00.000Z',
  };
}

void main() {
  test('route table registers exactly the eight Phase 1 screen routes and '
      'no future-phase placeholder screens', () {
    final Map<String, Phase1RouteBuilder> routes = buildPhase1Routes();
    expect(routes.keys.toSet(), <String>{
      AppRoutes.signIn,
      AppRoutes.signUp,
      AppRoutes.recoverAccess,
      AppRoutes.onboarding,
      AppRoutes.friendConnections,
      AppRoutes.notifications,
      AppRoutes.settings,
      AppRoutes.safetyHelp,
    });
    final List<String> futureRoutes = AppRoutes.declaredScreenRoutes
        .where((String route) => !routes.containsKey(route))
        .toList();
    expect(futureRoutes, <String>[
      AppRoutes.ownerSessions,
      AppRoutes.ownerSessionPattern,
      AppRoutes.friendThreadPattern,
      AppRoutes.agentControls,
      AppRoutes.memory,
      AppRoutes.approvals,
      AppRoutes.actionLog,
      AppRoutes.ownerProfile,
      AppRoutes.paymentMethods,
    ]);
  });

  testWidgets(
    'every Phase 1 route resolves to its screen under the auth gate',
    (WidgetTester tester) async {
      final Map<String, Type> screens = <String, Type>{
        AppRoutes.signIn: SignInScreen,
        AppRoutes.signUp: SignUpScreen,
        AppRoutes.recoverAccess: RecoverAccessScreen,
        AppRoutes.onboarding: OnboardingScreen,
        AppRoutes.friendConnections: FriendConnectionsScreen,
        AppRoutes.notifications: NotificationsScreen,
        AppRoutes.settings: SettingsScreen,
        AppRoutes.safetyHelp: SafetyHelpScreen,
      };
      for (final MapEntry<String, Type> entry in screens.entries) {
        final ShellHarness harness = ShellHarness();
        await harness.initialize();
        await harness.authenticate();
        final GoRouter router = await _pumpApp(tester, harness);
        router.go(entry.key);
        await tester.pumpAndSettle();
        expect(
          find.byType(entry.value),
          findsOneWidget,
          reason: '${entry.key} should render ${entry.value}',
        );
        expect(tester.takeException(), isNull, reason: entry.key);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        await harness.dispose();
      }
    },
  );

  testWidgets('unregistered future-phase routes show the router error '
      'boundary instead of a placeholder screen', (WidgetTester tester) async {
    final ShellHarness harness = ShellHarness();
    addTearDown(harness.dispose);
    await harness.initialize();
    await harness.authenticate();
    final GoRouter router = await _pumpApp(tester, harness);

    router.go(AppRoutes.approvals);
    await tester.pumpAndSettle();

    expect(find.byType(AppRouteErrorView), findsOneWidget);
  });

  testWidgets('a protected deep link redirects to Sign In, preserves the '
      'destination, and returns after authentication', (
    WidgetTester tester,
  ) async {
    final ShellHarness harness = ShellHarness();
    addTearDown(harness.dispose);
    await harness.initialize();
    final GoRouter router = await _pumpApp(tester, harness);

    router.go(AppRoutes.settings);
    await tester.pumpAndSettle();

    expect(find.byType(SignInScreen), findsOneWidget);
    expect(harness.controller.returnToRoute, AppRoutes.settings);
    expect(find.textContaining("We'll take you there"), findsOneWidget);
    expect(find.textContaining('Settings'), findsWidgets);

    await harness.authenticate();
    await tester.pumpAndSettle();

    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.settings);
  });

  testWidgets('notification deep link marks the notification read after '
      'authentication and opens its source, and back returns to the list', (
    WidgetTester tester,
  ) async {
    final ShellHarness harness = ShellHarness()
      ..notificationItemsOverride = <Map<String, Object?>>[
        _friendInvitationNotification(),
      ]
      ..unreadCount = 1;
    addTearDown(harness.dispose);
    harness.extraHandler = (CoreHttpRequest request, int index) async {
      if (request.method == CoreHttpMethod.put &&
          request.uri.path == '/notifications/n_1/read') {
        return jsonResponse(200, _friendInvitationNotification(read: true));
      }
      return null;
    };
    await harness.initialize();
    final GoRouter router = await _pumpApp(tester, harness);

    router.go(AppDeepLinks.notification('n_1'));
    await tester.pumpAndSettle();

    expect(find.byType(SignInScreen), findsOneWidget);
    expect(harness.controller.returnToRoute, AppDeepLinks.notification('n_1'));
    expect(find.textContaining('Notifications'), findsWidgets);
    expect(
      harness.transport.requests.where(
        (CoreHttpRequest request) => request.uri.path.endsWith('/read'),
      ),
      isEmpty,
    );

    await harness.authenticate();
    await _pumpAsyncFrames(tester);

    expect(
      harness.transport.requests.where(
        (CoreHttpRequest request) =>
            request.method == CoreHttpMethod.put &&
            request.uri.path == '/notifications/n_1/read',
      ),
      hasLength(1),
    );
    expect(find.byType(FriendConnectionsScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.friendConnections);
    expect(harness.controller.unreadNotificationsCount, 0);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(NotificationsScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.notifications);
  });

  testWidgets('Sign In hands off to Sign Up and Recover Access, and both back '
      'actions return to Sign In', (WidgetTester tester) async {
    final ShellHarness harness = ShellHarness();
    addTearDown(harness.dispose);
    await harness.initialize();
    final GoRouter router = await _pumpApp(tester, harness);

    expect(find.byType(SignInScreen), findsOneWidget);

    await _tapVisible(tester, find.text('Create account'));
    expect(find.byType(SignUpScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.signUp);

    await _tapVisible(
      tester,
      find.byKey(const ValueKey<String>('sign-up-back-to-sign-in')),
    );
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.signIn);

    await _tapVisible(tester, find.text('Forgot access?'));
    expect(find.byType(RecoverAccessScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.recoverAccess);

    await _tapVisible(
      tester,
      find.byKey(const ValueKey<String>('recover-access-back')),
    );
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.signIn);
  });

  testWidgets('Recover Access completion returns to Sign In with feedback', (
    WidgetTester tester,
  ) async {
    final ShellHarness harness = ShellHarness();
    addTearDown(harness.dispose);
    harness.extraHandler = (CoreHttpRequest request, int index) async {
      if (request.method == CoreHttpMethod.post &&
          request.uri.path == '/auth/recovery/complete') {
        return CoreHttpResponse(statusCode: 204);
      }
      return null;
    };
    await harness.initialize();
    final GoRouter router = await _pumpApp(tester, harness);

    await _tapVisible(tester, find.text('Forgot access?'));
    expect(find.byType(RecoverAccessScreen), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey<String>('recover-access-email')),
      'maya@example.com',
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey<String>('recover-access-send')),
    );
    expect(find.text('Check your email'), findsOneWidget);

    harness.auth.setIdentity(
      const AuthIdentity(
        email: 'maya@example.com',
        emailVerified: true,
        displayName: 'Maya',
      ),
    );
    await _pumpAsyncFrames(tester);

    expect(find.byType(SignInScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.signIn);
    expect(
      harness.transport.requests.where(
        (CoreHttpRequest request) =>
            request.uri.path == '/auth/recovery/complete',
      ),
      hasLength(1),
    );
    expect(find.textContaining('Access restored'), findsOneWidget);
  });

  testWidgets('Sign Up hands off to Onboarding, and Onboarding completion '
      'records completion and exits to Owner Sessions', (
    WidgetTester tester,
  ) async {
    final ShellHarness harness = ShellHarness()..onboardingCompletedAt = null;
    addTearDown(harness.dispose);
    harness.extraHandler = (CoreHttpRequest request, int index) async {
      if (request.method == CoreHttpMethod.get &&
          request.uri.path == '/legal-documents') {
        return jsonResponse(200, <String, Object?>{'items': _legalDocuments()});
      }
      if (request.method == CoreHttpMethod.post &&
          request.uri.path == '/auth/sign-up') {
        return jsonResponse(201, _signUpSuccessJson());
      }
      if (request.method == CoreHttpMethod.post &&
          request.uri.path == '/account/onboarding') {
        harness.onboardingCompletedAt = '2026-12-29T10:00:00.000Z';
        return jsonResponse(
          200,
          accountJson(onboardingCompletedAt: '2026-12-29T10:00:00.000Z'),
        );
      }
      return null;
    };
    await harness.initialize();
    final GoRouter router = await _pumpApp(tester, harness);

    await _tapVisible(tester, find.text('Create account'));
    expect(find.byType(SignUpScreen), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey<String>('sign-up-email')),
      'maya@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('sign-up-password')),
      'correct horse battery staple',
    );
    await tester.pump();
    await _tapVisible(tester, find.text('Send verification email'));

    harness.auth.markEmailVerified();
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey<String>('sign-up-display-name')),
      'Maya',
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey<String>('sign-up-age-confirmed')),
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey<String>('sign-up-legal-terms')),
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey<String>('sign-up-legal-privacy')),
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey<String>('sign-up-legal-aiDisclosure')),
    );
    await _tapVisible(
      tester,
      find.widgetWithText(FilledButton, 'Create account'),
    );
    await _pumpAsyncFrames(tester);

    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.onboarding);

    await _tapVisible(
      tester,
      find.byKey(const ValueKey<String>('onboarding-continue')),
    );
    await _pumpAsyncFrames(tester);

    expect(harness.controller.onboardingCompleted, isTrue);
    expect(find.byType(AppRouteErrorView), findsOneWidget);
  });

  testWidgets(
    'enabling push then signing out from Settings passes the active device '
    'registration id to DELETE /auth/session and clears it',
    (WidgetTester tester) async {
      final ShellHarness harness = ShellHarness();
      addTearDown(harness.dispose);
      Map<String, Object?>? deviceBody;
      Map<String, Object?>? signOutBody;
      bool registrationActive = false;
      harness.extraHandler = (CoreHttpRequest request, int index) async {
        final String path = request.uri.path;
        if (request.method == CoreHttpMethod.post && path == '/devices') {
          deviceBody = jsonBodyOf(request);
          registrationActive = true;
          return jsonResponse(201, <String, Object?>{
            'id': 'dr_1',
            'accountId': 'acc_1',
            'platform': 'ios',
            'status': 'active',
            'createdAt': '2026-12-29T09:00:00.000Z',
            'updatedAt': '2026-12-29T09:00:00.000Z',
          });
        }
        if (request.method == CoreHttpMethod.get && path == '/account') {
          return jsonResponse(200, accountJson(mfaEnabled: false));
        }
        if (request.method == CoreHttpMethod.get &&
            path == '/account/sessions') {
          return jsonResponse(200, <String, Object?>{
            'items': <Map<String, Object?>>[sessionJson()],
          });
        }
        if (request.method == CoreHttpMethod.get &&
            path == '/account/privacy-requests') {
          return jsonResponse(200, <String, Object?>{
            'items': <Map<String, Object?>>[],
          });
        }
        if (request.method == CoreHttpMethod.delete &&
            path == '/auth/session') {
          signOutBody = request.body == null ? null : jsonBodyOf(request);
          if (signOutBody?['deviceRegistrationId'] == 'dr_1') {
            registrationActive = false;
          }
          return CoreHttpResponse(statusCode: 204);
        }
        return null;
      };
      await harness.initialize();
      await harness.authenticate();
      final GoRouter router = await _pumpApp(tester, harness);

      router.go(AppRoutes.notifications);
      await tester.pumpAndSettle();
      expect(find.byType(NotificationsScreen), findsOneWidget);

      final Finder enablePush = find.byKey(
        const ValueKey<String>('notifications-enable-push'),
        skipOffstage: false,
      );
      await _tapVisible(tester, enablePush);
      await _pumpAsyncFrames(tester);
      expect(deviceBody?['pushToken'], 'fcm-token-1');
      expect(deviceBody?['platform'], isNotNull);
      expect(
        harness.container.read(activeDeviceRegistrationProvider)?.id,
        'dr_1',
      );

      router.go(AppRoutes.settings);
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);

      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('settings-sign-out')),
      );
      await _pumpAsyncFrames(tester);

      expect(signOutBody, <String, Object?>{'deviceRegistrationId': 'dr_1'});
      expect(registrationActive, isFalse);
      expect(
        harness.container.read(activeDeviceRegistrationProvider),
        isNull,
      );
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(router.state.uri.path, AppRoutes.signIn);
    },
  );

  testWidgets('Settings sign-out clears the return route and lands on Sign In '
      'without a re-authentication notice', (WidgetTester tester) async {
    final ShellHarness harness = ShellHarness();
    addTearDown(harness.dispose);
    harness.extraHandler = (CoreHttpRequest request, int index) async {
      final String path = request.uri.path;
      if (request.method == CoreHttpMethod.get && path == '/account') {
        return jsonResponse(200, accountJson(mfaEnabled: false));
      }
      if (request.method == CoreHttpMethod.get && path == '/account/sessions') {
        return jsonResponse(200, <String, Object?>{
          'items': <Map<String, Object?>>[sessionJson()],
        });
      }
      if (request.method == CoreHttpMethod.get &&
          path == '/account/privacy-requests') {
        return jsonResponse(200, <String, Object?>{
          'items': <Map<String, Object?>>[],
        });
      }
      if (request.method == CoreHttpMethod.delete && path == '/auth/session') {
        return CoreHttpResponse(statusCode: 204);
      }
      return null;
    };
    await harness.initialize();
    await harness.authenticate();
    final GoRouter router = await _pumpApp(tester, harness);

    router.go(AppRoutes.settings);
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);

    final SettingsController settings = harness.container.read(
      settingsControllerProvider.notifier,
    );
    await settings.signOut();
    await _pumpAsyncFrames(tester);

    expect(find.byType(SignInScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.signIn);
    expect(router.canPop(), isFalse);
    expect(harness.controller.returnToRoute, isNull);
    expect(find.textContaining("We'll take you there"), findsNothing);
  });

  testWidgets('legal re-acceptance gate redirects authenticated routes to '
      'Settings and lifts after Settings saves acceptance', (
    WidgetTester tester,
  ) async {
    final ShellHarness harness = ShellHarness()
      ..legalStatuses = <Map<String, Object?>>[
        legalStatusJson(
          documentType: 'terms',
          requiresAcceptance: true,
          acceptedVersion: '1.0',
          currentVersion: '2.0',
        ),
        legalStatusJson(documentType: 'privacy'),
        legalStatusJson(documentType: 'aiDisclosure'),
      ];
    addTearDown(harness.dispose);
    harness.extraHandler = (CoreHttpRequest request, int index) async {
      final String path = request.uri.path;
      if (request.method == CoreHttpMethod.get && path == '/account') {
        return jsonResponse(200, accountJson(mfaEnabled: false));
      }
      if (request.method == CoreHttpMethod.get && path == '/account/sessions') {
        return jsonResponse(200, <String, Object?>{
          'items': <Map<String, Object?>>[sessionJson()],
        });
      }
      if (request.method == CoreHttpMethod.get &&
          path == '/account/privacy-requests') {
        return jsonResponse(200, <String, Object?>{
          'items': <Map<String, Object?>>[],
        });
      }
      if (request.method == CoreHttpMethod.get && path == '/legal-documents') {
        return jsonResponse(200, <String, Object?>{
          'items': <Map<String, Object?>>[
            legalDocumentJson(
              id: 'doc_terms',
              documentType: 'terms',
              version: '2.0',
            ),
          ],
        });
      }
      if (request.method == CoreHttpMethod.post &&
          path == '/account/legal-acceptances') {
        harness.legalStatuses = <Map<String, Object?>>[
          <String, Object?>{
            'currentDocument': legalDocumentJson(
              id: 'doc_terms',
              documentType: 'terms',
              version: '2.0',
            ),
            'accepted': legalAcceptanceJson(
              id: 'la_terms',
              documentType: 'terms',
              documentVersion: '2.0',
            ),
            'requiresAcceptance': false,
          },
          legalStatusJson(documentType: 'privacy', currentVersion: '1.0'),
          legalStatusJson(documentType: 'aiDisclosure', currentVersion: '1.0'),
        ];
        return jsonResponse(
          201,
          legalAcceptanceJson(documentType: 'terms', documentVersion: '2.0'),
        );
      }
      return null;
    };
    await harness.initialize();
    await harness.authenticate();
    final GoRouter router = await _pumpApp(tester, harness);

    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(harness.controller.legalReacceptanceRequired, isTrue);

    router.go(AppRoutes.friendConnections);
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.byType(FriendConnectionsScreen), findsNothing);

    final SettingsController settings = harness.container.read(
      settingsControllerProvider.notifier,
    );
    await settings.loadLegalDocument(LegalDocumentType.terms);
    await settings.acceptLegalDocument(LegalDocumentType.terms);
    await _pumpAsyncFrames(tester);

    expect(harness.controller.legalReacceptanceRequired, isFalse);

    router.go(AppRoutes.friendConnections);
    await tester.pumpAndSettle();
    expect(find.byType(FriendConnectionsScreen), findsOneWidget);
  });

  testWidgets('navigation shell destinations and notices are wired from '
      'authenticated routes, and pushed screens return on back', (
    WidgetTester tester,
  ) async {
    final ShellHarness harness = ShellHarness()
      ..agentStatus = 'paused'
      ..unreadCount = 3;
    addTearDown(harness.dispose);
    await harness.initialize();
    await harness.authenticate();
    final GoRouter router = await _pumpApp(tester, harness);

    router.go(AppRoutes.settings);
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text('Your personal agent is paused'), findsOneWidget);

    await tester.tap(find.byTooltip('Open navigation'));
    await tester.pumpAndSettle();
    expect(find.text('3'), findsOneWidget);
    await tester.tap(find.text('Notifications'));
    await tester.pumpAndSettle();

    expect(find.byType(NotificationsScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.notifications);
    expect(find.text('Your personal agent is paused'), findsOneWidget);

    router.go(AppRoutes.friendConnections);
    await tester.pumpAndSettle();
    expect(find.byType(FriendConnectionsScreen), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('open-safety-help')));
    await tester.pumpAndSettle();
    expect(find.byType(SafetyHelpScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.safetyHelp);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(FriendConnectionsScreen), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.friendConnections);

    final EnvoyAppNavigationShell shell = tester.widget(
      find.byType(EnvoyAppNavigationShell),
    );
    expect(shell.selectedDestination, EnvoyShellDestination.friends);
  });
}
