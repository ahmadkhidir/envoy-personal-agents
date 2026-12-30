import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'widget_test_harness.dart';

void main() {
  testWidgets('checkbox row toggles and shows its inline error', (
    WidgetTester tester,
  ) async {
    bool? next;
    await tester.pumpWidget(
      wrapEnvoyWidget(
        EnvoyCheckboxRow(
          title: 'I am 18 or older',
          description: 'Envoy is only for adults.',
          value: false,
          errorText: 'Confirm you are 18 or older.',
          onChanged: (bool value) => next = value,
        ),
      ),
    );
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    expect(next, isTrue);
    expect(find.text('Confirm you are 18 or older.'), findsOneWidget);
    expect(find.text('Envoy is only for adults.'), findsOneWidget);
  });

  testWidgets('switch row toggles and a disabled row ignores taps', (
    WidgetTester tester,
  ) async {
    bool? next;
    await tester.pumpWidget(
      wrapEnvoyWidget(
        EnvoySwitchRow(
          title: 'Multi-factor authentication',
          value: true,
          onChanged: (bool value) => next = value,
        ),
      ),
    );
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(next, isFalse);

    next = null;
    await tester.pumpWidget(
      wrapEnvoyWidget(const EnvoySwitchRow(title: 'Disabled', value: true)),
    );
    await tester.tap(find.byType(Switch), warnIfMissed: false);
    await tester.pump();
    expect(next, isNull);
  });
}
