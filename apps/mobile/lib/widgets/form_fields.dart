/// Shared form fields for every screen, including password and
/// verification-code inputs (`docs/Envoy/branding.md` § Accessibility,
/// § Internationalization & Localization; NFR-027).
///
/// Inputs inherit the theme's input decoration and colour tokens, label every
/// field, keep the minimum touch target for suffix controls, and surface
/// inline validation errors without colour-only signals.
library;

import 'package:flutter/services.dart'
    show
        FilteringTextInputFormatter,
        LengthLimitingTextInputFormatter,
        TextInputFormatter;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../theme/theme.dart';

/// Text input with label, helper, and inline error slots.
class EnvoyTextField extends StatelessWidget {
  const EnvoyTextField({
    super.key,
    required this.label,
    this.hint,
    this.helper,
    this.errorText,
    this.controller,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.inputFormatters,
    this.obscureText = false,
    this.enabled = true,
    this.readOnly = false,
    this.maxLength,
    this.maxLines = 1,
    this.minLines,
    this.textAlign = TextAlign.start,
    this.suffixIcon,
    this.prefixIcon,
    this.enableSuggestions = true,
    this.autocorrect = true,
    this.showCounter = false,
  });

  final String label;
  final String? hint;
  final String? helper;
  final String? errorText;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;
  final bool obscureText;
  final bool enabled;
  final bool readOnly;
  final int? maxLength;
  final int maxLines;
  final int? minLines;
  final TextAlign textAlign;
  final Widget? suffixIcon;
  final Widget? prefixIcon;
  final bool enableSuggestions;
  final bool autocorrect;
  final bool showCounter;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      autofillHints: enabled ? autofillHints : null,
      inputFormatters: inputFormatters,
      obscureText: obscureText,
      enabled: enabled,
      readOnly: readOnly,
      maxLength: maxLength,
      maxLines: obscureText ? 1 : maxLines,
      minLines: obscureText ? 1 : minLines,
      textAlign: textAlign,
      enableSuggestions: enabled && enableSuggestions,
      autocorrect: enabled && autocorrect,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helper,
        errorText: errorText,
        suffixIcon: suffixIcon,
        prefixIcon: prefixIcon,
        counterText: showCounter || maxLength == null ? null : '',
      ),
    );
  }
}

/// One selectable option for [EnvoySelectField].
class EnvoySelectOption {
  const EnvoySelectOption({required this.value, required this.label});

  final String value;
  final String label;
}

/// Select input with label, helper, and inline error slots.
class EnvoySelectField extends StatelessWidget {
  const EnvoySelectField({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    this.helper,
    this.errorText,
    this.onChanged,
    this.enabled = true,
    this.focusNode,
  });

  final String label;
  final String value;
  final List<EnvoySelectOption> options;
  final String? helper;
  final String? errorText;
  final ValueChanged<String>? onChanged;
  final bool enabled;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final typography = context.typography;
    final bool interactive = enabled && onChanged != null;
    return KeyedSubtree(
      key: ValueKey<String>('$label::$value'),
      child: DropdownButtonFormField<String>(
        initialValue: value,
        focusNode: focusNode,
        isExpanded: true,
        itemHeight: null,
        borderRadius: context.radii.md,
        dropdownColor: colors.surface,
        iconEnabledColor: colors.neutral700,
        iconDisabledColor: colors.neutral500,
        iconSize: context.sizing.iconSm,
        style: typography.body.copyWith(
          color: interactive ? colors.textPrimary : colors.neutral500,
        ),
        decoration: InputDecoration(
          labelText: label,
          helperText: helper,
          errorText: errorText,
        ),
        onChanged: interactive
            ? (String? next) {
                if (next != null) {
                  onChanged!(next);
                }
              }
            : null,
        items: <DropdownMenuItem<String>>[
          for (final EnvoySelectOption option in options)
            DropdownMenuItem<String>(
              value: option.value,
              child: Text(
                option.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
    );
  }
}

/// Password input with a localized show/hide visibility toggle.
class EnvoyPasswordField extends StatefulWidget {
  const EnvoyPasswordField({
    super.key,
    required this.label,
    this.hint,
    this.helper,
    this.errorText,
    this.controller,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.enabled = true,
    this.textInputAction,
    this.autofillHints,
    this.isNewPassword = false,
  });

  final String label;
  final String? hint;
  final String? helper;
  final String? errorText;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;

  /// Uses new-password autofill semantics when creating or changing a secret.
  final bool isNewPassword;

  @override
  State<EnvoyPasswordField> createState() => _EnvoyPasswordFieldState();
}

class _EnvoyPasswordFieldState extends State<EnvoyPasswordField> {
  bool _obscured = true;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final String toggleLabel = _obscured
        ? l10n.passwordShow
        : l10n.passwordHide;
    final Iterable<String> hints =
        widget.autofillHints ??
        <String>[
          if (widget.isNewPassword)
            AutofillHints.newPassword
          else
            AutofillHints.password,
        ];
    return EnvoyTextField(
      label: widget.label,
      hint: widget.hint,
      helper: widget.helper,
      errorText: widget.errorText,
      controller: widget.controller,
      focusNode: widget.focusNode,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      enabled: widget.enabled,
      obscureText: _obscured,
      autocorrect: false,
      enableSuggestions: false,
      textInputAction: widget.textInputAction,
      autofillHints: hints,
      suffixIcon: IconButton(
        tooltip: toggleLabel,
        onPressed: widget.enabled
            ? () => setState(() => _obscured = !_obscured)
            : null,
        icon: Icon(
          _obscured ? LucideIcons.eye : LucideIcons.eyeOff,
          size: context.sizing.iconSm,
          color: widget.enabled
              ? context.colors.neutral700
              : context.colors.neutral500,
        ),
      ),
    );
  }
}

/// One-time email verification code input.
///
/// Accepts digits only, caps entry at [length], requests the platform
/// one-time-code autofill hint, and labels the field for screen readers.
class EnvoyVerificationCodeField extends StatelessWidget {
  const EnvoyVerificationCodeField({
    super.key,
    required this.label,
    this.hint,
    this.helper,
    this.errorText,
    this.controller,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.enabled = true,
    this.length = 6,
  });

  final String label;
  final String? hint;
  final String? helper;
  final String? errorText;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;
  final int length;

  @override
  Widget build(BuildContext context) {
    return EnvoyTextField(
      label: label,
      hint: hint,
      helper: helper,
      errorText: errorText,
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      enabled: enabled,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.done,
      autofillHints: const <String>[AutofillHints.oneTimeCode],
      inputFormatters: <TextInputFormatter>[
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(length),
      ],
      maxLength: length,
      textAlign: TextAlign.center,
      autocorrect: false,
      enableSuggestions: false,
    );
  }
}
