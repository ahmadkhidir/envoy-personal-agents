import 'dart:async';

import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/settings/settings.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/fake_core_transport.dart';
import '../../core/platform/fake_export_file_gateway.dart';
import 'settings_test_harness.dart';

const Size _defaultSurface = Size(430, 932);

Future<void> _pumpScreen(
  WidgetTester tester,
  SettingsTestHarness harness, {
  ValueChanged<String>? onNavigate,
  Size size = _defaultSurface,
  bool settle = true,
  bool disableAnimations = true,
}) async {
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await pumpSettingsSurface(
    tester,
    wrapSettingsWidget(
      harness,
      SettingsScreen(
        key: ObjectKey(harness),
        controller: harness.controller,
        onNavigate: onNavigate,
        exportFileGateway: harness.exportGateway,
        notificationSettingsGateway: harness.notificationSettings,
      ),
      disableAnimations: disableAnimations,
      onNavigate: onNavigate,
    ),
    size: size,
  );
  if (settle) {
    await tester.pumpAndSettle();
  }
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.tap(finder);
  await tester.pump();
}

Finder _primaryButton(String label) =>
    find.widgetWithText(EnvoyPrimaryButton, label);

Finder _secondaryButton(String label) =>
    find.widgetWithText(EnvoySecondaryButton, label);

Future<void> _selectLocale(WidgetTester tester, String label) async {
  await _tap(
    tester,
    find.byKey(const ValueKey<String>('settings-locale-field')),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

void main() {
  group('Screen 13 Settings /settings (FEAT-014, FEAT-013, C-006–C-018)', () {
    testWidgets(
      'renders account details first, lists sessions/legal/privacy, navigates '
      'to every declared destination, and opens device notification settings',
      (WidgetTester tester) async {
        final SettingsTestHarness harness = SettingsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          account: settingsAccountJson(
            displayName: 'Maya Chen',
            locale: 'en-US',
            mfaEnabled: true,
            credentialUpdatedAt: '2026-12-29T12:00:00.000Z',
          ),
          sessions: <Map<String, Object?>>[
            settingsSessionJson(id: 'ses_other', deviceLabel: 'Maya Pixel'),
          ],
          legalStatuses: settingsCurrentLegalStatuses(),
        );
        final List<String> navigated = <String>[];
        final SemanticsHandle semantics = tester.ensureSemantics();
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        expect(find.text('Settings'), findsWidgets);
        expect(find.text('Account details'), findsOneWidget);
        expect(
          find.text('Keep the name and locale your personal agent uses.'),
          findsOneWidget,
        );
        expect(find.text('Current email'), findsOneWidget);
        expect(find.text('maya@example.com'), findsOneWidget);
        expect(find.text('Maya Chen'), findsWidgets);
        expect(find.text('Sign-in security'), findsOneWidget);
        expect(find.text('Multi-factor authentication'), findsOneWidget);
        expect(
          find.text(
            'When on, signing in asks for a second-factor code sent to your '
            'email after your password is verified.',
          ),
          findsOneWidget,
        );
        expect(find.text('Active sessions'), findsOneWidget);
        expect(find.text('Maya Pixel'), findsOneWidget);
        expect(find.text('Platform: Android'), findsOneWidget);
        expect(find.text('Legal documents'), findsOneWidget);
        expect(find.text('Terms of Service'), findsWidgets);
        expect(
          find.textContaining('Accepted version 1.0 on'),
          findsNWidgets(3),
        );
        expect(find.text('Current published version 1.0'), findsNWidgets(3));
        expect(find.text('Privacy requests'), findsOneWidget);
        expect(find.text('No privacy requests yet'), findsOneWidget);
        expect(
          tester
              .widget<EnvoyRouteIllustration>(
                find.byType(EnvoyRouteIllustration),
              )
              .asset,
          EnvoyRouteAsset.noPrivacyRequestsRoute,
        );
        expect(find.text('More settings'), findsOneWidget);
        expect(find.text('Account lifecycle'), findsOneWidget);
        expect(find.text('Last changed Dec 29, 2026, 12:00 PM'), findsNothing);
        expect(find.textContaining('Last changed'), findsOneWidget);

        final Map<String, String> expectedRoutes = <String, String>{
          'settings-nav-agentControls': AppRoutes.agentControls,
          'settings-nav-memory': AppRoutes.memory,
          'settings-nav-onboarding': AppRoutes.onboarding,
          'settings-nav-notifications': AppRoutes.notifications,
          'settings-nav-ownerProfile': AppRoutes.ownerProfile,
          'settings-nav-paymentMethods': AppRoutes.paymentMethods,
          'settings-nav-safetyHelp': AppRoutes.safetyHelp,
        };
        for (final MapEntry<String, String> entry in expectedRoutes.entries) {
          await _tap(tester, find.byKey(ValueKey<String>(entry.key)));
          expect(navigated.last, entry.value);
        }
        expect(navigated, expectedRoutes.values.toList());

        await _tap(
          tester,
          find.byKey(const ValueKey<String>('settings-device-notifications')),
        );
        expect(harness.notificationSettings.callCount, 1);
        semantics.dispose();
      },
    );

    testWidgets(
      'saves profile through C-011, shows inline retry on failure, and keeps '
      'previous values while offline',
      (WidgetTester tester) async {
        final SettingsTestHarness harness = SettingsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();
        await _pumpScreen(tester, harness);

        final Finder nameField = find.byKey(
          const ValueKey<String>('settings-display-name-field'),
        );
        await tester.enterText(nameField, 'Maya Updated');
        await _selectLocale(tester, 'English (United Kingdom)');
        harness.transport.enqueueJson(500, body: errorJson());
        await _tap(tester, _primaryButton('Save profile'));
        await _settle(tester);

        expect(find.text("We couldn't save your profile"), findsOneWidget);
        expect(harness.controller.account?.displayName, 'Maya');
        expect(harness.controller.displayNameDraft, 'Maya Updated');

        harness.transport.enqueueJson(
          200,
          body: settingsAccountJson(
            displayName: 'Maya Updated',
            locale: 'en-GB',
          ),
        );
        await _tap(tester, find.text('Retry'));
        await _settle(tester);
        expect(find.text("We couldn't save your profile"), findsNothing);
        expect(harness.controller.account?.displayName, 'Maya Updated');
        expect(harness.controller.account?.locale, 'en-GB');
        expect(jsonBodyOf(harness.transport.requests.last), <String, Object?>{
          'displayName': 'Maya Updated',
          'locale': 'en-GB',
        });

        harness.connectivity.setStatus(ConnectionStatus.offline);
        await _settle(tester);
        expect(find.text("You're offline"), findsWidgets);
        expect(
          find.text(
            'Profile, email, security, privacy request, and account lifecycle '
            'changes are unavailable until you reconnect.',
          ),
          findsOneWidget,
        );
        expect(
          tester
              .widget<EnvoyPrimaryButton>(_primaryButton('Save profile'))
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widget<EnvoySecondaryButton>(_secondaryButton('Sign out'))
              .onPressed,
          isNull,
        );
      },
    );

    testWidgets(
      'changes email through C-013: pending notice with resend/cancel, code '
      'verification error and success',
      (WidgetTester tester) async {
        final SettingsTestHarness harness = SettingsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();
        await _pumpScreen(tester, harness);

        final Finder newEmail = find.byKey(
          const ValueKey<String>('settings-new-email-field'),
        );
        await tester.enterText(newEmail, 'not-an-email');
        await _tap(tester, _secondaryButton('Send verification code'));
        await _settle(tester);
        expect(find.text('Enter a valid email address.'), findsWidgets);
        expect(harness.transport.requests, hasLength(4));

        harness.transport.enqueueJson(
          200,
          body: settingsAccountJson(pendingEmail: 'new@example.com'),
        );
        await tester.enterText(newEmail, 'new@example.com');
        await _tap(tester, _secondaryButton('Send verification code'));
        await _settle(tester);
        expect(find.text('Verify your new email'), findsOneWidget);
        expect(
          find.text(
            'We sent a verification code to new@example.com. Your current '
            'email stays active until you verify it.',
          ),
          findsOneWidget,
        );
        expect(find.text('maya@example.com'), findsOneWidget);

        harness.transport.enqueueJson(500, body: errorJson());
        await _tap(tester, _secondaryButton('Resend code'));
        await _settle(tester);
        expect(find.text("We couldn't resend the code"), findsOneWidget);
        expect(harness.controller.pendingEmail, 'new@example.com');

        harness.transport.enqueueJson(409, body: errorJson());
        await tester.enterText(
          find.byKey(
            const ValueKey<String>('settings-verification-code-field'),
          ),
          '000000',
        );
        await _tap(tester, _primaryButton('Verify new email'));
        await _settle(tester);
        expect(find.text("That code didn't work"), findsOneWidget);
        expect(harness.controller.account?.email, 'maya@example.com');

        harness.transport.enqueueJson(
          200,
          body: settingsAccountJson(email: 'new@example.com'),
        );
        await _tap(tester, find.text('Retry').last);
        await _settle(tester);
        expect(harness.controller.account?.email, 'new@example.com');
        expect(find.text('Verify your new email'), findsNothing);
        expect(find.text('new@example.com'), findsOneWidget);
      },
    );

    testWidgets(
      'MFA toggle, credential change, and session revoke show working state '
      'and inline errors that retry',
      (WidgetTester tester) async {
        final SettingsTestHarness harness = SettingsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          sessions: <Map<String, Object?>>[
            settingsSessionJson(id: 'ses_other', deviceLabel: 'Maya Pixel'),
          ],
        );
        await _pumpScreen(tester, harness);

        harness.transport.enqueueJson(
          200,
          body: settingsSessionJson(
            id: 'ses_other',
            status: 'revoked',
            revokedAt: '2026-12-30T12:00:00.000Z',
          ),
        );
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('settings-revoke-ses_other')),
        );
        await _settle(tester);
        expect(
          harness.controller.sessions.single.status,
          AccountSessionStatus.revoked,
        );

        harness.transport.enqueueJson(500, body: errorJson());
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('settings-mfa-switch')),
        );
        await _settle(tester);
        expect(
          find.text("We couldn't update multi-factor authentication"),
          findsOneWidget,
        );
        expect(harness.controller.isMfaEnabled, isFalse);

        await _tap(tester, _secondaryButton('Update password'));
        await _settle(tester);
        expect(find.text('Enter a new password.'), findsWidgets);

        await tester.enterText(
          find.byKey(const ValueKey<String>('settings-new-credential-field')),
          'new-secret',
        );
        harness.transport.enqueueJson(400, body: errorJson());
        await _tap(tester, _secondaryButton('Update password'));
        await _settle(tester);
        expect(find.text("We couldn't update your password"), findsOneWidget);

        harness.transport.enqueueJson(
          200,
          body: settingsAccountJson(
            credentialUpdatedAt: '2026-12-30T11:00:00.000Z',
          ),
        );
        await _tap(tester, find.text('Retry').last);
        await _settle(tester);
        expect(harness.controller.newCredentialDraft, isEmpty);
        expect(find.textContaining('Last changed'), findsOneWidget);
      },
    );

    testWidgets(
      'legal documents open the legal overlay and accept the updated version; '
      'privacy empty state requests export and completed export downloads',
      (WidgetTester tester) async {
        final SettingsTestHarness harness = SettingsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          legalStatuses: <Map<String, Object?>>[
            settingsLegalStatusJson(
              documentType: 'terms',
              currentVersion: '2.0',
              acceptedVersion: '1.0',
              requiresAcceptance: true,
            ),
            settingsLegalStatusJson(documentType: 'privacy'),
            settingsLegalStatusJson(documentType: 'aiDisclosure'),
          ],
        );
        await _pumpScreen(tester, harness);

        expect(
          find.text('Updated legal documents need your acceptance'),
          findsOneWidget,
        );
        expect(find.text('Needs acceptance'), findsOneWidget);
        expect(
          find.text(
            'Accept the updated legal documents before changing account or '
            'security settings.',
          ),
          findsOneWidget,
        );
        expect(
          tester
              .widget<EnvoyPrimaryButton>(_primaryButton('Save profile'))
              .onPressed,
          isNull,
        );

        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{
            'items': <Map<String, Object?>>[
              settingsLegalDocumentJson(
                documentType: 'terms',
                version: '2.0',
                bodyText: 'Updated terms text.',
              ),
            ],
          },
        );
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('settings-legal-view-terms')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Terms of Service'), findsWidgets);
        expect(find.text('Updated terms text.'), findsOneWidget);
        await _tap(tester, find.byTooltip('Close'));
        await tester.pumpAndSettle();

        harness.shell.pendingLegal = harness.controller.pendingLegalDocuments;
        harness.transport.enqueueJson(
          201,
          body: settingsLegalAcceptanceJson(
            id: 'la_terms_2',
            documentType: 'terms',
            documentVersion: '2.0',
          ),
        );
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('settings-legal-accept-terms')),
        );
        await _settle(tester);
        expect(harness.controller.legalReacceptanceRequired, isFalse);
        expect(harness.shell.refreshCalls, 1);

        harness.transport.enqueueJson(
          201,
          body: settingsPrivacyRequestJson(
            id: 'pr_export',
            requestType: 'export',
          ),
        );
        await _tap(tester, _primaryButton('Request data export'));
        await _settle(tester);
        expect(
          find.byKey(
            const ValueKey<String>('settings-privacy-request-pr_export'),
          ),
          findsOneWidget,
        );
        expect(find.text('Data export'), findsOneWidget);
        expect(find.text('No privacy requests yet'), findsNothing);

        final SettingsTestHarness downloadHarness = SettingsTestHarness(
          exportFileGateway: FakeExportFileGateway(),
        );
        addTearDown(downloadHarness.dispose);
        await downloadHarness.loadInitial(
          privacyRequests: <Map<String, Object?>>[
            settingsPrivacyRequestJson(
              id: 'pr_done',
              requestType: 'export',
              status: 'completed',
              completedAt: '2026-12-30T10:00:00.000Z',
            ),
          ],
        );
        await _pumpScreen(tester, downloadHarness);
        downloadHarness.transport.enqueue(
          settingsExportResponse('pr_done', settingsPrivacyExportJson()),
        );
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('settings-download-pr_done')),
        );
        await _settle(tester);
        expect(downloadHarness.exportGateway.deliveries, hasLength(1));
        expect(
          downloadHarness.exportGateway.deliveries.single.privacyRequestId,
          'pr_done',
        );
      },
    );

    testWidgets(
      'lifecycle: sign-out returns to Sign In, deactivate/delete confirm '
      'destructively, show failure retry, and disable confirmations offline',
      (WidgetTester tester) async {
        final SettingsTestHarness harness = SettingsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        harness.transport.enqueue(settingsNoContent());
        harness.transport.enqueue(settingsNoContent());
        await _tap(tester, _secondaryButton('Sign out'));
        await _settle(tester);
        expect(navigated.last, AppRoutes.signIn);
        expect(harness.auth?.signOutCount, 1);

        final SettingsTestHarness modalHarness = SettingsTestHarness();
        addTearDown(modalHarness.dispose);
        await modalHarness.loadInitial();
        await _pumpScreen(tester, modalHarness, onNavigate: navigated.add);

        await _tap(tester, _secondaryButton('Deactivate account'));
        await tester.pumpAndSettle();
        expect(find.text('Deactivate your account?'), findsOneWidget);
        expect(
          find.text(
            "Deactivate Maya's account? Your personal agent will stop all "
            "actions, and you'll be signed out.",
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            'You can reactivate the account the next time you sign in. Until '
            'then, your personal agent cannot act.',
          ),
          findsOneWidget,
        );
        await _tap(tester, find.widgetWithText(TextButton, 'Cancel'));
        await tester.pumpAndSettle();
        expect(find.text('Deactivate your account?'), findsNothing);

        await _tap(tester, _secondaryButton('Deactivate account'));
        await tester.pumpAndSettle();
        modalHarness.transport.enqueueJson(500, body: errorJson());
        await _tap(
          tester,
          find.widgetWithText(EnvoyDestructiveButton, 'Deactivate account'),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            "We couldn't deactivate your account. It is still active. Try again.",
          ),
          findsOneWidget,
        );
        expect(modalHarness.controller.account?.status, AccountStatus.active);

        modalHarness.transport.enqueueJson(
          200,
          body: settingsAccountJson(status: 'deactivated'),
        );
        await _tap(tester, find.widgetWithText(TextButton, 'Retry'));
        await tester.pumpAndSettle();
        expect(find.text('Deactivate your account?'), findsNothing);
        expect(navigated.last, AppRoutes.signIn);

        final SettingsTestHarness offlineHarness = SettingsTestHarness();
        addTearDown(offlineHarness.dispose);
        await offlineHarness.loadInitial();
        await _pumpScreen(tester, offlineHarness, onNavigate: navigated.add);
        offlineHarness.connectivity.setStatus(ConnectionStatus.offline);
        await _settle(tester);
        await _tap(tester, _secondaryButton('Deactivate account'));
        await tester.pumpAndSettle();
        expect(find.text('Deactivate your account?'), findsOneWidget);
        expect(
          find.text('Reconnect to confirm this account change.'),
          findsOneWidget,
        );
        expect(
          tester
              .widget<EnvoyDestructiveButton>(
                find.widgetWithText(
                  EnvoyDestructiveButton,
                  'Deactivate account',
                ),
              )
              .onPressed,
          isNull,
        );
        await _tap(tester, find.widgetWithText(TextButton, 'Cancel'));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'loading, screen error with retry, and offline without cache render '
      'designed states',
      (WidgetTester tester) async {
        final SettingsTestHarness loadingHarness = SettingsTestHarness();
        addTearDown(loadingHarness.dispose);
        final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
        loadingHarness.transport.handler = (CoreHttpRequest request, int _) =>
            gate.future;
        await _pumpScreen(tester, loadingHarness, settle: false);
        await tester.pump();
        expect(find.text('Loading your settings…'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsWidgets);
        expect(find.text('Account details'), findsNothing);
        gate.complete(settingsJsonResponse(200, settingsAccountJson()));
        await tester.pumpAndSettle();
        expect(find.text('Account details'), findsOneWidget);

        final SettingsTestHarness errorHarness = SettingsTestHarness();
        addTearDown(errorHarness.dispose);
        for (var i = 0; i < 4; i++) {
          errorHarness.transport.enqueueJson(500, body: errorJson());
        }
        await errorHarness.controller.initialize();
        expect(errorHarness.controller.loadIssue, isNotNull);
        await _pumpScreen(tester, errorHarness);
        expect(find.text("We couldn't load your settings"), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);
        errorHarness.transport.enqueueJson(200, body: settingsAccountJson());
        errorHarness.transport.enqueueJson(
          200,
          body: <String, Object?>{'items': <Object?>[]},
        );
        errorHarness.transport.enqueueJson(
          200,
          body: <String, Object?>{'items': settingsCurrentLegalStatuses()},
        );
        errorHarness.transport.enqueueJson(
          200,
          body: <String, Object?>{'items': <Object?>[]},
        );
        await _tap(tester, find.text('Retry'));
        await _settle(tester);
        expect(find.text('Account details'), findsOneWidget);

        final SettingsTestHarness offlineHarness = SettingsTestHarness(
          connection: ConnectionStatus.offline,
        );
        addTearDown(offlineHarness.dispose);
        await offlineHarness.controller.initialize();
        await _pumpScreen(tester, offlineHarness);
        expect(find.text("You're offline"), findsWidgets);
        expect(find.text('Reconnect to load your settings.'), findsWidgets);
        expect(find.text('Account details'), findsNothing);
      },
    );
  });
}
