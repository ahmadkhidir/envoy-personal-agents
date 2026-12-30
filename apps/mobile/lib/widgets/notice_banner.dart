/// Shared notice banner for agent status, legal re-acceptance, offline, and
/// inline errors (`docs/Envoy/branding.md` § Color Palette, § Accessibility;
/// NFR-027).
library;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';
import 'status_pills.dart';

/// Inline notice with tinted token surface, icon, title, optional message,
/// and optional action.
class EnvoyNoticeBanner extends StatelessWidget {
  const EnvoyNoticeBanner({
    super.key,
    required this.title,
    this.message,
    this.tone = EnvoyStatusTone.info,
    this.icon,
    this.actionLabel,
    this.onAction,
    this.liveRegion = true,
  });

  final String title;
  final String? message;
  final EnvoyStatusTone tone;
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool liveRegion;

  @override
  Widget build(BuildContext context) {
    final palette = envoyTonePalette(context, tone);
    final spacing = context.spacing;
    final typography = context.typography;
    return Semantics(
      container: true,
      liveRegion: liveRegion,
      child: DecoratedBox(
        decoration: context.elevation.shadow1.decoration(
          color: palette.background,
          borderRadius: context.radii.md,
        ),
        child: Padding(
          padding: EdgeInsets.all(spacing.space3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                icon ?? palette.icon,
                size: context.sizing.iconMd,
                color: palette.accent,
              ),
              SizedBox(width: spacing.space3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: typography.body.copyWith(
                        color: palette.foreground,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (message != null) ...[
                      SizedBox(height: spacing.space1),
                      Text(
                        message!,
                        style: typography.caption.copyWith(
                          color: palette.foreground,
                        ),
                      ),
                    ],
                    if (actionLabel != null) ...[
                      SizedBox(height: spacing.space1),
                      TextButton(
                        onPressed: onAction,
                        style: TextButton.styleFrom(
                          foregroundColor: palette.foreground,
                          disabledForegroundColor: context.colors.neutral500,
                          padding: EdgeInsets.symmetric(
                            horizontal: spacing.space2,
                          ),
                          minimumSize: Size(
                            context.sizing.controlTouchMin,
                            context.sizing.controlTouchMin,
                          ),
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
      ),
    );
  }
}

/// Compact offline reminder that names why actions are unavailable.
class EnvoyOfflineNotice extends StatelessWidget {
  const EnvoyOfflineNotice({
    super.key,
    required this.title,
    required this.message,
    this.blockedActionsReason,
    this.actionLabel,
    this.onAction,
    this.actionEnabled = false,
  });

  final String title;
  final String message;

  /// Stated reason a blocked action is disabled while offline.
  final String? blockedActionsReason;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool actionEnabled;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        EnvoyNoticeBanner(
          title: title,
          message: message,
          tone: EnvoyStatusTone.warning,
          icon: LucideIcons.wifiOff,
          actionLabel: actionLabel,
          onAction: actionEnabled ? onAction : null,
        ),
        if (blockedActionsReason != null) ...[
          SizedBox(height: context.spacing.space2),
          EnvoyBlockedActionReason(reason: blockedActionsReason!),
        ],
      ],
    );
  }
}

/// Stated reason shown beside or under a disabled action.
class EnvoyBlockedActionReason extends StatelessWidget {
  const EnvoyBlockedActionReason({super.key, required this.reason});

  final String reason;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      label: reason,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            LucideIcons.lock,
            size: context.sizing.iconSm,
            color: colors.textSecondary,
          ),
          SizedBox(width: context.spacing.space2),
          Expanded(
            child: Text(
              reason,
              style: context.typography.caption.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
