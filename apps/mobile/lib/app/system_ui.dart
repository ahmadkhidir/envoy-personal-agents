import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Applies the structural status-bar and system-navigation-bar theme roles.
class EnvoySystemUi extends StatelessWidget {
  const EnvoySystemUi({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final brightness = Theme.of(context).brightness;
    final iconBrightness = brightness == Brightness.dark
        ? Brightness.light
        : Brightness.dark;
    final overlayStyle = SystemUiOverlayStyle(
      statusBarColor: colors.statusBar,
      statusBarIconBrightness: iconBrightness,
      statusBarBrightness: brightness,
      systemNavigationBarColor: colors.systemNavBar,
      systemNavigationBarIconBrightness: iconBrightness,
      systemNavigationBarDividerColor: colors.border,
      systemNavigationBarContrastEnforced: false,
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: child,
    );
  }
}
