import 'dart:async';

import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'widget_test_harness.dart';

void main() {
  testWidgets('confirm and cancel resolve the modal result', (
    WidgetTester tester,
  ) async {
    bool? result;
    await tester.pumpWidget(
      wrapEnvoyWidget(
        Builder(
          builder: (BuildContext context) => EnvoyTextButton(
            label: 'Open',
            onPressed: () async {
              result = await showEnvoyDestructiveConfirmation(
                context,
                title: 'Delete session?',
                message: 'This removes the conversation.',
                consequence: 'Its content will no longer appear in searches.',
                confirmLabel: 'Delete',
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Delete session?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(result, isFalse);

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('submitting disables actions and prevents a duplicate confirm', (
    WidgetTester tester,
  ) async {
    final Completer<void> gate = Completer<void>();
    var calls = 0;
    bool? result;
    await tester.pumpWidget(
      wrapEnvoyWidget(
        Builder(
          builder: (BuildContext context) => EnvoyTextButton(
            label: 'Open',
            onPressed: () async {
              result = await showEnvoyDestructiveConfirmation(
                context,
                title: 'Remove friend?',
                message: 'Future agent contact stops.',
                confirmLabel: 'Remove',
                onConfirm: () {
                  calls++;
                  return gate.future;
                },
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pump();
    expect(calls, 1);
    await tester.tap(find.text('Remove'), warnIfMissed: false);
    await tester.tap(find.text('Cancel'), warnIfMissed: false);
    await tester.pump();
    expect(calls, 1);
    expect(find.text('Remove friend?'), findsOneWidget);

    gate.complete();
    await tester.pumpAndSettle();
    expect(result, isTrue);
    expect(find.text('Remove friend?'), findsNothing);
  });

  testWidgets('a failed confirm shows an inline error with retry', (
    WidgetTester tester,
  ) async {
    var calls = 0;
    bool? result;
    await tester.pumpWidget(
      wrapEnvoyWidget(
        Builder(
          builder: (BuildContext context) => EnvoyTextButton(
            label: 'Open',
            onPressed: () async {
              result = await showEnvoyDestructiveConfirmation(
                context,
                title: 'Delete memory?',
                message: 'This cannot be undone.',
                confirmLabel: 'Delete',
                onConfirm: () async {
                  calls++;
                  if (calls == 1) {
                    throw StateError('failed');
                  }
                },
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(
      find.text('The action could not be completed. Try again.'),
      findsOneWidget,
    );
    expect(find.text('Delete memory?'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(result, isTrue);
  });

  testWidgets('offline disables confirm and states the reconnect reason', (
    WidgetTester tester,
  ) async {
    var calls = 0;
    bool? result;
    await tester.pumpWidget(
      wrapEnvoyWidget(
        Builder(
          builder: (BuildContext context) => EnvoyTextButton(
            label: 'Open',
            onPressed: () async {
              result = await showEnvoyDestructiveConfirmation(
                context,
                title: 'Delete account?',
                message: 'This deletes the account.',
                confirmLabel: 'Delete',
                isOffline: true,
                onConfirm: () async {
                  calls++;
                },
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Connect to the internet to continue.'), findsOneWidget);
    await tester.tap(find.text('Delete'), warnIfMissed: false);
    await tester.pump();
    expect(calls, 0);
    expect(find.text('Delete account?'), findsOneWidget);
    expect(result, isNull);
  });
}
