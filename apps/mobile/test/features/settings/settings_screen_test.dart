import 'dart:async';

import 'package:envoy/app/app_routes.dart';
import 'package:envoy/app/app_shell_controller.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/settings/settings.dart';
import 'package:envoy/theme/theme.dart';
import 'package:envoy/widgets/destructive_confirmation.dart';
import 'package:envoy/widgets/route_illustration.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/fake_core_transport.dart';
import 'settings_test_harness.dart';

enum _RenderedState {
  loading,
  error,
  offlineEmpty,
  empty,
  populated,
  pendingEmail,
  pendingLegal,
  sessionsError,
  privacyError,
}

Widget _host(
  SettingsController controller, {
  Key? key,
  ThemeMode themeMode = ThemeMode.light,
  ValueChanged<String>? onOpenRoute,
  VoidCallback? onSignedOut,
  AppShellController? shellController,
}) {
  return MaterialApp(
    key: key,
    theme: EnvoyTheme.light(),
    darkTheme: EnvoyTheme.dark(),
    themeMode: themeMode,
    home: SettingsScreen(
      controller: controller,
      shellController: shellController,
      onOpenRoute: onOpenRoute,
      onSignedOut: onSignedOut,
    ),
  );
}

Finder _tappable(Finder finder) {
  final Finder button = find.descendant(
    of: finder,
    matching: find.byWidgetPredicate(
      (Widget widget) =>
          widget is FilledButton ||
          widget is OutlinedButton ||
          widget is TextButton,
    ),
  );
  return button.evaluate().isNotEmpty ? button.first : finder;
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  final Finder target = _tappable(finder);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
}

bool _buttonEnabled(WidgetTester tester, String key) {
  final Finder button = find.descendant(
    of: find.byKey(ValueKey<String>(key)),
    matching: find.byWidgetPredicate(
      (Widget widget) =>
          widget is FilledButton ||
          widget is OutlinedButton ||
          widget is TextButton,
    ),
  );
  final ButtonStyleButton control = tester.widget<ButtonStyleButton>(
    button.first,
  );
  return control.onPressed != null;
}

void main() {
  testWidgets(
    'renders every Screen 13 state at narrow, standard, and widest mobile '
    'targets in light and dark modes with enlarged text',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;

      for (final _RenderedState state in _RenderedState.values) {
        final Completer<void>? loadingGate = state == _RenderedState.loading
            ? Completer<void>()
            : null;
        final SettingsBackend backend = SettingsBackend(
          account: state == _RenderedState.empty
              ? accountJson(displayName: '', locale: '')
              : state == _RenderedState.pendingEmail
              ? accountJson(pendingEmail: 'new@example.com')
              : null,
          privacyRequests: state == _RenderedState.populated
              ? <Map<String, Object?>>[
                  privacyRequestJson(id: 'pr_1', requestType: 'export'),
                ]
              : null,
        );
        if (state == _RenderedState.pendingLegal) {
          backend.setPendingLegal(
            'terms',
            currentVersion: '2.0',
            acceptedVersion: '1.0',
          );
        }
        if (state == _RenderedState.sessionsError) {
          backend.failures['GET /v1/account/sessions'] = settingsErrorResponse(
            500,
          );
        }
        if (state == _RenderedState.privacyError) {
          backend.failures['GET /v1/account/privacy-requests'] =
              settingsErrorResponse(500);
        }
        if (state == _RenderedState.error) {
          backend.failures['GET /v1/account'] = settingsErrorResponse(500);
        }
        final SettingsHarness harness = SettingsHarness(
          backend: backend,
          connection: state == _RenderedState.offlineEmpty
              ? ConnectionStatus.offline
              : ConnectionStatus.online,
        );
        addTearDown(harness.dispose);
        if (loadingGate != null) {
          harness.transport.handler = (CoreHttpRequest request, int _) async {
            await loadingGate.future;
            return harness.backend.handle(request);
          };
        }
        if (state != _RenderedState.loading) {
          await harness.initialize();
        }

        final String expectedText = switch (state) {
          _RenderedState.loading => 'Loading settings',
          _RenderedState.error => "Settings couldn't load",
          _RenderedState.offlineEmpty => "You're offline",
          _RenderedState.empty => 'No privacy requests yet',
          _RenderedState.populated => 'Data export',
          _RenderedState.pendingEmail => 'Pending email change',
          _RenderedState.pendingLegal => 'Review updated Terms',
          _RenderedState.sessionsError => "Active sessions couldn't load",
          _RenderedState.privacyError => "Privacy requests couldn't load",
        };

        for (final Size size in <Size>[
          const Size(320, 568),
          const Size(390, 844),
          const Size(1023, 1366),
        ]) {
          tester.view.physicalSize = size;
          for (final ThemeMode mode in <ThemeMode>[
            ThemeMode.light,
            ThemeMode.dark,
          ]) {
            await tester.pumpWidget(
              _host(
                harness.controller,
                key: ValueKey<String>('$state-$mode-$size'),
                themeMode: mode,
              ),
            );
            if (state == _RenderedState.loading) {
              await tester.pump();
            } else {
              await tester.pumpAndSettle();
            }
            expect(
              tester.takeException(),
              isNull,
              reason: '$state $mode at $size',
            );
            expect(find.text('Settings'), findsOneWidget);
            expect(
              find.text(expectedText),
              findsWidgets,
              reason: '$state $mode at $size',
            );
          }
        }
        if (loadingGate != null) {
          loadingGate.complete();
          await tester.pumpAndSettle();
        }
      }
    },
  );

  testWidgets(
    'renders the empty privacy state illustration and saves the profile',
    (WidgetTester tester) async {
      final SettingsHarness harness = SettingsHarness();
      addTearDown(harness.dispose);
      await harness.initialize();
      await tester.pumpWidget(_host(harness.controller));
      await tester.pumpAndSettle();

      final EnvoyRouteIllustration illustration = tester
          .widget<EnvoyRouteIllustration>(find.byType(EnvoyRouteIllustration));
      expect(
        illustration.illustration,
        RouteIllustration.noPrivacyRequestsRoute,
      );
      expect(find.text('No privacy requests yet'), findsOneWidget);

      await _tapVisible(
        tester,
        find.byKey(const ValueKey('settings-save-profile')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Profile saved.'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('settings-display-name')),
        'Maya K',
      );
      await tester.enterText(
        find.byKey(const ValueKey('settings-locale')),
        'fr-FR',
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('settings-save-profile')),
      );
      await tester.pumpAndSettle();
      expect(harness.backend.account['displayName'], 'Maya K');
      expect(harness.backend.account['locale'], 'fr-FR');

      await tester.enterText(
        find.byKey(const ValueKey('settings-display-name')),
        '',
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('settings-save-profile')),
      );
      await tester.pump();
      expect(find.text('Enter a display name.'), findsOneWidget);
    },
  );

  testWidgets(
    'walks email change through pending, resend, verify, and cancel',
    (WidgetTester tester) async {
      final SettingsHarness harness = SettingsHarness();
      addTearDown(harness.dispose);
      await harness.initialize();
      await tester.pumpWidget(_host(harness.controller));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('settings-new-email')),
        'not-an-email',
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('settings-change-email')),
      );
      await tester.pump();
      expect(find.text('Enter a valid email address.'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('settings-new-email')),
        'new@example.com',
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('settings-change-email')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Pending email change'), findsOneWidget);
      expect(
        find.textContaining('We sent a verification code to new@example.com'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const ValueKey('settings-verification-code')),
        '999999',
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('settings-verify-email')),
      );
      await tester.pumpAndSettle();
      expect(find.text("Email couldn't be verified"), findsOneWidget);
      expect(harness.backend.account['email'], 'maya@example.com');

      await _tapVisible(
        tester,
        find.byKey(const ValueKey('settings-resend-email-code')),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Earlier codes no longer work'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const ValueKey('settings-verification-code')),
        '123456',
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('settings-verify-email')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Pending email change'), findsNothing);
      expect(find.text('new@example.com'), findsWidgets);

      await tester.enterText(
        find.byKey(const ValueKey('settings-new-email')),
        'third@example.com',
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('settings-change-email')),
      );
      await tester.pumpAndSettle();
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('settings-cancel-email-change')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Pending email change'), findsNothing);
      expect(harness.backend.account['email'], 'new@example.com');
    },
  );

  testWidgets('toggles MFA, changes the credential, and revokes a session', (
    WidgetTester tester,
  ) async {
    final SettingsHarness harness = SettingsHarness(
      backend: SettingsBackend(
        sessions: <Map<String, Object?>>[
          sessionJson(),
          sessionJson(id: 'ses_2', deviceLabel: 'Maya iPad'),
          sessionJson(
            id: 'ses_3',
            deviceLabel: 'Maya Pixel',
            platform: 'android',
          ),
        ],
      ),
    );
    addTearDown(harness.dispose);
    await harness.initialize();
    await tester.pumpWidget(_host(harness.controller));
    await tester.pumpAndSettle();

    final TextField credentialField = tester.widget<TextField>(
      find.byKey(const ValueKey('settings-new-credential')),
    );
    expect(credentialField.obscureText, isTrue);
    expect(_buttonEnabled(tester, 'settings-save-mfa'), isFalse);

    await _tapVisible(
      tester,
      find.byKey(const ValueKey('settings-mfa-switch')),
    );
    await tester.pump();
    expect(_buttonEnabled(tester, 'settings-save-mfa'), isTrue);
    await _tapVisible(tester, find.byKey(const ValueKey('settings-save-mfa')));
    await tester.pumpAndSettle();
    expect(harness.backend.account['mfaEnabled'], isTrue);

    await _tapVisible(
      tester,
      find.byKey(const ValueKey('settings-revoke-session-ses_2')),
    );
    await tester.pumpAndSettle();
    expect(
      (harness.backend.sessions.firstWhere(
        (s) => s['id'] == 'ses_2',
      ))['status'],
      'revoked',
    );
    expect(find.text('Status: Revoked'), findsWidgets);

    await tester.enterText(
      find.byKey(const ValueKey('settings-new-credential')),
      'new-secret',
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('settings-change-credential')),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(
            find.byKey(const ValueKey('settings-new-credential')),
          )
          .controller
          ?.text,
      isEmpty,
    );
    expect(
      (harness.backend.sessions.firstWhere(
        (s) => s['id'] == 'ses_3',
      ))['status'],
      'revoked',
    );
  });

  testWidgets('views a pending legal document before accepting it', (
    WidgetTester tester,
  ) async {
    final SettingsBackend backend = SettingsBackend();
    backend.setPendingLegal(
      'terms',
      currentVersion: '2.0',
      acceptedVersion: '1.0',
    );
    final SettingsHarness harness = SettingsHarness(backend: backend);
    addTearDown(harness.dispose);
    await harness.initialize();
    await tester.pumpWidget(_host(harness.controller));
    await tester.pumpAndSettle();

    expect(find.text('Review updated Terms'), findsOneWidget);
    expect(_buttonEnabled(tester, 'settings-accept-legal-terms'), isFalse);

    await _tapVisible(
      tester,
      find.byKey(const ValueKey('settings-pending-view-legal-terms')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-legal-modal')), findsOneWidget);
    expect(find.text('Terms body'), findsOneWidget);
    await tester.tap(find.byTooltip('Close legal document'));
    await tester.pumpAndSettle();

    expect(_buttonEnabled(tester, 'settings-accept-legal-terms'), isTrue);
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('settings-accept-legal-terms')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Review updated Terms'), findsNothing);
    expect(harness.controller.pendingLegalStatuses, isEmpty);
  });

  testWidgets('shows legal document modal load failure and retries inside it', (
    WidgetTester tester,
  ) async {
    final SettingsHarness harness = SettingsHarness();
    addTearDown(harness.dispose);
    harness.backend.failures['GET /v1/legal-documents'] = settingsErrorResponse(
      500,
    );
    await harness.initialize();
    await tester.pumpWidget(_host(harness.controller));
    await tester.pumpAndSettle();

    await _tapVisible(
      tester,
      find.byKey(const ValueKey('settings-view-legal-privacy')),
    );
    await tester.pumpAndSettle();
    expect(find.text("Legal document couldn't load"), findsOneWidget);

    harness.backend.failures.remove('GET /v1/legal-documents');
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('settings-legal-document-error')),
        matching: find.text('Try again'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Privacy Policy'), findsWidgets);
    expect(find.text('Terms body'), findsOneWidget);
  });

  testWidgets('requests a privacy export and downloads a completed export', (
    WidgetTester tester,
  ) async {
    final SettingsHarness harness = SettingsHarness();
    addTearDown(harness.dispose);
    await harness.initialize();
    await tester.pumpWidget(_host(harness.controller));
    await tester.pumpAndSettle();

    await _tapVisible(
      tester,
      find.byKey(const ValueKey('settings-empty-request-export')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Data export'), findsOneWidget);
    expect(find.text('Status: Open'), findsOneWidget);

    harness.backend.privacyRequests.insert(
      0,
      privacyRequestJson(
        id: 'pr_done',
        requestType: 'export',
        status: 'completed',
        completedAt: '2026-12-29T10:00:00.000Z',
      ),
    );
    await harness.controller.loadPrivacyRequests();
    await tester.pumpAndSettle();
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('settings-download-export-pr_done')),
    );
    await tester.pumpAndSettle();
    expect(harness.saver.fileName, 'envoy-export-pr_done.json');
    expect(find.text('Saved envoy-export-pr_done.json.'), findsOneWidget);
  });

  testWidgets(
    'keeps the completed request visible on download error and retries',
    (WidgetTester tester) async {
      final SettingsHarness harness = SettingsHarness(
        backend: SettingsBackend(
          privacyRequests: <Map<String, Object?>>[
            privacyRequestJson(
              id: 'pr_done',
              requestType: 'export',
              status: 'completed',
              completedAt: '2026-12-29T10:00:00.000Z',
            ),
          ],
        ),
      );
      addTearDown(harness.dispose);
      harness
              .backend
              .failures['GET /v1/account/privacy-requests/pr_done/export'] =
          settingsErrorResponse(409);
      await harness.initialize();
      await tester.pumpWidget(_host(harness.controller));
      await tester.pumpAndSettle();

      await _tapVisible(
        tester,
        find.byKey(const ValueKey('settings-download-export-pr_done')),
      );
      await tester.pumpAndSettle();
      expect(find.text("Export couldn't be downloaded"), findsOneWidget);
      expect(find.text('Status: Completed'), findsOneWidget);

      harness.backend.failures.remove(
        'GET /v1/account/privacy-requests/pr_done/export',
      );
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('settings-download-error')),
          matching: find.text('Try again'),
        ),
      );
      await tester.pumpAndSettle();
      expect(harness.saver.fileName, 'envoy-export-pr_done.json');
    },
  );

  testWidgets('opens notification settings and shows an inline retry error', (
    WidgetTester tester,
  ) async {
    final SettingsHarness harness = SettingsHarness();
    addTearDown(harness.dispose);
    await harness.initialize();
    await tester.pumpWidget(_host(harness.controller));
    await tester.pumpAndSettle();

    await _tapVisible(
      tester,
      find.byKey(const ValueKey('settings-open-notification-settings')),
    );
    await tester.pumpAndSettle();
    expect(harness.launcher.openCount, 1);

    harness.launcher.error = const SettingsPlatformException(
      "We couldn't open notification settings.",
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('settings-open-notification-settings')),
    );
    await tester.pumpAndSettle();
    expect(find.text("Notification settings couldn't open"), findsOneWidget);

    harness.launcher.error = null;
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('settings-notification-error')),
        matching: find.text('Try again'),
      ),
    );
    await tester.pumpAndSettle();
    expect(harness.launcher.openCount, 3);
    expect(find.text("Notification settings couldn't open"), findsNothing);
  });

  testWidgets('shortcut links open declared routes', (
    WidgetTester tester,
  ) async {
    final SettingsHarness harness = SettingsHarness();
    addTearDown(harness.dispose);
    await harness.initialize();
    final List<String> opened = <String>[];
    await tester.pumpWidget(_host(harness.controller, onOpenRoute: opened.add));
    await tester.pumpAndSettle();

    final List<(String, String)> links = <(String, String)>[
      ('settings-open-agent-controls', AppRoutes.agentControls),
      ('settings-open-memory', AppRoutes.memory),
      ('settings-open-onboarding', AppRoutes.onboarding),
      ('settings-open-owner-profile', AppRoutes.ownerProfile),
      ('settings-open-payment-methods', AppRoutes.paymentMethods),
      ('settings-open-safety-help', AppRoutes.safetyHelp),
    ];
    for (final (String key, String route) in links) {
      await _tapVisible(tester, find.byKey(ValueKey<String>(key)));
      await tester.pump();
      expect(opened.last, route);
    }
    expect(opened, <String>[
      AppRoutes.agentControls,
      AppRoutes.memory,
      AppRoutes.onboarding,
      AppRoutes.ownerProfile,
      AppRoutes.paymentMethods,
      AppRoutes.safetyHelp,
    ]);
  });

  testWidgets('confirms deactivation and deletion with destructive modals', (
    WidgetTester tester,
  ) async {
    final SettingsHarness harness = SettingsHarness();
    addTearDown(harness.dispose);
    await harness.initialize();
    var signedOut = 0;
    await tester.pumpWidget(
      _host(harness.controller, onSignedOut: () => signedOut++),
    );
    await tester.pumpAndSettle();

    await _tapVisible(
      tester,
      find.byKey(const ValueKey('settings-deactivate')),
    );
    await tester.pumpAndSettle();
    expect(find.text("Deactivate Maya's account?"), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(EnvoyDestructiveConfirmation),
        matching: find.text('Cancel'),
      ),
    );
    await tester.pumpAndSettle();
    expect(signedOut, 0);
    expect(harness.backend.account['status'], 'active');

    await _tapVisible(tester, find.byKey(const ValueKey('settings-delete')));
    await tester.pumpAndSettle();
    expect(find.text("Delete Maya's account?"), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(EnvoyDestructiveConfirmation),
        matching: find.text('Delete account'),
      ),
    );
    await tester.pumpAndSettle();
    expect(signedOut, 1);
    expect(harness.sessions.isAuthenticated, isFalse);
  });

  testWidgets('keeps the confirmation open on failure and disables confirm '
      'offline', (WidgetTester tester) async {
    final SettingsHarness harness = SettingsHarness();
    addTearDown(harness.dispose);
    harness.backend.failures['DELETE /v1/account'] = settingsErrorResponse(500);
    await harness.initialize();
    var signedOut = 0;
    await tester.pumpWidget(
      _host(harness.controller, onSignedOut: () => signedOut++),
    );
    await tester.pumpAndSettle();

    await _tapVisible(tester, find.byKey(const ValueKey('settings-delete')));
    await tester.pumpAndSettle();
    final Finder confirm = find.descendant(
      of: find.byType(EnvoyDestructiveConfirmation),
      matching: find.widgetWithText(FilledButton, 'Delete account'),
    );
    expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull);

    harness.connectivity.setStatus(ConnectionStatus.offline);
    await tester.pump();
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    expect(find.textContaining("You're offline"), findsWidgets);
    harness.connectivity.setStatus(ConnectionStatus.online);
    await tester.pump();
    expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull);

    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(find.textContaining('having trouble'), findsOneWidget);
    expect(signedOut, 0);
    expect(find.byType(EnvoyDestructiveConfirmation), findsOneWidget);
  });

  testWidgets('signs out and calls the signed-out callback', (
    WidgetTester tester,
  ) async {
    final SettingsHarness harness = SettingsHarness();
    addTearDown(harness.dispose);
    await harness.initialize();
    var signedOut = 0;
    await tester.pumpWidget(
      _host(harness.controller, onSignedOut: () => signedOut++),
    );
    await tester.pumpAndSettle();

    await _tapVisible(tester, find.byKey(const ValueKey('settings-sign-out')));
    await tester.pumpAndSettle();
    expect(signedOut, 1);
    expect(harness.sessions.isAuthenticated, isFalse);
  });

  testWidgets(
    'renders cached settings offline and re-enables actions on reconnect',
    (WidgetTester tester) async {
      final OfflineCache cache = OfflineCache(
        store: InMemoryOfflineCacheStore(),
      );
      final SettingsHarness online = SettingsHarness(offlineCache: cache);
      addTearDown(online.dispose);
      await online.initialize();
      final SettingsHarness offline = SettingsHarness(
        connection: ConnectionStatus.offline,
        offlineCache: cache,
      );
      addTearDown(offline.dispose);
      await offline.initialize();
      await tester.pumpWidget(_host(offline.controller));
      await tester.pumpAndSettle();

      expect(find.text("You're offline"), findsOneWidget);
      expect(find.text('Account details'), findsOneWidget);
      expect(_buttonEnabled(tester, 'settings-save-profile'), isFalse);
      expect(_buttonEnabled(tester, 'settings-sign-out'), isFalse);

      offline.connectivity.setStatus(ConnectionStatus.online);
      await tester.pumpAndSettle();
      expect(find.text("You're offline"), findsNothing);
      expect(_buttonEnabled(tester, 'settings-save-profile'), isTrue);
      expect(_buttonEnabled(tester, 'settings-sign-out'), isTrue);
    },
  );

  testWidgets(
    'replaces animated progress with a static indicator under reduced motion',
    (WidgetTester tester) async {
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      final Completer<void> saveGate = Completer<void>();
      final SettingsHarness harness = SettingsHarness();
      addTearDown(harness.dispose);
      await harness.initialize();
      harness.transport.handler = (CoreHttpRequest request, int _) async {
        if (request.method == CoreHttpMethod.patch) {
          await saveGate.future;
        }
        return harness.backend.handle(request);
      };
      await tester.pumpWidget(_host(harness.controller));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('settings-display-name')),
        'Maya K',
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('settings-save-profile')),
      );
      await tester.pump();

      expect(find.text('Saving…'), findsOneWidget);
      expect(find.byIcon(Icons.hourglass_empty_rounded), findsWidgets);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      saveGate.complete();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'uses the shared app navigation shell when a shell controller is supplied',
    (WidgetTester tester) async {
      final SettingsHarness harness = SettingsHarness();
      addTearDown(harness.dispose);
      final AppShellController shell = AppShellController(
        authGateway: harness.auth,
        coreClient: harness.client,
        connectivity: harness.connectivity,
      );
      addTearDown(shell.dispose);
      await harness.initialize();
      await shell.initialize();
      await tester.pumpWidget(
        _host(harness.controller, shellController: shell),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Open navigation'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Account details'), findsOneWidget);
    },
  );
}
