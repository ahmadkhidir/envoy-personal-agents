import 'dart:async';

import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/safety/safety.dart';
import 'package:envoy/theme/theme.dart';
import 'package:envoy/widgets/envoy_app_navigation_shell.dart';
import 'package:envoy/widgets/route_illustration.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/fake_core_transport.dart' hide safetyReportJson;
import 'safety_help_test_harness.dart';

Widget _host(
  SafetyHelpHarness harness, {
  ThemeMode themeMode = ThemeMode.light,
  bool wrapInNavigationShell = true,
  bool disableAnimations = false,
}) {
  return UncontrolledProviderScope(
    container: harness.container,
    child: MaterialApp(
      theme: EnvoyTheme.light(),
      darkTheme: EnvoyTheme.dark(),
      themeMode: themeMode,
      routes: const <String, WidgetBuilder>{},
      builder: (BuildContext context, Widget? child) {
        return MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: disableAnimations),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: SafetyHelpScreen(
        wrapInNavigationShell: wrapInNavigationShell,
        onDestinationSelected: (EnvoyShellDestination _) {},
        onOpenSettings: () {},
      ),
    ),
  );
}

Future<SafetyHelpHarness> _pumpScreen(
  WidgetTester tester, {
  SafetyHelpHarness? harness,
  ThemeMode themeMode = ThemeMode.light,
  bool wrapInNavigationShell = true,
  bool disableAnimations = false,
  bool settle = true,
}) async {
  final SafetyHelpHarness active = harness ?? SafetyHelpHarness();
  addTearDown(active.dispose);
  await tester.pumpWidget(
    _host(active,
      themeMode: themeMode,
      wrapInNavigationShell: wrapInNavigationShell,
      disableAnimations: disableAnimations,
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
  return active;
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.pump();
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
}

Future<void> _drainSnackBar(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

OutlinedButton _unblockButton(WidgetTester tester, String id) {
  return tester.widget<OutlinedButton>(
    find.descendant(
      of: find.byKey(ValueKey<String>('safety-unblock-$id')),
      matching: find.byType(OutlinedButton),
    ),
  );
}

FilledButton _contactButton(WidgetTester tester) {
  return tester.widget<FilledButton>(
    find.descendant(
      of: find.byKey(const ValueKey<String>('safety-contact-support')),
      matching: find.byType(FilledButton),
    ),
  );
}

void main() {
  testWidgets(
    'renders Screen 16 components at narrow, standard, and widest targets in '
    'light and dark modes',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.devicePixelRatio = 1;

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
          final SafetyHelpHarness harness = SafetyHelpHarness(
            blockedItems: <Map<String, Object?>>[
              blockedViewJson(id: 'fr_1', displayName: 'Sam'),
              blockedViewJson(
                id: 'fr_2',
                otherAccountId: 'acc_3',
                displayName: 'Alex',
              ),
            ],
            reportItems: <Map<String, Object?>>[
              safetyReportJson(
                id: 'sr_1',
                reasonCode: 'unwantedContact',
                status: 'open',
              ),
              safetyReportJson(
                id: 'sr_2',
                reasonCode: 'spam',
                status: 'actioned',
                createdAt: '2026-12-28T08:00:00.000Z',
                closedAt: '2026-12-28T12:30:00.000Z',
              ),
            ],
          );
          await _pumpScreen(tester, harness: harness, themeMode: mode);

          expect(tester.takeException(), isNull, reason: '$mode at $size');
          expect(find.byType(EnvoyAppNavigationShell), findsOneWidget);
          expect(find.text('Safety & Help'), findsOneWidget);
          expect(find.text('Blocked accounts'), findsOneWidget);
          expect(find.text('Sam'), findsOneWidget);
          expect(find.text('Alex'), findsOneWidget);
          expect(find.text('Blocked'), findsNWidgets(2));
          expect(find.text('Unblock'), findsNWidgets(2));
          expect(find.text('Report history'), findsOneWidget);
          expect(find.text('Unwanted contact'), findsOneWidget);
          expect(find.text('Spam'), findsOneWidget);
          expect(find.text('Open'), findsOneWidget);
          expect(find.text('Actioned'), findsOneWidget);
          expect(find.textContaining('Filed '), findsNWidgets(2));
          expect(find.textContaining('Closed '), findsOneWidget);
          expect(find.text('Not closed yet'), findsOneWidget);
          expect(
            find.text('Crisis resources for the United States'),
            findsOneWidget,
          );
          expect(find.textContaining('988'), findsOneWidget);
          expect(find.text('Need help from a person?'), findsOneWidget);
          expect(find.text('Contact support'), findsOneWidget);
          expect(find.text('Safety guidance'), findsOneWidget);
          expect(find.text('Agent disclosure'), findsOneWidget);
          expect(find.text('Consent'), findsOneWidget);
          expect(find.text('Blocking'), findsOneWidget);
          expect(find.text('Reporting'), findsOneWidget);

          final Scaffold scaffold = tester.widget<Scaffold>(
            find.byType(Scaffold),
          );
          expect(
            scaffold.backgroundColor,
            mode == ThemeMode.dark
                ? EnvoyColors.dark.surface
                : EnvoyColors.light.surface,
          );
        }
      }
    },
  );

  testWidgets(
    'shows the empty blocked and report regions with the No safety activity '
    'route illustration and crisis resources',
    (tester) async {
      final SafetyHelpHarness harness = SafetyHelpHarness(
        blockedItems: const <Map<String, Object?>>[],
        reportItems: const <Map<String, Object?>>[],
      );
      await _pumpScreen(tester, harness: harness);

      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const ValueKey<String>('safety-blocked-empty')),
        findsOneWidget,
      );
      expect(find.text('No blocked accounts'), findsOneWidget);
      expect(find.textContaining('use Contact support below'), findsOneWidget);
      final EnvoyRouteIllustration illustration = tester
          .widget<EnvoyRouteIllustration>(find.byType(EnvoyRouteIllustration));
      expect(
        illustration.illustration,
        RouteIllustration.noSafetyActivityRoute,
      );
      expect(
        find.byKey(const ValueKey<String>('safety-reports-empty')),
        findsOneWidget,
      );
      expect(find.text('No reports yet'), findsOneWidget);
      expect(find.textContaining('Filed reports appear here'), findsOneWidget);
      expect(
        find.text('Crisis resources for the United States'),
        findsOneWidget,
      );
      expect(find.textContaining('988'), findsOneWidget);
      expect(_contactButton(tester).onPressed, isNotNull);
    },
  );

  testWidgets(
    'shows progress over blocked and report regions and resolves crisis '
    'resources once the account locale loads',
    (tester) async {
      final Completer<CoreHttpResponse> blockedCompleter =
          Completer<CoreHttpResponse>();
      final Completer<CoreHttpResponse> reportsCompleter =
          Completer<CoreHttpResponse>();
      final Completer<CoreHttpResponse> accountCompleter =
          Completer<CoreHttpResponse>();
      final SafetyHelpHarness harness = SafetyHelpHarness();
      harness.blockedHandler = (CoreHttpRequest request) =>
          blockedCompleter.future;
      harness.reportsHandler = (CoreHttpRequest request) =>
          reportsCompleter.future;
      harness.accountHandler = (CoreHttpRequest request) =>
          accountCompleter.future;

      await _pumpScreen(tester, harness: harness, settle: false);

      expect(
        find.byKey(const ValueKey<String>('safety-blocked-loading')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('safety-reports-loading')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('safety-crisis-loading')),
        findsOneWidget,
      );
      expect(find.byType(CircularProgressIndicator), findsWidgets);
      expect(find.textContaining('local emergency services'), findsOneWidget);

      accountCompleter.complete(
        jsonResponse(200, accountJson(locale: 'de-DE')),
      );
      await tester.pump();
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('safety-crisis-loading')),
        findsNothing,
      );
      expect(
        find.text('Crisis resources for the European Union'),
        findsOneWidget,
      );
      expect(find.textContaining('112'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('safety-blocked-loading')),
        findsOneWidget,
      );

      blockedCompleter.complete(
        jsonResponse(200, <String, Object?>{
          'items': <Map<String, Object?>>[
            blockedViewJson(id: 'fr_1', displayName: 'Sam'),
          ],
        }),
      );
      reportsCompleter.complete(
        jsonResponse(200, <String, Object?>{
          'items': <Map<String, Object?>>[
            safetyReportJson(id: 'sr_1', reasonCode: 'spam'),
          ],
        }),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sam'), findsOneWidget);
      expect(find.text('Spam'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('safety-blocked-loading')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('safety-reports-loading')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'shows inline load errors with retry for blocked accounts and reports '
    'while crisis resources stay available',
    (tester) async {
      final SafetyHelpHarness harness = SafetyHelpHarness();
      harness.blockedResponse = errorResponse(
        500,
        code: 'server_error',
        message: 'Down.',
      );
      harness.reportsResponse = errorResponse(
        500,
        code: 'server_error',
        message: 'Down.',
      );
      await _pumpScreen(tester, harness: harness);

      expect(
        find.byKey(const ValueKey<String>('safety-blocked-error')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('safety-reports-error')),
        findsOneWidget,
      );
      expect(find.textContaining('service is having trouble'), findsWidgets);
      expect(
        find.text('Crisis resources for the United States'),
        findsOneWidget,
      );
      expect(find.textContaining('988'), findsOneWidget);

      harness.blockedResponse = null;
      final Finder blockedRetry = find.descendant(
        of: find.byKey(const ValueKey<String>('safety-blocked-error')),
        matching: find.widgetWithText(FilledButton, 'Try again'),
      );
      await _tapVisible(tester, blockedRetry);
      await tester.pumpAndSettle();
      expect(find.text('Sam'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('safety-blocked-error')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('safety-reports-error')),
        findsOneWidget,
      );
      await _drainSnackBar(tester);

      harness.reportsResponse = null;
      final Finder reportsRetry = find.descendant(
        of: find.byKey(const ValueKey<String>('safety-reports-error')),
        matching: find.widgetWithText(FilledButton, 'Try again'),
      );
      await _tapVisible(tester, reportsRetry);
      await tester.pumpAndSettle();
      expect(find.text('Spam'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('safety-reports-error')),
        findsNothing,
      );
      await _drainSnackBar(tester);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'keeps an owner blocked with inline retry when unblock fails, then '
    'confirms the unblock and explains consent is required again',
    (tester) async {
      final SafetyHelpHarness harness = SafetyHelpHarness();
      harness.unblockResponse = errorResponse(
        500,
        code: 'server_error',
        message: 'Down.',
      );
      await _pumpScreen(tester, harness: harness);

      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('safety-unblock-fr_1')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('safety-blocked-row-fr_1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('safety-unblock-error-fr_1')),
        findsOneWidget,
      );
      expect(find.textContaining('Sam is still blocked'), findsWidgets);
      expect(
        tester
            .widget<TextButton>(
              find.byKey(const ValueKey<String>('safety-unblock-retry-fr_1')),
            )
            .onPressed,
        isNotNull,
      );
      expect(_unblockButton(tester, 'fr_1').onPressed, isNotNull);

      harness.unblockResponse = null;
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('safety-unblock-retry-fr_1')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('safety-blocked-row-fr_1')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('safety-blocked-empty')),
        findsOneWidget,
      );
      expect(find.textContaining('Unblocked Sam'), findsOneWidget);
      expect(find.textContaining('consent again'), findsWidgets);
      expect(
        harness.requestsFor(CoreHttpMethod.delete, '/block'),
        hasLength(2),
      );
      await _drainSnackBar(tester);
    },
  );

  testWidgets(
    'shows cached blocked accounts and report history offline with unblock '
    'disabled and Contact support available, then refreshes on reconnect',
    (tester) async {
      final OfflineCache cache = OfflineCache(
        store: InMemoryOfflineCacheStore(),
      );
      final SafetyHelpHarness online = SafetyHelpHarness(
        cache: cache,
        locale: 'de-DE',
      );
      addTearDown(online.dispose);
      await online.controller.initialize();

      final SafetyHelpHarness offline = SafetyHelpHarness(
        connection: ConnectionStatus.offline,
        cache: cache,
        locale: 'en-US',
      );
      await _pumpScreen(tester, harness: offline);

      expect(
        find.byKey(const ValueKey<String>('safety-offline-notice')),
        findsOneWidget,
      );
      expect(find.text('Sam'), findsOneWidget);
      expect(find.text('Spam'), findsOneWidget);
      expect(
        find.text('Crisis resources for the European Union'),
        findsOneWidget,
      );
      expect(_unblockButton(tester, 'fr_1').onPressed, isNull);
      expect(_contactButton(tester).onPressed, isNotNull);
      expect(offline.transport.requests, isEmpty);

      await tester.tap(
        find.byKey(const ValueKey<String>('safety-unblock-fr_1')),
        warnIfMissed: false,
      );
      await tester.pump();
      expect(offline.transport.requests, isEmpty);

      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('safety-contact-support')),
      );
      await tester.pumpAndSettle();
      expect(offline.supportCalls, <String>[safetySupportAddress]);
      expect(find.text('Opening support…'), findsWidgets);
      expect(offline.transport.requests, isEmpty);
      await _drainSnackBar(tester);

      offline.connectivity.setStatus(ConnectionStatus.online);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('safety-offline-notice')),
        findsNothing,
      );
      expect(offline.transport.requests, isNotEmpty);
      expect(_unblockButton(tester, 'fr_1').onPressed, isNotNull);
      expect(_contactButton(tester).onPressed, isNotNull);
      expect(find.text('Sam'), findsOneWidget);
      expect(find.text('Spam'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'shows unavailable offline regions with no cache and keeps crisis '
    'resources reachable',
    (tester) async {
      final SafetyHelpHarness harness = SafetyHelpHarness(
        connection: ConnectionStatus.offline,
      );
      await _pumpScreen(tester, harness: harness);

      expect(
        find.byKey(const ValueKey<String>('safety-blocked-offline')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('safety-reports-offline')),
        findsOneWidget,
      );
      expect(find.textContaining('unavailable offline'), findsNWidgets(2));
      expect(
        find.byKey(const ValueKey<String>('safety-crisis-card')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('safety-crisis-unavailable')),
        findsOneWidget,
      );
      expect(find.textContaining('988'), findsOneWidget);
      expect(find.textContaining('112'), findsOneWidget);
      expect(_contactButton(tester).onPressed, isNotNull);
      expect(harness.transport.requests, isEmpty);
    },
  );

  testWidgets(
    'matches crisis resources to US and EU locales and falls back to both '
    'regions when unsupported',
    (tester) async {
      final SafetyHelpHarness us = SafetyHelpHarness(locale: 'en-US');
      await _pumpScreen(tester, harness: us);
      expect(
        find.text('Crisis resources for the United States'),
        findsOneWidget,
      );
      expect(find.textContaining('988'), findsOneWidget);
      expect(find.textContaining('116 123'), findsNothing);

      final SafetyHelpHarness eu = SafetyHelpHarness(locale: 'fr-FR');
      await _pumpScreen(tester, harness: eu);
      expect(
        find.text('Crisis resources for the European Union'),
        findsOneWidget,
      );
      expect(find.textContaining('112'), findsOneWidget);
      expect(find.textContaining('116 123'), findsOneWidget);
      expect(find.textContaining('988'), findsNothing);

      final SafetyHelpHarness fallback = SafetyHelpHarness(locale: 'ja-JP');
      await _pumpScreen(tester, harness: fallback);
      expect(
        find.byKey(const ValueKey<String>('safety-crisis-unavailable')),
        findsOneWidget,
      );
      expect(find.textContaining('988'), findsOneWidget);
      expect(find.textContaining('112'), findsOneWidget);
      expect(find.text('United States'), findsOneWidget);
      expect(find.text('European Union'), findsOneWidget);
    },
  );

  testWidgets(
    'Contact support invokes the opener, then copies the address with '
    'feedback when no mail handler is available',
    (tester) async {
      final List<MethodCall> clipboardCalls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (
            MethodCall call,
          ) async {
            if (call.method == 'Clipboard.setData') {
              clipboardCalls.add(call);
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });
      final SafetyHelpHarness harness = SafetyHelpHarness();
      await _pumpScreen(tester, harness: harness);

      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('safety-contact-support')),
      );
      await tester.pumpAndSettle();
      expect(harness.supportCalls, <String>[safetySupportAddress]);
      expect(find.text('Opening support…'), findsWidgets);
      await _drainSnackBar(tester);

      harness.supportError = StateError('failed');
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('safety-contact-support')),
      );
      await tester.pumpAndSettle();
      expect(clipboardCalls, hasLength(1));
      expect(
        (clipboardCalls.single.arguments as Map<Object?, Object?>)['text'],
        safetySupportAddress,
      );
      expect(
        find.textContaining('Support email copied: support@envoy.app'),
        findsOneWidget,
      );
      await _drainSnackBar(tester);
    },
  );

  testWidgets(
    'uses static indicators instead of looping progress when reduced motion '
    'is on',
    (tester) async {
      final Completer<CoreHttpResponse> blockedCompleter =
          Completer<CoreHttpResponse>();
      final Completer<CoreHttpResponse> reportsCompleter =
          Completer<CoreHttpResponse>();
      final Completer<CoreHttpResponse> accountCompleter =
          Completer<CoreHttpResponse>();
      final SafetyHelpHarness harness = SafetyHelpHarness();
      harness.blockedHandler = (CoreHttpRequest request) =>
          blockedCompleter.future;
      harness.reportsHandler = (CoreHttpRequest request) =>
          reportsCompleter.future;
      harness.accountHandler = (CoreHttpRequest request) =>
          accountCompleter.future;

      await _pumpScreen(
        tester,
        harness: harness,
        disableAnimations: true,
        settle: false,
      );

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byIcon(LucideIcons.hourglass), findsWidgets);
      expect(
        find.byKey(const ValueKey<String>('safety-blocked-loading')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('safety-reports-loading')),
        findsOneWidget,
      );

      accountCompleter.complete(
        jsonResponse(200, accountJson(locale: 'en-US')),
      );
      blockedCompleter.complete(
        jsonResponse(200, <String, Object?>{
          'items': <Map<String, Object?>>[
            blockedViewJson(id: 'fr_1', displayName: 'Sam'),
          ],
        }),
      );
      reportsCompleter.complete(
        jsonResponse(200, <String, Object?>{
          'items': <Map<String, Object?>>[
            safetyReportJson(id: 'sr_1', reasonCode: 'spam'),
          ],
        }),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'keeps default and empty states readable at enlarged text without '
    'overflow on narrow and standard targets',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;

      for (final Size size in <Size>[
        const Size(320, 568),
        const Size(390, 844),
      ]) {
        tester.view.physicalSize = size;
        final SafetyHelpHarness filled = SafetyHelpHarness(
          blockedItems: <Map<String, Object?>>[
            blockedViewJson(
              id: 'fr_1',
              displayName:
                  'Alexandria Montgomery-Wellington the Third of North Harbor',
            ),
          ],
          reportItems: <Map<String, Object?>>[
            safetyReportJson(
              id: 'sr_1',
              reasonCode: 'unwantedContact',
              status: 'actioned',
              createdAt: '2026-12-28T08:00:00.000Z',
              closedAt: '2026-12-28T12:30:00.000Z',
            ),
          ],
        );
        await _pumpScreen(tester, harness: filled);
        expect(tester.takeException(), isNull, reason: 'filled at $size');
        for (final String key in <String>[
          'safety-blocked-section',
          'safety-reports-section',
          'safety-crisis-card',
          'safety-contact-support-section',
          'safety-help-resources',
        ]) {
          final Finder target = find.byKey(ValueKey<String>(key));
          await tester.ensureVisible(target);
          await tester.pump();
          expect(target, findsOneWidget, reason: '$key at $size');
          expect(tester.takeException(), isNull, reason: '$key at $size');
        }

        final SafetyHelpHarness empty = SafetyHelpHarness(
          blockedItems: const <Map<String, Object?>>[],
          reportItems: const <Map<String, Object?>>[],
        );
        await _pumpScreen(tester, harness: empty);
        expect(tester.takeException(), isNull, reason: 'empty at $size');
        for (final String key in <String>[
          'safety-blocked-empty',
          'safety-reports-empty',
          'safety-crisis-card',
          'safety-contact-support-section',
          'safety-help-resources',
        ]) {
          final Finder target = find.byKey(ValueKey<String>(key));
          await tester.ensureVisible(target);
          await tester.pump();
          expect(target, findsOneWidget, reason: '$key at $size');
          expect(tester.takeException(), isNull, reason: '$key at $size');
        }
      }
    },
  );
}
