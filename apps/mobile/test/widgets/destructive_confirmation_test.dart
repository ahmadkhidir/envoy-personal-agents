import 'dart:async';

import 'package:envoy/theme/theme.dart';
import 'package:envoy/widgets/destructive_confirmation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _openConfirmation(
  WidgetTester tester, {
  required void Function(bool) onResult,
  required String title,
  required String message,
  required String confirmLabel,
  bool isOffline = false,
  String offlineReason = "You're offline. Reconnect to continue.",
  Future<void> Function()? onConfirm,
  String Function(Object error)? describeError,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: EnvoyTheme.light(),
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) {
            return Center(
              child: TextButton(
                onPressed: () async {
                  final bool result = await showEnvoyDestructiveConfirmation(
                    context,
                    title: title,
                    message: message,
                    confirmLabel: confirmLabel,
                    isOffline: isOffline,
                    offlineReason: offlineReason,
                    onConfirm: onConfirm,
                    describeError: describeError,
                  );
                  onResult(result);
                },
                child: const Text('Open confirmation'),
              ),
            );
          },
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open confirmation'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('cancel closes the destructive confirmation without confirming', (
    tester,
  ) async {
    bool? result;
    var confirmCalls = 0;
    await _openConfirmation(
      tester,
      onResult: (value) => result = value,
      title: 'Delete session?',
      message: 'This hides the session and its content from later search.',
      confirmLabel: 'Delete session',
      onConfirm: () async {
        confirmCalls++;
      },
    );

    expect(find.text('Delete session?'), findsOneWidget);
    expect(
      find.text('This hides the session and its content from later search.'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(OutlinedButton, 'Cancel'));
    await tester.pumpAndSettle();

    expect(result, isFalse);
    expect(confirmCalls, 0);
    expect(find.byType(EnvoyDestructiveConfirmation), findsNothing);
  });

  testWidgets('offline confirmation disables the destructive action and shows '
      'the stated reason', (tester) async {
    bool? result;
    await _openConfirmation(
      tester,
      onResult: (value) => result = value,
      title: 'Delete account?',
      message: 'This deletes the account and its data.',
      confirmLabel: 'Delete account',
      isOffline: true,
      offlineReason: 'Reconnect before deleting your account.',
    );

    expect(
      find.text('Reconnect before deleting your account.'),
      findsOneWidget,
    );
    final FilledButton confirm = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Delete account'),
    );
    expect(confirm.onPressed, isNull);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
  });

  testWidgets(
    'submitting disables both actions and prevents duplicate submit',
    (tester) async {
      final Completer<void> pending = Completer<void>();
      bool? result;
      var confirmCalls = 0;
      await _openConfirmation(
        tester,
        onResult: (value) => result = value,
        title: 'Delete friend?',
        message: 'This stops future personal agent contact.',
        confirmLabel: 'Delete friend',
        onConfirm: () async {
          confirmCalls++;
          await pending.future;
        },
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Delete friend'));
      await tester.pump();

      expect(confirmCalls, 1);
      expect(find.text('Working…'), findsOneWidget);
      final FilledButton confirmBusy = tester.widget<FilledButton>(
        find.byType(FilledButton),
      );
      final OutlinedButton cancelBusy = tester.widget<OutlinedButton>(
        find.byType(OutlinedButton),
      );
      expect(confirmBusy.onPressed, isNull);
      expect(cancelBusy.onPressed, isNull);

      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      expect(confirmCalls, 1);

      pending.complete();
      await tester.pumpAndSettle();
      expect(result, isTrue);
      expect(find.byType(EnvoyDestructiveConfirmation), findsNothing);
    },
  );

  testWidgets('a failed destructive action shows inline error and retries', (
    tester,
  ) async {
    var attempts = 0;
    bool? result;
    await _openConfirmation(
      tester,
      onResult: (value) => result = value,
      title: 'Delete session?',
      message: 'This hides the session and its content from later search.',
      confirmLabel: 'Delete session',
      describeError: (_) => 'The session could not be deleted. Try again.',
      onConfirm: () async {
        attempts++;
        if (attempts == 1) {
          throw StateError('network');
        }
      },
    );

    await tester.tap(find.widgetWithText(FilledButton, 'Delete session'));
    await tester.pumpAndSettle();

    expect(attempts, 1);
    expect(find.byType(EnvoyDestructiveConfirmation), findsOneWidget);
    expect(
      find.text('The session could not be deleted. Try again.'),
      findsOneWidget,
    );
    final FilledButton retry = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Delete session'),
    );
    expect(retry.onPressed, isNotNull);

    await tester.tap(find.widgetWithText(FilledButton, 'Delete session'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(result, isTrue);
  });

  testWidgets('reduced motion replaces the submitting progress loop with a '
      'static working indicator', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final Completer<void> pending = Completer<void>();
    await _openConfirmation(
      tester,
      onResult: (_) {},
      title: 'Delete memory?',
      message: 'This removes the confirmed detail from later sessions.',
      confirmLabel: 'Delete memory',
      onConfirm: () => pending.future,
    );

    await tester.tap(find.widgetWithText(FilledButton, 'Delete memory'));
    await tester.pump();

    expect(find.text('Working…'), findsOneWidget);
    expect(find.byIcon(LucideIcons.hourglass), findsWidgets);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    pending.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('destructive and cancel actions meet the minimum touch target', (
    tester,
  ) async {
    await _openConfirmation(
      tester,
      onResult: (_) {},
      title: 'Delete item?',
      message: 'This cannot be undone.',
      confirmLabel: 'Delete item',
    );

    final Size confirmSize = tester.getSize(
      find.widgetWithText(FilledButton, 'Delete item'),
    );
    final Size cancelSize = tester.getSize(
      find.widgetWithText(OutlinedButton, 'Cancel'),
    );
    expect(confirmSize.height, greaterThanOrEqualTo(44));
    expect(cancelSize.height, greaterThanOrEqualTo(44));
    expect(confirmSize.width, greaterThanOrEqualTo(44));
    expect(cancelSize.width, greaterThanOrEqualTo(44));
  });
}
