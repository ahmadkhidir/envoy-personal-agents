/// Shared owner and personal-agent message disclosure
/// (`docs/Envoy/branding.md` § Accessibility, § Design Character;
/// `docs/Envoy/screens/03-owner-session.md`, `05-friend-thread.md`,
/// `08-approvals.md`; NFR-025, NFR-027; `apps/mobile/AGENTS.md`
/// § Operational invariants → Agent disclosure).
///
/// Every personal agent message, approval requester, thread, notification, and
/// action-log row renders the acting personal agent identity with its AI marker
/// and exposes that identity to screen readers. Owner takeover messages render
/// as the owner's, never as an agent's.
library;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../theme/theme.dart';

/// Who sent a message in an owner session or friend thread.
enum EnvoyMessageSenderKind { owner, personalAgent }

/// Screen-reader and visible identity for an acting personal agent.
///
/// When [agentOwnerName] is null the agent belongs to the current owner and
/// renders as "Your personal agent (AI)"; otherwise it renders as
/// "{agentOwnerName}'s personal agent (AI)". [agentId] is always part of the
/// screen-reader identity so the acting agent is never anonymous.
class EnvoyAgentDisclosure extends StatelessWidget {
  const EnvoyAgentDisclosure({
    super.key,
    required this.agentId,
    this.agentOwnerName,
  }) : assert(agentId != ''),
       assert(agentOwnerName == null || agentOwnerName != '');

  final String agentId;

  /// Display name of the agent's owner; null for the current owner's agent.
  final String? agentOwnerName;

  @override
  Widget build(BuildContext context) {
    final EnvoyLocalizations l10n = context.l10n;
    final String? ownerName = agentOwnerName;
    final String visibleLabel = ownerName == null
        ? l10n.agentIdentityOwn
        : l10n.agentIdentityOther(ownerName);
    final String semanticLabel = ownerName == null
        ? l10n.agentIdentityOwnSemantics(agentId)
        : l10n.agentIdentityOtherSemantics(ownerName, agentId);
    return _DisclosureRow(
      icon: LucideIcons.bot,
      label: visibleLabel,
      semanticLabel: semanticLabel,
    );
  }
}

/// Sender header for an owner or personal-agent message.
///
/// Personal-agent messages delegate to [EnvoyAgentDisclosure] so the AI marker
/// and acting-agent semantics always ship together. Owner messages render as
/// the owner's: "You" for the current owner or "{name} (owner)" for another
/// owner during a friend-thread takeover.
class EnvoyMessageDisclosure extends StatelessWidget {
  const EnvoyMessageDisclosure({
    super.key,
    required this.sender,
    this.ownerDisplayName,
    this.agentId,
    this.agentOwnerName,
  }) : assert(
         sender == EnvoyMessageSenderKind.personalAgent
             ? agentId != null && agentId != '' && ownerDisplayName == null
             : agentId == null && agentOwnerName == null,
       );

  final EnvoyMessageSenderKind sender;

  /// Display name of the sending owner; null renders as "You".
  final String? ownerDisplayName;

  /// Personal agent reference; required for [EnvoyMessageSenderKind.personalAgent].
  final String? agentId;

  /// Owner display name for another owner's personal agent; null for the
  /// current owner's agent.
  final String? agentOwnerName;

  @override
  Widget build(BuildContext context) {
    if (sender == EnvoyMessageSenderKind.personalAgent) {
      return EnvoyAgentDisclosure(
        agentId: agentId!,
        agentOwnerName: agentOwnerName,
      );
    }
    final EnvoyLocalizations l10n = context.l10n;
    final String? displayName = ownerDisplayName;
    final bool hasOwnerName = displayName != null && displayName.isNotEmpty;
    return _DisclosureRow(
      icon: LucideIcons.userRound,
      label: hasOwnerName
          ? l10n.messageDisclosureOwner(displayName)
          : l10n.messageDisclosureYou,
      semanticLabel: hasOwnerName
          ? l10n.messageDisclosureOwnerSemantics(displayName)
          : l10n.messageDisclosureYouSemantics,
    );
  }
}

class _DisclosureRow extends StatelessWidget {
  const _DisclosureRow({
    required this.icon,
    required this.label,
    required this.semanticLabel,
  });

  final IconData icon;
  final String label;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: semanticLabel,
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              icon,
              size: context.sizing.iconSm,
              color: context.colors.neutral700,
            ),
            SizedBox(width: context.spacing.space1),
            Flexible(
              child: Text(
                label,
                style: context.typography.caption.copyWith(
                  color: context.colors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
