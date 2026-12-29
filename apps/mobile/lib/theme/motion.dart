import 'package:material_ui/material_ui.dart';

/// Motion tokens derived from the motion character in
/// `docs/Envoy/branding.md` § Design Character: controls respond immediately,
/// transitions morph and settle calmly, and platform reduced motion replaces
/// all movement with an immediate state change.
@immutable
class EnvoyMotion extends ThemeExtension<EnvoyMotion> {
  const EnvoyMotion({
    required this.quick,
    required this.standard,
    required this.calm,
    required this.enterCurve,
    required this.exitCurve,
    required this.emphasizedCurve,
  });

  /// Control feedback that must feel immediate.
  final Duration quick;

  /// Standard screen and sheet transition.
  final Duration standard;

  /// Larger morphs and calm settling.
  final Duration calm;

  final Curve enterCurve;
  final Curve exitCurve;
  final Curve emphasizedCurve;

  /// Standard motion tokens for the mobile app.
  static const EnvoyMotion mobile = EnvoyMotion(
    quick: Duration(milliseconds: 120),
    standard: Duration(milliseconds: 200),
    calm: Duration(milliseconds: 280),
    enterCurve: Curves.easeOutCubic,
    exitCurve: Curves.easeInCubic,
    emphasizedCurve: Curves.easeInOutCubic,
  );

  /// Reduced-motion tokens: no duration and no spatial travel.
  static const EnvoyMotion reduced = EnvoyMotion(
    quick: Duration.zero,
    standard: Duration.zero,
    calm: Duration.zero,
    enterCurve: Curves.linear,
    exitCurve: Curves.linear,
    emphasizedCurve: Curves.linear,
  );

  /// Whether this token set has already collapsed to the reduced state.
  bool get isReduced =>
      quick == Duration.zero &&
      standard == Duration.zero &&
      calm == Duration.zero;

  /// Returns the token set to use for the platform reduced-motion preference.
  EnvoyMotion resolve({required bool reduceMotion}) {
    if (!reduceMotion || isReduced) {
      return this;
    }
    return reduced;
  }

  /// All motion tokens keyed by their purpose.
  Map<String, Object> get tokens => <String, Object>{
    'quick': quick,
    'standard': standard,
    'calm': calm,
    'enter-curve': enterCurve,
    'exit-curve': exitCurve,
    'emphasized-curve': emphasizedCurve,
  };

  @override
  EnvoyMotion copyWith({
    Duration? quick,
    Duration? standard,
    Duration? calm,
    Curve? enterCurve,
    Curve? exitCurve,
    Curve? emphasizedCurve,
  }) {
    return EnvoyMotion(
      quick: quick ?? this.quick,
      standard: standard ?? this.standard,
      calm: calm ?? this.calm,
      enterCurve: enterCurve ?? this.enterCurve,
      exitCurve: exitCurve ?? this.exitCurve,
      emphasizedCurve: emphasizedCurve ?? this.emphasizedCurve,
    );
  }

  @override
  EnvoyMotion lerp(covariant EnvoyMotion? other, double t) {
    if (other == null) {
      return this;
    }
    return EnvoyMotion(
      quick: _lerpDuration(quick, other.quick, t),
      standard: _lerpDuration(standard, other.standard, t),
      calm: _lerpDuration(calm, other.calm, t),
      enterCurve: t < 0.5 ? enterCurve : other.enterCurve,
      exitCurve: t < 0.5 ? exitCurve : other.exitCurve,
      emphasizedCurve: t < 0.5 ? emphasizedCurve : other.emphasizedCurve,
    );
  }

  static Duration _lerpDuration(Duration a, Duration b, double t) {
    final microseconds =
        a.inMicroseconds + (b.inMicroseconds - a.inMicroseconds) * t;
    return Duration(microseconds: microseconds.round());
  }
}

/// Page transition honouring the theme motion tokens and reduced motion.
class EnvoyPageTransitionsBuilder extends PageTransitionsBuilder {
  const EnvoyPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final tokens = Theme.of(context).extension<EnvoyMotion>()!;
    final motion = tokens.resolve(
      reduceMotion: MediaQuery.disableAnimationsOf(context),
    );
    if (motion.isReduced) {
      return child;
    }
    final curved = CurvedAnimation(
      parent: animation,
      curve: motion.enterCurve,
      reverseCurve: motion.exitCurve,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.04),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}
