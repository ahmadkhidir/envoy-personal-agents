import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'widget_test_harness.dart';

void main() {
  testWidgets('screen scaffold shows title, header, actions, and drawer menu '
      'when a drawer is present', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrapEnvoyWidget(
        EnvoyScreenScaffold(
          title: 'Settings',
          header: const Text('Header notice'),
          actions: <Widget>[
            EnvoyIconButton(
              icon: Icons.edit,
              label: 'Edit profile',
              onPressed: () {},
            ),
          ],
          drawer: const Drawer(child: Text('Drawer destination')),
          child: const Text('Screen content'),
        ),
        withScaffold: false,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Header notice'), findsOneWidget);
    expect(find.text('Screen content'), findsOneWidget);
    expect(find.byTooltip('Go back'), findsNothing);
    expect(find.byTooltip('Edit profile'), findsOneWidget);

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(find.text('Drawer destination'), findsOneWidget);
  });

  testWidgets('screen scaffold shows a back affordance when a route can pop', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      wrapEnvoyWidget(
        Builder(
          builder: (BuildContext context) => EnvoyPrimaryButton(
            label: 'Open detail',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (BuildContext context) => const EnvoyScreenScaffold(
                    title: 'Detail',
                    child: Text('Detail content'),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open detail'));
    await tester.pumpAndSettle();
    expect(find.text('Detail content'), findsOneWidget);
    await tester.tap(find.byTooltip('Go back'));
    await tester.pumpAndSettle();
    expect(find.text('Open detail'), findsOneWidget);
  });
}
