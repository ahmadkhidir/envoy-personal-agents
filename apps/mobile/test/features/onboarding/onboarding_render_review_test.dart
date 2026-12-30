import 'dart:async';

import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/onboarding/onboarding.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'onboarding_test_harness.dart';

const List<Size> _targets = <Size>[Size(320, 640), Size(430, 932)];
const List<ThemeMode> _modes = <ThemeMode>[ThemeMode.light, ThemeMode.dark];
const List<double> _scales = <double>[1.0, 2.0];

Future<OnboardingTestHarness> _buildState(String state) async {
  if (state == 'offline') {
    return OnboardingTestHarness(connection: ConnectionStatus.offline);
  }
  final OnboardingTestHarness harness = OnboardingTestHarness();
  switch (state) {
    case 'loading':
      final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
      harness.transport.handler = (CoreHttpRequest request, int index) =>
          gate.future;
      unawaited(harness.controller.loadChecklist());
      break;
    case 'empty':
      harness.transport.enqueueJson(200, body: onboardingEmptyStateJson());
      await harness.controller.loadChecklist();
      break;
    case 'error':
      harness.transport.enqueueJson(500, body: coreErrorBody(500));
      await harness.controller.loadChecklist();
      break;
    case 'partial':
      harness.transport.enqueueJson(
        200,
        body: onboardingStateJson(
          steps: <String, bool>{'ownerProfile': true, 'agentControls': true},
        ),
      );
      await harness.controller.loadChecklist();
      break;
    case 'complete':
      harness.transport.enqueueJson(200, body: onboardingAllCompleteJson());
      await harness.controller.loadChecklist();
      break;
    case 'stepError':
      harness.transport.enqueueJson(
        200,
        body: onboardingStateJson(omit: <String>{'memory'}),
      );
      await harness.controller.loadChecklist();
      break;
    case 'offlineCached':
      harness.transport.enqueueJson(
        200,
        body: onboardingStateJson(steps: <String, bool>{'ownerProfile': true}),
      );
      await harness.controller.loadChecklist();
      harness.connectivity.setStatus(ConnectionStatus.offline);
      break;
    case 'completeError':
      harness.transport.enqueueJson(200, body: onboardingAllCompleteJson());
      await harness.controller.loadChecklist();
      harness.transport.enqueueJson(500, body: coreErrorBody(500));
      await harness.controller.completeOnboarding();
      break;
    case 'completing':
      harness.transport.enqueueJson(200, body: onboardingAllCompleteJson());
      await harness.controller.loadChecklist();
      final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
      harness.transport.handler = (CoreHttpRequest request, int index) =>
          gate.future;
      unawaited(harness.controller.completeOnboarding());
      break;
    default:
      throw ArgumentError.value(state, 'state', 'Unknown render state.');
  }
  return harness;
}

String _expectedTextFor(String state) {
  return switch (state) {
    'loading' => 'Loading your setup checklist…',
    'empty' => 'Start setup',
    'error' => "We couldn't load your setup checklist",
    'offline' => "You're offline",
    'partial' => '2 of 5 steps complete',
    'complete' => 'Setup complete',
    'stepError' => "We couldn't load the Memory step",
    'offlineCached' => 'Showing the checklist saved on this device.',
    'completeError' => "We couldn't record onboarding completion",
    'completing' => 'Recording your onboarding…',
    _ => 'Start setup',
  };
}

void main() {
  testWidgets(
    'every declared Screen 11 state renders at 320 and 430 px portrait, light '
    'and dark, with enlarged text without overflow',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const List<String> states = <String>[
        'loading',
        'empty',
        'error',
        'offline',
        'partial',
        'complete',
        'stepError',
        'offlineCached',
        'completeError',
        'completing',
      ];
      for (final String state in states) {
        final OnboardingTestHarness harness = await _buildState(state);
        for (final Size size in _targets) {
          for (final ThemeMode mode in _modes) {
            for (final double scale in _scales) {
              final String reason =
                  '$state @ ${size.width.toInt()}px ${mode.name} x$scale';
              await pumpOnboardingSurface(
                tester,
                wrapOnboardingWidget(
                  harness,
                  OnboardingScreen(
                    key: ValueKey<String>(
                      'onboarding-$state-${size.width}-${mode.name}-$scale',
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
              expect(tester.takeException(), isNull, reason: reason);
              expect(
                find.text(_expectedTextFor(state)),
                findsWidgets,
                reason: reason,
              );
              expect(
                find.text('Continue to Owner Sessions'),
                findsWidgets,
                reason: reason,
              );
              expect(
                find.text('Your personal agent is ready'),
                findsOneWidget,
                reason: reason,
              );
            }
          }
        }
        await harness.dispose();
      }
    },
  );
}
