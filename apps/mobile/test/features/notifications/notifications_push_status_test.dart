import 'package:envoy/core/push/push.dart';
import 'package:envoy/features/notifications/notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Notification;

import 'notifications_test_harness.dart';

const List<Size> _targets = <Size>[Size(320, 640), Size(430, 932)];
const List<ThemeMode> _modes = <ThemeMode>[ThemeMode.light, ThemeMode.dark];
const List<double> _scales = <double>[1.0, 2.0];
const List<String> _states = <String>['off', 'denied', 'active', 'error'];

Future<(NotificationsTestHarness, String)> _buildState(String state) async {
  switch (state) {
    case 'off':
      final NotificationsTestHarness harness = NotificationsTestHarness();
      await harness.loadInitial();
      return (harness, 'Off for this device');
    case 'denied':
      final NotificationsTestHarness harness = NotificationsTestHarness(
        initialPermission: PushPermissionStatus.deniedPermanently,
      );
      await harness.loadInitial();
      return (harness, 'Off in device settings');
    case 'active':
      final NotificationsTestHarness harness = NotificationsTestHarness();
      await harness.loadInitial();
      harness.transport.enqueueJson(201, body: deviceRegistrationFixture());
      await harness.controller.enablePush();
      return (harness, 'On for this device');
    case 'error':
      final NotificationsTestHarness harness = NotificationsTestHarness();
      await harness.loadInitial();
      harness.transport.enqueueJson(500, body: notificationCoreErrorBody(500));
      await harness.controller.enablePush();
      return (harness, 'Off for this device');
    default:
      throw ArgumentError.value(state, 'state', 'Unknown push state.');
  }
}

/// Maximum expected status height from the wrapped label line height at each
/// target; the old full-radius pill measured 160 px (320) and 122 px (430).
double _maxCompactStatusHeight(Size size, double scale) {
  final double lineHeight = (14 * scale * 1.35).ceilToDouble();
  const double maxLines = 3;
  return lineHeight * maxLines + 0.5;
}

void main() {
  testWidgets('Screen 12 /notifications push setup status stays compact and '
      'non-overflowing at 320 and 430 px, light and dark, with enlarged text', (
    WidgetTester tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final SemanticsHandle semantics = tester.ensureSemantics();
    for (final String state in _states) {
      final (NotificationsTestHarness harness, String statusLabel) =
          await _buildState(state);
      for (final Size size in _targets) {
        for (final ThemeMode mode in _modes) {
          for (final double scale in _scales) {
            final String reason =
                '$state @ ${size.width.toInt()}px ${mode.name} x$scale';
            await pumpNotificationsSurface(
              tester,
              wrapNotificationsWidget(
                harness,
                NotificationsScreen(
                  key: ValueKey<String>(
                    'notifications-push-$state-${size.width}-${mode.name}-$scale',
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

            final Finder card = find.byKey(
              const ValueKey<String>('notifications-push-setup'),
            );
            final Finder status = find.byKey(
              const ValueKey<String>('notifications-push-status'),
            );
            expect(card, findsOneWidget, reason: reason);
            expect(status, findsOneWidget, reason: reason);
            expect(
              find.descendant(of: status, matching: find.text(statusLabel)),
              findsOneWidget,
              reason: reason,
            );
            expect(
              find.descendant(of: status, matching: find.byType(Icon)),
              findsOneWidget,
              reason: reason,
            );
            expect(
              find.bySemanticsLabel(statusLabel),
              findsWidgets,
              reason: reason,
            );

            final Size statusSize = tester.getSize(status);
            final Size cardSize = tester.getSize(card);
            expect(
              statusSize.width,
              lessThanOrEqualTo(cardSize.width),
              reason: reason,
            );
            expect(
              statusSize.height,
              lessThanOrEqualTo(_maxCompactStatusHeight(size, scale)),
              reason: reason,
            );
            expect(
              statusSize.height,
              lessThan(cardSize.height * 0.35),
              reason: reason,
            );
          }
        }
      }
      await harness.dispose();
    }
    semantics.dispose();
  });
}
