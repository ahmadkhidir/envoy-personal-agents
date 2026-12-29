import 'package:material_ui/material_ui.dart';

/// Colour tokens from `docs/Envoy/branding.md` § Color Palette.
///
/// Every palette shade and structural role is present in both light and dark
/// modes. Widgets read colours through this extension, never through raw
/// colour literals. Cite NFR-027 when verifying contrast pairs.
@immutable
class EnvoyColors extends ThemeExtension<EnvoyColors> {
  const EnvoyColors({
    required this.lagoon900,
    required this.lagoon700,
    required this.lagoon500,
    required this.lagoon300,
    required this.lagoon100,
    required this.neutral900,
    required this.neutral700,
    required this.neutral500,
    required this.neutral300,
    required this.neutral100,
    required this.success900,
    required this.success700,
    required this.success500,
    required this.success300,
    required this.success100,
    required this.warning900,
    required this.warning700,
    required this.warning500,
    required this.warning300,
    required this.warning100,
    required this.danger900,
    required this.danger700,
    required this.danger500,
    required this.danger300,
    required this.danger100,
    required this.surface,
    required this.surfaceSecondary,
    required this.textPrimary,
    required this.textSecondary,
    required this.border,
    required this.statusBar,
    required this.systemNavBar,
  });

  // lagoon family
  final Color lagoon900;
  final Color lagoon700;
  final Color lagoon500;
  final Color lagoon300;
  final Color lagoon100;

  // neutral family
  final Color neutral900;
  final Color neutral700;
  final Color neutral500;
  final Color neutral300;
  final Color neutral100;

  // success family
  final Color success900;
  final Color success700;
  final Color success500;
  final Color success300;
  final Color success100;

  // warning family
  final Color warning900;
  final Color warning700;
  final Color warning500;
  final Color warning300;
  final Color warning100;

  // danger family
  final Color danger900;
  final Color danger700;
  final Color danger500;
  final Color danger300;
  final Color danger100;

  // structural role mappings
  final Color surface;
  final Color surfaceSecondary;
  final Color textPrimary;
  final Color textSecondary;
  final Color border;
  final Color statusBar;
  final Color systemNavBar;

  /// Light mode tokens from `branding.md` § Color Palette.
  static const EnvoyColors light = EnvoyColors(
    lagoon900: Color(0xFF083344),
    lagoon700: Color(0xFF0E7490),
    lagoon500: Color(0xFF0891B2),
    lagoon300: Color(0xFF67E8F9),
    lagoon100: Color(0xFFCFFAFE),
    neutral900: Color(0xFF14201F),
    neutral700: Color(0xFF3F4A48),
    neutral500: Color(0xFF68766F),
    neutral300: Color(0xFFB9C4BF),
    neutral100: Color(0xFFEEF3F1),
    success900: Color(0xFF064E3B),
    success700: Color(0xFF047857),
    success500: Color(0xFF059669),
    success300: Color(0xFF6EE7B7),
    success100: Color(0xFFD1FAE5),
    warning900: Color(0xFF78350F),
    warning700: Color(0xFFB45309),
    warning500: Color(0xFFD97706),
    warning300: Color(0xFFFCD34D),
    warning100: Color(0xFFFEF3C7),
    danger900: Color(0xFF7F1D1D),
    danger700: Color(0xFFB91C1C),
    danger500: Color(0xFFDC2626),
    danger300: Color(0xFFFCA5A5),
    danger100: Color(0xFFFEE2E2),
    surface: Color(0xFFEEF3F1),
    surfaceSecondary: Color(0xFFCFFAFE),
    textPrimary: Color(0xFF14201F),
    textSecondary: Color(0xFF3F4A48),
    border: Color(0xFFB9C4BF),
    statusBar: Color(0xFFEEF3F1),
    systemNavBar: Color(0xFFEEF3F1),
  );

  /// Dark mode tokens from `branding.md` § Color Palette.
  static const EnvoyColors dark = EnvoyColors(
    lagoon900: Color(0xFFA5F3FC),
    lagoon700: Color(0xFF22D3EE),
    lagoon500: Color(0xFF06B6D4),
    lagoon300: Color(0xFF155E75),
    lagoon100: Color(0xFF083344),
    neutral900: Color(0xFFDDE7E4),
    neutral700: Color(0xFFA8B8B3),
    neutral500: Color(0xFF8FA39B),
    neutral300: Color(0xFF2C3A37),
    neutral100: Color(0xFF12201E),
    success900: Color(0xFFA7F3D0),
    success700: Color(0xFF34D399),
    success500: Color(0xFF10B981),
    success300: Color(0xFF065F46),
    success100: Color(0xFF022C22),
    warning900: Color(0xFFFDE68A),
    warning700: Color(0xFFFBBF24),
    warning500: Color(0xFFF59E0B),
    warning300: Color(0xFF92400E),
    warning100: Color(0xFF451A03),
    danger900: Color(0xFFFECACA),
    danger700: Color(0xFFF87171),
    danger500: Color(0xFFEF4444),
    danger300: Color(0xFF991B1B),
    danger100: Color(0xFF450A0A),
    surface: Color(0xFF12201E),
    surfaceSecondary: Color(0xFF083344),
    textPrimary: Color(0xFFDDE7E4),
    textSecondary: Color(0xFFA8B8B3),
    border: Color(0xFF2C3A37),
    statusBar: Color(0xFF12201E),
    systemNavBar: Color(0xFF12201E),
  );

  /// All colour tokens keyed by their `branding.md` token name.
  Map<String, Color> get tokens => <String, Color>{
    'lagoon-900': lagoon900,
    'lagoon-700': lagoon700,
    'lagoon-500': lagoon500,
    'lagoon-300': lagoon300,
    'lagoon-100': lagoon100,
    'neutral-900': neutral900,
    'neutral-700': neutral700,
    'neutral-500': neutral500,
    'neutral-300': neutral300,
    'neutral-100': neutral100,
    'success-900': success900,
    'success-700': success700,
    'success-500': success500,
    'success-300': success300,
    'success-100': success100,
    'warning-900': warning900,
    'warning-700': warning700,
    'warning-500': warning500,
    'warning-300': warning300,
    'warning-100': warning100,
    'danger-900': danger900,
    'danger-700': danger700,
    'danger-500': danger500,
    'danger-300': danger300,
    'danger-100': danger100,
    'surface': surface,
    'surface-secondary': surfaceSecondary,
    'text-primary': textPrimary,
    'text-secondary': textSecondary,
    'border': border,
    'status-bar': statusBar,
    'system-nav-bar': systemNavBar,
  };

  @override
  EnvoyColors copyWith({
    Color? lagoon900,
    Color? lagoon700,
    Color? lagoon500,
    Color? lagoon300,
    Color? lagoon100,
    Color? neutral900,
    Color? neutral700,
    Color? neutral500,
    Color? neutral300,
    Color? neutral100,
    Color? success900,
    Color? success700,
    Color? success500,
    Color? success300,
    Color? success100,
    Color? warning900,
    Color? warning700,
    Color? warning500,
    Color? warning300,
    Color? warning100,
    Color? danger900,
    Color? danger700,
    Color? danger500,
    Color? danger300,
    Color? danger100,
    Color? surface,
    Color? surfaceSecondary,
    Color? textPrimary,
    Color? textSecondary,
    Color? border,
    Color? statusBar,
    Color? systemNavBar,
  }) {
    return EnvoyColors(
      lagoon900: lagoon900 ?? this.lagoon900,
      lagoon700: lagoon700 ?? this.lagoon700,
      lagoon500: lagoon500 ?? this.lagoon500,
      lagoon300: lagoon300 ?? this.lagoon300,
      lagoon100: lagoon100 ?? this.lagoon100,
      neutral900: neutral900 ?? this.neutral900,
      neutral700: neutral700 ?? this.neutral700,
      neutral500: neutral500 ?? this.neutral500,
      neutral300: neutral300 ?? this.neutral300,
      neutral100: neutral100 ?? this.neutral100,
      success900: success900 ?? this.success900,
      success700: success700 ?? this.success700,
      success500: success500 ?? this.success500,
      success300: success300 ?? this.success300,
      success100: success100 ?? this.success100,
      warning900: warning900 ?? this.warning900,
      warning700: warning700 ?? this.warning700,
      warning500: warning500 ?? this.warning500,
      warning300: warning300 ?? this.warning300,
      warning100: warning100 ?? this.warning100,
      danger900: danger900 ?? this.danger900,
      danger700: danger700 ?? this.danger700,
      danger500: danger500 ?? this.danger500,
      danger300: danger300 ?? this.danger300,
      danger100: danger100 ?? this.danger100,
      surface: surface ?? this.surface,
      surfaceSecondary: surfaceSecondary ?? this.surfaceSecondary,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      border: border ?? this.border,
      statusBar: statusBar ?? this.statusBar,
      systemNavBar: systemNavBar ?? this.systemNavBar,
    );
  }

  @override
  EnvoyColors lerp(covariant EnvoyColors? other, double t) {
    if (other == null) {
      return this;
    }
    return EnvoyColors(
      lagoon900: Color.lerp(lagoon900, other.lagoon900, t)!,
      lagoon700: Color.lerp(lagoon700, other.lagoon700, t)!,
      lagoon500: Color.lerp(lagoon500, other.lagoon500, t)!,
      lagoon300: Color.lerp(lagoon300, other.lagoon300, t)!,
      lagoon100: Color.lerp(lagoon100, other.lagoon100, t)!,
      neutral900: Color.lerp(neutral900, other.neutral900, t)!,
      neutral700: Color.lerp(neutral700, other.neutral700, t)!,
      neutral500: Color.lerp(neutral500, other.neutral500, t)!,
      neutral300: Color.lerp(neutral300, other.neutral300, t)!,
      neutral100: Color.lerp(neutral100, other.neutral100, t)!,
      success900: Color.lerp(success900, other.success900, t)!,
      success700: Color.lerp(success700, other.success700, t)!,
      success500: Color.lerp(success500, other.success500, t)!,
      success300: Color.lerp(success300, other.success300, t)!,
      success100: Color.lerp(success100, other.success100, t)!,
      warning900: Color.lerp(warning900, other.warning900, t)!,
      warning700: Color.lerp(warning700, other.warning700, t)!,
      warning500: Color.lerp(warning500, other.warning500, t)!,
      warning300: Color.lerp(warning300, other.warning300, t)!,
      warning100: Color.lerp(warning100, other.warning100, t)!,
      danger900: Color.lerp(danger900, other.danger900, t)!,
      danger700: Color.lerp(danger700, other.danger700, t)!,
      danger500: Color.lerp(danger500, other.danger500, t)!,
      danger300: Color.lerp(danger300, other.danger300, t)!,
      danger100: Color.lerp(danger100, other.danger100, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceSecondary: Color.lerp(
        surfaceSecondary,
        other.surfaceSecondary,
        t,
      )!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      border: Color.lerp(border, other.border, t)!,
      statusBar: Color.lerp(statusBar, other.statusBar, t)!,
      systemNavBar: Color.lerp(systemNavBar, other.systemNavBar, t)!,
    );
  }
}
