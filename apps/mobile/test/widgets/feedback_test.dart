import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'widget_test_harness.dart';

void main() {
  testWidgets('snackbar feedback shows its message and runs its action', (
    WidgetTester tester,
  ) async {
    var actionCalls = 0;
    await tester.pumpWidget(
      wrapEnvoyWidget(
        Builder(
          builder: (BuildContext context) => EnvoyPrimaryButton(
            label: 'Copy address',
            onPressed: () {
              EnvoyFeedback.show(
                context,
                message: 'Address copied to your clipboard.',
                tone: EnvoyStatusTone.success,
                actionLabel: 'Dismiss',
                onAction: () => actionCalls++,
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Copy address'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Address copied to your clipboard.'), findsOneWidget);
    await tester.tap(find.text('Dismiss'));
    await tester.pump();
    expect(actionCalls, 1);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });
}
