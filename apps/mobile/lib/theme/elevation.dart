import 'package:material_ui/material_ui.dart';

/// One elevation step from `docs/Envoy/branding.md` § Shadows & Elevation.
///
/// The dark steps pair an outer drop shadow with a one-pixel inset highlight
/// ring; [decoration] applies both without callers reaching for raw values.
@immutable
class EnvoyShadowToken {
  const EnvoyShadowToken({
    required this.outer,
    this.insetColor,
    this.insetWidth = 0,
  });

  final List<BoxShadow> outer;
  final Color? insetColor;
  final double insetWidth;

  /// Builds a box decoration carrying this elevation step.
  BoxDecoration decoration({
    required Color color,
    BorderRadiusGeometry? borderRadius,
  }) {
    return BoxDecoration(
      color: color,
      borderRadius: borderRadius,
      boxShadow: outer,
      border: insetColor == null
          ? null
          : Border.all(color: insetColor!, width: insetWidth),
    );
  }

  EnvoyShadowToken copyWith({
    List<BoxShadow>? outer,
    Color? insetColor,
    double? insetWidth,
  }) {
    return EnvoyShadowToken(
      outer: outer ?? this.outer,
      insetColor: insetColor ?? this.insetColor,
      insetWidth: insetWidth ?? this.insetWidth,
    );
  }

  static EnvoyShadowToken lerp(
    EnvoyShadowToken a,
    EnvoyShadowToken b,
    double t,
  ) {
    return EnvoyShadowToken(
      outer: BoxShadow.lerpList(a.outer, b.outer, t) ?? const <BoxShadow>[],
      insetColor: Color.lerp(a.insetColor, b.insetColor, t),
      insetWidth: a.insetWidth + (b.insetWidth - a.insetWidth) * t,
    );
  }
}

/// Elevation tokens from `docs/Envoy/branding.md` § Shadows & Elevation.
@immutable
class EnvoyElevation extends ThemeExtension<EnvoyElevation> {
  const EnvoyElevation({
    required this.shadow1,
    required this.shadow2,
    required this.shadow3,
    required this.shadow4,
  });

  final EnvoyShadowToken shadow1;
  final EnvoyShadowToken shadow2;
  final EnvoyShadowToken shadow3;
  final EnvoyShadowToken shadow4;

  /// Light-mode elevation steps.
  static const EnvoyElevation light = EnvoyElevation(
    shadow1: EnvoyShadowToken(
      outer: <BoxShadow>[
        BoxShadow(
          color: Color.fromRGBO(8, 51, 68, 0.08),
          offset: Offset(0, 1),
          blurRadius: 2,
        ),
      ],
    ),
    shadow2: EnvoyShadowToken(
      outer: <BoxShadow>[
        BoxShadow(
          color: Color.fromRGBO(8, 51, 68, 0.12),
          offset: Offset(0, 4),
          blurRadius: 16,
        ),
      ],
    ),
    shadow3: EnvoyShadowToken(
      outer: <BoxShadow>[
        BoxShadow(
          color: Color.fromRGBO(8, 51, 68, 0.16),
          offset: Offset(0, 12),
          blurRadius: 32,
        ),
      ],
    ),
    shadow4: EnvoyShadowToken(
      outer: <BoxShadow>[
        BoxShadow(
          color: Color.fromRGBO(8, 51, 68, 0.20),
          offset: Offset(0, 24),
          blurRadius: 64,
        ),
      ],
    ),
  );

  /// Dark-mode elevation steps with inset highlight rings.
  static const EnvoyElevation dark = EnvoyElevation(
    shadow1: EnvoyShadowToken(
      outer: <BoxShadow>[
        BoxShadow(
          color: Color.fromRGBO(0, 0, 0, 0.35),
          offset: Offset(0, 1),
          blurRadius: 2,
        ),
      ],
      insetColor: Color.fromRGBO(255, 255, 255, 0.06),
      insetWidth: 1,
    ),
    shadow2: EnvoyShadowToken(
      outer: <BoxShadow>[
        BoxShadow(
          color: Color.fromRGBO(0, 0, 0, 0.45),
          offset: Offset(0, 4),
          blurRadius: 16,
        ),
      ],
      insetColor: Color.fromRGBO(255, 255, 255, 0.08),
      insetWidth: 1,
    ),
    shadow3: EnvoyShadowToken(
      outer: <BoxShadow>[
        BoxShadow(
          color: Color.fromRGBO(0, 0, 0, 0.55),
          offset: Offset(0, 12),
          blurRadius: 32,
        ),
      ],
      insetColor: Color.fromRGBO(255, 255, 255, 0.10),
      insetWidth: 1,
    ),
    shadow4: EnvoyShadowToken(
      outer: <BoxShadow>[
        BoxShadow(
          color: Color.fromRGBO(0, 0, 0, 0.65),
          offset: Offset(0, 24),
          blurRadius: 64,
        ),
      ],
      insetColor: Color.fromRGBO(255, 255, 255, 0.12),
      insetWidth: 1,
    ),
  );

  /// All elevation tokens keyed by their `branding.md` token name.
  Map<String, EnvoyShadowToken> get tokens => <String, EnvoyShadowToken>{
    'shadow-1': shadow1,
    'shadow-2': shadow2,
    'shadow-3': shadow3,
    'shadow-4': shadow4,
  };

  @override
  EnvoyElevation copyWith({
    EnvoyShadowToken? shadow1,
    EnvoyShadowToken? shadow2,
    EnvoyShadowToken? shadow3,
    EnvoyShadowToken? shadow4,
  }) {
    return EnvoyElevation(
      shadow1: shadow1 ?? this.shadow1,
      shadow2: shadow2 ?? this.shadow2,
      shadow3: shadow3 ?? this.shadow3,
      shadow4: shadow4 ?? this.shadow4,
    );
  }

  @override
  EnvoyElevation lerp(covariant EnvoyElevation? other, double t) {
    if (other == null) {
      return this;
    }
    return EnvoyElevation(
      shadow1: EnvoyShadowToken.lerp(shadow1, other.shadow1, t),
      shadow2: EnvoyShadowToken.lerp(shadow2, other.shadow2, t),
      shadow3: EnvoyShadowToken.lerp(shadow3, other.shadow3, t),
      shadow4: EnvoyShadowToken.lerp(shadow4, other.shadow4, t),
    );
  }
}
