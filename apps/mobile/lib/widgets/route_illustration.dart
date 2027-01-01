/// Shared route illustration widget for the declared Phase 1 and Phase 2
/// assets (`docs/Envoy/branding.md` § Asset Style Guide → Illustration
/// Direction, § Motion Direction; `docs/Envoy/screens.md` § Shared Assets;
/// `docs/Envoy/screens/02-owner-sessions.md`, `07-memory.md`,
/// `08-approvals.md`, `14-owner-profile.md`; NFR-027).
///
/// Each illustration carries a localized screen-reader label, renders a token-
/// styled fallback if the asset is missing, and collapses its entrance motion
/// to a static image when platform reduce-motion is on.
library;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../theme/theme.dart';

/// The declared Phase 1 and Phase 2 route illustrations in
/// `assets/illustrations/`.
enum EnvoyRouteAsset {
  firstPersonalAgentRoute,
  firstOwnerSignUpRoute,
  personalAgentOnboardingRoute,
  noNotificationsRoute,
  noPrivacyRequestsRoute,
  recoverAccessRoute,
  noFriendConnectionsRoute,
  noSafetyActivityRoute,
  noOwnerSessionsRoute,
  noConfirmedMemoryRoute,
  noApprovalRequestsRoute,
  noOwnerProfileRoute,
}

extension EnvoyRouteAssetDetail on EnvoyRouteAsset {
  /// Bundled asset path declared in `pubspec.yaml`.
  String get assetPath => switch (this) {
    EnvoyRouteAsset.firstPersonalAgentRoute =>
      'assets/illustrations/first-personal-agent-route/master.png',
    EnvoyRouteAsset.firstOwnerSignUpRoute =>
      'assets/illustrations/first-owner-sign-up-route/master.png',
    EnvoyRouteAsset.personalAgentOnboardingRoute =>
      'assets/illustrations/personal-agent-onboarding-route/master.png',
    EnvoyRouteAsset.noNotificationsRoute =>
      'assets/illustrations/no-notifications-route/master.png',
    EnvoyRouteAsset.noPrivacyRequestsRoute =>
      'assets/illustrations/no-privacy-requests-route/master.png',
    EnvoyRouteAsset.recoverAccessRoute =>
      'assets/illustrations/recover-access-route/master.png',
    EnvoyRouteAsset.noFriendConnectionsRoute =>
      'assets/illustrations/no-friend-connections-route/master.png',
    EnvoyRouteAsset.noSafetyActivityRoute =>
      'assets/illustrations/no-safety-activity-route/master.png',
    EnvoyRouteAsset.noOwnerSessionsRoute =>
      'assets/illustrations/no-owner-sessions-route/master.png',
    EnvoyRouteAsset.noConfirmedMemoryRoute =>
      'assets/illustrations/no-confirmed-memory-route/master.png',
    EnvoyRouteAsset.noApprovalRequestsRoute =>
      'assets/illustrations/no-approval-requests-route/master.png',
    EnvoyRouteAsset.noOwnerProfileRoute =>
      'assets/illustrations/no-owner-profile-route/master.png',
  };

  /// Localized screen-reader label describing the illustration's purpose.
  String semanticLabel(EnvoyLocalizations l10n) => switch (this) {
    EnvoyRouteAsset.firstPersonalAgentRoute =>
      l10n.illustrationFirstPersonalAgentRoute,
    EnvoyRouteAsset.firstOwnerSignUpRoute =>
      l10n.illustrationFirstOwnerSignUpRoute,
    EnvoyRouteAsset.personalAgentOnboardingRoute =>
      l10n.illustrationPersonalAgentOnboardingRoute,
    EnvoyRouteAsset.noNotificationsRoute =>
      l10n.illustrationNoNotificationsRoute,
    EnvoyRouteAsset.noPrivacyRequestsRoute =>
      l10n.illustrationNoPrivacyRequestsRoute,
    EnvoyRouteAsset.recoverAccessRoute => l10n.illustrationRecoverAccessRoute,
    EnvoyRouteAsset.noFriendConnectionsRoute =>
      l10n.illustrationNoFriendConnectionsRoute,
    EnvoyRouteAsset.noSafetyActivityRoute =>
      l10n.illustrationNoSafetyActivityRoute,
    EnvoyRouteAsset.noOwnerSessionsRoute =>
      l10n.illustrationNoOwnerSessionsRoute,
    EnvoyRouteAsset.noConfirmedMemoryRoute =>
      l10n.illustrationNoConfirmedMemoryRoute,
    EnvoyRouteAsset.noApprovalRequestsRoute =>
      l10n.illustrationNoApprovalRequestsRoute,
    EnvoyRouteAsset.noOwnerProfileRoute => l10n.illustrationNoOwnerProfileRoute,
  };
}

/// Renders one [EnvoyRouteAsset] with accessibility and reduced motion.
class EnvoyRouteIllustration extends StatelessWidget {
  const EnvoyRouteIllustration({
    super.key,
    required this.asset,
    this.semanticLabel,
    this.maxWidth,
    this.animate = true,
  });

  final EnvoyRouteAsset asset;

  /// Optional spoken label overriding the asset's default localized label.
  final String? semanticLabel;

  /// Optional maximum width; callers pass a token expression.
  final double? maxWidth;

  /// Disabled automatically when platform reduce-motion is on.
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final String label = semanticLabel ?? asset.semanticLabel(context.l10n);
    final Widget image = Semantics(
      image: true,
      label: label,
      child: ExcludeSemantics(
        child: Image.asset(
          asset.assetPath,
          fit: BoxFit.contain,
          width: double.infinity,
          errorBuilder:
              (BuildContext context, Object error, StackTrace? stack) {
                final colors = context.colors;
                return DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.surfaceSecondary,
                    borderRadius: context.radii.md,
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(context.spacing.space5),
                    child: AspectRatio(
                      aspectRatio: 3 / 2,
                      child: Center(
                        child: Icon(
                          LucideIcons.imageOff,
                          size: context.sizing.iconLg,
                          color: colors.neutral700,
                        ),
                      ),
                    ),
                  ),
                );
              },
        ),
      ),
    );
    final Widget sized = ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: maxWidth ?? context.spacing.space8 * 5,
      ),
      child: image,
    );
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (!animate || reduceMotion) {
      return sized;
    }
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: context.motion.calm,
      curve: context.motion.enterCurve,
      builder: (BuildContext context, double value, Widget? child) {
        return Opacity(opacity: value, child: child);
      },
      child: sized,
    );
  }
}
