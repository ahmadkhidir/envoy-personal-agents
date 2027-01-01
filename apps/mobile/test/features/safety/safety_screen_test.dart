import 'dart:async';

import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/platform/platform.dart';
import 'package:envoy/features/safety/safety.dart';
import 'package:envoy/l10n/l10n.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'safety_test_harness.dart';

const Size _defaultSurface = Size(430, 932);

Future<void> _pumpScreen(
  WidgetTester tester,
  SafetyTestHarness harness, {
  ValueChanged<String>? onNavigate,
  Size size = _defaultSurface,
  bool settle = true,
  ThemeMode themeMode = ThemeMode.light,
  double textScale = 1.0,
  bool disableAnimations = true,
}) async {
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await pumpSafetySurface(
    tester,
    wrapSafetyWidget(
      harness,
      SafetyScreen(
        key: ObjectKey(harness.controller),
        controller: harness.controller,
        onNavigate: onNavigate,
      ),
      themeMode: themeMode,
      textScale: textScale,
      disableAnimations: disableAnimations,
      onNavigate: onNavigate,
    ),
    size: size,
  );
  if (settle) {
    await tester.pumpAndSettle();
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pump();
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump();
}

Finder _contactSupportButton() =>
    find.byKey(const ValueKey<String>('safety-contact-support'));

String _filedAt(String iso) =>
    'Filed ${EnvoyFormatters.dateTime(DateTime.parse(iso), locale: const Locale('en'))}';

String _closedAt(String iso) =>
    'Closed ${EnvoyFormatters.dateTime(DateTime.parse(iso), locale: const Locale('en'))}';

void main() {
  group('Screen 16 Safety & Help /safety (FEAT-011, C-011, C-022, C-054)', () {
    testWidgets(
      'renders the navigation shell, blocked accounts, report history, '
      'guidance, and US crisis resources; unblocks and navigates declared routes',
      (WidgetTester tester) async {
        final SafetyTestHarness harness = SafetyTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          accountLocale: 'en-US',
          blockedAccounts: <Map<String, Object?>>[
            safetyBlockedByMeFixture(),
            safetyBlockedByOtherFixture(),
          ],
          reports: <Map<String, Object?>>[
            safetyReportFixture(
              id: 'sr_open',
              reasonCode: 'unwantedContact',
              status: 'open',
              createdAt: '2026-12-30T10:00:00.000Z',
            ),
            safetyReportFixture(
              id: 'sr_actioned',
              reasonCode: 'spam',
              status: 'actioned',
              createdAt: '2026-12-29T09:00:00.000Z',
              closedAt: '2026-12-30T12:30:00.000Z',
            ),
            safetyReportFixture(
              id: 'sr_dismissed',
              reasonCode: null,
              status: 'dismissed',
              createdAt: '2026-12-28T08:00:00.000Z',
              closedAt: '2026-12-29T11:15:00.000Z',
            ),
          ],
        );
        final List<String> navigated = <String>[];
        final SemanticsHandle semantics = tester.ensureSemantics();
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        expect(find.text('Safety & Help'), findsOneWidget);
        expect(find.text('Blocked accounts'), findsOneWidget);
        expect(find.text('Report history'), findsOneWidget);
        expect(find.text('Support resources'), findsOneWidget);
        expect(find.text('Morgan'), findsOneWidget);
        expect(find.text('Casey'), findsOneWidget);
        expect(find.text('Blocked by you'), findsOneWidget);
        expect(find.text('Blocked by them'), findsOneWidget);
        expect(
          find.text('Only the owner who blocked can unblock this account.'),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel('Unblock Morgan'), findsOneWidget);
        expect(
          find.widgetWithText(EnvoySecondaryButton, 'Unblock'),
          findsOneWidget,
        );

        expect(find.text('Unwanted contact'), findsOneWidget);
        expect(find.text('Spam'), findsOneWidget);
        expect(find.text('No reason provided'), findsOneWidget);
        expect(find.text('Open'), findsOneWidget);
        expect(find.text('Actioned'), findsOneWidget);
        expect(find.text('Dismissed'), findsOneWidget);
        expect(find.text(_filedAt('2026-12-30T10:00:00.000Z')), findsOneWidget);
        expect(
          find.text(_closedAt('2026-12-30T12:30:00.000Z')),
          findsOneWidget,
        );
        expect(
          find.text(_closedAt('2026-12-29T11:15:00.000Z')),
          findsOneWidget,
        );

        expect(find.text('Agent disclosure'), findsOneWidget);
        expect(find.text('Consent'), findsOneWidget);
        expect(find.text('Blocking'), findsOneWidget);
        expect(find.text('Reporting'), findsOneWidget);
        expect(find.text('988 Suicide & Crisis Lifeline'), findsOneWidget);
        expect(find.text('Call or text 988, 24 hours a day'), findsOneWidget);
        expect(find.text('Crisis Text Line'), findsOneWidget);
        expect(find.text('Text HOME to 741741'), findsOneWidget);
        expect(find.text('Emergency services'), findsNothing);
        expect(
          find.byKey(const ValueKey<String>('safety-crisis-default')),
          findsNothing,
        );

        harness.transport.enqueueJson(
          200,
          body: safetyBlockedViewFixture(
            id: 'fr_blocked',
            displayName: 'Morgan',
            otherId: 'acc_3',
            blockedBy: null,
            status: 'pending',
            aConsent: 'pending',
            bConsent: 'pending',
          ),
        );
        await _tap(
          tester,
          find.widgetWithText(EnvoySecondaryButton, 'Unblock'),
        );
        await _settle(tester);

        expect(find.text('Morgan'), findsNothing);
        expect(find.text('Casey'), findsOneWidget);
        expect(
          find.text(
            'Morgan is unblocked. Both owners must consent again before '
            'personal agent contact can resume.',
          ),
          findsOneWidget,
        );
        expect(harness.transport.requests.last.method, CoreHttpMethod.delete);
        expect(
          harness.transport.requests.last.uri.path,
          '/v1/friendships/fr_blocked/block',
        );

        final Map<String, String> destinations = <String, String>{
          'Owner Sessions': AppRoutes.ownerSessions,
          'Friend Connections': AppRoutes.friendConnections,
          'Approvals': AppRoutes.approvals,
          'Action Log': AppRoutes.actionLog,
          'Notifications': AppRoutes.notifications,
          'Settings': AppRoutes.settings,
        };
        for (final MapEntry<String, String> entry in destinations.entries) {
          await _tap(tester, find.byTooltip('Open navigation menu'));
          await _settle(tester);
          await _tap(
            tester,
            find.descendant(
              of: find.byType(Drawer),
              matching: find.text(entry.key),
            ),
          );
          await _settle(tester);
          expect(navigated.last, entry.value);
        }
        semantics.dispose();
      },
    );

    testWidgets(
      'empty blocked accounts show the No safety activity route illustration '
      'with Contact support and report history shows its empty message',
      (WidgetTester tester) async {
        final SafetyTestHarness harness = SafetyTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          accountLocale: 'en-US',
          blockedAccounts: const <Map<String, Object?>>[],
          reports: const <Map<String, Object?>>[],
        );
        await _pumpScreen(tester, harness);

        expect(find.text('No safety activity yet'), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (Widget widget) =>
                widget is Semantics &&
                widget.properties.label ==
                    'A calm route between personal agents leading to support, '
                        'pointing toward contacting support.',
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('safety-blocked-empty')),
          findsOneWidget,
        );
        expect(find.text('No reports yet'), findsOneWidget);
        expect(
          find.text('Filed reports appear here with their status.'),
          findsOneWidget,
        );
        expect(find.text('988 Suicide & Crisis Lifeline'), findsOneWidget);
        expect(_contactSupportButton(), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey<String>('safety-blocked-empty')),
            matching: find.widgetWithText(
              EnvoyPrimaryButton,
              'Contact support',
            ),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'loading keeps crisis resources and Contact support available while '
      'both list regions show progress',
      (WidgetTester tester) async {
        final SafetyTestHarness harness = SafetyTestHarness();
        addTearDown(harness.dispose);
        harness.transport.handler = (CoreHttpRequest request, int _) =>
            Completer<CoreHttpResponse>().future;
        await _pumpScreen(tester, harness, settle: false);

        expect(find.text('Loading your safety activity…'), findsNWidgets(2));
        expect(
          find.byKey(const ValueKey<String>('safety-blocked-loading')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('safety-reports-loading')),
          findsOneWidget,
        );
        expect(find.text('988 Suicide & Crisis Lifeline'), findsOneWidget);
        expect(find.text('Crisis Text Line'), findsOneWidget);
        expect(_contactSupportButton(), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('safety-crisis-default')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'error shows inline retry while crisis resources and Contact support '
      'stay available, and retry recovers',
      (WidgetTester tester) async {
        final SafetyTestHarness harness = SafetyTestHarness();
        addTearDown(harness.dispose);
        harness.transport.handler = (CoreHttpRequest request, int _) async =>
            safetyJsonResponse(500, safetyCoreErrorBody(500));
        await harness.controller.initialize();
        await _pumpScreen(tester, harness);

        expect(
          find.text("We couldn't load your safety activity"),
          findsOneWidget,
        );
        expect(
          find.text(
            'Envoy is having trouble right now. Try again in a moment.',
          ),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(EnvoySecondaryButton, 'Retry'),
          findsOneWidget,
        );
        expect(find.text('988 Suicide & Crisis Lifeline'), findsOneWidget);
        expect(find.text('Emergency services'), findsOneWidget);
        expect(_contactSupportButton(), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('safety-crisis-default')),
          findsOneWidget,
        );

        harness.transport.handler = null;
        harness.enqueueLoad(
          accountLocale: 'en-US',
          blockedAccounts: <Map<String, Object?>>[safetyBlockedByMeFixture()],
          reports: <Map<String, Object?>>[safetyReportFixture()],
        );
        await _tap(tester, find.widgetWithText(EnvoySecondaryButton, 'Retry'));
        await _settle(tester);

        expect(
          find.text("We couldn't load your safety activity"),
          findsNothing,
        );
        expect(find.text('Morgan'), findsOneWidget);
        expect(find.text('Spam'), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('safety-crisis-default')),
          findsNothing,
        );
        expect(find.text('Emergency services'), findsNothing);
      },
    );

    testWidgets(
      'offline shows cached blocked accounts and reports read-only, disables '
      'unblock with a stated reason, and Contact support still works',
      (WidgetTester tester) async {
        final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
        final SafetyTestHarness online = SafetyTestHarness(cacheStore: store);
        await online.loadInitial(
          accountLocale: 'en-US',
          blockedAccounts: <Map<String, Object?>>[safetyBlockedByMeFixture()],
          reports: <Map<String, Object?>>[safetyReportFixture()],
        );
        await online.dispose();

        final SafetyTestHarness harness = SafetyTestHarness(
          connection: ConnectionStatus.offline,
          cacheStore: store,
        );
        addTearDown(harness.dispose);
        await harness.controller.initialize();
        await _pumpScreen(tester, harness);

        expect(find.text("You're offline"), findsOneWidget);
        expect(
          find.text(
            'Showing your saved blocked accounts and report history. '
            'Reconnect to unblock someone.',
          ),
          findsOneWidget,
        );
        expect(find.text('Morgan'), findsOneWidget);
        expect(find.text('Spam'), findsOneWidget);
        expect(
          find.text('Unblocking is unavailable until you reconnect.'),
          findsOneWidget,
        );
        final EnvoySecondaryButton unblock = tester
            .widget<EnvoySecondaryButton>(
              find.widgetWithText(EnvoySecondaryButton, 'Unblock'),
            );
        expect(unblock.onPressed, isNull);
        expect(find.bySemanticsLabel('Unblock Morgan'), findsOneWidget);
        expect(find.text('988 Suicide & Crisis Lifeline'), findsOneWidget);

        await _tap(tester, _contactSupportButton());
        await _settle(tester);
        expect(harness.mailComposer.addresses, <String>[supportEmailAddress]);
        expect(harness.transport.requests, isEmpty);
      },
    );

    testWidgets(
      'offline without a cache explains that safety activity needs a '
      'connection while crisis resources and Contact support stay available',
      (WidgetTester tester) async {
        final SafetyTestHarness harness = SafetyTestHarness(
          connection: ConnectionStatus.offline,
        );
        addTearDown(harness.dispose);
        await harness.controller.initialize();
        await _pumpScreen(tester, harness);

        expect(find.text("You're offline"), findsOneWidget);
        expect(
          find.text(
            'Reconnect to load your blocked accounts and report history. '
            'Crisis resources and Contact support are still available.',
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('safety-offline-no-cache')),
          findsOneWidget,
        );
        expect(
          find.text("Safety activity isn't saved on this device"),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('safety-blocked-empty')),
          findsNothing,
        );
        expect(find.text('988 Suicide & Crisis Lifeline'), findsOneWidget);
        expect(find.text('Emergency services'), findsOneWidget);
        expect(_contactSupportButton(), findsOneWidget);
      },
    );

    testWidgets(
      'unblock failure keeps the owner blocked with inline retry, and retry '
      'clears the block after the server confirms',
      (WidgetTester tester) async {
        final SafetyTestHarness harness = SafetyTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          blockedAccounts: <Map<String, Object?>>[safetyBlockedByMeFixture()],
        );
        await _pumpScreen(tester, harness);
        harness.transport.enqueueJson(500, body: safetyCoreErrorBody(500));

        await _tap(
          tester,
          find.widgetWithText(EnvoySecondaryButton, 'Unblock'),
        );
        await _settle(tester);

        expect(find.text("We couldn't unblock Morgan"), findsOneWidget);
        expect(
          find.text(
            'Envoy is having trouble right now. Try again in a moment.',
          ),
          findsOneWidget,
        );
        expect(find.text('Morgan'), findsOneWidget);
        expect(find.widgetWithText(TextButton, 'Retry'), findsOneWidget);

        harness.transport.enqueueJson(
          200,
          body: safetyBlockedViewFixture(
            id: 'fr_blocked',
            displayName: 'Morgan',
            otherId: 'acc_3',
            blockedBy: null,
            status: 'pending',
            aConsent: 'pending',
            bConsent: 'pending',
          ),
        );
        await _tap(tester, find.widgetWithText(TextButton, 'Retry'));
        await _settle(tester);

        expect(find.text('Morgan'), findsNothing);
        expect(find.text("We couldn't unblock Morgan"), findsNothing);
        expect(
          find.text(
            'Morgan is unblocked. Both owners must consent again before '
            'personal agent contact can resume.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Contact support opens the mail composer addressed to support@envoy.app',
      (WidgetTester tester) async {
        final SafetyTestHarness harness = SafetyTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          blockedAccounts: <Map<String, Object?>>[safetyBlockedByMeFixture()],
        );
        await _pumpScreen(tester, harness);

        await _tap(tester, _contactSupportButton());
        await _settle(tester);

        expect(harness.mailComposer.addresses, <String>[supportEmailAddress]);
        expect(harness.copiedAddresses, isEmpty);
        expect(
          find.byKey(const ValueKey<String>('safety-contact-copied')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey<String>('safety-contact-error')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'handlerUnavailable copies support@envoy.app and shows copied feedback',
      (WidgetTester tester) async {
        final SafetyTestHarness harness = SafetyTestHarness(
          mailResult: MailComposerResult.unavailable,
        );
        addTearDown(harness.dispose);
        await harness.loadInitial(
          blockedAccounts: <Map<String, Object?>>[safetyBlockedByMeFixture()],
        );
        await _pumpScreen(tester, harness);

        await _tap(tester, _contactSupportButton());
        await _settle(tester);

        expect(harness.mailComposer.addresses, <String>[supportEmailAddress]);
        expect(harness.copiedAddresses, <String>[supportEmailAddress]);
        expect(harness.controller.handlerUnavailable, isTrue);
        expect(
          find.byKey(const ValueKey<String>('safety-contact-copied')),
          findsOneWidget,
        );
        expect(find.text('Support address copied'), findsWidgets);
        expect(
          find.text(
            'support@envoy.app is on your clipboard. Open your email app and '
            'paste it into a new message.',
          ),
          findsWidgets,
        );
      },
    );

    testWidgets(
      'copy failure shows fallback guidance with the support address',
      (WidgetTester tester) async {
        final SafetyTestHarness harness = SafetyTestHarness(
          mailResult: MailComposerResult.unavailable,
          copyToClipboard: (String address) async {
            throw StateError('clipboard unavailable');
          },
        );
        addTearDown(harness.dispose);
        await harness.loadInitial(
          blockedAccounts: <Map<String, Object?>>[safetyBlockedByMeFixture()],
        );
        await _pumpScreen(tester, harness);

        await _tap(tester, _contactSupportButton());
        await _settle(tester);

        expect(
          find.byKey(const ValueKey<String>('safety-contact-error')),
          findsOneWidget,
        );
        expect(find.text("We couldn't contact support"), findsOneWidget);
        expect(
          find.text(
            "We couldn't copy the support address. Write to support@envoy.app "
            'from your email app instead.',
          ),
          findsWidgets,
        );
        expect(harness.controller.handlerUnavailable, isFalse);
      },
    );

    testWidgets(
      'crisisUnavailable shows default United States and European Union '
      'resources with Contact support, while an EU locale shows EU resources',
      (WidgetTester tester) async {
        final SafetyTestHarness fallback = SafetyTestHarness();
        addTearDown(fallback.dispose);
        await fallback.loadInitial(
          accountLocale: 'ja-JP',
          blockedAccounts: <Map<String, Object?>>[safetyBlockedByMeFixture()],
        );
        await _pumpScreen(tester, fallback);

        expect(
          find.byKey(const ValueKey<String>('safety-crisis-default')),
          findsOneWidget,
        );
        expect(find.text('Showing default crisis resources'), findsOneWidget);
        expect(find.text('988 Suicide & Crisis Lifeline'), findsOneWidget);
        expect(find.text('Call or text 988, 24 hours a day'), findsOneWidget);
        expect(find.text('Emergency services'), findsOneWidget);
        expect(find.text('Call 112 for immediate danger'), findsOneWidget);
        expect(find.text('United States'), findsOneWidget);
        expect(find.text('European Union'), findsOneWidget);
        expect(_contactSupportButton(), findsOneWidget);

        final SafetyTestHarness eu = SafetyTestHarness();
        addTearDown(eu.dispose);
        await eu.loadInitial(accountLocale: 'de-DE');
        await _pumpScreen(tester, eu);

        expect(
          find.byKey(const ValueKey<String>('safety-crisis-default')),
          findsNothing,
        );
        expect(find.text('988 Suicide & Crisis Lifeline'), findsNothing);
        expect(find.text('Emergency services'), findsOneWidget);
        expect(find.text('Call 112 for immediate danger'), findsOneWidget);
        expect(find.text('Emotional support helpline'), findsOneWidget);
        expect(find.text('Call 116 123 where available'), findsOneWidget);
        expect(find.text('European Union'), findsOneWidget);
        expect(find.text('United States'), findsNothing);
      },
    );
  });
}
