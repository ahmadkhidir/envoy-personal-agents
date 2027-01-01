import 'dart:async';

import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/memory/memory.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'memory_test_harness.dart';

const List<Size> _targets = <Size>[Size(320, 640), Size(430, 932)];
const List<ThemeMode> _modes = <ThemeMode>[ThemeMode.light, ThemeMode.dark];
const List<double> _scales = <double>[1.0, 2.0];

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump();
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await _settle(tester);
}

Future<MemoryTestHarness> _buildState(String state) async {
  switch (state) {
    case 'loading':
      final MemoryTestHarness harness = MemoryTestHarness();
      harness.transport.handler = (CoreHttpRequest request, int _) =>
          Completer<CoreHttpResponse>().future;
      return harness;
    case 'empty':
      final MemoryTestHarness harness = MemoryTestHarness();
      await harness.loadInitial();
      return harness;
    case 'error':
      final MemoryTestHarness harness = MemoryTestHarness();
      harness.transport.enqueueJson(500, body: memoryCoreErrorBody(500));
      await harness.controller.initialize();
      return harness;
    case 'offlineCached':
      final MemoryTestHarness online = MemoryTestHarness();
      await online.loadInitial(
        memories: <Map<String, Object?>>[memoryFixture()],
      );
      await online.dispose();
      final MemoryTestHarness harness = MemoryTestHarness(
        connection: ConnectionStatus.offline,
        cacheStore: online.offlineStore,
      );
      await harness.controller.initialize();
      return harness;
    case 'offlineNoCache':
      final MemoryTestHarness harness = MemoryTestHarness(
        connection: ConnectionStatus.offline,
      );
      await harness.controller.initialize();
      return harness;
    case 'list':
      final MemoryTestHarness harness = MemoryTestHarness();
      await harness.loadInitial(
        memories: <Map<String, Object?>>[
          memoryFixture(),
          memoryFixture(
            id: 'cm_2',
            label: 'Weekend plan',
            detailText: 'Prefers a morning hike.',
          ),
        ],
      );
      return harness;
    case 'editorNew':
      final MemoryTestHarness harness = MemoryTestHarness();
      await harness.loadInitial();
      harness.controller.startCreate();
      return harness;
    case 'editorError':
      final MemoryTestHarness harness = MemoryTestHarness();
      await harness.loadInitial(
        memories: <Map<String, Object?>>[memoryFixture()],
      );
      harness.controller.selectMemory('cm_1');
      harness.controller.updateDetailDraft('Prefers quiet restaurants.');
      harness.transport.enqueueJson(500, body: memoryCoreErrorBody(500));
      await harness.controller.saveEditor();
      return harness;
    case 'deleteConfirm':
    case 'deleteError':
    case 'deleteOffline':
      final MemoryTestHarness harness;
      if (state == 'deleteOffline') {
        final MemoryTestHarness online = MemoryTestHarness();
        await online.loadInitial(
          memories: <Map<String, Object?>>[memoryFixture()],
        );
        await online.dispose();
        harness = MemoryTestHarness(
          connection: ConnectionStatus.offline,
          cacheStore: online.offlineStore,
        );
        await harness.controller.initialize();
      } else {
        harness = MemoryTestHarness();
        await harness.loadInitial(
          memories: <Map<String, Object?>>[memoryFixture()],
        );
      }
      return harness;
    default:
      throw ArgumentError.value(state, 'state', 'Unknown render state.');
  }
}

String _expectedTextFor(String state) {
  return switch (state) {
    'loading' => 'Loading confirmed memory…',
    'empty' => 'No confirmed memory yet',
    'error' => "We couldn't load your confirmed memory",
    'offlineCached' =>
      'Showing the confirmed memory saved on this device. Reconnect to add, '
          'correct, or delete details.',
    'offlineNoCache' => 'Reconnect to load your confirmed memory.',
    'list' => 'Dinner preference',
    'editorNew' => 'New detail',
    'editorError' => "We couldn't save that detail",
    'deleteConfirm' => 'Delete this detail?',
    'deleteError' =>
      "We couldn't delete that detail. It is still active. Try again.",
    'deleteOffline' => 'Reconnect to delete this detail.',
    _ => 'Memory',
  };
}

void main() {
  testWidgets(
    'every declared Screen 7 state and overlay renders at 320 and 430 px '
    'portrait, light and dark, with enlarged text without overflow',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const List<String> states = <String>[
        'loading',
        'empty',
        'error',
        'offlineCached',
        'offlineNoCache',
        'list',
        'editorNew',
        'editorError',
        'deleteConfirm',
        'deleteError',
        'deleteOffline',
      ];
      for (final String state in states) {
        for (final Size size in _targets) {
          for (final ThemeMode mode in _modes) {
            for (final double scale in _scales) {
              final String reason =
                  '$state @ ${size.width.toInt()}px ${mode.name} x$scale';
              final MemoryTestHarness harness = await _buildState(state);
              await pumpMemorySurface(
                tester,
                wrapMemoryWidget(
                  harness,
                  MemoryScreen(
                    key: ValueKey<String>(
                      'memory-$state-${size.width}-${mode.name}-$scale',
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
              await _settle(tester);
              if (state == 'deleteConfirm' ||
                  state == 'deleteError' ||
                  state == 'deleteOffline') {
                await _tapVisible(
                  tester,
                  find.byKey(const ValueKey<String>('memory-delete-cm_1')),
                );
                if (state == 'deleteError') {
                  harness.transport.enqueueJson(
                    500,
                    body: memoryCoreErrorBody(500),
                  );
                  await _tapVisible(
                    tester,
                    find.widgetWithText(
                      EnvoyDestructiveButton,
                      'Delete memory',
                    ),
                  );
                }
              }
              expect(tester.takeException(), isNull, reason: reason);
              expect(
                find.text(_expectedTextFor(state)),
                findsWidgets,
                reason: reason,
              );
              await tester.pumpWidget(const SizedBox.shrink());
              await tester.pump();
              await harness.dispose();
            }
          }
        }
      }
    },
  );
}
