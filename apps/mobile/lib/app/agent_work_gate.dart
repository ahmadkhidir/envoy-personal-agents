import 'package:material_ui/material_ui.dart';

import '../core/contracts/contract_enums.dart';
import '../theme/theme.dart';
import '../widgets/notice_banner.dart';
import 'app_shell_controller.dart';

/// Current availability of new personal agent work for an agent surface.
class AgentWorkAvailability {
  const AgentWorkAvailability({required this.allowed, this.refusalReason});

  final bool allowed;

  /// Owner-readable reason shown when new agent work is refused.
  final String? refusalReason;
}

/// Refuses new personal agent work when the shell state blocks it.
///
/// The builder receives [AgentWorkAvailability] so its controls can adopt their
/// disabled styling. When blocked, the gate also blocks pointer interaction,
/// disables semantics, and shows the refusal reason with an optional Settings
/// action (`FEAT-001`, `FEAT-014`).
class AgentWorkGate extends StatelessWidget {
  const AgentWorkGate({
    super.key,
    required this.controller,
    required this.builder,
    this.onOpenSettings,
    this.showNotice = true,
  });

  final AppShellController controller;
  final Widget Function(
    BuildContext context,
    AgentWorkAvailability availability,
  )
  builder;
  final VoidCallback? onOpenSettings;
  final bool showNotice;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (BuildContext context, Widget? _) {
        final String? reason = controller.agentWorkRefusalReason;
        final AgentWorkAvailability availability = AgentWorkAvailability(
          allowed: reason == null,
          refusalReason: reason,
        );
        final Widget surface = Semantics(
          enabled: availability.allowed,
          child: AbsorbPointer(
            absorbing: !availability.allowed,
            child: builder(context, availability),
          ),
        );
        if (availability.allowed || !showNotice) {
          return surface;
        }
        final spacing = context.spacing;
        final bool severe =
            controller.agentStatus == PersonalAgentStatus.suspended;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            EnvoyNoticeBanner(
              tone: severe ? EnvoyNoticeTone.danger : EnvoyNoticeTone.warning,
              icon: Icons.block_rounded,
              title: "Your personal agent can't start new work",
              message: reason!,
              actionLabel: onOpenSettings == null ? null : 'Open Settings',
              onAction: onOpenSettings,
            ),
            SizedBox(height: spacing.space3),
            surface,
          ],
        );
      },
    );
  }
}
