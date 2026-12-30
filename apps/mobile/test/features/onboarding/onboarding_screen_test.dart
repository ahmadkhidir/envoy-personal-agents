import 'dart:async';

import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/onboarding/onboarding.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'onboarding_test_harness.dart';

const Size _defaultSurface = Size(430, 932);

Future<void> _pumpScreen(
  WidgetTester tester,
  OnboardingTestHarness harness, {
  ValueChanged<String>? onNavigate,
  Size size = _defaultSurface,
  bool settle = true,
  bool disableAnimations = false,
}) async {
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await pumpOnboardingSurface(
    tester,
    wrapOnboardingWidget(
      harness,
      OnboardingScreen(controller: harness.controller, onNavigate: onNavigate),
      disableAnimations: disableAnimations,
    ),
    size: size,
  );
  if (settle) {
    await tester.pumpAndSettle();
  }
}

Future<void> _load(
  OnboardingTestHarness harness,
  Map<String, Object?> body,
) async {
  harness.transport.enqueueJson(200, body: body);
  await harness.controller.loadChecklist();
}

Future<void> _tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.tap(find.text(text));
  await tester.pump();
}

void main() {
  group('Screen 11 Onboarding /onboarding (FEAT-012, FEAT-001, C-009)', () {
    testWidgets(
      'renders the onboarding introduction and setup checklist, then opens '
      'each declared setup destination',
      (WidgetTester tester) async {
        final OnboardingTestHarness harness = OnboardingTestHarness();
        addTearDown(harness.dispose);
        await _load(
          harness,
          onboardingStateJson(
            steps: <String, bool>{
              'ownerProfile': true,
              'agentControls': true,
              'friendConnections': true,
            },
          ),
        );
        final List<String> navigated = <String>[];
        final SemanticsHandle semantics = tester.ensureSemantics();
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        expect(find.text('Onboarding'), findsOneWidget);
        expect(find.text('Your personal agent is ready'), findsOneWidget);
        expect(find.text('Identified in every message'), findsOneWidget);
        expect(
          find.text(
            'Every message and action from your personal agent names the '
            'agent and shows it is AI.',
          ),
          findsOneWidget,
        );
        expect(find.text('Contact needs mutual consent'), findsOneWidget);
        expect(
          find.text(
            "Your personal agent can contact a friend's agent only after both "
            'owners agree to the connection.',
          ),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(
            'Two personal agents agreeing on a shared route, pointing toward '
            'starting setup.',
          ),
          findsOneWidget,
        );
        expect(find.text('Set up your personal agent'), findsOneWidget);
        expect(find.text('3 of 5 steps complete'), findsOneWidget);
        for (final String title in <String>[
          'Owner Profile',
          'Agent Controls',
          'Memory',
          'Friend Connections',
          'Payment Methods',
        ]) {
          expect(find.text(title), findsOneWidget);
        }
        expect(find.text('Complete'), findsNWidgets(3));
        expect(find.text('Needs setup'), findsNWidgets(2));
        expect(find.text('Continue to Owner Sessions'), findsOneWidget);
        expect(
          find.text('You can finish the rest later from Settings.'),
          findsOneWidget,
        );

        final Map<String, String> expectedRoutes = <String, String>{
          'Owner Profile': AppRoutes.ownerProfile,
          'Agent Controls': AppRoutes.agentControls,
          'Memory': AppRoutes.memory,
          'Friend Connections': AppRoutes.friendConnections,
          'Payment Methods': AppRoutes.paymentMethods,
        };
        for (final MapEntry<String, String> entry in expectedRoutes.entries) {
          await _tapText(tester, entry.key);
          expect(
            navigated.last,
            entry.value,
            reason: '${entry.key} opens its declared destination',
          );
        }
        expect(navigated, expectedRoutes.values.toList());
        expect(harness.shell.onboardingCompletedCalls, 0);
        expect(harness.transport.requests, hasLength(1));
        semantics.dispose();
      },
    );

    testWidgets(
      'empty checklist shows the illustration and Start setup opening Agent '
      'Controls, and Continue records completion and opens Owner Sessions',
      (WidgetTester tester) async {
        final OnboardingTestHarness harness = OnboardingTestHarness();
        addTearDown(harness.dispose);
        await _load(harness, onboardingEmptyStateJson());
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        expect(find.text('Set up your personal agent'), findsOneWidget);
        expect(
          find.text(
            'Start with Agent Controls to choose what your agent can do, or '
            'pick any step once you begin.',
          ),
          findsOneWidget,
        );
        expect(find.text('Start setup'), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Start setup'),
              )
              .onPressed,
          isNotNull,
        );
        expect(
          tester
              .widget<OutlinedButton>(
                find.widgetWithText(
                  OutlinedButton,
                  'Continue to Owner Sessions',
                ),
              )
              .onPressed,
          isNotNull,
        );

        await _tapText(tester, 'Start setup');
        expect(navigated, <String>[AppRoutes.agentControls]);

        harness.transport.enqueueJson(
          200,
          body: onboardingCompletedAccountJson(),
        );
        await _tapText(tester, 'Continue to Owner Sessions');
        await tester.pumpAndSettle();

        expect(harness.controller.isCompleted, isTrue);
        expect(harness.shell.onboardingCompletedCalls, 1);
        expect(navigated, <String>[
          AppRoutes.agentControls,
          AppRoutes.ownerSessions,
        ]);
        expect(harness.transport.requests, hasLength(2));
        expect(harness.transport.requests.last.method, CoreHttpMethod.post);
        expect(
          harness.transport.requests.last.uri.path,
          '/v1/account/onboarding',
        );
      },
    );

    testWidgets(
      'loading state shows progress over the checklist region while Continue '
      'remains available',
      (WidgetTester tester) async {
        final OnboardingTestHarness harness = OnboardingTestHarness();
        addTearDown(harness.dispose);
        final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
        harness.transport.handler = (CoreHttpRequest request, int index) =>
            gate.future;
        final List<String> navigated = <String>[];
        await _pumpScreen(
          tester,
          harness,
          onNavigate: navigated.add,
          settle: false,
        );
        await tester.pump();

        expect(find.text('Loading your setup checklist…'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsWidgets);
        expect(find.text('Owner Profile'), findsNothing);
        expect(find.text('Start setup'), findsNothing);
        expect(
          tester
              .widget<OutlinedButton>(
                find.widgetWithText(
                  OutlinedButton,
                  'Continue to Owner Sessions',
                ),
              )
              .onPressed,
          isNotNull,
        );
        expect(harness.transport.requests, hasLength(1));

        gate.complete(jsonResponse(200, onboardingEmptyStateJson()));
        await tester.pumpAndSettle();
        expect(find.text('Start setup'), findsOneWidget);
      },
    );

    testWidgets(
      'checklist load error shows inline retry with Continue still available '
      'and retry recovers',
      (WidgetTester tester) async {
        final OnboardingTestHarness harness = OnboardingTestHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueueJson(500, body: coreErrorBody(500));
        await harness.controller.loadChecklist();
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        expect(
          find.text("We couldn't load your setup checklist"),
          findsOneWidget,
        );
        expect(
          find.text(
            "The service couldn't load your checklist. Try again, or continue "
            'to Owner Sessions.',
          ),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);
        expect(
          tester
              .widget<OutlinedButton>(
                find.widgetWithText(
                  OutlinedButton,
                  'Continue to Owner Sessions',
                ),
              )
              .onPressed,
          isNotNull,
        );

        harness.transport.enqueueJson(200, body: onboardingAllCompleteJson());
        await _tapText(tester, 'Retry');
        await tester.pumpAndSettle();

        expect(
          find.text("We couldn't load your setup checklist"),
          findsNothing,
        );
        expect(find.text('Setup complete'), findsOneWidget);
        expect(find.text('Complete'), findsNWidgets(5));
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Continue to Owner Sessions'),
              )
              .onPressed,
          isNotNull,
        );
      },
    );

    testWidgets(
      'offline keeps the explanation readable, disables setup navigation and '
      'Continue with a stated reason, and reconnects into the refreshed '
      'checklist',
      (WidgetTester tester) async {
        final OnboardingTestHarness harness = OnboardingTestHarness(
          connection: ConnectionStatus.offline,
        );
        addTearDown(harness.dispose);
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        expect(find.text('Your personal agent is ready'), findsOneWidget);
        expect(find.text('Identified in every message'), findsOneWidget);
        expect(find.text('Contact needs mutual consent'), findsOneWidget);
        expect(find.text("You're offline"), findsOneWidget);
        expect(
          find.text(
            'Setup steps and Continue to Owner Sessions are unavailable until '
            'you reconnect.',
          ),
          findsOneWidget,
        );
        expect(
          find.text('Your setup checklist needs a connection to load.'),
          findsOneWidget,
        );
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Start setup'),
              )
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widget<OutlinedButton>(
                find.widgetWithText(
                  OutlinedButton,
                  'Continue to Owner Sessions',
                ),
              )
              .onPressed,
          isNull,
        );
        expect(harness.transport.requests, isEmpty);

        harness.transport.enqueueJson(
          200,
          body: onboardingStateJson(
            steps: <String, bool>{'ownerProfile': true},
          ),
        );
        harness.connectivity.setStatus(ConnectionStatus.online);
        await tester.pumpAndSettle();

        expect(find.text("You're offline"), findsNothing);
        expect(find.text('Owner Profile'), findsOneWidget);
        expect(find.text('1 of 5 steps complete'), findsOneWidget);
        await _tapText(tester, 'Friend Connections');
        expect(navigated, <String>[AppRoutes.friendConnections]);

        harness.connectivity.setStatus(ConnectionStatus.offline);
        await tester.pumpAndSettle();
        expect(find.text("You're offline"), findsOneWidget);
        expect(
          find.text('Showing the checklist saved on this device.'),
          findsOneWidget,
        );
        expect(find.text('Owner Profile'), findsOneWidget);
        expect(
          tester
              .widget<OutlinedButton>(
                find.widgetWithText(
                  OutlinedButton,
                  'Continue to Owner Sessions',
                ),
              )
              .onPressed,
          isNull,
        );
        final EnvoyListRow memoryRow = tester.widget<EnvoyListRow>(
          find.widgetWithText(EnvoyListRow, 'Memory'),
        );
        expect(memoryRow.onTap, isNull);
        final EnvoyListRow friendRow = tester.widget<EnvoyListRow>(
          find.widgetWithText(EnvoyListRow, 'Friend Connections'),
        );
        expect(friendRow.onTap, isNull);
      },
    );

    testWidgets(
      'a setup step error names the step with retry while other steps remain '
      'usable',
      (WidgetTester tester) async {
        final OnboardingTestHarness harness = OnboardingTestHarness();
        addTearDown(harness.dispose);
        await _load(harness, onboardingStateJson(omit: <String>{'memory'}));
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        expect(find.text("We couldn't load the Memory step"), findsOneWidget);
        expect(
          find.text('Try again to refresh this step. Other steps still work.'),
          findsOneWidget,
        );
        expect(
          find.text("This step's status couldn't be loaded."),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);
        expect(find.text('Memory'), findsOneWidget);
        expect(find.text('Owner Profile'), findsOneWidget);
        expect(find.text('Friend Connections'), findsOneWidget);

        await _tapText(tester, 'Friend Connections');
        expect(navigated, <String>[AppRoutes.friendConnections]);
        await _tapText(tester, 'Agent Controls');
        expect(navigated, <String>[
          AppRoutes.friendConnections,
          AppRoutes.agentControls,
        ]);

        harness.transport.enqueueJson(200, body: onboardingAllCompleteJson());
        await _tapText(tester, 'Retry');
        await tester.pumpAndSettle();

        expect(find.text("We couldn't load the Memory step"), findsNothing);
        expect(find.text('5 of 5 steps complete'), findsOneWidget);
        expect(find.text('Complete'), findsNWidgets(5));
        expect(harness.transport.requests, hasLength(2));
      },
    );

    testWidgets(
      'complete checklist state makes Continue to Owner Sessions the primary '
      'forward action opening Owner Sessions',
      (WidgetTester tester) async {
        final OnboardingTestHarness harness = OnboardingTestHarness();
        addTearDown(harness.dispose);
        await _load(harness, onboardingAllCompleteJson());
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        expect(find.text('5 of 5 steps complete'), findsOneWidget);
        expect(find.text('Setup complete'), findsOneWidget);
        expect(
          find.text(
            'All five steps are done. Continue to Owner Sessions to begin.',
          ),
          findsOneWidget,
        );
        expect(find.text('Complete'), findsNWidgets(5));
        expect(
          find.text('You can finish the rest later from Settings.'),
          findsNothing,
        );
        expect(
          find.widgetWithText(FilledButton, 'Continue to Owner Sessions'),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(OutlinedButton, 'Continue to Owner Sessions'),
          findsNothing,
        );

        harness.transport.enqueueJson(
          200,
          body: onboardingCompletedAccountJson(),
        );
        await _tapText(tester, 'Continue to Owner Sessions');
        await tester.pumpAndSettle();

        expect(harness.controller.isCompleted, isTrue);
        expect(harness.shell.onboardingCompletedCalls, 1);
        expect(navigated, <String>[AppRoutes.ownerSessions]);
      },
    );

    testWidgets(
      'submitting completion disables Continue and prevents duplicate POST; '
      'a completion error stays inline with retry and no optimistic shell '
      'update',
      (WidgetTester tester) async {
        final OnboardingTestHarness harness = OnboardingTestHarness();
        addTearDown(harness.dispose);
        await _load(harness, onboardingAllCompleteJson());
        final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
        harness.transport.handler = (CoreHttpRequest request, int index) =>
            gate.future;
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        await _tapText(tester, 'Continue to Owner Sessions');
        expect(find.text('Recording your onboarding…'), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Continue to Owner Sessions'),
              )
              .onPressed,
          isNull,
        );
        expect(harness.shell.onboardingCompletedCalls, 0);
        expect(navigated, isEmpty);

        await tester.tap(
          find.text('Continue to Owner Sessions'),
          warnIfMissed: false,
        );
        await tester.pump();
        expect(harness.transport.requests, hasLength(2));

        gate.complete(jsonResponse(500, coreErrorBody(500)));
        await tester.pumpAndSettle();

        expect(
          find.text("We couldn't record onboarding completion"),
          findsOneWidget,
        );
        expect(
          find.text(
            "The service couldn't record onboarding completion. Try again. "
            "Onboarding wasn't marked complete yet.",
          ),
          findsOneWidget,
        );
        expect(harness.controller.isCompleted, isFalse);
        expect(harness.shell.onboardingCompletedCalls, 0);
        expect(navigated, isEmpty);

        harness.transport.handler = null;
        harness.transport.enqueueJson(
          200,
          body: onboardingCompletedAccountJson(),
        );
        await _tapText(tester, 'Retry');
        await tester.pumpAndSettle();

        expect(harness.controller.isCompleted, isTrue);
        expect(harness.shell.onboardingCompletedCalls, 1);
        expect(navigated, <String>[AppRoutes.ownerSessions]);
        expect(harness.transport.requests, hasLength(3));
      },
    );

    testWidgets(
      'continue is available from a checklist load error without marking '
      'onboarding complete until C-009 succeeds',
      (WidgetTester tester) async {
        final OnboardingTestHarness harness = OnboardingTestHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueueJson(500, body: coreErrorBody(500));
        await harness.controller.loadChecklist();
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        harness.transport.enqueueJson(
          200,
          body: onboardingCompletedAccountJson(),
        );
        await _tapText(tester, 'Continue to Owner Sessions');
        await tester.pumpAndSettle();

        expect(harness.controller.isCompleted, isTrue);
        expect(harness.shell.onboardingCompletedCalls, 1);
        expect(navigated, <String>[AppRoutes.ownerSessions]);
      },
    );

    testWidgets(
      'reduced motion renders the onboarding route illustration statically',
      (WidgetTester tester) async {
        final OnboardingTestHarness harness = OnboardingTestHarness();
        addTearDown(harness.dispose);
        await _load(harness, onboardingEmptyStateJson());
        await _pumpScreen(
          tester,
          harness,
          onNavigate: (_) {},
          disableAnimations: true,
        );
        expect(find.byType(EnvoyRouteIllustration), findsOneWidget);
        expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
      },
    );
  });
}
