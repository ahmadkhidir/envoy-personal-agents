import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';
import '../widgets/envoy_brand_mark.dart';

/// Root bootstrap surface shown before a product route is available.
///
/// It carries only the brand mark and product name, using theme tokens so the
/// surface follows light, dark, and dynamic-type settings.
class AppLaunchSurface extends StatelessWidget {
  const AppLaunchSurface({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final typography = context.typography;

    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: spacing.space5,
              vertical: spacing.space5,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                EnvoyBrandMark(size: sizing.iconLg * 3),
                SizedBox(height: spacing.space4),
                Semantics(
                  header: true,
                  child: Text(
                    'Envoy',
                    textAlign: TextAlign.center,
                    style: typography.display.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
