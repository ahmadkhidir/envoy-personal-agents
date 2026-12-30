/// Shared destructive confirmation modal
/// (`docs/Envoy/screens.md` § Shared Assets; `apps/mobile/AGENTS.md` platform
/// craft and offline invariants; NFR-027).
///
/// The modal blocks until confirmed or cancelled, disables both actions while
/// confirming to prevent duplicate submits, shows an inline error with retry
/// when confirmation fails, and disables confirmation with a stated reason
/// while offline.
library;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../theme/theme.dart';
import 'buttons.dart';
import 'notice_banner.dart';

/// Opens a destructive confirmation modal and returns whether the owner
/// confirmed the action.
///
/// When [onConfirm] is provided the modal runs it, keeps the dialog open on
/// failure with inline retry, and closes only after it succeeds. When
/// [onConfirm] is null, confirming closes the dialog and returns true so the
/// caller can perform the destructive action itself.
Future<bool> showEnvoyDestructiveConfirmation(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String? consequence,
  String? cancelLabel,
  Future<void> Function()? onConfirm,
  String? errorMessage,
  bool isOffline = false,
  String? offlineReason,
}) async {
  final bool? result = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) {
      return EnvoyDestructiveConfirmation(
        title: title,
        message: message,
        confirmLabel: confirmLabel,
        consequence: consequence,
        cancelLabel: cancelLabel,
        onConfirm: onConfirm,
        errorMessage: errorMessage,
        isOffline: isOffline,
        offlineReason: offlineReason,
      );
    },
  );
  return result ?? false;
}

/// Dialog body for destructive confirmation; exposed for widget tests.
class EnvoyDestructiveConfirmation extends StatefulWidget {
  const EnvoyDestructiveConfirmation({
    super.key,
    required this.title,
    required this.message,
    required this.confirmLabel,
    this.consequence,
    this.cancelLabel,
    this.onConfirm,
    this.errorMessage,
    this.isOffline = false,
    this.offlineReason,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final String? consequence;
  final String? cancelLabel;
  final Future<void> Function()? onConfirm;
  final String? errorMessage;
  final bool isOffline;
  final String? offlineReason;

  @override
  State<EnvoyDestructiveConfirmation> createState() =>
      _EnvoyDestructiveConfirmationState();
}

class _EnvoyDestructiveConfirmationState
    extends State<EnvoyDestructiveConfirmation> {
  bool _submitting = false;
  String? _error;

  bool get _canConfirm => !_submitting && !widget.isOffline;

  Future<void> _confirm() async {
    if (!_canConfirm) {
      return;
    }
    if (widget.onConfirm == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.onConfirm!.call();
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _submitting = false;
        _error =
            widget.errorMessage ?? context.l10n.destructiveConfirmationError;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final spacing = context.spacing;
    final typography = context.typography;
    return PopScope(
      canPop: !_submitting,
      child: AlertDialog(
        backgroundColor: colors.surface,
        surfaceTintColor: colors.surface,
        shape: RoundedRectangleBorder(borderRadius: context.radii.lg),
        insetPadding: EdgeInsets.all(spacing.space4),
        titlePadding: EdgeInsets.fromLTRB(
          spacing.space5,
          spacing.space5,
          spacing.space5,
          spacing.space3,
        ),
        contentPadding: EdgeInsets.only(
          left: spacing.space5,
          right: spacing.space5,
          bottom: spacing.space3,
        ),
        actionsPadding: EdgeInsets.only(
          left: spacing.space5,
          right: spacing.space5,
          bottom: spacing.space5,
        ),
        title: Text(
          widget.title,
          style: typography.title.copyWith(color: colors.textPrimary),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.message,
                style: typography.body.copyWith(color: colors.textSecondary),
              ),
              if (widget.consequence != null) ...[
                SizedBox(height: spacing.space3),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.danger100,
                    borderRadius: context.radii.sm,
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(spacing.space3),
                    child: Text(
                      widget.consequence!,
                      style: typography.body.copyWith(color: colors.danger900),
                    ),
                  ),
                ),
              ],
              if (widget.isOffline) ...[
                SizedBox(height: spacing.space3),
                EnvoyBlockedActionReason(
                  reason:
                      widget.offlineReason ?? l10n.commonReconnectToContinue,
                ),
              ],
              if (_error != null) ...[
                SizedBox(height: spacing.space3),
                Semantics(
                  liveRegion: true,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        LucideIcons.circleAlert,
                        size: context.sizing.iconSm,
                        color: colors.danger700,
                      ),
                      SizedBox(width: spacing.space2),
                      Expanded(
                        child: Text(
                          _error!,
                          style: typography.caption.copyWith(
                            color: colors.danger700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    onPressed: _submitting ? null : _confirm,
                    child: Text(l10n.commonRetry),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _submitting
                ? null
                : () => Navigator.of(context).pop(false),
            child: Text(widget.cancelLabel ?? l10n.commonCancel),
          ),
          EnvoyDestructiveButton(
            label: widget.confirmLabel,
            loading: _submitting,
            onPressed: _canConfirm ? _confirm : null,
          ),
        ],
      ),
    );
  }
}
