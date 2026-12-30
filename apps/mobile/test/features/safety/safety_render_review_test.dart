import 'dart:async';

import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/platform/platform.dart';
import 'package:envoy/features/safety/safety.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'safety_test_harness.dart';

const List<Size> _targets = <Size>[Size(320, 640), Size(430, 932)];
const List<ThemeMode> _modes = <ThemeMode>[ThemeMode.light, ThemeMode.dark];
const List<double> _scales = <double>[1.0, 2.0];

Future<SafetyTestHarness> _buildState(String state) async {
  switch (state) {
    case 'loading':
      final SafetyTestHarness harness = SafetyTestHarness();
      harness.transport.handler = (CoreHttpRequest request, int _) =>
          Completer<CoreHttpResponse>().future;
      return harness;
    case 'error':
      final SafetyTestHarness harness = SafetyTestHarness();
      harness.transport.handler = (CoreHttpRequest request, int _) async =>
          safetyJsonResponse(500, safetyCoreErrorBody(500));
      await harness.controller.initialize();
      return harness;
    case 'offlineCached':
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
      await harness.controller.initialize();
      return harness;
    case 'offlineNoCache':
      final SafetyTestHarness harness = SafetyTestHarness(
        connection: ConnectionStatus.offline,
      );
      await harness.controller.initialize();
      return harness;
    case 'activity':
      final SafetyTestHarness harness = SafetyTestHarness();
      await harness.loadInitial(
        accountLocale: 'en-US',
        blockedAccounts: <Map<String, Object?>>[
          safetyBlockedByMeFixture(),
          safetyBlockedByOtherFixture(),
        ],
        reports: <Map<String, Object?>>[
          safetyReportFixture(
            reasonCode: 'unwantedContact',
            status: 'open',
            createdAt: '2026-12-30T10:00:00.000Z',
          ),
          safetyReportFixture(
            id: 'sr_2',
            reasonCode: 'spam',
            status: 'actioned',
            createdAt: '2026-12-29T09:00:00.000Z',
            closedAt: '2026-12-30T12:30:00.000Z',
          ),
        ],
      );
      return harness;
    case 'blockedEmpty':
      final SafetyTestHarness harness = SafetyTestHarness();
      await harness.loadInitial(
        accountLocale: 'en-US',
        blockedAccounts: const <Map<String, Object?>>[],
        reports: <Map<String, Object?>>[safetyReportFixture()],
      );
      return harness;
    case 'reportsEmpty':
      final SafetyTestHarness harness = SafetyTestHarness();
      await harness.loadInitial(
        accountLocale: 'en-US',
        blockedAccounts: <Map<String, Object?>>[safetyBlockedByMeFixture()],
        reports: const <Map<String, Object?>>[],
      );
      return harness;
    case 'allEmpty':
      final SafetyTestHarness harness = SafetyTestHarness();
      await harness.loadInitial(
        accountLocale: 'en-US',
        blockedAccounts: const <Map<String, Object?>>[],
        reports: const <Map<String, Object?>>[],
      );
      return harness;
    case 'unblockError':
      final SafetyTestHarness harness = SafetyTestHarness();
      await harness.loadInitial(
        accountLocale: 'en-US',
        blockedAccounts: <Map<String, Object?>>[safetyBlockedByMeFixture()],
      );
      harness.transport.enqueueJson(500, body: safetyCoreErrorBody(500));
      await harness.controller.unblock('fr_blocked');
      return harness;
    case 'handlerUnavailable':
      final SafetyTestHarness harness = SafetyTestHarness(
        mailResult: MailComposerResult.unavailable,
      );
      await harness.loadInitial(
        accountLocale: 'en-US',
        blockedAccounts: <Map<String, Object?>>[safetyBlockedByMeFixture()],
      );
      await harness.controller.contactSupport();
      return harness;
    case 'crisisUnavailable':
      final SafetyTestHarness harness = SafetyTestHarness();
      await harness.loadInitial(
        accountLocale: 'ja-JP',
        blockedAccounts: <Map<String, Object?>>[safetyBlockedByMeFixture()],
        reports: <Map<String, Object?>>[safetyReportFixture()],
      );
      return harness;
    case 'eu':
      final SafetyTestHarness harness = SafetyTestHarness();
      await harness.loadInitial(
        accountLocale: 'de-DE',
        blockedAccounts: <Map<String, Object?>>[safetyBlockedByMeFixture()],
        reports: <Map<String, Object?>>[safetyReportFixture()],
      );
      return harness;
    default:
      throw ArgumentError.value(state, 'state', 'Unknown render state.');
  }
}

String _expectedTextFor(String state) {
  return switch (state) {
    'loading' => 'Loading your safety activity…',
    'error' => "We couldn't load your safety activity",
    'offlineCached' =>
      'Showing your saved blocked accounts and report history. Reconnect to '
          'unblock someone.',
    'offlineNoCache' =>
      'Reconnect to load your blocked accounts and report history. Crisis '
          'resources and Contact support are still available.',
    'activity' => 'Blocked by you',
    'blockedEmpty' => 'No safety activity yet',
    'reportsEmpty' => 'Filed reports appear here with their status.',
    'allEmpty' => 'No safety activity yet',
    'unblockError' => "We couldn't unblock Morgan",
    'handlerUnavailable' => 'Support address copied',
    'crisisUnavailable' => 'Showing default crisis resources',
    'eu' => 'European Union',
    _ => 'Safety & Help',
  };
}

void main() {
  testWidgets(
    'every declared Screen 16 state renders at 320 and 430 px portrait, light '
    'and dark, with enlarged text without overflow',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const List<String> states = <String>[
        'loading',
        'error',
        'offlineCached',
        'offlineNoCache',
        'activity',
        'blockedEmpty',
        'reportsEmpty',
        'allEmpty',
        'unblockError',
        'handlerUnavailable',
        'crisisUnavailable',
        'eu',
      ];
      for (final String state in states) {
        final SafetyTestHarness harness = await _buildState(state);
        for (final Size size in _targets) {
          for (final ThemeMode mode in _modes) {
            for (final double scale in _scales) {
              final String reason =
                  '$state @ ${size.width.toInt()}px ${mode.name} x$scale';
              await pumpSafetySurface(
                tester,
                wrapSafetyWidget(
                  harness,
                  SafetyScreen(
                    key: ObjectKey(harness.controller),
                    controller: harness.controller,
                    onNavigate: (String _) {},
                  ),
                  themeMode: mode,
                  textScale: scale,
                  disableAnimations: true,
                ),
                size: size,
              );
              expect(tester.takeException(), isNull, reason: reason);
              expect(
                find.text(_expectedTextFor(state)),
                findsWidgets,
                reason: reason,
              );
              expect(find.text('Safety & Help'), findsWidgets, reason: reason);
            }
          }
        }
        await harness.dispose();
      }
    },
  );
}
