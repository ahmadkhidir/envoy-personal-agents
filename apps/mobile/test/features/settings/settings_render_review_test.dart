import 'dart:async';

import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/settings/settings.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/fake_core_transport.dart';
import 'settings_test_harness.dart';

const List<Size> _targets = <Size>[Size(320, 640), Size(430, 932)];
const List<ThemeMode> _modes = <ThemeMode>[ThemeMode.light, ThemeMode.dark];
const List<double> _scales = <double>[1.0, 2.0];

Future<SettingsTestHarness> _buildState(String state) async {
  switch (state) {
    case 'loading':
      final SettingsTestHarness harness = SettingsTestHarness();
      harness.transport.handler = (CoreHttpRequest request, int _) =>
          Completer<CoreHttpResponse>().future;
      return harness;
    case 'error':
      final SettingsTestHarness harness = SettingsTestHarness();
      for (var i = 0; i < 4; i++) {
        harness.transport.enqueueJson(500, body: errorJson());
      }
      await harness.controller.initialize();
      return harness;
    case 'offlineCached':
      final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
      final SettingsTestHarness online = SettingsTestHarness(cacheStore: store);
      await online.loadInitial(
        sessions: <Map<String, Object?>>[
          settingsSessionJson(id: 'ses_other'),
        ],
        legalStatuses: settingsCurrentLegalStatuses(),
      );
      await online.dispose();
      final SettingsTestHarness harness = SettingsTestHarness(
        connection: ConnectionStatus.offline,
        cacheStore: store,
      );
      await harness.controller.initialize();
      return harness;
    case 'offlineNoCache':
      final SettingsTestHarness harness = SettingsTestHarness(
        connection: ConnectionStatus.offline,
      );
      await harness.controller.initialize();
      return harness;
    case 'loaded':
      final SettingsTestHarness harness = SettingsTestHarness();
      await harness.loadInitial(
        account: settingsAccountJson(
          mfaEnabled: true,
          credentialUpdatedAt: '2026-12-29T12:00:00.000Z',
        ),
        sessions: <Map<String, Object?>>[
          settingsSessionJson(id: 'ses_other'),
        ],
        legalStatuses: settingsCurrentLegalStatuses(),
      );
      return harness;
    case 'profileError':
      final SettingsTestHarness harness = SettingsTestHarness();
      await harness.loadInitial(legalStatuses: settingsCurrentLegalStatuses());
      harness.controller.setDisplayNameDraft('');
      await harness.controller.saveProfile();
      return harness;
    case 'emailError':
      final SettingsTestHarness harness = SettingsTestHarness();
      await harness.loadInitial(legalStatuses: settingsCurrentLegalStatuses());
      harness.controller.setNewEmailDraft('not-an-email');
      await harness.controller.startEmailChange();
      return harness;
    case 'pendingEmail':
      final SettingsTestHarness harness = SettingsTestHarness();
      await harness.loadInitial(
        account: settingsAccountJson(pendingEmail: 'new@example.com'),
        legalStatuses: settingsCurrentLegalStatuses(),
      );
      return harness;
    case 'resendError':
      final SettingsTestHarness harness = SettingsTestHarness();
      await harness.loadInitial(
        account: settingsAccountJson(pendingEmail: 'new@example.com'),
        legalStatuses: settingsCurrentLegalStatuses(),
      );
      harness.transport.enqueueJson(500, body: errorJson());
      await harness.controller.resendPendingEmail();
      return harness;
    case 'cancelError':
      final SettingsTestHarness harness = SettingsTestHarness();
      await harness.loadInitial(
        account: settingsAccountJson(pendingEmail: 'new@example.com'),
        legalStatuses: settingsCurrentLegalStatuses(),
      );
      harness.transport.enqueueJson(500, body: errorJson());
      await harness.controller.cancelPendingEmail();
      return harness;
    case 'codeError':
      final SettingsTestHarness harness = SettingsTestHarness();
      await harness.loadInitial(
        account: settingsAccountJson(pendingEmail: 'new@example.com'),
        legalStatuses: settingsCurrentLegalStatuses(),
      );
      harness.controller.setVerificationCodeDraft('123456');
      harness.transport.enqueueJson(409, body: errorJson());
      await harness.controller.verifyPendingEmail();
      return harness;
    case 'mfaError':
      final SettingsTestHarness harness = SettingsTestHarness();
      await harness.loadInitial(legalStatuses: settingsCurrentLegalStatuses());
      harness.transport.enqueueJson(500, body: errorJson());
      await harness.controller.setMfaEnabled(true);
      return harness;
    case 'credentialError':
      final SettingsTestHarness harness = SettingsTestHarness();
      await harness.loadInitial(legalStatuses: settingsCurrentLegalStatuses());
      harness.controller.setNewCredentialDraft('new-secret');
      harness.transport.enqueueJson(400, body: errorJson());
      await harness.controller.changeCredential();
      return harness;
    case 'sessionsEmpty':
      final SettingsTestHarness harness = SettingsTestHarness();
      await harness.loadInitial(legalStatuses: settingsCurrentLegalStatuses());
      return harness;
    case 'sessionsError':
      final SettingsTestHarness harness = SettingsTestHarness();
      harness.transport.enqueueJson(200, body: settingsAccountJson());
      harness.transport.enqueueJson(500, body: errorJson());
      harness.transport.enqueueJson(
        200,
        body: <String, Object?>{'items': settingsCurrentLegalStatuses()},
      );
      harness.transport.enqueueJson(
        200,
        body: <String, Object?>{'items': <Object?>[]},
      );
      await harness.controller.initialize();
      return harness;
    case 'revokeError':
      final SettingsTestHarness harness = SettingsTestHarness();
      await harness.loadInitial(
        legalStatuses: settingsCurrentLegalStatuses(),
        sessions: <Map<String, Object?>>[
          settingsSessionJson(id: 'ses_other'),
        ],
      );
      harness.transport.enqueueJson(500, body: errorJson());
      await harness.controller.revokeSession('ses_other');
      return harness;
    case 'legalPending':
      final SettingsTestHarness harness = SettingsTestHarness();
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
      return harness;
    case 'acceptError':
      final SettingsTestHarness harness = SettingsTestHarness();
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
      harness.transport.enqueueJson(500, body: errorJson());
      await harness.controller.acceptLegalDocument(LegalDocumentType.terms);
      return harness;
    case 'privacyEmpty':
      final SettingsTestHarness harness = SettingsTestHarness();
      await harness.loadInitial(legalStatuses: settingsCurrentLegalStatuses());
      return harness;
    case 'downloadError':
      final SettingsTestHarness harness = SettingsTestHarness();
      await harness.loadInitial(
        legalStatuses: settingsCurrentLegalStatuses(),
        privacyRequests: <Map<String, Object?>>[
          settingsPrivacyRequestJson(
            id: 'pr_done',
            requestType: 'export',
            status: 'completed',
            completedAt: '2026-12-30T10:00:00.000Z',
          ),
        ],
      );
      harness.transport.enqueueJson(409, body: errorJson());
      await harness.controller.downloadExport('pr_done');
      return harness;
    case 'savingProfile':
      final SettingsTestHarness harness = SettingsTestHarness();
      await harness.loadInitial(legalStatuses: settingsCurrentLegalStatuses());
      harness.controller.setDisplayNameDraft('Maya Updated');
      harness.transport.handler = (CoreHttpRequest request, int _) =>
          Completer<CoreHttpResponse>().future;
      unawaited(harness.controller.saveProfile());
      return harness;
    default:
      throw ArgumentError.value(state, 'state', 'Unknown render state.');
  }
}

String _expectedTextFor(String state) {
  return switch (state) {
    'loading' => 'Loading your settings…',
    'error' => "We couldn't load your settings",
    'offlineCached' => 'Showing the settings saved on this device. Reconnect to change your account.',
    'offlineNoCache' => 'Reconnect to load your settings.',
    'loaded' => 'Account details',
    'profileError' => "We couldn't save your profile",
    'emailError' => "We couldn't start the email change",
    'pendingEmail' => 'Verify your new email',
    'resendError' => "We couldn't resend the code",
    'cancelError' => "We couldn't cancel the email change",
    'codeError' => "That code didn't work",
    'mfaError' => "We couldn't update multi-factor authentication",
    'credentialError' => "We couldn't update your sign-in credential",
    'sessionsEmpty' => 'Your active signed-in sessions will appear here.',
    'sessionsError' => "We couldn't load active sessions",
    'revokeError' => "We couldn't revoke that session",
    'legalPending' => 'Updated legal documents need your acceptance',
    'acceptError' => "We couldn't save your acceptance",
    'privacyEmpty' => 'No privacy requests yet',
    'downloadError' => "We couldn't download that export",
    'savingProfile' => 'Saving profile…',
    _ => 'Settings',
  };
}

void main() {
  testWidgets(
    'every declared Screen 13 state renders at 320 and 430 px portrait, light '
    'and dark, with enlarged text without overflow',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const List<String> states = <String>[
        'loading',
        'error',
        'offlineCached',
        'offlineNoCache',
        'loaded',
        'profileError',
        'emailError',
        'pendingEmail',
        'resendError',
        'cancelError',
        'codeError',
        'mfaError',
        'credentialError',
        'sessionsEmpty',
        'sessionsError',
        'revokeError',
        'legalPending',
        'acceptError',
        'privacyEmpty',
        'downloadError',
        'savingProfile',
      ];
      for (final String state in states) {
        final SettingsTestHarness harness = await _buildState(state);
        for (final Size size in _targets) {
          for (final ThemeMode mode in _modes) {
            for (final double scale in _scales) {
              final String reason =
                  '$state @ ${size.width.toInt()}px ${mode.name} x$scale';
              await pumpSettingsSurface(
                tester,
                wrapSettingsWidget(
                  harness,
                  SettingsScreen(
                    key: ValueKey<String>(
                      'settings-$state-${size.width}-${mode.name}-$scale',
                    ),
                    controller: harness.controller,
                    exportFileGateway: harness.exportGateway,
                    notificationSettingsGateway: harness.notificationSettings,
                    onNavigate: (String _) {},
                  ),
                  themeMode: mode,
                  textScale: scale,
                  disableAnimations: true,
                ),
                size: size,
              );
              expect(tester.takeException(), isNull, reason: reason);
              expect(
                find.text(_expectedTextFor(state)),
                findsWidgets,
                reason: reason,
              );
              expect(find.text('Settings'), findsWidgets, reason: reason);
            }
          }
        }
        await harness.dispose();
      }
    },
  );

  testWidgets(
    'deactivate and delete confirmation error/offline states render at 320 and '
    '430 px portrait, light and dark, with enlarged text',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const List<String> states = <String>[
        'deactivateOffline',
        'deactivateError',
        'deleteOffline',
        'deleteError',
      ];
      for (final String state in states) {
        for (final Size size in _targets) {
          for (final ThemeMode mode in _modes) {
            final String reason =
                '$state @ ${size.width.toInt()}px ${mode.name} x2.0';
            final SettingsTestHarness harness = SettingsTestHarness();
            await harness.loadInitial(
              legalStatuses: settingsCurrentLegalStatuses(),
            );
            await pumpSettingsSurface(
              tester,
              wrapSettingsWidget(
                harness,
                SettingsScreen(
                  key: ValueKey<String>(
                    'settings-$state-${size.width}-${mode.name}',
                  ),
                  controller: harness.controller,
                  exportFileGateway: harness.exportGateway,
                  notificationSettingsGateway: harness.notificationSettings,
                  onNavigate: (String _) {},
                ),
                themeMode: mode,
                textScale: 2.0,
                disableAnimations: true,
              ),
              size: size,
            );
            if (state.endsWith('Offline')) {
              harness.connectivity.setStatus(ConnectionStatus.offline);
              await tester.pump();
              await tester.pump(const Duration(milliseconds: 300));
            }
            final bool delete = state.startsWith('delete');
            final Finder opener = find.byKey(
              ValueKey<String>(
                delete ? 'settings-delete' : 'settings-deactivate',
              ),
            );
            FocusManager.instance.primaryFocus?.unfocus();
            await tester.pump();
            await tester.ensureVisible(opener);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 600));
            await tester.tap(opener);
            await tester.pumpAndSettle();
            if (state.endsWith('Error')) {
              harness.transport.enqueueJson(500, body: errorJson());
              final Finder confirm = find.descendant(
                of: find.byType(AlertDialog),
                matching: find.byType(EnvoyDestructiveButton),
              );
              await tester.tap(confirm);
              await tester.pumpAndSettle();
              expect(
                find.text(
                  delete
                      ? "We couldn't delete your account. It is still active. "
                            'Try again.'
                      : "We couldn't deactivate your account. It is still "
                            'active. Try again.',
                ),
                findsOneWidget,
                reason: reason,
              );
            } else {
              expect(
                find.text('Reconnect to confirm this account change.'),
                findsOneWidget,
                reason: reason,
              );
              expect(
                tester
                    .widget<EnvoyDestructiveButton>(
                      find.descendant(
                        of: find.byType(AlertDialog),
                        matching: find.byType(EnvoyDestructiveButton),
                      ),
                    )
                    .onPressed,
                isNull,
                reason: reason,
              );
            }
            expect(tester.takeException(), isNull, reason: reason);
            final Finder cancel = find.widgetWithText(TextButton, 'Cancel');
            if (cancel.evaluate().isNotEmpty) {
              await tester.tap(cancel);
              await tester.pumpAndSettle();
            }
            await harness.dispose();
          }
        }
      }
    },
  );
}
