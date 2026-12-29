import 'dart:async';

import 'package:envoy/app/agent_work_gate.dart';
import 'package:envoy/app/app.dart';
import 'package:envoy/app/app_shell.dart';
import 'package:envoy/app/app_shell_gate.dart';
import 'package:envoy/core/auth/auth.dart';
import 'package:envoy/theme/theme.dart';
import 'package:envoy/widgets/envoy_app_navigation_shell.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../core/auth/fake_auth_gateway.dart';
import 'shell_test_harness.dart';

class _DelayedAuthGateway extends FakeAuthGateway {
  _DelayedAuthGateway(this.completer);

  final Completer<AuthIdentity?> completer;

  @override
  Future<AuthIdentity?> currentIdentity({bool refresh = false}) {
    return completer.future;
  }
}

void main() {
  testWidgets('AppShellGate moves through loading, sign-in, authenticated, '
      'and sign-out states', (tester) async {
    final Completer<AuthIdentity?> identityCompleter =
        Completer<AuthIdentity?>();
    final _DelayedAuthGateway auth = _DelayedAuthGateway(identityCompleter);
    final ShellHarness harness = ShellHarness(authGateway: auth);
    addTearDown(harness.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: harness.container,
        child: EnvoyApp(
          themeMode: ThemeMode.light,
          home: AppShellGate(
            signedOutBuilder: (context, decision) =>
                const Scaffold(body: Text('Sign in route')),
            signedInBuilder: (context, decision) =>
                const Scaffold(body: Text('Authenticated route')),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Loading Envoy'), findsOneWidget);
    expect(find.text('Sign in route'), findsNothing);

    identityCompleter.complete(null);
    await tester.pumpAndSettle();
    expect(find.text('Sign in route'), findsOneWidget);
    expect(find.text('Authenticated route'), findsNothing);

    await harness.authenticate();
    await tester.pumpAndSettle();
    expect(find.text('Authenticated route'), findsOneWidget);
    expect(find.text('Sign in route'), findsNothing);

    await harness.auth.signOut();
    await tester.pumpAndSettle();
    expect(find.text('Sign in route'), findsOneWidget);
    expect(find.text('Authenticated route'), findsNothing);
  });

  testWidgets('AppShell binds controller notices, badges, and retry to the '
      'shared navigation shell', (tester) async {
    final ShellHarness harness = ShellHarness()
      ..agentStatus = 'paused'
      ..unreadCount = 3;
    addTearDown(harness.dispose);
    await harness.initialize();
    await harness.authenticate();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: harness.container,
        child: const EnvoyApp(
          themeMode: ThemeMode.light,
          home: AppShell(
            selectedDestination: EnvoyShellDestination.sessions,
            child: Text('Owner sessions body'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Owner sessions body'), findsOneWidget);
    expect(find.text('Your personal agent is paused'), findsOneWidget);

    await tester.tap(find.byTooltip('Open navigation'));
    await tester.pumpAndSettle();
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets(
    'AgentWorkGate refuses paused-agent work and shows Open Settings',
    (tester) async {
      final ShellHarness harness = ShellHarness()..agentStatus = 'paused';
      addTearDown(harness.dispose);
      await harness.initialize();
      await harness.authenticate();

      var taps = 0;
      var openedSettings = 0;
      AgentWorkAvailability? availability;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: harness.container,
          child: MaterialApp(
            theme: EnvoyTheme.light(),
            home: Scaffold(
              body: AgentWorkGate(
                onOpenSettings: () => openedSettings++,
              builder: (context, current) {
                availability = current;
                  return FilledButton(
                    onPressed: current.allowed ? () => taps++ : null,
                    child: const Text('Start session'),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(availability!.allowed, isFalse);
      expect(availability!.refusalReason, contains('paused'));
      expect(
        find.text("Your personal agent can't start new work"),
        findsOneWidget,
      );
      expect(find.textContaining('paused'), findsWidgets);
      await tester.tap(
        find.widgetWithText(FilledButton, 'Start session'),
        warnIfMissed: false,
      );
      expect(taps, 0);

      await tester.tap(find.widgetWithText(TextButton, 'Open Settings'));
      expect(openedSettings, 1);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('AgentWorkGate allows active agent work when no legal or '
      'connectivity gate blocks it', (tester) async {
    final ShellHarness harness = ShellHarness();
    addTearDown(harness.dispose);
    await harness.initialize();
    await harness.authenticate();

    var taps = 0;
    AgentWorkAvailability? availability;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: harness.container,
        child: MaterialApp(
          theme: EnvoyTheme.light(),
          home: Scaffold(
            body: AgentWorkGate(
              builder: (context, current) {
                availability = current;
                return FilledButton(
                  onPressed: current.allowed ? () => taps++ : null,
                  child: const Text('Start session'),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(availability!.allowed, isTrue);
    expect(availability!.refusalReason, isNull);
    expect(find.text("Your personal agent can't start new work"), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Start session'));
    expect(taps, 1);
  });

  testWidgets('AgentWorkGate refuses legal-pending work while the agent is '
      'active', (tester) async {
    final ShellHarness harness = ShellHarness()
      ..legalStatuses = <Map<String, Object?>>[
        legalStatusJson(documentType: 'terms', requiresAcceptance: true),
        legalStatusJson(documentType: 'privacy'),
        legalStatusJson(documentType: 'aiDisclosure'),
      ];
    addTearDown(harness.dispose);
    await harness.initialize();
    await harness.authenticate();

    var taps = 0;
    AgentWorkAvailability? availability;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: harness.container,
        child: MaterialApp(
          theme: EnvoyTheme.light(),
          home: Scaffold(
            body: AgentWorkGate(
              builder: (context, current) {
                availability = current;
                return FilledButton(
                  onPressed: current.allowed ? () => taps++ : null,
                  child: const Text('Start session'),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(availability!.allowed, isFalse);
    expect(availability!.refusalReason, contains('legal documents'));
    await tester.tap(
      find.widgetWithText(FilledButton, 'Start session'),
      warnIfMissed: false,
    );
    expect(taps, 0);
  });
}
