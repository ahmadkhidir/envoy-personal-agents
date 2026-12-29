import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';
import 'route_illustration.dart';

/// Shared full-region treatments for a screen or list region.
enum EnvoyStateTreatment { loading, empty, error, offline }

/// Designed loading, empty, error, and offline treatments for screen regions.
///
/// Every treatment pairs a visual with a named state, keeps actions at the
/// minimum touch target, announces dynamic changes, and replaces looping
/// progress with a static working indicator under reduced motion
/// (`docs/Envoy/branding.md` § Accessibility; `NFR-027`).
class EnvoyStateView extends StatelessWidget {
  const EnvoyStateView.loading({
    super.key,
    this.title = 'Loading',
    this.message,
    this.semanticLabel,
  }) : treatment = EnvoyStateTreatment.loading,
       illustration = null,
       actionLabel = null,
       onAction = null,
       retryLabel = null,
       onRetry = null,
       isRetrying = false;

  const EnvoyStateView.empty({
    super.key,
    required this.illustration,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.semanticLabel,
  }) : treatment = EnvoyStateTreatment.empty,
       retryLabel = null,
       onRetry = null,
       isRetrying = false;

  const EnvoyStateView.error({
    super.key,
    required this.message,
    required this.onRetry,
    this.title = 'Something went wrong',
    this.retryLabel = 'Try again',
    this.isRetrying = false,
    this.semanticLabel,
  }) : treatment = EnvoyStateTreatment.error,
       illustration = null,
       actionLabel = null,
       onAction = null;

  const EnvoyStateView.offline({
    super.key,
    required this.message,
    this.title = "You're offline",
    this.semanticLabel,
  }) : treatment = EnvoyStateTreatment.offline,
       illustration = null,
       actionLabel = null,
       onAction = null,
       retryLabel = null,
       onRetry = null,
       isRetrying = false;

  final EnvoyStateTreatment treatment;
  final String title;
  final String? message;
  final RouteIllustration? illustration;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? retryLabel;
  final VoidCallback? onRetry;
  final bool isRetrying;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final typography = context.typography;

    final Widget visual = switch (treatment) {
      EnvoyStateTreatment.loading => _LoadingVisual(
        semanticLabel: semanticLabel,
      ),
      EnvoyStateTreatment.empty => EnvoyRouteIllustration(
        illustration: illustration!,
        width: sizing.controlPrimary * 5,
        semanticLabel: semanticLabel,
      ),
      EnvoyStateTreatment.error => ExcludeSemantics(
        child: Icon(
          LucideIcons.circleAlert,
          size: sizing.iconLg * 2,
          color: colors.danger700,
        ),
      ),
      EnvoyStateTreatment.offline => ExcludeSemantics(
        child: Icon(
          LucideIcons.cloudOff,
          size: sizing.iconLg * 2,
          color: colors.neutral700,
        ),
      ),
    };

    return Semantics(
      container: true,
      liveRegion: treatment != EnvoyStateTreatment.empty,
      label: semanticLabel,
      child: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(spacing.space5),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: sizing.controlPrimary * 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                visual,
                SizedBox(height: spacing.space4),
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    style: typography.heading.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                if (message != null) ...<Widget>[
                  SizedBox(height: spacing.space2),
                  Text(
                    message!,
                    textAlign: TextAlign.center,
                    style: typography.bodyLarge.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
                if (treatment == EnvoyStateTreatment.empty &&
                    actionLabel != null &&
                    onAction != null) ...<Widget>[
                  SizedBox(height: spacing.space5),
                  _StateActionButton(label: actionLabel!, onPressed: onAction),
                ],
                if (treatment == EnvoyStateTreatment.error &&
                    onRetry != null) ...<Widget>[
                  SizedBox(height: spacing.space5),
                  _StateActionButton(
                    label: isRetrying ? 'Trying again…' : retryLabel!,
                    onPressed: isRetrying ? null : onRetry,
                    busy: isRetrying,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LoadingVisual extends StatelessWidget {
  const _LoadingVisual({this.semanticLabel});

  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final sizing = context.sizing;
    final bool reduced = context.motion.isReduced;
    if (reduced) {
      return ExcludeSemantics(
        child: Icon(
          LucideIcons.hourglass,
          size: sizing.iconLg,
          color: colors.lagoon700,
        ),
      );
    }
    return Semantics(
      label: semanticLabel ?? 'Loading',
      child: SizedBox.square(
        dimension: sizing.controlTouchMin,
        child: CircularProgressIndicator(
          color: colors.lagoon700,
          backgroundColor: colors.lagoon100,
          strokeWidth: sizing.focusRingWidth * 2,
        ),
      ),
    );
  }
}

class _StateActionButton extends StatelessWidget {
  const _StateActionButton({
    required this.label,
    required this.onPressed,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final typography = context.typography;
    final bool reduced = context.motion.isReduced;
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: colors.lagoon700,
        foregroundColor: colors.lagoon100,
        disabledBackgroundColor: colors.neutral300,
        disabledForegroundColor: colors.neutral500,
        minimumSize: Size(sizing.controlTouchMin, sizing.controlPrimary),
        padding: EdgeInsets.symmetric(horizontal: spacing.space5),
        textStyle: typography.label,
        shape: RoundedRectangleBorder(borderRadius: radii.md),
      ),
      child: busy
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (!reduced)
                  SizedBox.square(
                    dimension: sizing.iconSm,
                    child: CircularProgressIndicator(
                      color: colors.lagoon100,
                      strokeWidth: sizing.focusRingWidth,
                    ),
                  )
                else
                  Icon(
                    LucideIcons.hourglass,
                    size: sizing.iconSm,
                    color: colors.lagoon100,
                  ),
                SizedBox(width: spacing.space2),
                Text(label),
              ],
            )
          : Text(label),
    );
  }
}
