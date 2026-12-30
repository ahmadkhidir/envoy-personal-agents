/// Designed launch surface shown at `/` while the app shell resolves the
/// session and gates (`docs/Envoy/screens.md` § Navigation Map;
/// `docs/Envoy/user-flow.md` § Global Flows → Authentication gate; `C-003`,
/// `C-050`; NFR-027).
///
/// The brand mark and product name own the first view, with a calm progress
/// indicator below and one live-region announcement for screen readers. All
/// spacing, type, colour, radius, and elevation come from `lib/theme/`.
library;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../theme/theme.dart';
import 'l10n/app_shell_l10n.dart';

/// Launch destination for [AppRoutes.launch] (`/`).
class AppLaunchSurface extends StatelessWidget {
  const AppLaunchSurface({super.key});

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;
    final EnvoyRadii radii = context.radii;
    final EnvoyTypography typography = context.typography;
    final EnvoyLocalizations l10n = context.l10n;
    final AppShellLocalizations shellL10n = context.appShellL10n;
    final Widget mark = Image.asset(
      'assets/brand/master.png',
      width: sizing.controlPrimary * 2,
      height: sizing.controlPrimary * 2,
      fit: BoxFit.contain,
      semanticLabel: l10n.appName,
      errorBuilder: (BuildContext context, Object error, StackTrace? stack) {
        return Icon(
          LucideIcons.messageSquare,
          size: sizing.iconLg,
          color: colors.lagoon700,
        );
      },
    );
    return Scaffold(
      key: const ValueKey<String>('app-launch-surface'),
      backgroundColor: colors.surface,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(spacing.space5),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: spacing.space8 * 12),
              child: Semantics(
                container: true,
                liveRegion: true,
                label: shellL10n.appShellLaunchSemantics,
                child: ExcludeSemantics(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      DecoratedBox(
                        decoration: context.elevation.shadow1.decoration(
                          color: colors.surface,
                          borderRadius: radii.lg,
                        ),
                        child: Padding(
                          padding: EdgeInsets.all(spacing.space4),
                          child: mark,
                        ),
                      ),
                      SizedBox(height: spacing.space5),
                      Text(
                        l10n.appName,
                        textAlign: TextAlign.center,
                        style: typography.display.copyWith(
                          color: colors.textPrimary,
                        ),
                      ),
                      SizedBox(height: spacing.space2),
                      Text(
                        shellL10n.appShellLaunchMessage,
                        textAlign: TextAlign.center,
                        style: typography.body.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                      SizedBox(height: spacing.space6),
                      SizedBox(
                        width: sizing.iconLg,
                        height: sizing.iconLg,
                        child: CircularProgressIndicator(
                          strokeWidth: sizing.focusRingWidth,
                          color: colors.lagoon700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
