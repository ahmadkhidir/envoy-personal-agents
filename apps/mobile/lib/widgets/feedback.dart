/// Shared snackbar and inline feedback presentation
/// (`docs/Envoy/branding.md` § Color Palette, § Accessibility; NFR-027).
library;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';
import 'status_pills.dart';

/// Shows a token-styled floating snackbar with optional tone and action.
abstract final class EnvoyFeedback {
  static ScaffoldFeatureController<SnackBar, SnackBarClosedReason> show(
    BuildContext context, {
    required String message,
    EnvoyStatusTone tone = EnvoyStatusTone.info,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final SnackBar snackBar = SnackBar(
      content: EnvoySnackBarContent(message: message, tone: tone),
      action: actionLabel != null && onAction != null
          ? SnackBarAction(
              label: actionLabel,
              textColor: context.colors.lagoon300,
              onPressed: onAction,
            )
          : null,
    );
    return messenger.showSnackBar(snackBar);
  }
}

/// Content row rendered inside [SnackBar]; exposed for widget tests.
class EnvoySnackBarContent extends StatelessWidget {
  const EnvoySnackBarContent({
    super.key,
    required this.message,
    this.tone = EnvoyStatusTone.info,
  });

  final String message;
  final EnvoyStatusTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final TextStyle style =
        Theme.of(context).snackBarTheme.contentTextStyle ??
        context.typography.body.copyWith(color: colors.neutral100);
    final IconData icon = switch (tone) {
      EnvoyStatusTone.success => LucideIcons.circleCheck,
      EnvoyStatusTone.warning => LucideIcons.triangleAlert,
      EnvoyStatusTone.danger => LucideIcons.circleAlert,
      EnvoyStatusTone.neutral || EnvoyStatusTone.info => LucideIcons.info,
    };
    return Semantics(
      liveRegion: true,
      child: Row(
        children: [
          Icon(icon, size: context.sizing.iconSm, color: style.color),
          SizedBox(width: context.spacing.space2),
          Expanded(child: Text(message, style: style)),
        ],
      ),
    );
  }
}
