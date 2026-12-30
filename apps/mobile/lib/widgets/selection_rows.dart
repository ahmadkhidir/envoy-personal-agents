/// Shared checkbox and toggle rows for consent, settings, and forms
/// (`docs/Envoy/branding.md` § Accessibility; NFR-027).
///
/// Both rows keep the minimum touch target, merge title, description, and
/// control into one screen-reader node, and treat colour as secondary to the
/// control state and text.
library;

import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Checkbox row with title, optional description, and inline error text.
class EnvoyCheckboxRow extends StatelessWidget {
  const EnvoyCheckboxRow({
    super.key,
    required this.title,
    required this.value,
    this.description,
    this.onChanged,
    this.errorText,
  });

  final String title;
  final String? description;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final bool enabled = onChanged != null;
    final TextStyle titleStyle = context.typography.body.copyWith(
      color: enabled ? colors.textPrimary : colors.neutral500,
    );
    final TextStyle descriptionStyle = context.typography.caption.copyWith(
      color: enabled ? colors.textSecondary : colors.neutral500,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        MergeSemantics(
          child: CheckboxListTile(
            value: value,
            onChanged: enabled
                ? (bool? next) => onChanged!(next ?? false)
                : null,
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.symmetric(
              horizontal: context.spacing.space2,
            ),
            activeColor: colors.lagoon700,
            checkColor: colors.lagoon100,
            shape: RoundedRectangleBorder(borderRadius: context.radii.sm),
            title: Text(title, style: titleStyle),
            subtitle: description == null
                ? null
                : Text(description!, style: descriptionStyle),
          ),
        ),
        if (errorText != null)
          Padding(
            padding: EdgeInsets.only(
              left: context.spacing.space3,
              right: context.spacing.space3,
              top: context.spacing.space1,
            ),
            child: Text(
              errorText!,
              style: context.typography.caption.copyWith(
                color: colors.danger700,
              ),
            ),
          ),
      ],
    );
  }
}

/// Switch row with title, optional description, and inline error text.
class EnvoySwitchRow extends StatelessWidget {
  const EnvoySwitchRow({
    super.key,
    required this.title,
    required this.value,
    this.description,
    this.onChanged,
    this.errorText,
  });

  final String title;
  final String? description;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final bool enabled = onChanged != null;
    final TextStyle titleStyle = context.typography.body.copyWith(
      color: enabled ? colors.textPrimary : colors.neutral500,
    );
    final TextStyle descriptionStyle = context.typography.caption.copyWith(
      color: enabled ? colors.textSecondary : colors.neutral500,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        MergeSemantics(
          child: SwitchListTile(
            value: value,
            onChanged: enabled
                ? (bool? next) => onChanged!(next ?? false)
                : null,
            contentPadding: EdgeInsets.symmetric(
              horizontal: context.spacing.space2,
            ),
            activeThumbColor: colors.lagoon100,
            activeTrackColor: colors.lagoon700,
            inactiveThumbColor: colors.neutral100,
            inactiveTrackColor: colors.neutral300,
            shape: RoundedRectangleBorder(borderRadius: context.radii.sm),
            title: Text(title, style: titleStyle),
            subtitle: description == null
                ? null
                : Text(description!, style: descriptionStyle),
          ),
        ),
        if (errorText != null)
          Padding(
            padding: EdgeInsets.only(
              left: context.spacing.space3,
              right: context.spacing.space3,
              top: context.spacing.space1,
            ),
            child: Text(
              errorText!,
              style: context.typography.caption.copyWith(
                color: colors.danger700,
              ),
            ),
          ),
      ],
    );
  }
}
