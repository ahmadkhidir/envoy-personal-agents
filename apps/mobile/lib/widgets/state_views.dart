/// Shared state treatments for loading, empty, inline error, and offline
/// (`apps/mobile/AGENTS.md` § Discipline → Every state is composed; NFR-027).
///
/// Screens drive these views with their own localized copy, declared route
/// illustration, and actions. Offline views keep cached content visible,
/// disable blocked actions, and state why they are disabled.
library;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../theme/theme.dart';
import 'buttons.dart';
import 'notice_banner.dart';
import 'route_illustration.dart';

/// Progress treatment for a screen region or overlay.
class EnvoyLoadingView extends StatelessWidget {
  const EnvoyLoadingView({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    return Semantics(
      container: true,
      liveRegion: true,
      label: message ?? l10n.commonLoading,
      child: Padding(
        padding: EdgeInsets.all(spacing.space5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: context.sizing.iconLg,
              height: context.sizing.iconLg,
              child: CircularProgressIndicator(
                strokeWidth: context.sizing.focusRingWidth,
                color: context.colors.lagoon700,
              ),
            ),
            if (message != null) ...[
              SizedBox(height: spacing.space3),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: context.typography.body.copyWith(
                  color: context.colors.textSecondary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Declared empty-state treatment with route illustration and primary action.
class EnvoyEmptyView extends StatelessWidget {
  const EnvoyEmptyView({
    super.key,
    required this.illustration,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  });

  final EnvoyRouteAsset illustration;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return Semantics(
      container: true,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: spacing.space5,
          vertical: spacing.space6,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            EnvoyRouteIllustration(asset: illustration),
            SizedBox(height: spacing.space5),
            Text(
              title,
              textAlign: TextAlign.center,
              style: context.typography.title.copyWith(
                color: context.colors.textPrimary,
              ),
            ),
            if (message != null) ...[
              SizedBox(height: spacing.space2),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: context.typography.body.copyWith(
                  color: context.colors.textSecondary,
                ),
              ),
            ],
            if (actionLabel != null) ...[
              SizedBox(height: spacing.space5),
              EnvoyPrimaryButton(
                label: actionLabel!,
                onPressed: onAction,
                expand: true,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Inline error treatment with retry.
class EnvoyErrorView extends StatelessWidget {
  const EnvoyErrorView({
    super.key,
    required this.title,
    required this.message,
    this.onRetry,
    this.retryLabel,
  });

  final String title;
  final String message;
  final VoidCallback? onRetry;
  final String? retryLabel;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Padding(
        padding: EdgeInsets.all(spacing.space4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(
              LucideIcons.circleAlert,
              size: context.sizing.iconLg,
              color: context.colors.danger700,
            ),
            SizedBox(height: spacing.space3),
            Text(
              title,
              textAlign: TextAlign.center,
              style: context.typography.heading.copyWith(
                color: context.colors.textPrimary,
              ),
            ),
            SizedBox(height: spacing.space1),
            Text(
              message,
              textAlign: TextAlign.center,
              style: context.typography.body.copyWith(
                color: context.colors.textSecondary,
              ),
            ),
            SizedBox(height: spacing.space4),
            EnvoySecondaryButton(
              label: retryLabel ?? context.l10n.commonRetry,
              icon: LucideIcons.refreshCw,
              onPressed: onRetry,
              expand: true,
            ),
          ],
        ),
      ),
    );
  }
}

/// Offline state wrapper that keeps cached content visible and read-only.
///
/// Renders [notice] above [child]; screens render cached content in [child]
/// and disable blocked actions with an [EnvoyBlockedActionReason].
class EnvoyOfflineContent extends StatelessWidget {
  const EnvoyOfflineContent({
    super.key,
    required this.notice,
    required this.child,
  });

  final Widget notice;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              spacing.space4,
              spacing.space4,
              spacing.space4,
              spacing.space2,
            ),
            child: notice,
          ),
          Padding(
            padding: EdgeInsets.only(
              left: spacing.space4,
              right: spacing.space4,
              bottom: spacing.space4,
            ),
            child: child,
          ),
        ],
      ),
    );
  }
}

/// Offline state built from the shared notice and blocked-action reason.
class EnvoyOfflineNoticeView extends StatelessWidget {
  const EnvoyOfflineNoticeView({
    super.key,
    this.title,
    this.message,
    this.blockedActionsReason,
    this.onRetry,
    this.retryLabel,
  });

  final String? title;
  final String? message;
  final String? blockedActionsReason;
  final VoidCallback? onRetry;
  final String? retryLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return EnvoyOfflineNotice(
      title: title ?? l10n.commonOfflineTitle,
      message: message ?? l10n.commonOfflineMessage,
      blockedActionsReason:
          blockedActionsReason ?? l10n.commonOfflineBlockedReason,
      actionLabel: onRetry != null ? retryLabel ?? l10n.commonRetry : null,
      onAction: onRetry,
      actionEnabled: false,
    );
  }
}
