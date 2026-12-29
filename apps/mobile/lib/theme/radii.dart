import 'package:material_ui/material_ui.dart';

/// Corner radius tokens from `docs/Envoy/branding.md` § Spacing & Sizing.
@immutable
class EnvoyRadii extends ThemeExtension<EnvoyRadii> {
  const EnvoyRadii({
    required this.radiusSm,
    required this.radiusMd,
    required this.radiusLg,
    required this.radiusFull,
  });

  final double radiusSm;
  final double radiusMd;
  final double radiusLg;
  final double radiusFull;

  /// The complete mobile radius scale.
  static const EnvoyRadii standard = EnvoyRadii(
    radiusSm: 8,
    radiusMd: 16,
    radiusLg: 24,
    radiusFull: 999,
  );

  /// Ready-to-use border radii for the declared shape roles.
  BorderRadius get sm => BorderRadius.circular(radiusSm);
  BorderRadius get md => BorderRadius.circular(radiusMd);
  BorderRadius get lg => BorderRadius.circular(radiusLg);
  BorderRadius get full => BorderRadius.circular(radiusFull);

  /// All radius tokens keyed by their `branding.md` token name.
  Map<String, double> get tokens => <String, double>{
    'radius-sm': radiusSm,
    'radius-md': radiusMd,
    'radius-lg': radiusLg,
    'radius-full': radiusFull,
  };

  @override
  EnvoyRadii copyWith({
    double? radiusSm,
    double? radiusMd,
    double? radiusLg,
    double? radiusFull,
  }) {
    return EnvoyRadii(
      radiusSm: radiusSm ?? this.radiusSm,
      radiusMd: radiusMd ?? this.radiusMd,
      radiusLg: radiusLg ?? this.radiusLg,
      radiusFull: radiusFull ?? this.radiusFull,
    );
  }

  @override
  EnvoyRadii lerp(covariant EnvoyRadii? other, double t) {
    if (other == null) {
      return this;
    }
    return EnvoyRadii(
      radiusSm: _lerp(radiusSm, other.radiusSm, t),
      radiusMd: _lerp(radiusMd, other.radiusMd, t),
      radiusLg: _lerp(radiusLg, other.radiusLg, t),
      radiusFull: _lerp(radiusFull, other.radiusFull, t),
    );
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;
}
