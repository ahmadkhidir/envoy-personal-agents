import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/l10n/l10n.dart';
import 'package:envoy/theme/theme.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../app/shell_test_harness.dart';

const List<Size> _targets = <Size>[Size(320, 640), Size(430, 932)];
const List<ThemeMode> _modes = <ThemeMode>[ThemeMode.light, ThemeMode.dark];
const List<double> _scales = <double>[1.0, 2.0];

Widget _wrap(
  Widget child, {
  required Size size,
  required ThemeMode mode,
  required double textScale,
  bool withScaffold = true,
}) {
  return MaterialApp(
    theme: EnvoyTheme.light(),
    darkTheme: EnvoyTheme.dark(),
    themeMode: mode,
    supportedLocales: envoySupportedLocales,
    localizationsDelegates: envoyLocalizationsDelegates,
    builder: (BuildContext context, Widget? inner) {
      return MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: inner ?? const SizedBox.shrink(),
      );
    },
    home: withScaffold ? Scaffold(body: child) : child,
  );
}

Widget innerScroll(Widget child) {
  return SingleChildScrollView(padding: const EdgeInsets.all(16), child: child);
}

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  required Size size,
  required ThemeMode mode,
  required double textScale,
  String? reasonLabel,
  bool withScaffold = true,
  bool scroll = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  await tester.pumpWidget(
    _wrap(
      scroll ? innerScroll(child) : child,
      size: size,
      mode: mode,
      textScale: textScale,
      withScaffold: withScaffold,
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 50));
  expect(
    tester.takeException(),
    isNull,
    reason: reasonLabel ?? '$size ${mode.name} textScale=$textScale',
  );
}

LegalDocument _legalDocument() {
  return LegalDocument(
    id: 'doc-terms',
    documentType: LegalDocumentType.terms,
    version: '2026.1',
    title: 'Terms of Service',
    bodyText: List<String>.filled(
      12,
      'This legal document explains how your personal agent coordinates '
      'with friends inside owner-set rules.',
    ).join('\n\n'),
    effectiveAt: DateTime.utc(2026, 12, 1),
    createdAt: DateTime.utc(2026, 11, 1),
    updatedAt: DateTime.utc(2026, 12, 1),
  );
}

Map<String, Widget Function()> _components() {
  return <String, Widget Function()>{
    'buttons': () => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EnvoyPrimaryButton(
          label: 'Continue to Owner Sessions with a longer label',
          onPressed: () {},
          expand: true,
        ),
        const SizedBox(height: 8),
        EnvoySecondaryButton(label: 'Retry', onPressed: () {}, expand: true),
        const SizedBox(height: 8),
        EnvoyTextButton(label: 'Create account', onPressed: () {}),
        const SizedBox(height: 8),
        EnvoyDestructiveButton(
          label: 'Delete account',
          loading: true,
          onPressed: () {},
          expand: true,
        ),
      ],
    ),
    'text fields': () => const Column(
      children: [
        EnvoyTextField(
          label: 'Display name',
          hint: 'How friends see you',
          helper: 'Shown in friend invitations.',
          errorText: 'Enter a display name of 100 characters or fewer.',
        ),
        SizedBox(height: 12),
        EnvoyPasswordField(
          label: 'Sign-in credential',
          helper: 'At least 12 characters.',
        ),
        SizedBox(height: 12),
        EnvoyVerificationCodeField(label: 'Verification code'),
      ],
    ),
    'selection rows': () => const Column(
      children: [
        EnvoyCheckboxRow(
          title: 'I confirm I am 18 or older and accept the Terms of Service',
          description:
              'Envoy is only for adults. You can read each legal document '
              'before accepting it.',
          value: true,
          onChanged: _ignoreBool,
          errorText: 'Confirm that you are 18 or older.',
        ),
        EnvoySwitchRow(
          title: 'Multi-factor authentication',
          description:
              'Send a second-factor email code each time you sign in on a '
              'new device.',
          value: true,
          onChanged: _ignoreBool,
        ),
      ],
    ),
    'cards and rows': () => Column(
      children: [
        EnvoyCard(
          onTap: () {},
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Plan the weekend hike with Sam',
                style: TextStyle(fontSize: 16),
              ),
              Text('Latest message preview with a long body.'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const EnvoyListRow(
          title: 'Approvals',
          subtitle: '3 pending approvals',
          leading: Icon(Icons.shield),
          trailing: Text('3'),
          onTap: _noOp,
          selected: true,
          showDivider: true,
        ),
        const EnvoyListRow(
          title: 'Owner Sessions',
          subtitle: 'Open your conversation with your personal agent',
          leading: Icon(Icons.chat),
          trailing: Text('99+'),
          onTap: _noOp,
        ),
        const EnvoyRowMeta(text: 'Updated 2 minutes ago'),
      ],
    ),
    'status pills and notices': () => const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            EnvoyStatusPill(label: 'Neutral'),
            EnvoyStatusPill(label: 'Info', tone: EnvoyStatusTone.info),
            EnvoyStatusPill(label: 'Consented', tone: EnvoyStatusTone.success),
            EnvoyStatusPill(
              label: 'Pending re-acceptance',
              tone: EnvoyStatusTone.warning,
            ),
            EnvoyStatusPill(label: 'Blocked', tone: EnvoyStatusTone.danger),
          ],
        ),
        SizedBox(height: 12),
        EnvoyNoticeBanner(
          title: 'Your personal agent is paused',
          message:
              'Your personal agent will not start new work until you resume '
              'it in Settings.',
          tone: EnvoyStatusTone.warning,
          actionLabel: 'Open Settings',
        ),
        SizedBox(height: 12),
        EnvoyOfflineNotice(
          title: "You're offline",
          message:
              "You're viewing saved content. Reconnect to refresh it and make "
              'changes.',
          blockedActionsReason:
              'Sending, deleting, and approving are unavailable until you '
              'reconnect.',
          actionLabel: 'Retry',
        ),
        SizedBox(height: 12),
        EnvoySnackBarContent(
          message: 'Address copied to your clipboard.',
          tone: EnvoyStatusTone.success,
        ),
      ],
    ),
    'state views': () => const Column(
      children: [
        EnvoyLoadingView(message: 'Loading owner sessions…'),
        EnvoyErrorView(
          title: "We couldn't load owner sessions",
          message: 'Check your connection and try again.',
          onRetry: _noOp,
        ),
        EnvoyEmptyView(
          illustration: EnvoyRouteAsset.noFriendConnectionsRoute,
          title: 'No friends yet',
          message:
              'Personal agents connect only after both owners consent. Invite '
              'a friend to begin.',
          actionLabel: 'Invite a friend',
          onAction: _noOp,
        ),
        SizedBox(
          height: 420,
          child: EnvoyOfflineContent(
            notice: EnvoyOfflineNoticeView(
              blockedActionsReason:
                  'Inviting, consenting, and deleting are disabled.',
            ),
            child: Text('Cached friendship list'),
          ),
        ),
      ],
    ),
    'illustrations': () => Column(
      children: [
        for (final EnvoyRouteAsset asset in EnvoyRouteAsset.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: EnvoyRouteIllustration(asset: asset, animate: false),
          ),
      ],
    ),
    'legal overlay loaded': () => SizedBox(
      height: 560,
      child: EnvoyLegalDocumentOverlay(
        documentType: LegalDocumentType.terms,
        loader: ({LegalDocumentType? documentType}) async => <LegalDocument>[
          _legalDocument(),
        ],
      ),
    ),
    'legal overlay offline': () => SizedBox(
      height: 560,
      child: EnvoyLegalDocumentOverlay(
        documentType: LegalDocumentType.terms,
        cachedDocument: _legalDocument(),
        loader: ({LegalDocumentType? documentType}) async {
          throw const CoreTransportException(message: 'offline');
        },
      ),
    ),
    'legal overlay error': () => SizedBox(
      height: 560,
      child: EnvoyLegalDocumentOverlay(
        documentType: LegalDocumentType.terms,
        loader: ({LegalDocumentType? documentType}) async {
          throw const CoreApiException(
            statusCode: 500,
            error: CoreApiError(code: 'serverError', message: 'failure'),
            correlationId: 'corr-matrix',
          );
        },
      ),
    ),
  };
}

void _ignoreBool(bool _) {}
void _noOp() {}

void main() {
  testWidgets('every shared component renders at 320 and 430 portrait, light '
      'and dark, with enlarged text without overflow', (
    WidgetTester tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final Map<String, Widget Function()> components = _components();
    for (final Size size in _targets) {
      for (final ThemeMode mode in _modes) {
        for (final double scale in _scales) {
          for (final MapEntry<String, Widget Function()> entry
              in components.entries) {
            await _pump(
              tester,
              ProviderScope(child: entry.value()),
              size: size,
              mode: mode,
              textScale: scale,
              reasonLabel:
                  '${entry.key} @ ${size.width.toInt()}px '
                  '${mode.name} x$scale',
            );
          }
        }
      }
    }
  });

  testWidgets('navigation shell and destructive confirmation render at 320 '
      'and 430 portrait, light and dark, with enlarged text and notices', (
    WidgetTester tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final harness = ShellHarness()
      ..agentStatus = 'paused'
      ..legalStatuses = <Map<String, Object?>>[
        legalStatusJson(documentType: 'terms', requiresAcceptance: true),
        legalStatusJson(documentType: 'privacy'),
        legalStatusJson(documentType: 'aiDisclosure'),
      ]
      ..unreadCount = 5
      ..notificationItems = 1;
    addTearDown(harness.dispose);
    await harness.initialize();
    await harness.authenticate();
    harness.controller.updatePendingApprovalsCount(2);

    for (final Size size in _targets) {
      for (final ThemeMode mode in _modes) {
        for (final double scale in _scales) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: harness.container,
              child: _wrap(
                EnvoyNavigationShell(
                  title: 'Owner Sessions',
                  selectedRoute: AppRoutes.ownerSessions,
                  onNavigate: (String _) {},
                  child: const Text('Session list content'),
                ),
                size: size,
                mode: mode,
                textScale: scale,
                withScaffold: false,
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          expect(
            tester.takeException(),
            isNull,
            reason: 'shell @ ${size.width.toInt()}px ${mode.name} x$scale',
          );
          await tester.tap(find.byTooltip('Open navigation menu'));
          await tester.pumpAndSettle();
          expect(
            find.text('Friend Connections'),
            findsOneWidget,
            reason: 'drawer @ ${size.width.toInt()}px ${mode.name} x$scale',
          );
          expect(tester.takeException(), isNull);
          await tester.tap(find.byTooltip('Close navigation menu'));
          await tester.pumpAndSettle();

          await tester.pumpWidget(
            _wrap(
              Builder(
                builder: (BuildContext context) => EnvoyPrimaryButton(
                  label: 'Delete account',
                  onPressed: () {
                    showEnvoyDestructiveConfirmation(
                      context,
                      title: 'Delete account?',
                      message:
                          'This removes your account, sessions, memories, '
                          'and connected accounts.',
                      consequence:
                          'Personal agent contact stops for every friend.',
                      confirmLabel: 'Delete account',
                      isOffline: true,
                      onConfirm: () async {},
                    );
                  },
                ),
              ),
              size: size,
              mode: mode,
              textScale: scale,
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('Delete account').first);
          await tester.pumpAndSettle();
          expect(
            find.text('Connect to the internet to continue.'),
            findsOneWidget,
            reason: 'dialog @ ${size.width.toInt()}px ${mode.name} x$scale',
          );
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
        }
      }
    }
  });
}
