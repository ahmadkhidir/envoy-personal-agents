/// Designed route-error view for unknown routes and later-phase destinations
/// that remain declared [AppRoutes] targets without placeholder screens
/// (`docs/Envoy/screens.md` § Navigation Map; `docs/Envoy/branding.md` § Design
/// Character, NFR-027).
///
/// The view names no technical URL or error code. Its primary action returns
/// the owner to an available Phase 1 screen supplied by the router gate.
library;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../theme/theme.dart';
import '../widgets/buttons.dart';
import 'l10n/app_shell_l10n.dart';

/// Route-error destination rendered by `GoRouter.errorBuilder`.
class AppRouteErrorView extends StatelessWidget {
  const AppRouteErrorView({super.key, required this.onReturn});

  /// Returns to an available Phase 1 screen chosen from the current gate.
  final VoidCallback onReturn;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;
    final EnvoyRadii radii = context.radii;
    final EnvoyTypography typography = context.typography;
    final EnvoyLocalizations l10n = context.l10n;
    final AppShellLocalizations shellL10n = context.appShellL10n;
    return Scaffold(
      key: const ValueKey<String>('app-route-error'),
      backgroundColor: colors.surface,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(spacing.space5),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: spacing.space8 * 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Center(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.surfaceSecondary,
                        borderRadius: radii.lg,
                      ),
                      child: Padding(
                        padding: EdgeInsets.all(spacing.space4),
                        child: Icon(
                          LucideIcons.routeOff,
                          size: sizing.iconLg,
                          color: colors.lagoon700,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: spacing.space5),
                  Semantics(
                    container: true,
                    liveRegion: true,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          shellL10n.appShellRouteErrorTitle,
                          textAlign: TextAlign.center,
                          style: typography.title.copyWith(
                            color: colors.textPrimary,
                          ),
                        ),
                        SizedBox(height: spacing.space2),
                        Text(
                          shellL10n.appShellRouteErrorMessage,
                          textAlign: TextAlign.center,
                          style: typography.body.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: spacing.space6),
                  EnvoyPrimaryButton(
                    key: const ValueKey<String>('app-route-error-return'),
                    label: shellL10n.appShellRouteErrorAction,
                    icon: LucideIcons.arrowRight,
                    onPressed: onReturn,
                    expand: true,
                  ),
                  SizedBox(height: spacing.space3),
                  Text(
                    l10n.appName,
                    textAlign: TextAlign.center,
                    style: typography.caption.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
