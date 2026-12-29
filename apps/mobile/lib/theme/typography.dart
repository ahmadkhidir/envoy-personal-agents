import 'package:material_ui/material_ui.dart';

/// Font families named by `docs/Envoy/branding.md` § Typography.
///
/// The licensed typefaces are not embedded until their app-embedding licence
/// verification is complete; the declared system fallback renders the scale
/// meanwhile.
abstract final class EnvoyFontFamilies {
  static const String display = 'Clash Display';
  static const String body = 'Satoshi';
  static const List<String> fallback = <String>['system-ui', 'sans-serif'];
}

/// Mobile type scale from `docs/Envoy/branding.md` § Typography.
@immutable
class EnvoyTypography extends ThemeExtension<EnvoyTypography> {
  const EnvoyTypography({
    required this.hero,
    required this.display,
    required this.title,
    required this.heading,
    required this.bodyLarge,
    required this.body,
    required this.label,
    required this.caption,
  });

  final TextStyle hero;
  final TextStyle display;
  final TextStyle title;
  final TextStyle heading;
  final TextStyle bodyLarge;
  final TextStyle body;
  final TextStyle label;
  final TextStyle caption;

  /// The complete mobile type scale.
  static const EnvoyTypography standard = EnvoyTypography(
    hero: TextStyle(
      fontFamily: EnvoyFontFamilies.display,
      fontFamilyFallback: EnvoyFontFamilies.fallback,
      fontSize: 40,
      fontWeight: FontWeight.w700,
      height: 1.1,
    ),
    display: TextStyle(
      fontFamily: EnvoyFontFamilies.display,
      fontFamilyFallback: EnvoyFontFamilies.fallback,
      fontSize: 32,
      fontWeight: FontWeight.w700,
      height: 1.15,
    ),
    title: TextStyle(
      fontFamily: EnvoyFontFamilies.display,
      fontFamilyFallback: EnvoyFontFamilies.fallback,
      fontSize: 24,
      fontWeight: FontWeight.w600,
      height: 1.2,
    ),
    heading: TextStyle(
      fontFamily: EnvoyFontFamilies.display,
      fontFamilyFallback: EnvoyFontFamilies.fallback,
      fontSize: 20,
      fontWeight: FontWeight.w600,
      height: 1.25,
    ),
    bodyLarge: TextStyle(
      fontFamily: EnvoyFontFamilies.body,
      fontFamilyFallback: EnvoyFontFamilies.fallback,
      fontSize: 18,
      fontWeight: FontWeight.w400,
      height: 1.5,
    ),
    body: TextStyle(
      fontFamily: EnvoyFontFamilies.body,
      fontFamilyFallback: EnvoyFontFamilies.fallback,
      fontSize: 16,
      fontWeight: FontWeight.w400,
      height: 1.5,
    ),
    label: TextStyle(
      fontFamily: EnvoyFontFamilies.body,
      fontFamilyFallback: EnvoyFontFamilies.fallback,
      fontSize: 14,
      fontWeight: FontWeight.w600,
      height: 1.35,
    ),
    caption: TextStyle(
      fontFamily: EnvoyFontFamilies.body,
      fontFamilyFallback: EnvoyFontFamilies.fallback,
      fontSize: 13,
      fontWeight: FontWeight.w400,
      height: 1.4,
    ),
  );

  /// All type tokens keyed by their `branding.md` token name.
  Map<String, TextStyle> get tokens => <String, TextStyle>{
    'hero': hero,
    'display': display,
    'title': title,
    'heading': heading,
    'body-lg': bodyLarge,
    'body': body,
    'label': label,
    'caption': caption,
  };

  @override
  EnvoyTypography copyWith({
    TextStyle? hero,
    TextStyle? display,
    TextStyle? title,
    TextStyle? heading,
    TextStyle? bodyLarge,
    TextStyle? body,
    TextStyle? label,
    TextStyle? caption,
  }) {
    return EnvoyTypography(
      hero: hero ?? this.hero,
      display: display ?? this.display,
      title: title ?? this.title,
      heading: heading ?? this.heading,
      bodyLarge: bodyLarge ?? this.bodyLarge,
      body: body ?? this.body,
      label: label ?? this.label,
      caption: caption ?? this.caption,
    );
  }

  @override
  EnvoyTypography lerp(covariant EnvoyTypography? other, double t) {
    if (other == null) {
      return this;
    }
    return EnvoyTypography(
      hero: TextStyle.lerp(hero, other.hero, t)!,
      display: TextStyle.lerp(display, other.display, t)!,
      title: TextStyle.lerp(title, other.title, t)!,
      heading: TextStyle.lerp(heading, other.heading, t)!,
      bodyLarge: TextStyle.lerp(bodyLarge, other.bodyLarge, t)!,
      body: TextStyle.lerp(body, other.body, t)!,
      label: TextStyle.lerp(label, other.label, t)!,
      caption: TextStyle.lerp(caption, other.caption, t)!,
    );
  }
}
