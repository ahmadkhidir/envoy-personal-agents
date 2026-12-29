import 'package:material_ui/material_ui.dart';

/// Sizing and accessibility measurement tokens from
/// `docs/Envoy/branding.md` § Spacing & Sizing and § Accessibility.
@immutable
class EnvoySizing extends ThemeExtension<EnvoySizing> {
  const EnvoySizing({
    required this.controlTouchMin,
    required this.controlPrimary,
    required this.iconSm,
    required this.iconMd,
    required this.iconLg,
    required this.focusRingWidth,
    required this.focusRingOffset,
  });

  final double controlTouchMin;
  final double controlPrimary;
  final double iconSm;
  final double iconMd;
  final double iconLg;
  final double focusRingWidth;
  final double focusRingOffset;

  /// The complete mobile sizing scale.
  static const EnvoySizing standard = EnvoySizing(
    controlTouchMin: 44,
    controlPrimary: 48,
    iconSm: 20,
    iconMd: 28,
    iconLg: 36,
    focusRingWidth: 2,
    focusRingOffset: 2,
  );

  /// All sizing tokens keyed by their specification token name.
  Map<String, double> get tokens => <String, double>{
    'control-touch-min': controlTouchMin,
    'control-primary': controlPrimary,
    'icon-sm': iconSm,
    'icon-md': iconMd,
    'icon-lg': iconLg,
    'focus-ring-width': focusRingWidth,
    'focus-ring-offset': focusRingOffset,
  };

  @override
  EnvoySizing copyWith({
    double? controlTouchMin,
    double? controlPrimary,
    double? iconSm,
    double? iconMd,
    double? iconLg,
    double? focusRingWidth,
    double? focusRingOffset,
  }) {
    return EnvoySizing(
      controlTouchMin: controlTouchMin ?? this.controlTouchMin,
      controlPrimary: controlPrimary ?? this.controlPrimary,
      iconSm: iconSm ?? this.iconSm,
      iconMd: iconMd ?? this.iconMd,
      iconLg: iconLg ?? this.iconLg,
      focusRingWidth: focusRingWidth ?? this.focusRingWidth,
      focusRingOffset: focusRingOffset ?? this.focusRingOffset,
    );
  }

  @override
  EnvoySizing lerp(covariant EnvoySizing? other, double t) {
    if (other == null) {
      return this;
    }
    return EnvoySizing(
      controlTouchMin: _lerp(controlTouchMin, other.controlTouchMin, t),
      controlPrimary: _lerp(controlPrimary, other.controlPrimary, t),
      iconSm: _lerp(iconSm, other.iconSm, t),
      iconMd: _lerp(iconMd, other.iconMd, t),
      iconLg: _lerp(iconLg, other.iconLg, t),
      focusRingWidth: _lerp(focusRingWidth, other.focusRingWidth, t),
      focusRingOffset: _lerp(focusRingOffset, other.focusRingOffset, t),
    );
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;
}
