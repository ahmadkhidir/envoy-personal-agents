import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';
import 'envoy_brand_mark.dart';

/// Phase 1 route illustrations copied from `.assets/ASSETS.md`.
///
/// Each entry carries the ledger path the app consumes and the alternative
/// text exposed to screen readers (`docs/Envoy/branding.md` § Accessibility).
enum RouteIllustration {
  firstPersonalAgentRoute(
    assetPath: 'assets/illustrations/first-personal-agent-route/master.png',
    semanticLabel:
        'A personal agent inside a boundary of owner-set rules, connected to '
        'friend agents by flowing routes.',
  ),
  firstOwnerSignUpRoute(
    assetPath: 'assets/illustrations/first-owner-sign-up-route/master.png',
    semanticLabel:
        'An owner verifies an email and accepts the terms before a personal '
        'agent starts working inside the rules.',
  ),
  personalAgentOnboardingRoute(
    assetPath:
        'assets/illustrations/personal-agent-onboarding-route/master.png',
    semanticLabel:
        'Two personal agents meet through a consent knot on one flowing route.',
  ),
  noNotificationsRoute(
    assetPath: 'assets/illustrations/no-notifications-route/master.png',
    semanticLabel:
        'A quiet network of personal agent nodes waits beside an open gateway '
        'for the first notification.',
  ),
  noPrivacyRequestsRoute(
    assetPath: 'assets/illustrations/no-privacy-requests-route/master.png',
    semanticLabel:
        'A personal agent sends routes toward export, correction, and erasure '
        'request markers.',
  ),
  recoverAccessRoute(
    assetPath: 'assets/illustrations/recover-access-route/master.png',
    semanticLabel:
        'A recovery envelope opens a route that reconnects an isolated '
        'personal agent with companion agents.',
  ),
  noFriendConnectionsRoute(
    assetPath: 'assets/illustrations/no-friend-connections-route/master.png',
    semanticLabel:
        'Two personal agents wait on opposite sides of an open consent link, '
        'pointing toward an invitation to connect.',
  ),
  noSafetyActivityRoute(
    assetPath: 'assets/illustrations/no-safety-activity-route/master.png',
    semanticLabel:
        'A calm safety route connects personal agents to an open support node.',
  );

  const RouteIllustration({
    required this.assetPath,
    required this.semanticLabel,
  });

  /// App asset path copied from `.assets/`.
  final String assetPath;

  /// Default screen-reader alternative text.
  final String semanticLabel;
}

/// Renders one declared route illustration from the asset ledger.
///
/// The widget uses the bounded image box, exposes an accessible label, and
/// falls back to the brand mark if an asset cannot be decoded.
class EnvoyRouteIllustration extends StatelessWidget {
  const EnvoyRouteIllustration({
    super.key,
    required this.illustration,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.semanticLabel,
  });

  final RouteIllustration illustration;
  final double? width;
  final double? height;
  final BoxFit fit;

  /// Overrides the ledger alternative text. Pass an empty string when the
  /// illustration repeats adjacent copy and should be hidden from semantics.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final String label = semanticLabel ?? illustration.semanticLabel;
    final bool decorative = label.isEmpty;
    final sizing = context.sizing;
    return Image.asset(
      illustration.assetPath,
      width: width,
      height: height,
      fit: fit,
      semanticLabel: decorative ? null : label,
      excludeFromSemantics: decorative,
      errorBuilder: (context, error, stackTrace) {
        return Center(
          child: EnvoyBrandMark(
            size: sizing.iconLg * 2,
            semanticLabel: decorative ? null : label,
          ),
        );
      },
    );
  }
}
