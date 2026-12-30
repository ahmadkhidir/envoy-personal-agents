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
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: colors.lagoon700,
        selectionColor: colors.lagoon300,
        selectionHandleColor: colors.lagoon700,
      ),
      appBarTheme: AppBarThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: colors.surface,
        foregroundColor: colors.textPrimary,
        titleTextStyle: typography.heading.copyWith(color: colors.textPrimary),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: colors.lagoon700,
          foregroundColor: colors.lagoon100,
          disabledBackgroundColor: colors.neutral300,
          disabledForegroundColor: colors.neutral500,
          minimumSize: Size(sizing.controlTouchMin, sizing.controlPrimary),
          padding: EdgeInsets.symmetric(horizontal: spacing.space5),
          textStyle: typography.label,
          shape: RoundedRectangleBorder(borderRadius: radii.md),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith<Color?>(
            (Set<WidgetState> states) => states.contains(WidgetState.disabled)
                ? colors.neutral500
                : colors.lagoon700,
          ),
          overlayColor: WidgetStateProperty.resolveWith<Color?>((
            Set<WidgetState> states,
          ) {
            if (states.contains(WidgetState.pressed)) {
              return colors.lagoon300;
            }
            if (states.contains(WidgetState.focused)) {
              return colors.lagoon300;
            }
            return null;
          }),
          side: WidgetStateProperty.resolveWith<BorderSide?>(
            (Set<WidgetState> states) => BorderSide(
              color: states.contains(WidgetState.disabled)
                  ? colors.neutral300
                  : colors.lagoon700,
            ),
          ),
          minimumSize: WidgetStatePropertyAll<Size>(
            Size(sizing.controlTouchMin, sizing.controlPrimary),
          ),
          padding: WidgetStatePropertyAll<EdgeInsetsGeometry>(
            EdgeInsets.symmetric(horizontal: spacing.space5),
          ),
          textStyle: WidgetStatePropertyAll<TextStyle>(typography.label),
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(borderRadius: radii.md),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colors.lagoon700,
          disabledForegroundColor: colors.neutral500,
          minimumSize: Size(sizing.controlTouchMin, sizing.controlTouchMin),
          padding: EdgeInsets.symmetric(horizontal: spacing.space3),
          textStyle: typography.label,
          shape: RoundedRectangleBorder(borderRadius: radii.md),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: colors.neutral700,
          disabledForegroundColor: colors.neutral500,
          iconSize: sizing.iconMd,
          minimumSize: Size(sizing.controlTouchMin, sizing.controlTouchMin),
          padding: EdgeInsets.all(spacing.space2),
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        labelStyle: typography.label.copyWith(color: colors.textSecondary),
        floatingLabelStyle: typography.label.copyWith(color: colors.lagoon700),
        hintStyle: typography.body.copyWith(color: colors.neutral500),
        helperStyle: typography.caption.copyWith(color: colors.textSecondary),
        errorStyle: typography.caption.copyWith(color: colors.danger700),
        counterStyle: typography.caption.copyWith(color: colors.textSecondary),
        helperMaxLines: 2,
        errorMaxLines: 3,
        filled: true,
        fillColor: colors.surface,
        contentPadding: EdgeInsets.symmetric(
          horizontal: spacing.space4,
          vertical: spacing.space3,
        ),
        border: OutlineInputBorder(
          borderRadius: radii.sm,
          borderSide: BorderSide(color: colors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radii.sm,
          borderSide: BorderSide(color: colors.border),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: radii.sm,
          borderSide: BorderSide(color: colors.neutral300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radii.sm,
          borderSide: BorderSide(
            color: colors.lagoon500,
            width: sizing.focusRingWidth,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: radii.sm,
          borderSide: BorderSide(color: colors.danger700),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: radii.sm,
          borderSide: BorderSide(
            color: colors.danger700,
            width: sizing.focusRingWidth,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: colors.neutral900,
        contentTextStyle: typography.body.copyWith(color: colors.neutral100),
        behavior: SnackBarBehavior.floating,
        insetPadding: EdgeInsets.all(spacing.space4),
        shape: RoundedRectangleBorder(borderRadius: radii.md),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: colors.surface,
        shape: RoundedRectangleBorder(borderRadius: radii.lg),
        insetPadding: EdgeInsets.all(spacing.space4),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surface,
        modalBackgroundColor: colors.surface,
        surfaceTintColor: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(radii.radiusLg),
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          foregroundColor: colors.textPrimary,
          backgroundColor: colors.surface,
          selectedForegroundColor: colors.lagoon900,
          selectedBackgroundColor: colors.lagoon100,
          disabledForegroundColor: colors.neutral500,
          disabledBackgroundColor: colors.surface,
          side: BorderSide(color: colors.border),
          minimumSize: Size(sizing.controlTouchMin, sizing.controlTouchMin),
          padding: EdgeInsets.symmetric(
            horizontal: spacing.space3,
            vertical: spacing.space2,
          ),
          textStyle: typography.label,
          shape: RoundedRectangleBorder(borderRadius: radii.md),
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith<Color?>(
          (Set<WidgetState> states) =>
              states.contains(WidgetState.selected) ? colors.lagoon700 : null,
        ),
        checkColor: WidgetStatePropertyAll<Color>(colors.lagoon100),
        side: BorderSide(color: colors.border, width: sizing.focusRingWidth),
      ),
      dividerTheme: DividerThemeData(
        color: colors.border,
        thickness: sizing.focusRingWidth / 2,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.lagoon700,
        linearTrackColor: colors.lagoon100,
        circularTrackColor: colors.lagoon100,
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
