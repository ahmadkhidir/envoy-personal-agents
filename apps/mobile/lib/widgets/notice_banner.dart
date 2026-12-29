import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Semantic tone for a shared inline notice.
enum EnvoyNoticeTone { info, warning, danger, neutral }

/// Inline notice used for shell status, legal notices, offline notices, and
/// inline errors.
///
/// Every tone maps to theme colour tokens, names its state in text, and exposes
/// an optional labelled action with the minimum touch target.
class EnvoyNoticeBanner extends StatelessWidget {
  const EnvoyNoticeBanner({
    super.key,
    required this.message,
    this.title,
    this.tone = EnvoyNoticeTone.info,
    this.icon,
    this.details = const <String>[],
    this.actionLabel,
    this.onAction,
    this.actionEnabled = true,
    this.liveRegion = true,
  });

  final String? title;
  final String message;
  final EnvoyNoticeTone tone;
  final IconData? icon;
  final List<String> details;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool actionEnabled;

  /// Whether screen readers announce changes to this notice.
  final bool liveRegion;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final sizing = context.sizing;
    final typography = context.typography;

    final ({Color background, Color foreground, Color border, Color accent})
    palette = switch (tone) {
      EnvoyNoticeTone.info => (
        background: colors.surfaceSecondary,
        foreground: colors.lagoon900,
        border: colors.lagoon700,
        accent: colors.lagoon700,
      ),
      EnvoyNoticeTone.warning => (
        background: colors.warning100,
        foreground: colors.warning900,
        border: colors.warning300,
        accent: colors.warning700,
      ),
      EnvoyNoticeTone.danger => (
        background: colors.danger100,
        foreground: colors.danger900,
        border: colors.danger300,
        accent: colors.danger700,
      ),
      EnvoyNoticeTone.neutral => (
        background: colors.surface,
        foreground: colors.textPrimary,
        border: colors.border,
        accent: colors.textSecondary,
      ),
    };

    return Semantics(
      container: true,
      liveRegion: liveRegion,
      child: Container(
        decoration: BoxDecoration(
          color: palette.background,
          borderRadius: radii.md,
          border: Border.all(color: palette.border),
        ),
        padding: EdgeInsets.all(spacing.space4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              ExcludeSemantics(
                child: Icon(icon, size: sizing.iconMd, color: palette.accent),
              ),
              SizedBox(width: spacing.space3),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (title != null) ...<Widget>[
                    Semantics(
                      header: true,
                      child: Text(
                        title!,
                        style: typography.label.copyWith(
                          color: palette.foreground,
                        ),
                      ),
                    ),
                    SizedBox(height: spacing.space1),
                  ],
                  Text(
                    message,
                    style: typography.body.copyWith(color: palette.foreground),
                  ),
                  for (final String detail in details) ...<Widget>[
                    SizedBox(height: spacing.space2),
                    Text(
                      detail,
                      style: typography.body.copyWith(
                        color: palette.foreground,
                      ),
                    ),
                  ],
                  if (actionLabel != null && onAction != null) ...<Widget>[
                    SizedBox(height: spacing.space2),
                    TextButton(
                      onPressed: actionEnabled ? onAction : null,
                      style: TextButton.styleFrom(
                        foregroundColor: palette.accent,
                        disabledForegroundColor: colors.neutral500,
                        minimumSize: Size(
                          sizing.controlTouchMin,
                          sizing.controlTouchMin,
                        ),
                        padding: EdgeInsets.symmetric(
                          horizontal: spacing.space3,
                        ),
                        textStyle: typography.label,
                        shape: RoundedRectangleBorder(borderRadius: radii.md),
                      ),
                      child: Text(actionLabel!),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
