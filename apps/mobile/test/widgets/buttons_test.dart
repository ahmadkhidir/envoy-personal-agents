import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'widget_test_harness.dart';

void main() {
  testWidgets('primary, secondary, text, and destructive buttons invoke '
      'their callbacks', (WidgetTester tester) async {
    final List<String> taps = <String>[];
    await tester.pumpWidget(
      wrapEnvoyWidget(
        Column(
          children: [
            EnvoyPrimaryButton(
              label: 'Save',
              onPressed: () => taps.add('primary'),
            ),
            EnvoySecondaryButton(
              label: 'Review',
              onPressed: () => taps.add('secondary'),
            ),
            EnvoyTextButton(label: 'Later', onPressed: () => taps.add('text')),
            EnvoyDestructiveButton(
              label: 'Delete',
              onPressed: () => taps.add('destructive'),
            ),
          ],
        ),
      ),
    );
    await tester.tap(find.text('Save'));
    await tester.tap(find.text('Review'));
    await tester.tap(find.text('Later'));
    await tester.tap(find.text('Delete'));
    await tester.pump();
    expect(taps, <String>['primary', 'secondary', 'text', 'destructive']);
  });

  testWidgets('a loading button disables the action and prevents duplicate '
      'submit', (WidgetTester tester) async {
    var taps = 0;
    await tester.pumpWidget(
      wrapEnvoyWidget(
        EnvoyPrimaryButton(
          label: 'Save',
          loading: true,
          onPressed: () => taps++,
        ),
      ),
    );
    await tester.tap(find.text('Save'), warnIfMissed: false);
    await tester.pump();
    expect(taps, 0);
    final Semantics semantics = tester.widget<Semantics>(
      find
          .descendant(
            of: find.byType(EnvoyPrimaryButton),
            matching: find.byType(Semantics),
          )
          .first,
    );
    expect(semantics.properties.enabled, isFalse);
    expect(semantics.properties.label, 'Save, in progress');
  });

  testWidgets('disabled label-only buttons do not invoke callbacks', (
    WidgetTester tester,
  ) async {
    const taps = 0;
    await tester.pumpWidget(
      wrapEnvoyWidget(
        const EnvoySecondaryButton(label: 'Retry', onPressed: null),
      ),
    );
    await tester.tap(find.text('Retry'), warnIfMissed: false);
    await tester.pump();
    expect(taps, 0);
    final Semantics semantics = tester.widget<Semantics>(
      find
          .descendant(
            of: find.byType(EnvoySecondaryButton),
            matching: find.byType(Semantics),
          )
          .first,
    );
    expect(semantics.properties.enabled, isFalse);
  });
}
