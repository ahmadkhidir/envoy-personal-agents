import 'dart:typed_data';

import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'widget_test_harness.dart';

void main() {
  testWidgets('agent activity motion plays the bundled loop and always names '
      'the acting agent and work state', (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(
      wrapEnvoyWidget(
        const EnvoyAgentActivityMotion(
          agentName: 'Your personal agent (AI)',
          workState: 'working',
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(Image), findsOneWidget);
    final Image image = tester.widget<Image>(find.byType(Image));
    expect(
      (image.image as AssetImage).assetName,
      EnvoyMotionAssets.agentActivityLoop,
    );
    expect(find.text('Your personal agent (AI) is working'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Your personal agent (AI) is working'),
      findsOneWidget,
    );
    final Semantics semantics = tester.widget<Semantics>(
      find
          .descendant(
            of: find.byType(EnvoyAgentActivityMotion),
            matching: find.byType(Semantics),
          )
          .first,
    );
    expect(semantics.properties.liveRegion, isTrue);
    expect(semantics.properties.label, 'Your personal agent (AI) is working');
    handle.dispose();
  });

  testWidgets('reduced motion replaces the loop with a static indicator that '
      'keeps the acting agent and work state', (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(
      wrapEnvoyWidget(
        const EnvoyAgentActivityMotion(
          agentName: "Zoe's personal agent (AI)",
          workState: 'negotiating',
        ),
        disableAnimations: true,
      ),
    );
    await tester.pump();

    expect(find.byType(Image), findsNothing);
    expect(find.byIcon(LucideIcons.route), findsOneWidget);
    expect(
      find.text("Zoe's personal agent (AI) is negotiating"),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel("Zoe's personal agent (AI) is negotiating"),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('motion presentation keeps the status when the motion asset '
      'cannot be shown', (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'flutter/assets',
      (ByteData? message) async => null,
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMessageHandler(
        'flutter/assets',
        null,
      );
    });
    await tester.pumpWidget(
      wrapEnvoyWidget(
        const EnvoyAgentActivityMotion(
          agentName: 'Your personal agent (AI)',
          workState: 'working',
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Your personal agent (AI) is working'), findsOneWidget);
    handle.dispose();
  });
}
