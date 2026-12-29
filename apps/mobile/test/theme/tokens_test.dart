import 'package:envoy/theme/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const Map<String, int> _lightColorValues = <String, int>{
  'lagoon-900': 0xFF083344,
  'lagoon-700': 0xFF0E7490,
  'lagoon-500': 0xFF0891B2,
  'lagoon-300': 0xFF67E8F9,
  'lagoon-100': 0xFFCFFAFE,
  'neutral-900': 0xFF14201F,
  'neutral-700': 0xFF3F4A48,
  'neutral-500': 0xFF68766F,
  'neutral-300': 0xFFB9C4BF,
  'neutral-100': 0xFFEEF3F1,
  'success-900': 0xFF064E3B,
  'success-700': 0xFF047857,
  'success-500': 0xFF059669,
  'success-300': 0xFF6EE7B7,
  'success-100': 0xFFD1FAE5,
  'warning-900': 0xFF78350F,
  'warning-700': 0xFFB45309,
  'warning-500': 0xFFD97706,
  'warning-300': 0xFFFCD34D,
  'warning-100': 0xFFFEF3C7,
  'danger-900': 0xFF7F1D1D,
  'danger-700': 0xFFB91C1C,
  'danger-500': 0xFFDC2626,
  'danger-300': 0xFFFCA5A5,
  'danger-100': 0xFFFEE2E2,
  'surface': 0xFFEEF3F1,
  'surface-secondary': 0xFFCFFAFE,
  'text-primary': 0xFF14201F,
  'text-secondary': 0xFF3F4A48,
  'border': 0xFFB9C4BF,
  'status-bar': 0xFFEEF3F1,
  'system-nav-bar': 0xFFEEF3F1,
};

const Map<String, int> _darkColorValues = <String, int>{
  'lagoon-900': 0xFFA5F3FC,
  'lagoon-700': 0xFF22D3EE,
  'lagoon-500': 0xFF06B6D4,
  'lagoon-300': 0xFF155E75,
  'lagoon-100': 0xFF083344,
  'neutral-900': 0xFFDDE7E4,
  'neutral-700': 0xFFA8B8B3,
  'neutral-500': 0xFF8FA39B,
  'neutral-300': 0xFF2C3A37,
  'neutral-100': 0xFF12201E,
  'success-900': 0xFFA7F3D0,
  'success-700': 0xFF34D399,
  'success-500': 0xFF10B981,
  'success-300': 0xFF065F46,
  'success-100': 0xFF022C22,
  'warning-900': 0xFFFDE68A,
  'warning-700': 0xFFFBBF24,
  'warning-500': 0xFFF59E0B,
  'warning-300': 0xFF92400E,
  'warning-100': 0xFF451A03,
  'danger-900': 0xFFFECACA,
  'danger-700': 0xFFF87171,
  'danger-500': 0xFFEF4444,
  'danger-300': 0xFF991B1B,
  'danger-100': 0xFF450A0A,
  'surface': 0xFF12201E,
  'surface-secondary': 0xFF083344,
  'text-primary': 0xFFDDE7E4,
  'text-secondary': 0xFFA8B8B3,
  'border': 0xFF2C3A37,
  'status-bar': 0xFF12201E,
  'system-nav-bar': 0xFF12201E,
};

const Map<String, double> _spacingValues = <String, double>{
  'space-1': 4,
  'space-2': 8,
  'space-3': 12,
  'space-4': 16,
  'space-5': 24,
  'space-6': 32,
  'space-8': 48,
};

const Map<String, double> _sizingValues = <String, double>{
  'control-touch-min': 44,
  'control-primary': 48,
  'icon-sm': 20,
  'icon-md': 28,
  'icon-lg': 36,
  'focus-ring-width': 2,
  'focus-ring-offset': 2,
};

const Map<String, double> _radiusValues = <String, double>{
  'radius-sm': 8,
  'radius-md': 16,
  'radius-lg': 24,
  'radius-full': 999,
};

typedef _TypeSpec = ({
  double size,
  FontWeight weight,
  double height,
  String family,
});

final Map<String, _TypeSpec> _typeValues = <String, _TypeSpec>{
  'hero': (
    size: 40,
    weight: FontWeight.w700,
    height: 1.1,
    family: 'Clash Display',
  ),
  'display': (
    size: 32,
    weight: FontWeight.w700,
    height: 1.15,
    family: 'Clash Display',
  ),
  'title': (
    size: 24,
    weight: FontWeight.w600,
    height: 1.2,
    family: 'Clash Display',
  ),
  'heading': (
    size: 20,
    weight: FontWeight.w600,
    height: 1.25,
    family: 'Clash Display',
  ),
  'body-lg': (
    size: 18,
    weight: FontWeight.w400,
    height: 1.5,
    family: 'Satoshi',
  ),
  'body': (size: 16, weight: FontWeight.w400, height: 1.5, family: 'Satoshi'),
  'label': (size: 14, weight: FontWeight.w600, height: 1.35, family: 'Satoshi'),
  'caption': (
    size: 13,
    weight: FontWeight.w400,
    height: 1.4,
    family: 'Satoshi',
  ),
};

void main() {
  test('every colour token family, shade, and structural role exists in both '
      'modes with branding.md values', () {
    expect(
      EnvoyColors.light.tokens.keys.toSet(),
      _lightColorValues.keys.toSet(),
    );
    expect(EnvoyColors.dark.tokens.keys.toSet(), _darkColorValues.keys.toSet());

    for (final entry in _lightColorValues.entries) {
      expect(
        EnvoyColors.light.tokens[entry.key]!.toARGB32(),
        entry.value,
        reason: 'light ${entry.key}',
      );
    }
    for (final entry in _darkColorValues.entries) {
      expect(
        EnvoyColors.dark.tokens[entry.key]!.toARGB32(),
        entry.value,
        reason: 'dark ${entry.key}',
      );
    }
  });

  test(
    'light and dark themes expose every token extension and map core roles',
    () {
      final cases = <(ThemeData, EnvoyColors, EnvoyElevation)>[
        (EnvoyTheme.light(), EnvoyColors.light, EnvoyElevation.light),
        (EnvoyTheme.dark(), EnvoyColors.dark, EnvoyElevation.dark),
      ];

      for (final (theme, colors, elevation) in cases) {
        expect(
          theme.brightness,
          colors.surface.computeLuminance() < 0.5
              ? Brightness.dark
              : Brightness.light,
        );
        expect(theme.extension<EnvoyColors>(), same(colors));
        expect(
          theme.extension<EnvoyTypography>(),
          same(EnvoyTypography.standard),
        );
        expect(theme.extension<EnvoySpacing>(), same(EnvoySpacing.standard));
        expect(theme.extension<EnvoySizing>(), same(EnvoySizing.standard));
        expect(theme.extension<EnvoyRadii>(), same(EnvoyRadii.standard));
        expect(theme.extension<EnvoyElevation>(), same(elevation));
        expect(theme.extension<EnvoyMotion>(), same(EnvoyMotion.mobile));

        expect(theme.scaffoldBackgroundColor, colors.surface);
        expect(theme.colorScheme.surface, colors.surface);
        expect(theme.colorScheme.onSurface, colors.textPrimary);
        expect(theme.colorScheme.onSurfaceVariant, colors.textSecondary);
        expect(theme.colorScheme.primary, colors.lagoon700);
        expect(theme.colorScheme.onPrimary, colors.lagoon100);
        expect(theme.colorScheme.outline, colors.border);
        expect(theme.textTheme.bodyMedium?.color, colors.textPrimary);
        expect(theme.textTheme.bodySmall?.color, colors.textSecondary);
        expect(theme.textTheme.displayLarge?.fontFamily, 'Clash Display');
        expect(theme.textTheme.bodyMedium?.fontFamily, 'Satoshi');
        expect(
          theme.pageTransitionsTheme.builders[TargetPlatform.android],
          isA<EnvoyPageTransitionsBuilder>(),
        );
        expect(
          theme.pageTransitionsTheme.builders[TargetPlatform.iOS],
          isA<EnvoyPageTransitionsBuilder>(),
        );
      }
    },
  );

  test('typography implements the full mobile type scale', () {
    final tokens = EnvoyTypography.standard.tokens;
    expect(tokens.keys.toSet(), _typeValues.keys.toSet());
    for (final entry in _typeValues.entries) {
      final style = tokens[entry.key]!;
      final expected = entry.value;
      expect(style.fontSize, expected.size, reason: entry.key);
      expect(style.fontWeight, expected.weight, reason: entry.key);
      expect(style.height, expected.height, reason: entry.key);
      expect(style.fontFamily, expected.family, reason: entry.key);
      expect(style.fontFamilyFallback, <String>[
        'system-ui',
        'sans-serif',
      ], reason: entry.key);
    }
  });

  test('spacing, sizing, focus ring, and radius tokens match branding.md', () {
    expect(EnvoySpacing.standard.tokens, _spacingValues);
    expect(EnvoySizing.standard.tokens, _sizingValues);
    expect(EnvoyRadii.standard.tokens, _radiusValues);
    expect(EnvoyRadii.standard.sm, BorderRadius.circular(8));
    expect(EnvoyRadii.standard.md, BorderRadius.circular(16));
    expect(EnvoyRadii.standard.lg, BorderRadius.circular(24));
    expect(EnvoyRadii.standard.full, BorderRadius.circular(999));
  });

  test('elevation tokens match light and dark specifications', () {
    const steps = <String, ({Offset offset, double blur})>{
      'shadow-1': (offset: Offset(0, 1), blur: 2),
      'shadow-2': (offset: Offset(0, 4), blur: 16),
      'shadow-3': (offset: Offset(0, 12), blur: 32),
      'shadow-4': (offset: Offset(0, 24), blur: 64),
    };
    const lightAlphas = <String, double>{
      'shadow-1': 0.08,
      'shadow-2': 0.12,
      'shadow-3': 0.16,
      'shadow-4': 0.20,
    };
    const darkAlphas = <String, double>{
      'shadow-1': 0.35,
      'shadow-2': 0.45,
      'shadow-3': 0.55,
      'shadow-4': 0.65,
    };
    const ringAlphas = <String, double>{
      'shadow-1': 0.06,
      'shadow-2': 0.08,
      'shadow-3': 0.10,
      'shadow-4': 0.12,
    };

    expect(EnvoyElevation.light.tokens.keys.toSet(), steps.keys.toSet());
    expect(EnvoyElevation.dark.tokens.keys.toSet(), steps.keys.toSet());

    for (final entry in steps.entries) {
      final light = EnvoyElevation.light.tokens[entry.key]!;
      expect(light.outer, hasLength(1), reason: 'light ${entry.key}');
      expect(light.outer.single.offset, entry.value.offset);
      expect(light.outer.single.blurRadius, entry.value.blur);
      expect(
        light.outer.single.color.a,
        closeTo(lightAlphas[entry.key]!, 1e-6),
      );
      expect(light.outer.single.color.r, closeTo(8 / 255, 1e-6));
      expect(light.outer.single.color.g, closeTo(51 / 255, 1e-6));
      expect(light.outer.single.color.b, closeTo(68 / 255, 1e-6));
      expect(light.insetColor, isNull);
      expect(light.insetWidth, 0);

      final dark = EnvoyElevation.dark.tokens[entry.key]!;
      expect(dark.outer, hasLength(1), reason: 'dark ${entry.key}');
      expect(dark.outer.single.offset, entry.value.offset);
      expect(dark.outer.single.blurRadius, entry.value.blur);
      expect(dark.outer.single.color.a, closeTo(darkAlphas[entry.key]!, 1e-6));
      expect(dark.insetColor, isNotNull);
      expect(dark.insetColor!.a, closeTo(ringAlphas[entry.key]!, 1e-6));
      expect(dark.insetWidth, 1);
    }

    final decoration = EnvoyElevation.dark.shadow3.decoration(
      color: EnvoyColors.dark.surface,
      borderRadius: EnvoyRadii.standard.lg,
    );
    expect(decoration.color, EnvoyColors.dark.surface);
    expect(decoration.borderRadius, EnvoyRadii.standard.lg);
    expect(decoration.boxShadow, hasLength(1));
    expect(decoration.border, isNotNull);
  });

  test('motion tokens collapse to zero under reduced motion', () {
    expect(EnvoyMotion.mobile.quick, const Duration(milliseconds: 120));
    expect(EnvoyMotion.mobile.standard, const Duration(milliseconds: 200));
    expect(EnvoyMotion.mobile.calm, const Duration(milliseconds: 280));
    expect(EnvoyMotion.mobile.enterCurve, isNot(Curves.linear));
    expect(EnvoyMotion.mobile.exitCurve, isNot(Curves.linear));
    expect(EnvoyMotion.mobile.emphasizedCurve, isNot(Curves.linear));
    expect(EnvoyMotion.mobile.isReduced, isFalse);
    expect(
      EnvoyMotion.mobile.resolve(reduceMotion: false),
      same(EnvoyMotion.mobile),
    );

    final reduced = EnvoyMotion.mobile.resolve(reduceMotion: true);
    expect(reduced.isReduced, isTrue);
    expect(reduced.quick, Duration.zero);
    expect(reduced.standard, Duration.zero);
    expect(reduced.calm, Duration.zero);
    expect(reduced.enterCurve, Curves.linear);
    expect(reduced.exitCurve, Curves.linear);
    expect(reduced.emphasizedCurve, Curves.linear);
  });

  testWidgets('BuildContext.motion honors disableAnimations', (tester) async {
    late EnvoyMotion regular;
    late EnvoyMotion reduced;

    Widget probe({
      required bool disableAnimations,
      required void Function(EnvoyMotion) capture,
    }) {
      return MaterialApp(
        theme: EnvoyTheme.light(),
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: disableAnimations),
          child: Builder(
            builder: (context) {
              capture(context.motion);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
    }

    await tester.pumpWidget(
      probe(disableAnimations: false, capture: (value) => regular = value),
    );
    expect(regular.isReduced, isFalse);
    expect(regular.standard, EnvoyMotion.mobile.standard);

    await tester.pumpWidget(
      probe(disableAnimations: true, capture: (value) => reduced = value),
    );
    expect(reduced.isReduced, isTrue);
    expect(reduced.standard, Duration.zero);
  });

  test('token extensions interpolate cleanly', () {
    final halfway = EnvoyColors.light.lerp(EnvoyColors.dark, 0.5);
    expect(halfway.surface, isNot(EnvoyColors.light.surface));
    expect(halfway.surface, isNot(EnvoyColors.dark.surface));
    expect(
      EnvoySpacing.standard
          .lerp(EnvoySpacing.standard.copyWith(space4: 32), 0.5)
          .space4,
      24,
    );
    expect(
      EnvoyRadii.standard
          .lerp(EnvoyRadii.standard.copyWith(radiusMd: 24), 0.5)
          .radiusMd,
      20,
    );
    expect(
      EnvoyTypography.standard
          .lerp(
            EnvoyTypography.standard.copyWith(
              hero: EnvoyTypography.standard.hero.copyWith(fontSize: 44),
            ),
            0.5,
          )
          .hero
          .fontSize,
      42,
    );
    expect(
      EnvoyMotion.mobile.lerp(EnvoyMotion.reduced, 0.25).quick,
      const Duration(milliseconds: 90),
    );
  });
}
