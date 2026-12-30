import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'widget_test_harness.dart';

void main() {
  testWidgets('loading view announces its message and shows progress', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      wrapEnvoyWidget(const EnvoyLoadingView(message: 'Loading sessions')),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Loading sessions'), findsOneWidget);
    final Semantics semantics = tester.widget<Semantics>(
      find
          .descendant(
            of: find.byType(EnvoyLoadingView),
            matching: find.byType(Semantics),
          )
          .first,
    );
    expect(semantics.properties.liveRegion, isTrue);
    expect(semantics.properties.label, 'Loading sessions');
  });

  testWidgets('empty view shows its route illustration and action', (
    WidgetTester tester,
  ) async {
    var opened = 0;
    await tester.pumpWidget(
      wrapEnvoyWidget(
        EnvoyEmptyView(
          illustration: EnvoyRouteAsset.noNotificationsRoute,
          title: 'No notifications yet',
          message: 'Invitations and approvals will appear here.',
          actionLabel: 'Open sessions',
          onAction: () => opened++,
        ),
      ),
    );
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('No notifications yet'), findsOneWidget);
    await tester.tap(find.text('Open sessions'));
    await tester.pump();
    expect(opened, 1);

    await tester.pumpWidget(
      wrapEnvoyWidget(
        const EnvoyEmptyView(
          illustration: EnvoyRouteAsset.noNotificationsRoute,
          title: 'No notifications yet',
          actionLabel: 'Open sessions',
        ),
      ),
    );
    await tester.tap(find.text('Open sessions'), warnIfMissed: false);
    await tester.pump();
    expect(opened, 1);
  });

  testWidgets('error view retries and offline view states the blocked-action '
      'reason with disabled retry', (WidgetTester tester) async {
    var retries = 0;
    await tester.pumpWidget(
      wrapEnvoyWidget(
        EnvoyErrorView(
          title: 'Could not load',
          message: 'Try again in a moment.',
          onRetry: () => retries++,
        ),
      ),
    );
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(retries, 1);

    await tester.pumpWidget(
      wrapEnvoyWidget(
        EnvoyOfflineNoticeView(
          onRetry: () => retries++,
          blockedActionsReason: 'Sending is disabled until you reconnect.',
        ),
      ),
    );
    expect(find.text("You're offline"), findsOneWidget);
    expect(
      find.text('Sending is disabled until you reconnect.'),
      findsOneWidget,
    );
    final TextButton retry = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Retry'),
    );
    expect(retry.onPressed, isNull);
    await tester.tap(find.text('Retry'), warnIfMissed: false);
    await tester.pump();
    expect(retries, 1);
  });

  testWidgets('offline content keeps cached content visible below the notice', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      wrapEnvoyWidget(
        const EnvoyOfflineContent(
          notice: EnvoyBlockedActionReason(
            reason: 'Editing waits for a connection.',
          ),
          child: Text('Cached session'),
        ),
      ),
    );
    expect(find.text('Editing waits for a connection.'), findsOneWidget);
    expect(find.text('Cached session'), findsOneWidget);
  });
}
