import 'package:envoy/app/app_launch_surface.dart';
import 'package:envoy/app/app_localizations.dart';
import 'package:envoy/app/app_route_error_view.dart';
import 'package:envoy/l10n/l10n.dart';
import 'package:envoy/theme/theme.dart';
import 'package:envoy/widgets/buttons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const List<Size> _targets = <Size>[Size(320, 640), Size(430, 932)];
const List<ThemeMode> _modes = <ThemeMode>[ThemeMode.light, ThemeMode.dark];
const List<double> _scales = <double>[1.0, 2.0];

Widget _wrap(
  Widget child, {
  required ThemeMode mode,
  required double textScale,
}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: EnvoyTheme.light(),
    darkTheme: EnvoyTheme.dark(),
    themeMode: mode,
    supportedLocales: envoySupportedLocales,
    localizationsDelegates: appLocalizationsDelegates,
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(320, 640),
        textScaler: TextScaler.linear(textScale),
        disableAnimations: true,
      ),
      child: child,
    ),
  );
}

void main() {
  testWidgets(
    'launch surface and route-error view render at 320 and 430 px portrait, '
    'light and dark, with enlarged text without overflow',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final Size size in _targets) {
        for (final ThemeMode mode in _modes) {
          for (final double scale in _scales) {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1.0;
            final String reason =
                '${size.width.toInt()}px ${mode.name} x$scale';

            await tester.pumpWidget(
              _wrap(const AppLaunchSurface(), mode: mode, textScale: scale),
            );
            await tester.pump();
            expect(tester.takeException(), isNull, reason: 'launch $reason');
            expect(
              find.byKey(const ValueKey<String>('app-launch-surface')),
              findsOneWidget,
            );
            expect(find.text('Envoy'), findsOneWidget);
            expect(find.byType(CircularProgressIndicator), findsOneWidget);

            await tester.pumpWidget(
              _wrap(
                AppRouteErrorView(onReturn: () {}),
                mode: mode,
                textScale: scale,
              ),
            );
            await tester.pump();
            expect(tester.takeException(), isNull, reason: 'error $reason');
            expect(
              find.byKey(const ValueKey<String>('app-route-error')),
              findsOneWidget,
            );
            expect(find.byType(EnvoyPrimaryButton), findsOneWidget);
            expect(find.text('Continue'), findsOneWidget);
          }
        }
      }
    },
  );
}
