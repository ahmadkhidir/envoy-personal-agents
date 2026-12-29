import 'package:material_ui/material_ui.dart';

/// Spacing tokens from `docs/Envoy/branding.md` § Spacing & Sizing.
@immutable
class EnvoySpacing extends ThemeExtension<EnvoySpacing> {
  const EnvoySpacing({
    required this.space1,
    required this.space2,
    required this.space3,
    required this.space4,
    required this.space5,
    required this.space6,
    required this.space8,
  });

  final double space1;
  final double space2;
  final double space3;
  final double space4;
  final double space5;
  final double space6;
  final double space8;

  /// The complete mobile spacing scale.
  static const EnvoySpacing standard = EnvoySpacing(
    space1: 4,
    space2: 8,
    space3: 12,
    space4: 16,
    space5: 24,
    space6: 32,
    space8: 48,
  );

  /// All spacing tokens keyed by their `branding.md` token name.
  Map<String, double> get tokens => <String, double>{
    'space-1': space1,
    'space-2': space2,
    'space-3': space3,
    'space-4': space4,
    'space-5': space5,
    'space-6': space6,
    'space-8': space8,
  };

  @override
  EnvoySpacing copyWith({
    double? space1,
    double? space2,
    double? space3,
    double? space4,
    double? space5,
    double? space6,
    double? space8,
  }) {
    return EnvoySpacing(
      space1: space1 ?? this.space1,
      space2: space2 ?? this.space2,
      space3: space3 ?? this.space3,
      space4: space4 ?? this.space4,
      space5: space5 ?? this.space5,
      space6: space6 ?? this.space6,
      space8: space8 ?? this.space8,
    );
  }

  @override
  EnvoySpacing lerp(covariant EnvoySpacing? other, double t) {
    if (other == null) {
      return this;
    }
    return EnvoySpacing(
      space1: _lerp(space1, other.space1, t),
      space2: _lerp(space2, other.space2, t),
      space3: _lerp(space3, other.space3, t),
      space4: _lerp(space4, other.space4, t),
      space5: _lerp(space5, other.space5, t),
      space6: _lerp(space6, other.space6, t),
      space8: _lerp(space8, other.space8, t),
    );
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;
}
