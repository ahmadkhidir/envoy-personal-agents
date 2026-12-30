import 'dart:async';

import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/auth/sign_in/sign_in.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'sign_in_test_harness.dart';

const List<Size> _targets = <Size>[Size(320, 640), Size(430, 932)];
const List<ThemeMode> _modes = <ThemeMode>[ThemeMode.light, ThemeMode.dark];
const List<double> _scales = <double>[1.0, 2.0];

Future<SignInTestHarness> _buildState(String state) async {
  if (state == 'offline') {
    return SignInTestHarness(connection: ConnectionStatus.offline);
  }
  final SignInTestHarness harness = SignInTestHarness();
  switch (state) {
    case 'credentials':
      break;
    case 'loading':
      final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
      harness.transport.handler = (CoreHttpRequest request, int index) =>
          gate.future;
      unawaited(
        harness.controller.submitCredentials(
          email: 'maya@example.com',
          password: 'correct horse battery staple',
        ),
      );
      break;
    case 'error':
      harness.transport.enqueueJson(500, body: coreErrorBody(500));
      await harness.controller.submitCredentials(
        email: 'maya@example.com',
        password: 'correct horse battery staple',
      );
      break;
    case 'reauth':
      break;
    case 'mfa':
      harness.transport.enqueueJson(
        200,
        body: mfaRequiredBody(challengeId: 'mfa_1'),
      );
      await harness.controller.submitCredentials(
        email: 'maya@example.com',
        password: 'correct horse battery staple',
      );
      break;
    case 'mfaError':
      harness.transport.enqueueJson(200, body: mfaRequiredBody());
      await harness.controller.submitCredentials(
        email: 'maya@example.com',
        password: 'correct horse battery staple',
      );
      harness.transport.enqueueJson(401, body: coreErrorBody(401));
      await harness.controller.verifyMfaCode('000000');
      break;
    case 'legalPending':
      harness.transport.enqueueJson(
        200,
        body: legalReacceptanceBody(
          token: 're_1',
          documents: <Map<String, Object?>>[
            legalDocumentBody(documentType: 'terms', version: '2.0'),
            legalDocumentBody(documentType: 'privacy', version: '2.0'),
          ],
        ),
      );
      await harness.controller.submitCredentials(
        email: 'maya@example.com',
        password: 'correct horse battery staple',
      );
      break;
    case 'legalError':
      harness.transport.enqueueJson(
        200,
        body: legalReacceptanceBody(
          token: 're_1',
          documents: <Map<String, Object?>>[
            legalDocumentBody(documentType: 'terms', version: '2.0'),
          ],
        ),
      );
      await harness.controller.submitCredentials(
        email: 'maya@example.com',
        password: 'correct horse battery staple',
      );
      harness.transport.enqueueJson(500, body: coreErrorBody(500));
      await harness.controller.acceptLegalDocument(
        harness.controller.pendingLegalDocuments.single,
      );
      break;
    case 'reactivation':
      harness.transport.enqueueJson(
        200,
        body: reactivationRequiredBody(token: 'reactivate_1'),
      );
      await harness.controller.submitCredentials(
        email: 'maya@example.com',
        password: 'correct horse battery staple',
      );
      break;
    case 'reactivationError':
      harness.transport.enqueueJson(
        200,
        body: reactivationRequiredBody(token: 'reactivate_1'),
      );
      await harness.controller.submitCredentials(
        email: 'maya@example.com',
        password: 'correct horse battery staple',
      );
      harness.transport.enqueueJson(500, body: coreErrorBody(500));
      await harness.controller.reactivateAccount();
      break;
    case 'provisioningError':
      harness.transport.handler = (CoreHttpRequest request, int index) async {
        if (request.uri.path.endsWith('/auth/sign-in')) {
          return jsonResponse(200, signedInBody(includeAgent: false));
        }
        if (request.uri.path.endsWith('/account/personal-agent') &&
            request.method == CoreHttpMethod.get) {
          return coreError(404, code: 'personalAgentNotFound');
        }
        if (request.uri.path.endsWith('/account/personal-agent') &&
            request.method == CoreHttpMethod.post) {
          return coreError(500);
        }
        return coreError(404);
      };
      await harness.controller.submitCredentials(
        email: 'maya@example.com',
        password: 'correct horse battery staple',
      );
      break;
    case 'provisioningReady':
      harness.transport.enqueueJson(200, body: signedInBody());
      await harness.controller.submitCredentials(
        email: 'maya@example.com',
        password: 'correct horse battery staple',
      );
      break;
    default:
      throw ArgumentError.value(state, 'state', 'Unknown render state.');
  }
  return harness;
}

String _expectedTextFor(String state) {
  return switch (state) {
    'credentials' => 'Continue',
    'loading' => 'Signing you in…',
    'error' => 'Retry',
    'offline' => "You're offline",
    'reauth' => 'Sign in to open Settings.',
    'mfa' => 'Verify code',
    'mfaError' => 'Retry',
    'legalPending' => 'Accept',
    'legalError' => 'Retry',
    'reactivation' => 'Reactivate account',
    'reactivationError' => 'Retry',
    'provisioningError' => 'Retry',
    'provisioningReady' => 'Ready',
    _ => 'Continue',
  };
}

void main() {
  testWidgets(
    'every declared Screen 1 state renders at 320 and 430 px portrait, light '
    'and dark, with enlarged text without overflow',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const List<String> states = <String>[
        'credentials',
        'loading',
        'error',
        'offline',
        'reauth',
        'mfa',
        'mfaError',
        'legalPending',
        'legalError',
        'reactivation',
        'reactivationError',
        'provisioningError',
        'provisioningReady',
      ];
      for (final String state in states) {
        final SignInTestHarness harness = await _buildState(state);
        for (final Size size in _targets) {
          for (final ThemeMode mode in _modes) {
            for (final double scale in _scales) {
              final String reason =
                  '$state @ ${size.width.toInt()}px ${mode.name} x$scale';
              await pumpSignInSurface(
                tester,
                wrapSignInWidget(
                  harness,
                  SignInScreen(
                    key: ValueKey<String>('sign-in-$state'),
                    controller: harness.controller,
                    onNavigate: (String _) {},
                    destinationRoute: state == 'reauth'
                        ? AppRoutes.settings
                        : null,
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
        final SignInTestHarness harness = SignInTestHarness();
        final LegalDocument cached = LegalDocument.fromJson(
          legalDocumentBody(documentType: 'terms', version: '2.0'),
        );
        final Completer<List<LegalDocument>> gate =
            Completer<List<LegalDocument>>();
        final EnvoyLegalDocumentOverlay overlay = EnvoyLegalDocumentOverlay(
          key: ValueKey<String>('legal-overlay-$state'),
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
                    correlationId: 'corr-render-overlay',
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
              await pumpSignInSurface(
                tester,
                wrapSignInWidget(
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
