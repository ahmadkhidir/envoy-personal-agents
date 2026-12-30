import 'dart:async';

import 'package:envoy/core/auth/auth.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/auth/sign_up/sign_up.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/fake_core_transport.dart';
import 'sign_up_test_harness.dart';

const List<Size> _targets = <Size>[Size(320, 640), Size(430, 932)];
const List<ThemeMode> _modes = <ThemeMode>[ThemeMode.light, ThemeMode.dark];
const List<double> _scales = <double>[1.0, 2.0];

Future<void> _loadLegalDocs(SignUpTestHarness harness) async {
  harness.transport.enqueueJson(200, body: signUpLegalDocumentsBody());
  await harness.controller.loadLegalDocuments();
}

Future<void> _readyForm(SignUpTestHarness harness) async {
  await _loadLegalDocs(harness);
  harness.controller.setAgeChoice(true);
  for (final LegalDocumentType type in LegalDocumentType.values) {
    harness.controller.setLegalAccepted(type, true);
  }
}

Future<void> _verifiedForm(SignUpTestHarness harness) async {
  await _readyForm(harness);
  await harness.controller.submit(signUpValues());
  harness.auth.markEmailVerified();
}

Future<SignUpTestHarness> _buildState(WidgetTester tester, String state) async {
  if (state == 'offline') {
    return SignUpTestHarness(connection: ConnectionStatus.offline);
  }
  final SignUpTestHarness harness = SignUpTestHarness(
    resendCooldownSeconds: state == 'resendThrottled' ? 30 : 0,
  );
  switch (state) {
    case 'form':
      await _loadLegalDocs(harness);
      break;
    case 'validation':
      await _loadLegalDocs(harness);
      await harness.controller.submit(
        const SignUpFormValues(
          email: '',
          credential: '',
          displayName: '',
          locale: 'en_US',
        ),
      );
      break;
    case 'underage':
      await _readyForm(harness);
      harness.controller.setAgeChoice(false);
      break;
    case 'legalDocsError':
      harness.transport.enqueueJson(500, body: coreErrorBody(500));
      await harness.controller.loadLegalDocuments();
      break;
    case 'loading':
      await _verifiedForm(harness);
      final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
      harness.transport.handler = (CoreHttpRequest request, int index) =>
          gate.future;
      unawaited(harness.controller.submit(signUpValues()));
      break;
    case 'error':
      await _verifiedForm(harness);
      harness.transport.enqueueJson(500, body: coreErrorBody(500));
      await harness.controller.submit(signUpValues());
      break;
    case 'credentialError':
      await _readyForm(harness);
      harness.auth.signUpError = AuthGatewayException(
        AuthGatewayErrorCode.weakPassword,
      );
      await harness.controller.submit(signUpValues());
      break;
    case 'localeError':
      await _readyForm(harness);
      await harness.controller.submit(signUpValues(locale: 'en_US'));
      break;
    case 'verificationSent':
      await _readyForm(harness);
      await harness.controller.submit(signUpValues());
      break;
    case 'unverified':
      await _readyForm(harness);
      await harness.controller.submit(signUpValues());
      await harness.controller.refreshVerification();
      break;
    case 'verificationError':
      await _readyForm(harness);
      harness.auth.sendVerificationError = AuthGatewayException(
        AuthGatewayErrorCode.network,
      );
      await harness.controller.submit(signUpValues());
      break;
    case 'verificationOffline':
      await _readyForm(harness);
      harness.auth.sendVerificationError = AuthGatewayException(
        AuthGatewayErrorCode.network,
      );
      await harness.controller.submit(signUpValues());
      harness.connectivity.setStatus(ConnectionStatus.offline);
      break;
    case 'resendError':
      await _readyForm(harness);
      await harness.controller.submit(signUpValues());
      harness.auth.resendVerificationError = AuthGatewayException(
        AuthGatewayErrorCode.network,
      );
      await harness.controller.resendVerification();
      break;
    case 'resendThrottled':
      await _readyForm(harness);
      await harness.controller.submit(signUpValues());
      break;
    case 'provisioningPending':
      await _verifiedForm(harness);
      int getCalls = 0;
      harness.transport.handler = (CoreHttpRequest request, int index) async {
        if (request.uri.path.endsWith('/auth/sign-up')) {
          return jsonResponse(201, body: signUpResultBody(includeAgent: false));
        }
        if (request.uri.path.endsWith('/account/personal-agent') &&
            request.method == CoreHttpMethod.get) {
          getCalls++;
          if (getCalls == 1) {
            return coreError(404, code: 'personalAgentNotFound');
          }
          return jsonResponse(200, body: personalAgentJson());
        }
        if (request.uri.path.endsWith('/account/personal-agent') &&
            request.method == CoreHttpMethod.post) {
          return coreError(500);
        }
        return coreError(404);
      };
      await harness.controller.submit(signUpValues());
      break;
    case 'provisioningReady':
      await _verifiedForm(harness);
      harness.transport.enqueueJson(201, body: signUpResultBody());
      await harness.controller.submit(signUpValues());
      break;
    default:
      throw ArgumentError.value(state, 'state', 'Unknown render state.');
  }
  return harness;
}

String _expectedTextFor(String state) {
  return switch (state) {
    'form' => 'Create account',
    'validation' => 'Confirm that you are 18 or older.',
    'underage' => 'Envoy is only for adults',
    'offline' => "You're offline",
    'legalDocsError' => "Couldn't load the legal documents",
    'loading' => 'Creating your account and personal agent…',
    'error' => "We couldn't continue your sign-up",
    'credentialError' => 'Choose a stronger password and try again.',
    'localeError' => "That locale tag isn't valid. Use a tag like en-US.",
    'verificationSent' => 'Check your email',
    'unverified' =>
      "We haven't confirmed your email yet. Open the link, then check again.",
    'verificationError' => "We couldn't send the verification email",
    'verificationOffline' =>
      'Verification email needs a connection. Reconnect to send it.',
    'resendError' => "We couldn't resend the verification email",
    'resendThrottled' => 'You can resend in 30 seconds.',
    'provisioningPending' => 'Personal agent setup needs a retry',
    'provisioningReady' => 'Your personal agent is ready.',
    _ => 'Create account',
  };
}

void main() {
  testWidgets(
    'every declared Screen 10 state renders at 320 and 430 px portrait, light '
    'and dark, with enlarged text without overflow',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const List<String> states = <String>[
        'form',
        'validation',
        'underage',
        'offline',
        'legalDocsError',
        'loading',
        'error',
        'credentialError',
        'localeError',
        'verificationSent',
        'unverified',
        'verificationError',
        'verificationOffline',
        'resendError',
        'resendThrottled',
        'provisioningPending',
        'provisioningReady',
      ];
      for (final String state in states) {
        final SignUpTestHarness harness = await _buildState(tester, state);
        for (final Size size in _targets) {
          for (final ThemeMode mode in _modes) {
            for (final double scale in _scales) {
              final String reason =
                  '$state @ ${size.width.toInt()}px ${mode.name} x$scale';
              await pumpSignUpSurface(
                tester,
                wrapSignUpWidget(
                  harness,
                  SignUpScreen(
                    key: ValueKey<String>(
                      'sign-up-$state-${size.width}-$mode-$scale',
                    ),
                    controller: harness.controller,
                    onNavigate: (String _) {},
                    initialLocale: state == 'localeError' ? 'en_US' : 'en-US',
                  ),
                  themeMode: mode,
                  textScale: scale,
                  disableAnimations: true,
                ),
                size: size,
              );
              expect(tester.takeException(), isNull, reason: reason);
              final Finder expectedFinder = state == 'resendThrottled'
                  ? find.textContaining('You can resend in ')
                  : find.text(_expectedTextFor(state));
              expect(expectedFinder, findsWidgets, reason: reason);
              if (state == 'form') {
                expect(
                  find.text('Personal agent setup'),
                  findsNothing,
                  reason: 'provisioning status stays hidden: $reason',
                );
              }
              if (state == 'verificationSent' ||
                  state == 'unverified' ||
                  state == 'resendThrottled') {
                expect(
                  find.byType(EnvoyVerificationCodeField),
                  findsNothing,
                  reason: reason,
                );
              }
            }
          }
        }
        await harness.dispose();
      }
    },
  );

  testWidgets(
    'legal document overlay loading, error, and offline states render at 320 '
    'and 430 px portrait, light and dark, with enlarged text without overflow',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const List<String> states = <String>['loading', 'error', 'offline'];
      for (final String state in states) {
        final SignUpTestHarness harness = SignUpTestHarness();
        final LegalDocument cached = LegalDocument.fromJson(
          signUpLegalDocumentJson('terms'),
        );
        final Completer<List<LegalDocument>> gate =
            Completer<List<LegalDocument>>();
        final EnvoyLegalDocumentOverlay overlay = EnvoyLegalDocumentOverlay(
          key: ValueKey<String>('sign-up-legal-overlay-$state'),
          documentType: LegalDocumentType.terms,
          cachedDocument: cached,
          loader: ({LegalDocumentType? documentType}) {
            switch (state) {
              case 'loading':
                return gate.future;
              case 'error':
                return Future<List<LegalDocument>>.error(
                  const CoreApiException(
                    statusCode: 500,
                    error: CoreApiError(
                      code: 'serverError',
                      message: 'failure',
                    ),
                    correlationId: 'corr-sign-up-overlay',
                  ),
                );
              case 'offline':
              default:
                return Future<List<LegalDocument>>.error(
                  const CoreTransportException(message: 'offline'),
                );
            }
          },
        );
        final String expected = switch (state) {
          'loading' => 'Loading legal document…',
          'error' => "Couldn't load this legal document",
          _ => "You're offline",
        };
        for (final Size size in _targets) {
          for (final ThemeMode mode in _modes) {
            for (final double scale in _scales) {
              final String reason =
                  'legal overlay $state @ ${size.width.toInt()}px '
                  '${mode.name} x$scale';
              await pumpSignUpSurface(
                tester,
                wrapSignUpWidget(
                  harness,
                  overlay,
                  themeMode: mode,
                  textScale: scale,
                  disableAnimations: true,
                ),
                size: size,
              );
              await tester.pump(const Duration(milliseconds: 50));
              expect(tester.takeException(), isNull, reason: reason);
              expect(find.text(expected), findsWidgets, reason: reason);
            }
          }
        }
        await harness.dispose();
      }
    },
  );
}
