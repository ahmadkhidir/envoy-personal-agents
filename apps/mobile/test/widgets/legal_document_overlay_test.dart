import 'dart:async';

import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/l10n/l10n.dart';
import 'package:envoy/theme/theme.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

LegalDocument _document({
  LegalDocumentType type = LegalDocumentType.terms,
  String title = 'Terms of Service',
  String body = 'Full terms text for the owner.',
  String version = '2026.1',
}) {
  return LegalDocument(
    id: 'doc-${type.wire}',
    documentType: type,
    version: version,
    title: title,
    bodyText: body,
    effectiveAt: DateTime.utc(2026, 12, 1),
    createdAt: DateTime.utc(2026, 11, 1),
    updatedAt: DateTime.utc(2026, 12, 1),
  );
}

Widget _host(Widget child, {bool withScaffold = true}) {
  return ProviderScope(
    child: MaterialApp(
      theme: EnvoyTheme.light(),
      darkTheme: EnvoyTheme.dark(),
      supportedLocales: envoySupportedLocales,
      localizationsDelegates: envoyLocalizationsDelegates,
      home: withScaffold ? Scaffold(body: child) : child,
    ),
  );
}

void main() {
  testWidgets('loading shows progress, then the C-007 document title, version, '
      'effective date, and body', (WidgetTester tester) async {
    final Completer<List<LegalDocument>> gate =
        Completer<List<LegalDocument>>();
    await tester.pumpWidget(
      _host(
        EnvoyLegalDocumentOverlay(
          documentType: LegalDocumentType.terms,
          cachedDocument: _document(title: 'Saved Terms'),
          loader: ({LegalDocumentType? documentType}) => gate.future,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Saved Terms'), findsOneWidget);
    expect(find.text('Loading legal document…'), findsOneWidget);
    expect(
      find.text('Acceptance waits until the document loads.'),
      findsOneWidget,
    );

    gate.complete(<LegalDocument>[_document()]);
    await tester.pumpAndSettle();
    expect(find.text('Terms of Service'), findsOneWidget);
    expect(find.text('Version 2026.1'), findsOneWidget);
    expect(find.textContaining('2026'), findsWidgets);
    expect(find.text('Full terms text for the owner.'), findsOneWidget);
  });

  testWidgets('error state retries and loads the document', (
    WidgetTester tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      _host(
        EnvoyLegalDocumentOverlay(
          documentType: LegalDocumentType.privacy,
          loader: ({LegalDocumentType? documentType}) async {
            calls++;
            if (calls == 1) {
              throw const CoreApiException(
                statusCode: 500,
                error: CoreApiError(
                  code: 'serverError',
                  message: 'Server failure',
                ),
                correlationId: 'corr-1',
              );
            }
            return <LegalDocument>[
              _document(
                type: LegalDocumentType.privacy,
                title: 'Privacy Policy',
                body: 'Privacy body.',
              ),
            ];
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text("Couldn't load this legal document"), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('Privacy Policy'), findsOneWidget);
    expect(find.text('Privacy body.'), findsOneWidget);
  });

  testWidgets('offline state shows cached title, waits for reconnection, and '
      'disables retry', (WidgetTester tester) async {
    await tester.pumpWidget(
      _host(
        EnvoyLegalDocumentOverlay(
          documentType: LegalDocumentType.aiDisclosure,
          cachedDocument: _document(
            type: LegalDocumentType.aiDisclosure,
            title: 'Saved AI Disclosure',
          ),
          loader: ({LegalDocumentType? documentType}) async {
            throw const CoreTransportException(message: 'offline');
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Saved AI Disclosure'), findsOneWidget);
    expect(find.text("You're offline"), findsOneWidget);
    expect(
      find.text('Showing the saved title. The full text needs a connection.'),
      findsOneWidget,
    );
    final TextButton retry = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Retry'),
    );
    expect(retry.onPressed, isNull);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('overlay modal closes back to the screen that opened it', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _host(
        Builder(
          builder: (BuildContext context) => EnvoyPrimaryButton(
            label: 'Read terms',
            onPressed: () {
              showEnvoyLegalDocumentOverlay(
                context,
                documentType: LegalDocumentType.terms,
                loader: ({LegalDocumentType? documentType}) async =>
                    <LegalDocument>[_document(title: 'Terms of Service')],
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Read terms'));
    await tester.pumpAndSettle();
    expect(find.text('Terms of Service'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Read terms'), findsOneWidget);
    expect(find.text('Full terms text for the owner.'), findsNothing);
  });
}
