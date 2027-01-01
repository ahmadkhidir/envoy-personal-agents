import 'package:envoy/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/widget_test_harness.dart';

void main() {
  test('shared catalog supports English and exposes material delegates '
      'alongside the Envoy delegate (NFR-027)', () {
    expect(envoySupportedLocales, contains(const Locale('en')));
    expect(envoyLocalizationsDelegates, contains(EnvoyLocalizations.delegate));
    expect(
      envoyLocalizationsDelegates.length,
      greaterThan(1),
      reason: 'platform material delegates are registered with the catalog',
    );
  });

  testWidgets('an unsupported device locale falls back to English copy', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      wrapEnvoyWidget(
        Builder(
          builder: (BuildContext context) => Text(context.l10n.navSettings),
        ),
        locale: const Locale('fr'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
  });

  test('locale resolution falls back to English for unsupported or malformed '
      'language tags', () {
    expect(EnvoyFormatters.resolveLanguageTag(const Locale('en')), 'en');
    expect(EnvoyFormatters.resolveLanguageTag(const Locale('zz')), 'en');
    expect(
      EnvoyFormatters.resolveLanguageTag(const Locale('en', 'US')),
      startsWith('en'),
    );
  });

  test('shared Phase 2 illustration, motion, and disclosure copy is available '
      'from the shared catalog', () {
    final EnvoyLocalizations l10n = lookupEnvoyLocalizations(
      const Locale('en'),
    );
    expect(l10n.illustrationNoOwnerSessionsRoute, contains('new session'));
    expect(
      l10n.illustrationNoConfirmedMemoryRoute,
      contains('confirmed detail'),
    );
    expect(l10n.illustrationNoApprovalRequestsRoute, contains('action log'));
    expect(l10n.illustrationNoOwnerProfileRoute, contains('owner profile'));
    expect(
      l10n.agentActivityStatus('Your personal agent (AI)', 'working'),
      'Your personal agent (AI) is working',
    );
    expect(l10n.agentIdentityOwn, 'Your personal agent (AI)');
    expect(l10n.agentIdentityOther('Zoe'), "Zoe's personal agent (AI)");
    expect(
      l10n.agentIdentityOwnSemantics('pa_1'),
      'Acting personal agent (AI), reference pa_1',
    );
    expect(
      l10n.agentIdentityOtherSemantics('Zoe', 'pa_2'),
      'Acting personal agent (AI) for Zoe, reference pa_2',
    );
    expect(l10n.messageDisclosureYou, 'You');
    expect(l10n.messageDisclosureOwner('Zoe'), 'Zoe (owner)');
    expect(
      l10n.messageDisclosureYouSemantics,
      'Message from you, the account owner',
    );
    expect(
      l10n.messageDisclosureOwnerSemantics('Zoe'),
      'Message from Zoe, the account owner',
    );
  });

  test('numbers, dates, and badge counts format through platform locale APIs '
      'and keep English fallback', () {
    const EnvoyLocaleFormatters english = EnvoyLocaleFormatters(Locale('en'));
    expect(english.number(1234), '1,234');
    expect(english.badgeCount(3, overflowLabel: '99+'), '3');
    expect(english.badgeCount(100, overflowLabel: '99+'), '99+');
    expect(english.date(DateTime.utc(2026, 12, 30, 12)), contains('2026'));
    expect(english.dateTime(DateTime.utc(2026, 12, 30, 12)), contains('2026'));

    const EnvoyLocaleFormatters fallback = EnvoyLocaleFormatters(Locale('zz'));
    expect(fallback.resolvedLanguageTag, 'en');
    expect(fallback.number(1234), '1,234');
    expect(fallback.date(DateTime.utc(2026, 12, 30, 12)), contains('2026'));
  });
}
