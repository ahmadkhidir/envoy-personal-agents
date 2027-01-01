import 'dart:math' as math;

import 'package:envoy/theme/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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

double _contrastRatio(Color foreground, Color background) {
  final first = _relativeLuminance(foreground);
  final second = _relativeLuminance(background);
  final lighter = math.max(first, second);
  final darker = math.min(first, second);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  test('shared disclosure and motion indicator text pairs meet WCAG 2.2 AA '
      'contrast in both modes (NFR-027)', () {
    for (final ({String mode, EnvoyColors colors}) entry
        in <({String mode, EnvoyColors colors})>[
          (mode: 'light', colors: EnvoyColors.light),
          (mode: 'dark', colors: EnvoyColors.dark),
        ]) {
      final disclosureRatio = _contrastRatio(
        entry.colors.textSecondary,
        entry.colors.surface,
      );
      expect(
        disclosureRatio,
        greaterThanOrEqualTo(4.5),
        reason: '${entry.mode} disclosure label contrast',
      );
      final indicatorRatio = _contrastRatio(
        entry.colors.lagoon900,
        entry.colors.surfaceSecondary,
      );
      expect(
        indicatorRatio,
        greaterThanOrEqualTo(4.5),
        reason: '${entry.mode} static motion indicator label contrast',
      );
    }
  });
}
