/// Shared cards and list rows
/// (`docs/Envoy/branding.md` § Shadows & Elevation, § Spacing & Sizing;
/// NFR-027).
library;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Resting surface card with token elevation and radius.
class EnvoyCard extends StatelessWidget {
  const EnvoyCard({
    super.key,
    required this.child,
    this.padding,
    this.backgroundColor,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Color? backgroundColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final BorderRadius borderRadius = context.radii.md;
    final Widget content = Padding(
      padding: padding ?? EdgeInsets.all(context.spacing.space4),
      child: child,
    );
    final BoxDecoration decoration = context.elevation.shadow1.decoration(
      color: backgroundColor ?? context.colors.surface,
      borderRadius: borderRadius,
    );
    if (onTap == null) {
      return Semantics(
        container: true,
        child: DecoratedBox(decoration: decoration, child: content),
      );
    }
    return Semantics(
      container: true,
      button: true,
      child: MergeSemantics(
        child: DecoratedBox(
          decoration: decoration,
          child: Material(
            color: backgroundColor ?? context.colors.surface,
            borderRadius: borderRadius,
            clipBehavior: Clip.antiAlias,
            child: InkWell(onTap: onTap, child: content),
          ),
        ),
      ),
    );
  }
}

/// Shared list row for sessions, friendships, notifications, settings, and
/// navigation destinations.
class EnvoyListRow extends StatelessWidget {
  const EnvoyListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.selected = false,
    this.showDivider = false,
    this.semanticLabel,
    this.iconColor,
    this.titleColor,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool selected;
  final bool showDivider;

  /// Optional spoken label overriding the merged title/subtitle copy.
  final String? semanticLabel;
  final Color? iconColor;
  final Color? titleColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final BorderRadius borderRadius = context.radii.sm;
    final Color background = selected
        ? colors.lagoon100
        : Theme.of(context).colorScheme.surface;
    final Color foreground =
        titleColor ?? (selected ? colors.lagoon900 : colors.textPrimary);
    final Color secondary = selected ? colors.lagoon900 : colors.textSecondary;
    final Widget row = ConstrainedBox(
      constraints: BoxConstraints(minHeight: context.sizing.controlTouchMin),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: spacing.space3,
          vertical: spacing.space2,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (leading != null) ...[
              IconTheme(
                data: IconThemeData(
                  color:
                      iconColor ??
                      (selected ? colors.lagoon700 : colors.neutral700),
                  size: context.sizing.iconMd,
                ),
                child: leading!,
              ),
              SizedBox(width: spacing.space3),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: context.typography.body.copyWith(color: foreground),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: context.typography.caption.copyWith(
                        color: secondary,
                      ),
                    ),
                ],
              ),
            ),
            if (trailing != null) ...[
              SizedBox(width: spacing.space3),
              trailing!,
            ],
            if (onTap != null) ...[
              SizedBox(width: spacing.space2),
              Icon(
                LucideIcons.chevronRight,
                size: context.sizing.iconSm,
                color: selected ? colors.lagoon700 : colors.neutral700,
              ),
            ],
          ],
        ),
      ),
    );
    final Widget interactive = Material(
      color: background,
      borderRadius: borderRadius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, borderRadius: borderRadius, child: row),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MergeSemantics(
          child: Semantics(
            button: onTap != null,
            selected: selected,
            enabled: onTap != null ? true : null,
            label: semanticLabel,
            child: interactive,
          ),
        ),
        if (showDivider) Divider(height: context.sizing.focusRingWidth),
      ],
    );
  }
}

/// Small date/time text helper used by rows that show activity metadata.
class EnvoyRowMeta extends StatelessWidget {
  const EnvoyRowMeta({super.key, required this.text, this.icon});

  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(
            icon,
            size: context.sizing.iconSm,
            color: context.colors.textSecondary,
          ),
          SizedBox(width: context.spacing.space1),
        ],
        Flexible(
          child: Text(
            text,
            style: context.typography.caption.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}
