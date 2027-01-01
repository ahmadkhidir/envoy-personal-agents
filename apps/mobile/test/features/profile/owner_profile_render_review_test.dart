import 'dart:async';

import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/profile/profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/fake_core_transport.dart';
import 'profile_test_harness.dart';

const List<Size> _targets = <Size>[Size(320, 640), Size(430, 932)];
const List<ThemeMode> _modes = <ThemeMode>[ThemeMode.light, ThemeMode.dark];
const List<double> _scales = <double>[1.0, 2.0];

Future<ProfileTestHarness> _buildState(String state) async {
  switch (state) {
    case 'loading':
      final ProfileTestHarness harness = ProfileTestHarness();
      harness.transport.handler = (CoreHttpRequest request, int index) =>
          Completer<CoreHttpResponse>().future;
      return harness;
    case 'empty':
      final ProfileTestHarness harness = ProfileTestHarness();
      await harness.loadInitial(profile: emptyOwnerProfileJson());
      return harness;
    case 'error':
      final ProfileTestHarness harness = ProfileTestHarness();
      harness.transport.enqueueJson(500, body: errorJson());
      await harness.controller.initialize();
      return harness;
    case 'offlineCached':
      final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
      final ProfileTestHarness online = ProfileTestHarness(cacheStore: store);
      await online.loadInitial();
      await online.dispose();
      final ProfileTestHarness harness = ProfileTestHarness(
        connection: ConnectionStatus.offline,
        cacheStore: store,
      );
      await harness.controller.initialize();
      return harness;
    case 'offlineNoCache':
      final ProfileTestHarness harness = ProfileTestHarness(
        connection: ConnectionStatus.offline,
      );
      await harness.controller.initialize();
      return harness;
    case 'loaded':
      final ProfileTestHarness harness = ProfileTestHarness();
      await harness.loadInitial();
      return harness;
    case 'refreshError':
      final ProfileTestHarness harness = ProfileTestHarness();
      await harness.loadInitial();
      harness.transport.enqueueJson(500, body: errorJson());
      await harness.controller.refresh();
      return harness;
    case 'saveError':
      final ProfileTestHarness harness = ProfileTestHarness();
      await harness.loadInitial();
      harness.controller.setAvailabilityDraft('Updated availability.');
      harness.transport.enqueueJson(500, body: errorJson());
      await harness.controller.saveProfile();
      return harness;
    case 'validationError':
      final ProfileTestHarness harness = ProfileTestHarness();
      await harness.loadInitial();
      harness.controller.setAvailabilityDraft('a' * 2001);
      await harness.controller.saveProfile();
      return harness;
    case 'saving':
      final ProfileTestHarness harness = ProfileTestHarness();
      await harness.loadInitial();
      harness.controller.setAvailabilityDraft('Pending availability.');
      harness.transport.handler = (CoreHttpRequest request, int index) =>
          Completer<CoreHttpResponse>().future;
      unawaited(harness.controller.saveProfile());
      return harness;
    default:
      throw ArgumentError.value(state, 'state', 'Unknown render state.');
  }
}

String _expectedTextFor(String state) {
  return switch (state) {
    'loading' => 'Loading your owner profile…',
    'empty' => 'No profile details yet',
    'error' => "We couldn't load your owner profile",
    'offlineCached' =>
      'Showing the owner profile saved on this device. Reconnect to save '
          'changes.',
    'offlineNoCache' => 'Reconnect to load and edit your owner profile.',
    'loaded' => 'Availability',
    'refreshError' => "We couldn't refresh your owner profile",
    'saveError' => "We couldn't save your owner profile",
    'validationError' => 'Availability must be 2,000 characters or fewer.',
    'saving' => 'Saving profile…',
    _ => 'Owner profile',
  };
}

void main() {
  testWidgets(
    'every declared Screen 14 state renders at 320 and 430 px portrait, light '
    'and dark, with enlarged text without overflow',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const List<String> states = <String>[
        'loading',
        'empty',
        'error',
        'offlineCached',
        'offlineNoCache',
        'loaded',
        'refreshError',
        'saveError',
        'validationError',
        'saving',
      ];
      for (final String state in states) {
        final ProfileTestHarness harness = await _buildState(state);
        for (final Size size in _targets) {
          for (final ThemeMode mode in _modes) {
            for (final double scale in _scales) {
              final String reason =
                  '$state @ ${size.width.toInt()}px ${mode.name} x$scale';
              await pumpProfileSurface(
                tester,
                wrapProfileWidget(
                  harness,
                  OwnerProfileScreen(
                    key: ValueKey<String>(
                      'profile-$state-${size.width}-${mode.name}-$scale',
                    ),
                    controller: harness.controller,
                    onNavigate: (String _) {},
                  ),
                  themeMode: mode,
                  textScale: scale,
                  disableAnimations: true,
                ),
                size: size,
              );
              await tester.pump();
              expect(tester.takeException(), isNull, reason: reason);
              expect(
                find.text(_expectedTextFor(state)),
                findsWidgets,
                reason: reason,
              );
              expect(find.text('Owner profile'), findsWidgets, reason: reason);
            }
          }
        }
        await harness.dispose();
      }
    },
  );
}
