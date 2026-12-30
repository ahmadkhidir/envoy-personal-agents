import 'dart:async';

import 'package:envoy/core/auth/auth.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/auth/recover_access/recover_access.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'recover_access_test_harness.dart';

const List<Size> _targets = <Size>[Size(320, 640), Size(430, 932)];
const List<ThemeMode> _modes = <ThemeMode>[ThemeMode.light, ThemeMode.dark];
const List<double> _scales = <double>[1.0, 2.0];

Future<RecoverAccessTestHarness> _buildState(String state) async {
  if (state == 'offline') {
    return RecoverAccessTestHarness(connection: ConnectionStatus.offline);
  }
  final RecoverAccessTestHarness harness = RecoverAccessTestHarness(
    resendCooldownSeconds: state == 'throttled' || state == 'resendThrottled'
        ? 30
        : 0,
  );
  switch (state) {
    case 'form':
      break;
    case 'loading':
      final Completer<void> gate = Completer<void>();
      harness.auth.resetGate = gate;
      unawaited(harness.controller.sendRecoveryEmail('maya@example.com'));
      break;
    case 'error':
    case 'sendError':
      harness.auth.passwordResetError = AuthGatewayException(
        AuthGatewayErrorCode.network,
      );
      await harness.controller.sendRecoveryEmail('maya@example.com');
      break;
    case 'throttled':
      harness.auth.passwordResetError = AuthGatewayException(
        AuthGatewayErrorCode.tooManyRequests,
        retryAfterSeconds: 30,
      );
      await harness.controller.sendRecoveryEmail('maya@example.com');
      break;
    case 'sent':
      await harness.controller.sendRecoveryEmail('maya@example.com');
      break;
    case 'resendError':
      await harness.controller.sendRecoveryEmail('maya@example.com');
      harness.auth.passwordResetError = AuthGatewayException(
        AuthGatewayErrorCode.network,
      );
      await harness.controller.resendRecoveryEmail();
      break;
    case 'resendThrottled':
      await harness.controller.sendRecoveryEmail('maya@example.com');
      harness.auth.passwordResetError = AuthGatewayException(
        AuthGatewayErrorCode.tooManyRequests,
        retryAfterSeconds: 30,
      );
      await harness.controller.resendRecoveryEmail();
      break;
    case 'completionError':
      await harness.controller.sendRecoveryEmail('maya@example.com');
      harness.transport.enqueueJson(500, body: coreErrorBody(500));
      await harness.controller.completeRecovery();
      break;
    default:
      throw ArgumentError.value(state, 'state', 'Unknown render state.');
  }
  return harness;
}

String _expectedTextFor(String state) {
  return switch (state) {
    'form' => 'Reset your password',
    'loading' => 'Sending recovery email…',
    'error' || 'sendError' => "We couldn't send the recovery email",
    'offline' => "You're offline",
    'sent' => 'Check your email',
    'throttled' => 'Try again in 30 seconds.',
    'resendError' => "We couldn't resend the recovery email",
    'resendThrottled' => 'You can resend in 30 seconds.',
    'completionError' => "We couldn't complete recovery",
    _ => 'Reset your password',
  };
}

bool _isFormState(String state) {
  return state == 'form' ||
      state == 'loading' ||
      state == 'error' ||
      state == 'sendError' ||
      state == 'offline' ||
      state == 'throttled';
}

void main() {
  testWidgets(
    'every declared Screen 17 state renders at 320 and 430 px portrait, light '
    'and dark, with enlarged text without overflow',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const List<String> states = <String>[
        'form',
        'loading',
        'error',
        'offline',
        'sent',
        'sendError',
        'throttled',
        'resendError',
        'resendThrottled',
        'completionError',
      ];
      for (final String state in states) {
        final RecoverAccessTestHarness harness = await _buildState(state);
        for (final Size size in _targets) {
          for (final ThemeMode mode in _modes) {
            for (final double scale in _scales) {
              final String reason =
                  '$state @ ${size.width.toInt()}px ${mode.name} x$scale';
              await pumpRecoverAccessSurface(
                tester,
                wrapRecoverAccessWidget(
                  harness,
                  RecoverAccessScreen(
                    key: ValueKey<String>(
                      'recover-access-$state-${size.width}-${mode.name}-$scale',
                    ),
                    controller: harness.controller,
                    onNavigate: (String _) {},
                  ),
                  themeMode: mode,
                  textScale: scale,
                  disableAnimations: true,
                ),
                size: size,
              );
              expect(tester.takeException(), isNull, reason: reason);
              final Finder expectedFinder = switch (state) {
                'throttled' => find.textContaining('Try again in '),
                'resendThrottled' => find.textContaining('You can resend in '),
                _ => find.text(_expectedTextFor(state)),
              };
              expect(expectedFinder, findsWidgets, reason: reason);
              expect(
                find.byType(EnvoyPasswordField),
                findsNothing,
                reason: reason,
              );
              expect(
                find.byType(EnvoyVerificationCodeField),
                findsNothing,
                reason: reason,
              );
              expect(
                find.byType(TextField),
                _isFormState(state) ? findsOneWidget : findsNothing,
                reason: reason,
              );
              if (state == 'offline') {
                final TextButton backButton = tester.widget<TextButton>(
                  find.widgetWithText(TextButton, 'Back to Sign In'),
                );
                expect(
                  backButton.onPressed,
                  isNotNull,
                  reason: 'sign-in navigation stays available offline: $reason',
                );
              }
            }
          }
        }
        await harness.dispose();
      }
    },
  );
}
