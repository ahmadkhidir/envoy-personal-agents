import 'dart:math' as math;

import 'package:envoy/theme/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// WCAG 2.2 relative luminance and contrast ratio.
double _relativeLuminance(Color color) {
  final argb = color.toARGB32();
  double channel(int shift) {
    final value = ((argb >> shift) & 0xFF) / 255;
    return value <= 0.04045
        ? value / 12.92
        : math.pow((value + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0);
}

double _contrastRatio(Color a, Color b) {
  final first = _relativeLuminance(a);
  final second = _relativeLuminance(b);
  final lighter = math.max(first, second);
  final darker = math.min(first, second);
  return (lighter + 0.05) / (darker + 0.05);
}

void _expectPairs(
  EnvoyColors colors,
  String mode,
  List<({String label, String foreground, String background})> pairs,
  double threshold,
) {
  for (final pair in pairs) {
    final foreground = colors.tokens[pair.foreground]!;
    final background = colors.tokens[pair.background]!;
    final ratio = _contrastRatio(foreground, background);
    expect(
      ratio,
      greaterThanOrEqualTo(threshold),
      reason:
          '$mode ${pair.label}: ${pair.foreground} on ${pair.background} '
          'is ${ratio.toStringAsFixed(2)}:1, needs $threshold:1 (NFR-027)',
    );
  }
}

const List<({String label, String foreground, String background})> _textPairs =
    <({String label, String foreground, String background})>[
      (
        label: 'primary text on surface',
        foreground: 'text-primary',
        background: 'surface',
      ),
      (
        label: 'secondary text on surface',
        foreground: 'text-secondary',
        background: 'surface',
      ),
      (
        label: 'primary text on surface-secondary',
        foreground: 'text-primary',
        background: 'surface-secondary',
      ),
      (
        label: 'secondary text on surface-secondary',
        foreground: 'text-secondary',
        background: 'surface-secondary',
      ),
      (
        label: 'primary text on selected neutral',
        foreground: 'text-primary',
        background: 'neutral-300',
      ),
      (
        label: 'primary text on selected lagoon',
        foreground: 'text-primary',
        background: 'lagoon-300',
      ),
      (
        label: 'label on filled lagoon primary',
        foreground: 'lagoon-100',
        background: 'lagoon-700',
      ),
      (
        label: 'label on filled success',
        foreground: 'success-100',
        background: 'success-700',
      ),
      (
        label: 'label on filled warning',
        foreground: 'warning-100',
        background: 'warning-700',
      ),
      (
        label: 'label on filled danger',
        foreground: 'danger-100',
        background: 'danger-700',
      ),
      (
        label: 'success text on success tint',
        foreground: 'success-900',
        background: 'success-100',
      ),
      (
        label: 'warning text on warning tint',
        foreground: 'warning-900',
        background: 'warning-100',
      ),
      (
        label: 'danger text on danger tint',
        foreground: 'danger-900',
        background: 'danger-100',
      ),
      (
        label: 'primary accent as text on surface',
        foreground: 'lagoon-700',
        background: 'surface',
      ),
    ];

const List<({String label, String foreground, String background})>
_nonTextPairs = <({String label, String foreground, String background})>[
  (
    label: 'focus ring on surface',
    foreground: 'lagoon-500',
    background: 'surface',
  ),
  (
    label: 'focus ring on surface-secondary',
    foreground: 'lagoon-500',
    background: 'surface-secondary',
  ),
  (
    label: 'primary fill on surface',
    foreground: 'lagoon-700',
    background: 'surface',
  ),
  (
    label: 'secondary signal on surface',
    foreground: 'neutral-500',
    background: 'surface',
  ),
  (
    label: 'success accent on surface',
    foreground: 'success-700',
    background: 'surface',
  ),
  (
    label: 'warning accent on surface',
    foreground: 'warning-700',
    background: 'surface',
  ),
  (
    label: 'danger accent on surface',
    foreground: 'danger-700',
    background: 'surface',
  ),
];

void _expectColorSchemePairs(ThemeData theme, String mode) {
  final scheme = theme.colorScheme;
  final pairs = <({String label, Color foreground, Color background})>[
    (
      label: 'ColorScheme primary',
      foreground: scheme.onPrimary,
      background: scheme.primary,
    ),
    (
      label: 'ColorScheme primary container',
      foreground: scheme.onPrimaryContainer,
      background: scheme.primaryContainer,
    ),
    (
      label: 'ColorScheme secondary',
      foreground: scheme.onSecondary,
      background: scheme.secondary,
    ),
    (
      label: 'ColorScheme secondary container',
      foreground: scheme.onSecondaryContainer,
      background: scheme.secondaryContainer,
    ),
    (
      label: 'ColorScheme tertiary',
      foreground: scheme.onTertiary,
      background: scheme.tertiary,
    ),
    (
      label: 'ColorScheme tertiary container',
      foreground: scheme.onTertiaryContainer,
      background: scheme.tertiaryContainer,
    ),
    (
      label: 'ColorScheme error',
      foreground: scheme.onError,
      background: scheme.error,
    ),
    (
      label: 'ColorScheme error container',
      foreground: scheme.onErrorContainer,
      background: scheme.errorContainer,
    ),
    (
      label: 'ColorScheme surface',
      foreground: scheme.onSurface,
      background: scheme.surface,
    ),
    (
      label: 'ColorScheme surface variant text',
      foreground: scheme.onSurfaceVariant,
      background: scheme.surface,
    ),
    (
      label: 'ColorScheme high surface',
      foreground: scheme.onSurface,
      background: scheme.surfaceContainerHigh,
    ),
    (
      label: 'ColorScheme inverse surface',
      foreground: scheme.onInverseSurface,
      background: scheme.inverseSurface,
    ),
  ];
  for (final pair in pairs) {
    final ratio = _contrastRatio(pair.foreground, pair.background);
    expect(
      ratio,
      greaterThanOrEqualTo(4.5),
      reason:
          '$mode ${pair.label} is ${ratio.toStringAsFixed(2)}:1, '
          'needs 4.5:1 (NFR-027)',
    );
  }
}

void main() {
  test('contrast calculator matches WCAG reference values', () {
    expect(
      _contrastRatio(const Color(0xFF000000), const Color(0xFFFFFFFF)),
      closeTo(21, 1e-9),
    );
    expect(
      _contrastRatio(const Color(0xFF777777), const Color(0xFF777777)),
      closeTo(1, 1e-9),
    );
  });

  for (final (mode, colors) in <(String, EnvoyColors)>[
    ('light', EnvoyColors.light),
    ('dark', EnvoyColors.dark),
  ]) {
    test('$mode text token pairs meet WCAG 2.2 AA normal text (NFR-027)', () {
      _expectPairs(colors, mode, _textPairs, 4.5);
    });

    test('$mode non-text token pairs meet WCAG 2.2 AA (NFR-027)', () {
      _expectPairs(colors, mode, _nonTextPairs, 3.0);
    });
  }

  test('light ColorScheme token pairs meet WCAG 2.2 AA (NFR-027)', () {
    _expectColorSchemePairs(EnvoyTheme.light(), 'light');
  });

  test('dark ColorScheme token pairs meet WCAG 2.2 AA (NFR-027)', () {
    _expectColorSchemePairs(EnvoyTheme.dark(), 'dark');
  });
}
