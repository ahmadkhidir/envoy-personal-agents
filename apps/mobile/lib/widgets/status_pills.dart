/// Shared status pills, chips, and status tone mapping
/// (`docs/Envoy/branding.md` § Color Palette, § Accessibility; NFR-027).
///
/// Colour is never the only carrier: every non-neutral tone pairs its tint
/// with an icon and a text label.
library;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Semantic status tone shared by pills, chips, notices, and feedback.
enum EnvoyStatusTone { neutral, info, success, warning, danger }

/// Resolved token colours and default icon for one [EnvoyStatusTone].
@immutable
class EnvoyTonePalette {
  const EnvoyTonePalette({
    required this.background,
    required this.foreground,
    required this.accent,
    required this.icon,
  });

  final Color background;
  final Color foreground;
  final Color accent;
  final IconData icon;
}

/// Maps a [EnvoyStatusTone] onto the active light or dark token set.
EnvoyTonePalette envoyTonePalette(BuildContext context, EnvoyStatusTone tone) {
  final colors = context.colors;
  switch (tone) {
    case EnvoyStatusTone.neutral:
      return EnvoyTonePalette(
        background: colors.neutral300,
        foreground: colors.neutral900,
        accent: colors.neutral700,
        icon: LucideIcons.info,
      );
    case EnvoyStatusTone.info:
      return EnvoyTonePalette(
        background: colors.lagoon100,
        foreground: colors.lagoon900,
        accent: colors.lagoon700,
        icon: LucideIcons.info,
      );
    case EnvoyStatusTone.success:
      return EnvoyTonePalette(
        background: colors.success100,
        foreground: colors.success900,
        accent: colors.success700,
        icon: LucideIcons.circleCheck,
      );
    case EnvoyStatusTone.warning:
      return EnvoyTonePalette(
        background: colors.warning100,
        foreground: colors.warning900,
        accent: colors.warning700,
        icon: LucideIcons.triangleAlert,
      );
    case EnvoyStatusTone.danger:
      return EnvoyTonePalette(
        background: colors.danger100,
        foreground: colors.danger900,
        accent: colors.danger700,
        icon: LucideIcons.circleAlert,
      );
  }
}

/// Compact pill or chip for statuses, consent states, and filters.
class EnvoyStatusPill extends StatelessWidget {
  const EnvoyStatusPill({
    super.key,
    required this.label,
    this.tone = EnvoyStatusTone.neutral,
    this.icon,
  });

  final String label;
  final EnvoyStatusTone tone;

  /// Overrides the tone's default icon; pass a different icon to fit the
  /// domain meaning while keeping the tone's colours.
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final palette = envoyTonePalette(context, tone);
    final IconData? resolvedIcon =
        icon ?? (tone == EnvoyStatusTone.neutral ? null : palette.icon);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: context.radii.full,
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: context.spacing.space3,
          vertical: context.spacing.space1,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (resolvedIcon != null) ...[
              Icon(
                resolvedIcon,
                size: context.sizing.iconSm,
                color: palette.accent,
              ),
              SizedBox(width: context.spacing.space1),
            ],
            Flexible(
              child: Text(
                label,
                style: context.typography.label.copyWith(
                  color: palette.foreground,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
