import 'package:envoy/app/app_shell_status.dart';
import 'package:envoy/core/contracts/contract_enums.dart';
import 'package:envoy/theme/theme.dart';
import 'package:envoy/widgets/envoy_app_navigation_shell.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _shellApp({
  ThemeMode themeMode = ThemeMode.light,
  EnvoyShellDestination? selectedDestination,
  PersonalAgentStatus? agentStatus,
  List<EnvoyLegalNotice> legalNotices = const <EnvoyLegalNotice>[],
  int pendingApprovals = 0,
  int unreadNotifications = 0,
  AppShellLoadStatus status = AppShellLoadStatus.ready,
  String? statusMessage,
  VoidCallback? onRetryStatus,
  ValueChanged<EnvoyShellDestination>? onDestinationSelected,
  VoidCallback? onOpenSettings,
  Widget child = const Text('Shell body'),
}) {
  return MaterialApp(
    theme: EnvoyTheme.light(),
    darkTheme: EnvoyTheme.dark(),
    themeMode: themeMode,
    home: EnvoyAppNavigationShell(
      selectedDestination: selectedDestination,
      agentStatus: agentStatus,
      legalNotices: legalNotices,
      pendingApprovalsCount: pendingApprovals,
      unreadNotificationsCount: unreadNotifications,
      status: status,
      statusMessage: statusMessage,
      onRetryStatus: onRetryStatus,
      onDestinationSelected: onDestinationSelected ?? (_) {},
      onOpenSettings: onOpenSettings,
      child: child,
    ),
  );
}

void main() {
  testWidgets('drawer exposes all six destinations, badges, and selection', (
    tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    EnvoyShellDestination? selected;
    await tester.pumpWidget(
      _shellApp(
        selectedDestination: EnvoyShellDestination.sessions,
        pendingApprovals: 3,
        unreadNotifications: 12,
        onDestinationSelected: (destination) => selected = destination,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Open navigation'));
    await tester.pumpAndSettle();

    for (final String label in <String>[
      'Sessions',
      'Friends',
      'Approvals',
      'Action Log',
      'Notifications',
      'Settings',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(
      find.bySemanticsLabel(RegExp('Approvals, 3 pending')),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp('Notifications, 12 unread')),
      findsOneWidget,
    );
    expect(find.text('3'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);

    await tester.tap(find.text('Approvals'));
    await tester.pumpAndSettle();
    expect(selected, EnvoyShellDestination.approvals);
    expect(find.text('Approvals'), findsNothing);
    semantics.dispose();
  });

  testWidgets('selected destination title and body render in the shell', (
    tester,
  ) async {
    await tester.pumpWidget(
      _shellApp(
        selectedDestination: EnvoyShellDestination.friends,
        child: const Text('Friendship list body'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Friend Connections'), findsOneWidget);
    expect(find.text('Friendship list body'), findsOneWidget);
  });

  testWidgets('paused and suspended agents show the named status notice and '
      'open Settings action', (tester) async {
    var openedSettings = 0;
    for (final (PersonalAgentStatus status, String stateWord)
        in <(PersonalAgentStatus, String)>[
          (PersonalAgentStatus.paused, 'paused'),
          (PersonalAgentStatus.suspended, 'suspended'),
        ]) {
      openedSettings = 0;
      await tester.pumpWidget(
        _shellApp(agentStatus: status, onOpenSettings: () => openedSettings++),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Your personal agent is $stateWord'),
        findsOneWidget,
        reason: stateWord,
      );
      expect(find.byType(TextButton), findsOneWidget);
      final Size buttonSize = tester.getSize(find.byType(TextButton));
      expect(buttonSize.height, greaterThanOrEqualTo(44));
      await tester.tap(find.widgetWithText(TextButton, 'Open Settings'));
      expect(openedSettings, 1);
    }
  });

  testWidgets('pending legal notices name the document type and accepted '
      'version and pause account and agent actions', (tester) async {
    var openedSettings = 0;
    await tester.pumpWidget(
      _shellApp(
        legalNotices: const <EnvoyLegalNotice>[
          EnvoyLegalNotice(documentLabel: 'Terms', acceptedVersion: '1.0'),
          EnvoyLegalNotice(documentLabel: 'Privacy Policy'),
        ],
        onOpenSettings: () => openedSettings++,
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Updated legal documents need your review'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Account and agent actions are paused until you review and accept the '
        'current version in Settings.',
      ),
      findsOneWidget,
    );
    expect(find.text('Terms: you accepted version 1.0.'), findsOneWidget);
    expect(
      find.text('Privacy Policy: no version accepted yet.'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(TextButton, 'Open Settings'));
    expect(openedSettings, 1);
  });

  testWidgets('loading, offline, and error shell statuses render designed '
      'notices with retry', (tester) async {
    await tester.pumpWidget(_shellApp(status: AppShellLoadStatus.loading));
    await tester.pumpAndSettle();
    expect(
      find.text('Checking your account and personal agent status…'),
      findsOneWidget,
    );

    await tester.pumpWidget(_shellApp(status: AppShellLoadStatus.offline));
    await tester.pumpAndSettle();
    expect(find.text("You're offline"), findsOneWidget);
    expect(
      find.text(
        'Showing saved details. Reconnect to refresh and make changes.',
      ),
      findsOneWidget,
    );

    var retries = 0;
    await tester.pumpWidget(
      _shellApp(
        status: AppShellLoadStatus.error,
        statusMessage: "We couldn't refresh your account status. Try again.",
        onRetryStatus: () => retries++,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text("Couldn't refresh your account status"), findsOneWidget);
    expect(
      find.text("We couldn't refresh your account status. Try again."),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(TextButton, 'Try again'));
    expect(retries, 1);
  });

  testWidgets('shell lays out at narrow and widest targets with enlarged '
      'text, light and dark themes, and every notice', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;

    for (final Size size in <Size>[
      const Size(320, 568),
      const Size(1023, 1366),
    ]) {
      tester.view.physicalSize = size;
      for (final ThemeMode mode in <ThemeMode>[
        ThemeMode.light,
        ThemeMode.dark,
      ]) {
        await tester.pumpWidget(
          _shellApp(
            themeMode: mode,
            selectedDestination: EnvoyShellDestination.notifications,
            agentStatus: PersonalAgentStatus.suspended,
            legalNotices: const <EnvoyLegalNotice>[
              EnvoyLegalNotice(documentLabel: 'Terms', acceptedVersion: '1.0'),
              EnvoyLegalNotice(documentLabel: 'Privacy Policy'),
              EnvoyLegalNotice(documentLabel: 'AI disclosure'),
            ],
            pendingApprovals: 22,
            unreadNotifications: 120,
            status: AppShellLoadStatus.error,
            statusMessage: 'A long status message that wraps across lines.',
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$size $mode');

        await tester.tap(find.byTooltip('Open navigation'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'drawer $size $mode');
        expect(
          find.descendant(
            of: find.byType(NavigationDrawer),
            matching: find.text('Notifications'),
          ),
          findsOneWidget,
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
    }
  });

  testWidgets('shell status and notice actions meet the minimum touch target', (
    tester,
  ) async {
    await tester.pumpWidget(
      _shellApp(
        selectedDestination: EnvoyShellDestination.sessions,
        onOpenSettings: () {},
      ),
    );
    await tester.pumpAndSettle();

    final Size menuSize = tester.getSize(find.byTooltip('Open navigation'));
    expect(menuSize.width, greaterThanOrEqualTo(44));
    expect(menuSize.height, greaterThanOrEqualTo(44));

    await tester.pumpWidget(
      _shellApp(agentStatus: PersonalAgentStatus.paused, onOpenSettings: () {}),
    );
    await tester.pumpAndSettle();
    final Size actionSize = tester.getSize(
      find.widgetWithText(TextButton, 'Open Settings'),
    );
    expect(actionSize.height, greaterThanOrEqualTo(44));
    expect(actionSize.width, greaterThanOrEqualTo(44));
  });
}
