/// Shared Agent activity motion presentation
/// (`docs/Envoy/branding.md` § Design Character, § Asset Style Guide →
/// Motion Direction; `docs/Envoy/screens.md` § Shared Assets;
/// `docs/Envoy/screens/03-owner-session.md`, `05-friend-thread.md`;
/// NFR-027).
///
/// The presentation always exposes a text status naming the acting personal
/// agent and its work state. With motion enabled it plays the bundled
/// agent-activity loop; with platform reduce-motion on it renders a static
/// indicator carrying the same status instead, so information is never gated
/// on motion.
library;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../theme/theme.dart';

/// Bundled motion asset paths declared in `pubspec.yaml`.
abstract final class EnvoyMotionAssets {
  /// The approved motion master copied from `.assets/agent-activity-motion/`.
  static const String agentActivityMaster =
      'assets/motion/agent-activity-motion/master.mp4';

  /// A dependency-free 640x360, 10 fps looping transcode of
  /// [agentActivityMaster] for inline playback inside the Flutter widget tree
  /// without adding a video-player plugin dependency.
  static const String agentActivityLoop =
      'assets/motion/agent-activity-motion/loop.webp';
}

/// Shows that a personal agent is working while naming the acting agent.
///
/// [agentName] is the localized identity of the acting agent (for example
/// "Your personal agent (AI)" or "Zoe's personal agent (AI)") and [workState]
/// is the localized work state (for example "working" or "negotiating").
class EnvoyAgentActivityMotion extends StatelessWidget {
  const EnvoyAgentActivityMotion({
    super.key,
    required this.agentName,
    required this.workState,
  }) : assert(agentName != ''),
       assert(workState != '');

  final String agentName;
  final String workState;

  /// The motion master's 16:9 frame.
  static const double aspectRatio = 16 / 9;

  @override
  Widget build(BuildContext context) {
    final EnvoyLocalizations l10n = context.l10n;
    final String statusLabel = l10n.agentActivityStatus(agentName, workState);
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      container: true,
      liveRegion: true,
      label: statusLabel,
      child: ExcludeSemantics(
        child: reduceMotion
            ? _StaticMotionIndicator(label: statusLabel)
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  ClipRRect(
                    borderRadius: context.radii.md,
                    child: ColoredBox(
                      color: context.colors.surfaceSecondary,
                      child: AspectRatio(
                        aspectRatio: aspectRatio,
                        child: Image.asset(
                          EnvoyMotionAssets.agentActivityLoop,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                          errorBuilder: (
                            BuildContext context,
                            Object error,
                            StackTrace? stack,
                          ) => const _MotionFallbackFrame(),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: context.spacing.space3),
                  _StatusLine(label: statusLabel),
                ],
              ),
      ),
    );
  }
}

/// Static reduced-motion replacement for the looping motion asset.
class _StaticMotionIndicator extends StatelessWidget {
  const _StaticMotionIndicator({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceSecondary,
        borderRadius: context.radii.md,
        border: Border.all(color: colors.border),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: spacing.space4,
          vertical: spacing.space3,
        ),
        child: Row(
          children: <Widget>[
            Icon(
              LucideIcons.route,
              size: context.sizing.iconMd,
              color: colors.lagoon900,
            ),
            SizedBox(width: spacing.space3),
            Expanded(
              child: Text(
                label,
                style: context.typography.label.copyWith(
                  color: colors.lagoon900,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Icon(
          LucideIcons.bot,
          size: context.sizing.iconSm,
          color: context.colors.neutral700,
        ),
        SizedBox(width: context.spacing.space2),
        Expanded(
          child: Text(
            label,
            style: context.typography.label.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

class _MotionFallbackFrame extends StatelessWidget {
  const _MotionFallbackFrame();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceSecondary,
        borderRadius: context.radii.md,
      ),
      child: Center(
        child: Icon(
          LucideIcons.route,
          size: context.sizing.iconLg,
          color: colors.lagoon900,
        ),
      ),
    );
  }
}
