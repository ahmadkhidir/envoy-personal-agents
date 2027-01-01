import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'widget_test_harness.dart';

void main() {
  testWidgets('owner message disclosure renders owner identity and semantics '
      'without an AI marker', (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(
      wrapEnvoyWidget(
        const EnvoyMessageDisclosure(sender: EnvoyMessageSenderKind.owner),
      ),
    );

    expect(find.text('You'), findsOneWidget);
    expect(find.textContaining('(AI)'), findsNothing);
    expect(find.byIcon(LucideIcons.userRound), findsOneWidget);
    expect(
      find.bySemanticsLabel('Message from you, the account owner'),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('other-owner takeover disclosure names that owner, not an '
      'agent', (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(
      wrapEnvoyWidget(
        const EnvoyMessageDisclosure(
          sender: EnvoyMessageSenderKind.owner,
          ownerDisplayName: 'Zoe',
        ),
      ),
    );

    expect(find.text('Zoe (owner)'), findsOneWidget);
    expect(find.textContaining('(AI)'), findsNothing);
    expect(
      find.bySemanticsLabel('Message from Zoe, the account owner'),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('personal-agent message disclosure shows the visible AI marker '
      'and screen-reader identity', (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(
      wrapEnvoyWidget(
        const EnvoyMessageDisclosure(
          sender: EnvoyMessageSenderKind.personalAgent,
          agentId: 'pa_1',
        ),
      ),
    );

    expect(find.text('Your personal agent (AI)'), findsOneWidget);
    expect(find.byIcon(LucideIcons.bot), findsOneWidget);
    expect(
      find.bySemanticsLabel('Acting personal agent (AI), reference pa_1'),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets("another owner's personal-agent disclosure names that owner's "
      'agent with its AI marker and reference', (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(
      wrapEnvoyWidget(
        const EnvoyMessageDisclosure(
          sender: EnvoyMessageSenderKind.personalAgent,
          agentId: 'pa_2',
          agentOwnerName: 'Zoe',
        ),
      ),
    );

    expect(find.text("Zoe's personal agent (AI)"), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        'Acting personal agent (AI) for Zoe, reference pa_2',
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets(
    'approval agent disclosure uses the shared own-agent identity and '
    'semantics',
    (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(
        wrapEnvoyWidget(const EnvoyAgentDisclosure(agentId: 'pa_9')),
      );

      expect(find.text('Your personal agent (AI)'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Acting personal agent (AI), reference pa_9'),
        findsOneWidget,
      );
      handle.dispose();
    },
  );
}
