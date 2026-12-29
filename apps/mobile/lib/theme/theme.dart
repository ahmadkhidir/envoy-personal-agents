import 'package:material_ui/material_ui.dart';

import 'colors.dart';
import 'elevation.dart';
import 'motion.dart';
import 'radii.dart';
import 'sizing.dart';
import 'spacing.dart';
import 'typography.dart';

export 'colors.dart';
export 'elevation.dart';
export 'motion.dart';
export 'radii.dart';
export 'sizing.dart';
export 'spacing.dart';
export 'typography.dart';

/// Builds the light and dark Envoy themes from the design tokens in
/// `docs/Envoy/branding.md` and exposes them as extensions on [ThemeData].
abstract final class EnvoyTheme {
  static ThemeData light() => _build(
    brightness: Brightness.light,
    colors: EnvoyColors.light,
    elevation: EnvoyElevation.light,
  );

  static ThemeData dark() => _build(
    brightness: Brightness.dark,
    colors: EnvoyColors.dark,
    elevation: EnvoyElevation.dark,
  );

  static ThemeData _build({
    required Brightness brightness,
    required EnvoyColors colors,
    required EnvoyElevation elevation,
  }) {
    const typography = EnvoyTypography.standard;
    const spacing = EnvoySpacing.standard;
    const sizing = EnvoySizing.standard;
    const radii = EnvoyRadii.standard;
    const motion = EnvoyMotion.mobile;
    final colorScheme = _colorScheme(colors, brightness);
    final textTheme = _textTheme(typography, colors);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colors.surface,
      canvasColor: colors.surface,
      cardColor: colors.surface,
      dividerColor: colors.border,
      hintColor: colors.textSecondary,
      disabledColor: colors.neutral500,
      primaryColor: colors.lagoon700,
      textTheme: textTheme,
      primaryTextTheme: textTheme.apply(
        bodyColor: colors.lagoon100,
        displayColor: colors.lagoon100,
      ),
      iconTheme: IconThemeData(color: colors.neutral700, size: sizing.iconMd),
      primaryIconTheme: IconThemeData(
        color: colors.lagoon100,
        size: sizing.iconMd,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: EnvoyPageTransitionsBuilder(),
          TargetPlatform.iOS: EnvoyPageTransitionsBuilder(),
        },
      ),
      extensions: <ThemeExtension<dynamic>>[
        colors,
        typography,
        spacing,
        sizing,
        radii,
        elevation,
        motion,
      ],
    );
  }

  static ColorScheme _colorScheme(EnvoyColors colors, Brightness brightness) {
    return ColorScheme(
      brightness: brightness,
      primary: colors.lagoon700,
      onPrimary: colors.lagoon100,
      primaryContainer: colors.lagoon100,
      onPrimaryContainer: colors.lagoon900,
      secondary: colors.lagoon300,
      onSecondary: colors.neutral900,
      secondaryContainer: colors.lagoon100,
      onSecondaryContainer: colors.lagoon900,
      tertiary: colors.success700,
      onTertiary: colors.success100,
      tertiaryContainer: colors.success100,
      onTertiaryContainer: colors.success900,
      error: colors.danger700,
      onError: colors.danger100,
      errorContainer: colors.danger100,
      onErrorContainer: colors.danger900,
      surface: colors.surface,
      onSurface: colors.textPrimary,
      onSurfaceVariant: colors.textSecondary,
      surfaceDim: colors.surface,
      surfaceBright: colors.surface,
      surfaceContainerLowest: colors.surface,
      surfaceContainerLow: colors.surface,
      surfaceContainer: colors.surface,
      surfaceContainerHigh: colors.neutral300,
      surfaceContainerHighest: colors.neutral300,
      outline: colors.border,
      outlineVariant: colors.border,
      shadow: colors.neutral900,
      scrim: colors.neutral900,
      inverseSurface: colors.neutral900,
      onInverseSurface: colors.neutral100,
      inversePrimary: colors.lagoon300,
      surfaceTint: colors.lagoon500,
    );
  }

  static TextTheme _textTheme(EnvoyTypography typography, EnvoyColors colors) {
    TextStyle primary(TextStyle style) =>
        style.copyWith(color: colors.textPrimary);
    TextStyle secondary(TextStyle style) =>
        style.copyWith(color: colors.textSecondary);

    return TextTheme(
      displayLarge: primary(typography.hero),
      displayMedium: primary(typography.display),
      displaySmall: primary(typography.title),
      headlineLarge: primary(typography.title),
      headlineMedium: primary(typography.heading),
      headlineSmall: primary(typography.heading),
      titleLarge: primary(typography.heading),
      titleMedium: primary(typography.body),
      titleSmall: primary(typography.label),
      bodyLarge: primary(typography.bodyLarge),
      bodyMedium: primary(typography.body),
      bodySmall: secondary(typography.caption),
      labelLarge: primary(typography.label),
      labelMedium: primary(typography.label),
      labelSmall: secondary(typography.caption),
    );
  }
}

/// Read design tokens from the nearest [Theme].
extension EnvoyThemeContext on BuildContext {
  EnvoyColors get colors => Theme.of(this).extension<EnvoyColors>()!;

  EnvoyTypography get typography =>
      Theme.of(this).extension<EnvoyTypography>()!;

  EnvoySpacing get spacing => Theme.of(this).extension<EnvoySpacing>()!;

  EnvoySizing get sizing => Theme.of(this).extension<EnvoySizing>()!;

  EnvoyRadii get radii => Theme.of(this).extension<EnvoyRadii>()!;

  EnvoyElevation get elevation => Theme.of(this).extension<EnvoyElevation>()!;

  /// Motion tokens with the platform reduced-motion preference applied.
  EnvoyMotion get motion {
    final tokens = Theme.of(this).extension<EnvoyMotion>()!;
    return tokens.resolve(reduceMotion: MediaQuery.disableAnimationsOf(this));
  }
}
