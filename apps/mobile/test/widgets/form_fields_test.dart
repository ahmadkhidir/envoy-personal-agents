import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'widget_test_harness.dart';

void main() {
  testWidgets('password field toggles visibility with localized tooltips', (
    WidgetTester tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      wrapEnvoyWidget(
        EnvoyPasswordField(label: 'Sign-in credential', controller: controller),
      ),
    );
    TextField field() => tester.widget<TextField>(find.byType(TextField));
    expect(field().obscureText, isTrue);
    expect(find.byTooltip('Show password'), findsOneWidget);

    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(field().obscureText, isFalse);
    expect(find.byTooltip('Hide password'), findsOneWidget);

    await tester.tap(find.byTooltip('Hide password'));
    await tester.pump();
    expect(field().obscureText, isTrue);
  });

  testWidgets('verification-code field accepts digits only and caps its '
      'length', (WidgetTester tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      wrapEnvoyWidget(
        EnvoyVerificationCodeField(
          label: 'Verification code',
          controller: controller,
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'a1b2c3d4e5f6g7');
    await tester.pump();
    expect(controller.text, '123456');
    final TextField field = tester.widget<TextField>(find.byType(TextField));
    expect(field.keyboardType, TextInputType.number);
    expect(field.autofillHints, contains(AutofillHints.oneTimeCode));
    expect(field.obscureText, isFalse);
  });

  testWidgets('select field shows options and reports the chosen value', (
    WidgetTester tester,
  ) async {
    String? selected;
    await tester.pumpWidget(
      wrapEnvoyWidget(
        EnvoySelectField(
          label: 'Locale',
          value: 'en-US',
          helper: 'Choose a locale',
          options: const <EnvoySelectOption>[
            EnvoySelectOption(value: 'en-US', label: 'English (United States)'),
            EnvoySelectOption(
              value: 'en-GB',
              label: 'English (United Kingdom)',
            ),
          ],
          onChanged: (String value) {
            selected = value;
          },
        ),
      ),
    );
    await tester.tap(find.byType(EnvoySelectField));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English (United Kingdom)').last);
    await tester.pumpAndSettle();
    expect(selected, 'en-GB');
  });

  testWidgets('select field exposes label, inline error, and disabled state', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      wrapEnvoyWidget(
        const EnvoySelectField(
          label: 'Locale',
          value: 'en-US',
          errorText: 'Choose a locale',
          options: <EnvoySelectOption>[
            EnvoySelectOption(value: 'en-US', label: 'English (United States)'),
          ],
        ),
      ),
    );
    expect(find.text('Locale'), findsOneWidget);
    expect(find.text('Choose a locale'), findsOneWidget);
    final DropdownButtonFormField<String> field = tester
        .widget<DropdownButtonFormField<String>>(
          find.byType(DropdownButtonFormField<String>),
        );
    expect(field.onChanged, isNull);
  });

  testWidgets('text field shows label, helper, inline error, and disabled '
      'state', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrapEnvoyWidget(
        const EnvoyTextField(label: 'Email', helper: 'Used for sign-in'),
      ),
    );
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Used for sign-in'), findsOneWidget);

    await tester.pumpWidget(
      wrapEnvoyWidget(
        const EnvoyTextField(
          label: 'Email',
          errorText: 'Enter an email address',
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Enter an email address'), findsOneWidget);

    await tester.pumpWidget(
      wrapEnvoyWidget(const EnvoyTextField(label: 'Email', enabled: false)),
    );
    final TextField disabled = tester.widget<TextField>(find.byType(TextField));
    expect(disabled.enabled, isFalse);
  });
}
