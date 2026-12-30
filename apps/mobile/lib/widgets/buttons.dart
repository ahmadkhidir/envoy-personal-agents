/// Shared button controls for every screen
/// (`docs/Envoy/branding.md` § Design System, § Accessibility; NFR-027).
///
/// Every button reads colour, type, sizing, radius, and motion from
/// `lib/theme/` only, meets the minimum touch target, exposes a screen-reader
/// label, and disables itself while [loading] so a duplicate submit cannot
/// fire.
library;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../theme/theme.dart';

/// Filled primary action button.
class EnvoyPrimaryButton extends StatelessWidget {
  const EnvoyPrimaryButton({
    super.key,
    required this.label,
    this.onPressed,
    this.loading = false,
    this.icon,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;

  /// Shows progress and disables the action while a submit is in flight.
  final bool loading;
  final IconData? icon;

  /// Stretches to the available form width when true, otherwise intrinsic.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    return _EnvoyButtonFrame(
      label: label,
      loading: loading,
      enabled: onPressed != null && !loading,
      expand: expand,
      builder: (VoidCallback? handler) => FilledButton(
        onPressed: handler,
        child: _ButtonContent(
          label: label,
          loading: loading,
          icon: icon,
          expand: expand,
          progressColor: context.colors.neutral700,
        ),
      ),
      onPressed: onPressed,
    );
  }
}

/// Outlined secondary action button.
class EnvoySecondaryButton extends StatelessWidget {
  const EnvoySecondaryButton({
    super.key,
    required this.label,
    this.onPressed,
    this.loading = false,
    this.icon,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    return _EnvoyButtonFrame(
      label: label,
      loading: loading,
      enabled: onPressed != null && !loading,
      expand: expand,
      builder: (VoidCallback? handler) => OutlinedButton(
        onPressed: handler,
        child: _ButtonContent(
          label: label,
          loading: loading,
          icon: icon,
          expand: expand,
          progressColor: context.colors.neutral700,
        ),
      ),
      onPressed: onPressed,
    );
  }
}

/// Text-only tertiary/link button.
class EnvoyTextButton extends StatelessWidget {
  const EnvoyTextButton({
    super.key,
    required this.label,
    this.onPressed,
    this.loading = false,
    this.icon,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    return _EnvoyButtonFrame(
      label: label,
      loading: loading,
      enabled: onPressed != null && !loading,
      expand: expand,
      builder: (VoidCallback? handler) => TextButton(
        onPressed: handler,
        child: _ButtonContent(
          label: label,
          loading: loading,
          icon: icon,
          expand: expand,
          progressColor: context.colors.neutral700,
        ),
      ),
      onPressed: onPressed,
    );
  }
}

/// Filled destructive action button used inside destructive confirmations.
class EnvoyDestructiveButton extends StatelessWidget {
  const EnvoyDestructiveButton({
    super.key,
    required this.label,
    this.onPressed,
    this.loading = false,
    this.icon,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final sizing = context.sizing;
    final spacing = context.spacing;
    final typography = context.typography;
    final radii = context.radii;
    return _EnvoyButtonFrame(
      label: label,
      loading: loading,
      enabled: onPressed != null && !loading,
      expand: expand,
      builder: (VoidCallback? handler) => FilledButton(
        onPressed: handler,
        style: FilledButton.styleFrom(
          backgroundColor: colors.danger700,
          foregroundColor: colors.danger100,
          disabledBackgroundColor: colors.neutral300,
          disabledForegroundColor: colors.neutral500,
          minimumSize: Size(sizing.controlTouchMin, sizing.controlPrimary),
          padding: EdgeInsets.symmetric(horizontal: spacing.space5),
          textStyle: typography.label,
          shape: RoundedRectangleBorder(borderRadius: radii.md),
        ),
        child: _ButtonContent(
          label: label,
          loading: loading,
          icon: icon,
          expand: expand,
          progressColor: colors.neutral700,
        ),
      ),
      onPressed: onPressed,
    );
  }
}

class _EnvoyButtonFrame extends StatelessWidget {
  const _EnvoyButtonFrame({
    required this.label,
    required this.loading,
    required this.enabled,
    required this.expand,
    required this.builder,
    required this.onPressed,
  });

  final String label;
  final bool loading;
  final bool enabled;
  final bool expand;
  final Widget Function(VoidCallback? handler) builder;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final Widget button = builder(enabled ? onPressed : null);
    return Semantics(
      button: true,
      enabled: enabled,
      label: loading ? context.l10n.buttonBusySemantics(label) : label,
      onTap: enabled ? onPressed : null,
      excludeSemantics: true,
      child: expand ? SizedBox(width: double.infinity, child: button) : button,
    );
  }
}

class _ButtonContent extends StatelessWidget {
  const _ButtonContent({
    required this.label,
    required this.loading,
    required this.icon,
    required this.expand,
    required this.progressColor,
  });

  final String label;
  final bool loading;
  final IconData? icon;
  final bool expand;
  final Color progressColor;

  @override
  Widget build(BuildContext context) {
    final sizing = context.sizing;
    final spacing = context.spacing;
    final Widget leading;
    if (loading) {
      leading = SizedBox(
        width: sizing.iconSm,
        height: sizing.iconSm,
        child: CircularProgressIndicator(
          strokeWidth: sizing.focusRingWidth,
          color: progressColor,
        ),
      );
    } else if (icon != null) {
      leading = Icon(icon, size: sizing.iconSm);
    } else {
      leading = const SizedBox.shrink();
    }
    return Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (loading || icon != null) ...[
          leading,
          SizedBox(width: spacing.space2),
        ],
        Flexible(
          child: Text(label, textAlign: TextAlign.center, softWrap: true),
        ),
      ],
    );
  }
}

/// Convenience icon-only button used by the navigation shell and overlays.
///
/// The [label] becomes the accessible tooltip and semantic label.
class EnvoyIconButton extends StatelessWidget {
  const EnvoyIconButton({
    super.key,
    required this.icon,
    required this.label,
    this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: label,
      icon: Icon(
        icon,
        size: context.sizing.iconMd,
        color: onPressed == null
            ? context.colors.neutral500
            : context.colors.neutral700,
      ),
    );
  }
}

/// Shared back affordance for screen scaffolds.
class EnvoyBackButton extends StatelessWidget {
  const EnvoyBackButton({super.key, required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return EnvoyIconButton(
      icon: LucideIcons.arrowLeft,
      label: context.l10n.commonBack,
      onPressed: onPressed,
    );
  }
}
