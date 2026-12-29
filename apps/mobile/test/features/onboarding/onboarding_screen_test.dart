import 'dart:async';

import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/onboarding/onboarding.dart';
import 'package:envoy/theme/theme.dart';
import 'package:envoy/widgets/notice_banner.dart';
import 'package:envoy/widgets/route_illustration.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/fake_core_transport.dart';
import 'onboarding_test_harness.dart';

Widget _host(
  OnboardingHarness harness, {
  ThemeMode themeMode = ThemeMode.light,
  VoidCallback? onStartSetup,
  ValueChanged<OnboardingStepKey>? onOpenStep,
  ValueChanged<OnboardingCompletion>? onCompleted,
  Map<String, WidgetBuilder>? routes,
  bool disableAnimations = false,
}) {
  return UncontrolledProviderScope(
    container: harness.container,
    child: MaterialApp(
      theme: EnvoyTheme.light(),
      darkTheme: EnvoyTheme.dark(),
      themeMode: themeMode,
      routes: routes ?? const <String, WidgetBuilder>{},
      builder: (BuildContext context, Widget? child) {
        return MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: disableAnimations),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: OnboardingScreen(
        onStartSetup: onStartSetup,
        onOpenStep: onOpenStep,
        onCompleted: onCompleted,
      ),
    ),
  );
}

Future<OnboardingHarness> _pumpScreen(
  WidgetTester tester, {
  OnboardingHarness? harness,
  ThemeMode themeMode = ThemeMode.light,
  VoidCallback? onStartSetup,
  ValueChanged<OnboardingStepKey>? onOpenStep,
  ValueChanged<OnboardingCompletion>? onCompleted,
  Map<String, WidgetBuilder>? routes,
  bool disableAnimations = false,
}) async {
  final OnboardingHarness active = harness ?? OnboardingHarness();
  addTearDown(active.dispose);
  await tester.pumpWidget(
    _host(active,
      themeMode: themeMode,
      onStartSetup: onStartSetup,
      onOpenStep: onOpenStep,
      onCompleted: onCompleted,
      routes: routes,
      disableAnimations: disableAnimations,
    ),
  );
  await tester.pumpAndSettle();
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

OutlinedButton _outlinedButtonByKey(WidgetTester tester, String key) {
  return tester.widget<OutlinedButton>(
    find.descendant(
      of: find.byKey(ValueKey<String>(key)),
      matching: find.byType(OutlinedButton),
    ),
  );
}

FilledButton _filledButtonByKey(WidgetTester tester, String key) {
  return tester.widget<FilledButton>(
    find.descendant(
      of: find.byKey(ValueKey<String>(key)),
      matching: find.byType(FilledButton),
    ),
  );
}

void main() {
  testWidgets(
    'renders Screen 11 components at narrow, standard, and widest targets in '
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
          final OnboardingHarness harness = OnboardingHarness(
            steps: onboardingStepsJson(ownerProfile: true, agentControls: true),
          );
          await _pumpScreen(tester, harness: harness, themeMode: mode);

          expect(tester.takeException(), isNull, reason: '$mode at $size');
          expect(find.text('Meet your personal agent'), findsOneWidget);
          expect(find.textContaining('mutual owner consent'), findsOneWidget);
          expect(find.text('Setup checklist'), findsOneWidget);
          expect(find.text('Owner Profile'), findsOneWidget);
          expect(find.text('Agent Controls'), findsOneWidget);
          expect(find.text('Memory'), findsOneWidget);
          expect(find.text('Friend Connections'), findsOneWidget);
          expect(find.text('Payment Methods'), findsOneWidget);
          expect(find.text('Continue to Owner Sessions'), findsOneWidget);
          expect(find.text('Start setup'), findsOneWidget);
          expect(find.text('2 of 5 steps complete'), findsOneWidget);

          final EnvoyRouteIllustration illustration = tester
              .widget<EnvoyRouteIllustration>(
                find.byType(EnvoyRouteIllustration),
              );
          expect(
            illustration.illustration,
            RouteIllustration.personalAgentOnboardingRoute,
          );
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
    'keeps all Screen 11 components readable at enlarged text without overflow',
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
        final OnboardingHarness harness = OnboardingHarness(
          steps: onboardingAllCompleteStepsJson(),
        );
        await _pumpScreen(tester, harness: harness);

        expect(tester.takeException(), isNull, reason: 'scale 2 at $size');
        expect(find.text('Setup checklist'), findsOneWidget);
        expect(find.text('Continue to Owner Sessions'), findsOneWidget);
        for (final String title in onboardingStepTitles.values) {
          await tester.ensureVisible(find.text(title));
          await tester.pump();
          expect(find.text(title), findsOneWidget);
        }
      }
    },
  );

  testWidgets(
    'shows loading over the checklist region while the explanation stays '
    'readable',
    (tester) async {
      final Completer<CoreHttpResponse> completer =
          Completer<CoreHttpResponse>();
      final OnboardingHarness harness = OnboardingHarness();
      harness.checklistHandler = (CoreHttpRequest request) => completer.future;
      addTearDown(harness.dispose);

      await tester.pumpWidget(_host(harness));
      await tester.pump();
      await tester.pump();

      expect(find.text('Setup checklist'), findsOneWidget);
      expect(find.text('Loading your setup checklist…'), findsOneWidget);
      expect(find.text('Meet your personal agent'), findsOneWidget);
      expect(find.textContaining('mutual owner consent'), findsOneWidget);
      final FilledButton continueButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Continue to Owner Sessions'),
      );
      expect(continueButton.onPressed, isNotNull);

      completer.complete(
        jsonResponse(200, onboardingStateJson(steps: onboardingStepsJson())),
      );
      await tester.pumpAndSettle();
      expect(find.text('Loading your setup checklist…'), findsNothing);
      expect(find.text('Owner Profile'), findsOneWidget);
    },
  );

  testWidgets(
    'shows the empty checklist state with the route illustration and Start '
    'setup action',
    (tester) async {
      var startSetupCalls = 0;
      final OnboardingHarness harness = OnboardingHarness(steps: const []);
      await _pumpScreen(
        tester,
        harness: harness,
        onStartSetup: () => startSetupCalls++,
      );

      expect(
        find.byKey(const ValueKey<String>('onboarding-checklist-empty')),
        findsOneWidget,
      );
      expect(find.text('No setup steps are available yet'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('onboarding-start-setup')),
        findsNothing,
      );
      expect(find.byType(EnvoyRouteIllustration), findsNWidgets(2));
      final Finder emptyStart = find.byKey(
        const ValueKey<String>('onboarding-empty-start-setup'),
      );
      expect(emptyStart, findsOneWidget);
      final Size targetSize = tester.getSize(emptyStart);
      expect(targetSize.height, greaterThanOrEqualTo(44));
      expect(targetSize.width, greaterThanOrEqualTo(44));
      final FilledButton continueButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Continue to Owner Sessions'),
      );
      expect(continueButton.onPressed, isNotNull);

      await _tapVisible(tester, emptyStart);
      expect(startSetupCalls, 1);
      expect(find.text('Opening Agent Controls…'), findsOneWidget);
      await _drainSnackBar(tester);
    },
  );

  testWidgets(
    'shows an inline checklist error with retry while Continue stays available',
    (tester) async {
      final OnboardingHarness harness = OnboardingHarness();
      harness.checklistResponse = errorResponse(
        500,
        code: 'server_error',
        message: 'Down.',
      );
      await _pumpScreen(tester, harness: harness);

      expect(
        find.text(
          'The service is having trouble right now. Try again in a moment.',
        ),
        findsOneWidget,
      );
      final Finder retry = find.byKey(
        const ValueKey<String>('onboarding-retry-checklist'),
      );
      expect(retry, findsOneWidget);
      final FilledButton continueButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Continue to Owner Sessions'),
      );
      expect(continueButton.onPressed, isNotNull);
      final OutlinedButton startSetup = _outlinedButtonByKey(
        tester,
        'onboarding-start-setup',
      );
      expect(startSetup.onPressed, isNotNull);

      harness.checklistResponse = null;
      harness.checklistBody = onboardingStateJson(
        steps: onboardingStepsJson(ownerProfile: true),
      );
      await _tapVisible(tester, retry);
      await tester.pumpAndSettle();
      expect(find.text('Owner Profile'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('onboarding-retry-checklist')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'disables setup navigation and Continue offline, keeps the explanation '
    'readable, and refreshes on reconnect',
    (tester) async {
      final OnboardingHarness harness = OnboardingHarness(
        connection: ConnectionStatus.offline,
      );
      await _pumpScreen(tester, harness: harness);

      expect(
        find.byKey(const ValueKey<String>('onboarding-offline-notice')),
        findsOneWidget,
      );
      expect(find.text('Meet your personal agent'), findsOneWidget);
      expect(find.textContaining('mutual owner consent'), findsOneWidget);
      expect(find.text('Setup checklist unavailable offline'), findsOneWidget);
      final OutlinedButton startSetup = _outlinedButtonByKey(
        tester,
        'onboarding-start-setup',
      );
      expect(startSetup.onPressed, isNull);
      final FilledButton continueButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Continue to Owner Sessions'),
      );
      expect(continueButton.onPressed, isNull);
      expect(harness.transport.requests, isEmpty);

      harness.connectivity.setStatus(ConnectionStatus.online);
      await tester.pumpAndSettle();
      expect(find.text('Owner Profile'), findsOneWidget);
      expect(
        _outlinedButtonByKey(tester, 'onboarding-start-setup').onPressed,
        isNotNull,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Continue to Owner Sessions'),
            )
            .onPressed,
        isNotNull,
      );

      harness.connectivity.setStatus(ConnectionStatus.offline);
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('onboarding-offline-notice')),
        findsOneWidget,
      );
      expect(find.text('Owner Profile'), findsOneWidget);
      expect(
        tester
            .widget<InkWell>(
              find.byKey(
                const ValueKey<String>('onboarding-step-ownerProfile'),
              ),
            )
            .onTap,
        isNull,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Continue to Owner Sessions'),
            )
            .onPressed,
        isNull,
      );
    },
  );

  testWidgets(
    'opens Start setup and setup steps through declared route targets',
    (tester) async {
      var startSetupCalls = 0;
      final List<OnboardingStepKey> opened = <OnboardingStepKey>[];
      final OnboardingHarness harness = OnboardingHarness(
        steps: onboardingStepsJson(ownerProfile: true),
      );
      await _pumpScreen(
        tester,
        harness: harness,
        onStartSetup: () => startSetupCalls++,
        onOpenStep: opened.add,
      );

      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('onboarding-start-setup')),
      );
      expect(startSetupCalls, 1);
      expect(find.text('Opening Agent Controls…'), findsOneWidget);
      expect(harness.controller.startSetupRoute, '/agent-controls');

      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('onboarding-step-ownerProfile')),
      );
      expect(opened, <OnboardingStepKey>[OnboardingStepKey.ownerProfile]);
      expect(find.text('Opening Owner Profile…'), findsOneWidget);
      await _drainSnackBar(tester);

      final OnboardingHarness navigated = OnboardingHarness(
        steps: onboardingStepsJson(),
      );
      await _pumpScreen(
        tester,
        harness: navigated,
        routes: <String, WidgetBuilder>{
          '/agent-controls': (_) =>
              const Scaffold(body: Text('agent controls route')),
          '/profile': (_) => const Scaffold(body: Text('owner profile route')),
        },
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('onboarding-start-setup')),
      );
      await tester.pumpAndSettle();
      expect(find.text('agent controls route'), findsOneWidget);
      Navigator.of(tester.element(find.text('agent controls route'))).pop();
      await tester.pumpAndSettle();
      await _drainSnackBar(tester);
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('onboarding-step-ownerProfile')),
      );
      await tester.pumpAndSettle();
      expect(find.text('owner profile route'), findsOneWidget);
      await _drainSnackBar(tester);
    },
  );

  testWidgets(
    'records onboarding completion, blocks duplicate submit, and opens Owner '
    'Sessions',
    (tester) async {
      final List<OnboardingCompletion> completed = <OnboardingCompletion>[];
      final OnboardingHarness harness = OnboardingHarness(
        steps: onboardingAllCompleteStepsJson(),
      );
      final Completer<CoreHttpResponse> completer =
          Completer<CoreHttpResponse>();
      harness.completeHandler = (CoreHttpRequest request) => completer.future;
      await _pumpScreen(tester, harness: harness, onCompleted: completed.add);

      expect(
        find.byKey(const ValueKey<String>('onboarding-all-complete')),
        findsOneWidget,
      );
      expect(find.text('Complete'), findsNWidgets(5));
      final Finder continueButton = find.byKey(
        const ValueKey<String>('onboarding-continue'),
      );
      await tester.tap(continueButton);
      await tester.pump();
      expect(
        harness.requestsFor(CoreHttpMethod.post, '/account/onboarding'),
        hasLength(1),
      );
      expect(harness.controller.isCompleting, isTrue);
      expect(find.text('Saving your completion…'), findsOneWidget);
      expect(
        _filledButtonByKey(tester, 'onboarding-continue').onPressed,
        isNull,
      );

      await tester.tap(continueButton, warnIfMissed: false);
      await tester.pump();
      expect(
        harness.requestsFor(CoreHttpMethod.post, '/account/onboarding'),
        hasLength(1),
      );

      completer.complete(
        jsonResponse(
          200,
          accountJson(onboardingCompletedAt: '2026-12-29T10:00:00.000Z'),
        ),
      );
      await tester.pumpAndSettle();
      expect(completed, hasLength(1));
      expect(completed.single.nextRoute, '/sessions');
      expect(
        completed.single.account.onboardingCompletedAt,
        DateTime.utc(2026, 12, 29, 10),
      );
      expect(
        find.text('Onboarding complete. Opening Owner Sessions…'),
        findsOneWidget,
      );
      await _drainSnackBar(tester);
    },
  );

  testWidgets(
    'shows completion server errors inline with retry and keeps Continue '
    'available',
    (tester) async {
      final List<OnboardingCompletion> completed = <OnboardingCompletion>[];
      final OnboardingHarness harness = OnboardingHarness();
      await _pumpScreen(tester, harness: harness, onCompleted: completed.add);

      harness.completeResponse = errorResponse(
        403,
        code: 'agent_unavailable',
        message: 'Your personal agent is not ready yet. Try again shortly.',
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('onboarding-continue')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Your personal agent is not ready yet. Try again shortly.'),
        findsOneWidget,
      );
      expect(completed, isEmpty);
      expect(
        _filledButtonByKey(tester, 'onboarding-continue').onPressed,
        isNotNull,
      );

      harness.completeResponse = errorResponse(
        500,
        code: 'server_error',
        message: 'Down.',
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('onboarding-continue')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          'The service is having trouble right now. Try again in a moment.',
        ),
        findsOneWidget,
      );
      final EnvoyNoticeBanner errorBanner = tester.widget<EnvoyNoticeBanner>(
        find.byKey(const ValueKey<String>('onboarding-completion-error')),
      );
      expect(errorBanner.actionLabel, 'Try again');

      harness.completeResponse = null;
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey<String>('onboarding-completion-error')),
          matching: find.widgetWithText(TextButton, 'Try again'),
        ),
      );
      await tester.pumpAndSettle();
      expect(completed, hasLength(1));
      expect(completed.single.nextRoute, '/sessions');
      expect(
        find.byKey(const ValueKey<String>('onboarding-completion-error')),
        findsNothing,
      );
      await _drainSnackBar(tester);
    },
  );

  testWidgets(
    'isolates an unreadable step with retry while other steps remain usable',
    (tester) async {
      final List<OnboardingStepKey> opened = <OnboardingStepKey>[];
      final OnboardingHarness harness = OnboardingHarness(
        steps: <Map<String, Object?>>[
          <String, Object?>{'step': 'ownerProfile', 'complete': true},
          <String, Object?>{'step': 'memory', 'complete': false},
        ],
      );
      await _pumpScreen(tester, harness: harness, onOpenStep: opened.add);

      final Finder stepError = find.byKey(
        const ValueKey<String>('onboarding-step-error-agentControls'),
      );
      expect(stepError, findsOneWidget);
      expect(find.textContaining('Agent Controls'), findsOneWidget);
      final Finder retryStep = find.byKey(
        const ValueKey<String>('onboarding-retry-step-agentControls'),
      );
      expect(retryStep, findsOneWidget);

      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('onboarding-step-ownerProfile')),
      );
      expect(opened, <OnboardingStepKey>[OnboardingStepKey.ownerProfile]);
      await _drainSnackBar(tester);

      harness.checklistResponse = errorResponse(
        500,
        code: 'server_error',
        message: 'Down.',
      );
      await _tapVisible(tester, retryStep);
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          const ValueKey<String>('onboarding-step-error-agentControls'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('service is having trouble'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('onboarding-step-ownerProfile')),
        findsOneWidget,
      );

      harness.checklistResponse = null;
      harness.checklistBody = onboardingStateJson(
        steps: onboardingAllCompleteStepsJson(),
      );
      await _tapVisible(
        tester,
        find.byKey(
          const ValueKey<String>('onboarding-retry-step-agentControls'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          const ValueKey<String>('onboarding-step-error-agentControls'),
        ),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('onboarding-all-complete')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'shows pending and paused personal agent states with C-010 retry setup',
    (tester) async {
      final OnboardingHarness harness = OnboardingHarness();
      harness.agentResponse = errorResponse(
        404,
        code: 'not_found',
        message: 'Not provisioned.',
      );
      await _pumpScreen(tester, harness: harness);

      expect(
        find.byKey(const ValueKey<String>('onboarding-agent-pending')),
        findsOneWidget,
      );
      expect(
        find.text('Your personal agent setup is pending.'),
        findsOneWidget,
      );
      final Finder retrySetup = find.byKey(
        const ValueKey<String>('onboarding-agent-retry-setup'),
      );
      expect(retrySetup, findsOneWidget);
      await _tapVisible(tester, retrySetup);
      await tester.pumpAndSettle();
      expect(
        harness.requestsFor(CoreHttpMethod.post, '/account/personal-agent'),
        hasLength(1),
      );
      expect(
        find.byKey(const ValueKey<String>('onboarding-agent-pending')),
        findsNothing,
      );

      harness.agentResponse = null;
      harness.agentBody = personalAgentJson(status: 'paused');
      unawaited(harness.controller.loadPersonalAgent());
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('onboarding-agent-paused')),
        findsOneWidget,
      );
      expect(
        find.textContaining('Your personal agent is paused.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('uses a static busy indicator when reduced motion is enabled', (
    tester,
  ) async {
    final Completer<CoreHttpResponse> completer = Completer<CoreHttpResponse>();
    final OnboardingHarness harness = OnboardingHarness();
    harness.checklistHandler = (CoreHttpRequest request) => completer.future;
    addTearDown(harness.dispose);

    await tester.pumpWidget(_host(harness, disableAnimations: true));
    await tester.pump();
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byIcon(LucideIcons.hourglass), findsWidgets);
    expect(find.text('Loading your setup checklist…'), findsOneWidget);

    completer.complete(
      jsonResponse(200, onboardingStateJson(steps: onboardingStepsJson())),
    );
    await tester.pumpAndSettle();
    expect(find.text('Owner Profile'), findsOneWidget);
  });
}
