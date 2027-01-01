import 'package:envoy/app/app_routes.dart';
import 'package:envoy/l10n/l10n.dart';
import 'package:envoy/theme/theme.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../app/shell_test_harness.dart';

Widget _shellApp(
  Widget child, {
  bool disableAnimations = false,
  double textScale = 1.0,
}) {
  return MaterialApp(
    theme: EnvoyTheme.light(),
    darkTheme: EnvoyTheme.dark(),
    supportedLocales: envoySupportedLocales,
    localizationsDelegates: envoyLocalizationsDelegates,
    builder: (BuildContext context, Widget? inner) {
      return MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: disableAnimations,
        ),
        child: inner ?? const SizedBox.shrink(),
      );
    },
    home: child,
  );
}

void main() {
  testWidgets('shell exposes six destinations with pending-approval and '
      'unread badges and navigates by callback', (WidgetTester tester) async {
    final harness = ShellHarness()
      ..unreadCount = 2
      ..notificationItems = 1;
    addTearDown(harness.dispose);
    await harness.initialize();
    await harness.authenticate();
    harness.controller.updatePendingApprovalsCount(3);
    final List<String> navigated = <String>[];

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: harness.container,
        child: _shellApp(
          EnvoyNavigationShell(
            title: 'Owner Sessions',
            selectedRoute: AppRoutes.ownerSessions,
            onNavigate: navigated.add,
            child: const Text('Body content'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Body content'), findsOneWidget);

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    for (final String label in <String>[
      'Friend Connections',
      'Approvals',
      'Action Log',
      'Notifications',
      'Settings',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('Owner Sessions'), findsNWidgets(2));
    expect(find.text('3'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);

    await tester.tap(find.text('Approvals'));
    await tester.pumpAndSettle();
    expect(navigated, <String>[AppRoutes.approvals]);
    expect(find.text('Owner Sessions'), findsOneWidget);
  });

  testWidgets('badge count overflow shows 99+ while the semantic label keeps '
      'the localized count', (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final harness = ShellHarness()
      ..unreadCount = 120
      ..notificationItems = 1;
    addTearDown(harness.dispose);
    await harness.initialize();
    await harness.authenticate();
    harness.controller.updatePendingApprovalsCount(120);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: harness.container,
        child: _shellApp(
          const EnvoyNavigationShell(
            title: 'Owner Sessions',
            selectedRoute: AppRoutes.ownerSessions,
            child: SizedBox.shrink(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(find.text('99+'), findsNWidgets(2));
    expect(
      find.bySemanticsLabel(RegExp('120 pending approvals')),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp('120 unread notifications')),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('paused and suspended agent status notices open Settings', (
    WidgetTester tester,
  ) async {
    for (final String status in <String>['paused', 'suspended']) {
      final harness = ShellHarness()..agentStatus = status;
      addTearDown(harness.dispose);
      await harness.initialize();
      await harness.authenticate();
      final List<String> navigated = <String>[];
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: harness.container,
          child: _shellApp(
            EnvoyNavigationShell(
              title: 'Owner Sessions',
              selectedRoute: AppRoutes.ownerSessions,
              onNavigate: navigated.add,
              child: const SizedBox.shrink(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          status == 'paused'
              ? 'Your personal agent is paused'
              : 'Your personal agent is suspended',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Open Settings'));
      await tester.pump();
      expect(navigated, <String>[AppRoutes.settings]);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }
  });

  testWidgets('pending legal re-acceptance notice names the document and '
      'opens Settings', (WidgetTester tester) async {
    final harness = ShellHarness()
      ..legalStatuses = <Map<String, Object?>>[
        legalStatusJson(
          documentType: 'terms',
          requiresAcceptance: true,
          acceptedVersion: '1.0',
        ),
        legalStatusJson(documentType: 'privacy'),
        legalStatusJson(documentType: 'aiDisclosure'),
      ];
    addTearDown(harness.dispose);
    await harness.initialize();
    await harness.authenticate();
    final List<String> navigated = <String>[];

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: harness.container,
        child: _shellApp(
          EnvoyNavigationShell(
            title: 'Owner Sessions',
            selectedRoute: AppRoutes.ownerSessions,
            onNavigate: navigated.add,
            child: const SizedBox.shrink(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Updated legal document'), findsOneWidget);
    expect(
      find.text(
        'The updated Terms of Service needs your acceptance. Review it in '
        'Settings to continue.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Review in Settings'));
    await tester.pump();
    expect(navigated, <String>[AppRoutes.settings]);
  });

  testWidgets('shell renders without a shell controller and honors reduced '
      'motion', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: _shellApp(
          const EnvoyNavigationShell(
            title: 'Owner Sessions',
            selectedRoute: AppRoutes.ownerSessions,
            child: Text('Body content'),
          ),
          disableAnimations: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Body content'), findsOneWidget);
    expect(find.text('Open Settings'), findsNothing);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
  });
  testWidgets(
    'nested scaffold renders back navigation and retains agent and legal notices',
    (WidgetTester tester) async {
      final harness = ShellHarness()
        ..agentStatus = 'suspended'
        ..legalStatuses = <Map<String, Object?>>[
          legalStatusJson(documentType: 'terms', requiresAcceptance: true),
        ];
      addTearDown(harness.dispose);
      await harness.initialize();
      await harness.authenticate();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: harness.container,
          child: _shellApp(
            const EnvoyNestedScreenScaffold(
              title: 'Agent Controls',
              fallbackRoute: AppRoutes.settings,
              child: Text('Nested body'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Nested body'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('nested-screen-back')),
        findsOneWidget,
      );
      expect(find.byTooltip('Open navigation menu'), findsNothing);
      expect(find.byType(Drawer), findsNothing);
      expect(find.text('Your personal agent is suspended'), findsOneWidget);
      expect(find.text('Updated legal document'), findsOneWidget);
    },
  );
}
