import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';
import 'notice_banner.dart';

/// Opens the shared destructive confirmation modal.
///
/// Resolves `true` only when the destructive action completes (or is confirmed
/// immediately when no [onConfirm] callback is supplied). Cancelling, backing
/// out, or dismissing resolves `false`. When [isOffline] is true the confirm
/// action is disabled with the stated [offlineReason].
Future<bool> showEnvoyDestructiveConfirmation(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Cancel',
  String? semanticLabel,
  bool isOffline = false,
  String offlineReason = "You're offline. Reconnect to continue.",
  Future<void> Function()? onConfirm,
  String Function(Object error)? describeError,
}) async {
  final bool? confirmed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext dialogContext) {
      return EnvoyDestructiveConfirmation(
        title: title,
        message: message,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        semanticLabel: semanticLabel,
        isOffline: isOffline,
        offlineReason: offlineReason,
        onConfirm: onConfirm,
        describeError: describeError,
      );
    },
  );
  return confirmed ?? false;
}

/// Modal confirmation shown before a destructive action.
///
/// Owns the submitting lock, inline failure with retry, and the offline
/// disabled state declared for destructive confirmations across the screen
/// library (`docs/Envoy/screens.md` § Destructive confirmation).
class EnvoyDestructiveConfirmation extends StatefulWidget {
  const EnvoyDestructiveConfirmation({
    super.key,
    required this.title,
    required this.message,
    required this.confirmLabel,
    this.cancelLabel = 'Cancel',
    this.semanticLabel,
    this.isOffline = false,
    this.offlineReason = "You're offline. Reconnect to continue.",
    this.onConfirm,
    this.describeError,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final String? semanticLabel;
  final bool isOffline;
  final String offlineReason;
  final Future<void> Function()? onConfirm;
  final String Function(Object error)? describeError;

  @override
  State<EnvoyDestructiveConfirmation> createState() =>
      _EnvoyDestructiveConfirmationState();
}

class _EnvoyDestructiveConfirmationState
    extends State<EnvoyDestructiveConfirmation> {
  bool _isSubmitting = false;
  String? _errorMessage;

  Future<void> _confirm() async {
    if (_isSubmitting || widget.isOffline) {
      return;
    }
    final Future<void> Function()? action = widget.onConfirm;
    if (action == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      await action();
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isSubmitting = false;
        _errorMessage =
            widget.describeError?.call(error) ??
            "We couldn't complete that. Try again.";
      });
    }
  }

  void _cancel() {
    if (_isSubmitting) {
      return;
    }
    Navigator.of(context).pop(false);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final typography = context.typography;
    final bool reduced = context.motion.isReduced;

    return PopScope(
      canPop: !_isSubmitting,
      child: Dialog(
        backgroundColor: colors.surface,
        surfaceTintColor: colors.surface,
        shape: RoundedRectangleBorder(borderRadius: radii.lg),
        insetPadding: EdgeInsets.symmetric(
          horizontal: spacing.space4,
          vertical: spacing.space5,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: sizing.controlPrimary * 11),
          child: SingleChildScrollView(
            padding: EdgeInsets.all(spacing.space5),
            child: Semantics(
              namesRoute: true,
              scopesRoute: true,
              explicitChildNodes: true,
              label: widget.semanticLabel ?? widget.title,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      ExcludeSemantics(
                        child: Icon(
                          LucideIcons.triangleAlert,
                          size: sizing.iconLg,
                          color: colors.danger700,
                        ),
                      ),
                      SizedBox(width: spacing.space3),
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            widget.title,
                            style: typography.title.copyWith(
                              color: colors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: spacing.space4),
                  Text(
                    widget.message,
                    style: typography.body.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                  if (widget.isOffline) ...<Widget>[
                    SizedBox(height: spacing.space4),
                    EnvoyNoticeBanner(
                      tone: EnvoyNoticeTone.warning,
                      icon: LucideIcons.cloudOff,
                      message: widget.offlineReason,
                      liveRegion: false,
                    ),
                  ],
                  if (_errorMessage != null) ...<Widget>[
                    SizedBox(height: spacing.space4),
                    EnvoyNoticeBanner(
                      tone: EnvoyNoticeTone.danger,
                      icon: LucideIcons.circleAlert,
                      message: _errorMessage!,
                    ),
                  ],
                  SizedBox(height: spacing.space5),
                  OutlinedButton(
                    onPressed: _isSubmitting ? null : _cancel,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colors.lagoon700,
                      disabledForegroundColor: colors.neutral500,
                      side: BorderSide(color: colors.border),
                      minimumSize: Size(
                        sizing.controlTouchMin,
                        sizing.controlPrimary,
                      ),
                      padding: EdgeInsets.symmetric(horizontal: spacing.space5),
                      textStyle: typography.label,
                      shape: RoundedRectangleBorder(borderRadius: radii.md),
                    ),
                    child: Text(widget.cancelLabel),
                  ),
                  SizedBox(height: spacing.space2),
                  FilledButton(
                    onPressed: widget.isOffline || _isSubmitting
                        ? null
                        : _confirm,
                    style: FilledButton.styleFrom(
                      backgroundColor: colors.danger700,
                      foregroundColor: colors.danger100,
                      disabledBackgroundColor: colors.neutral300,
                      disabledForegroundColor: colors.neutral500,
                      minimumSize: Size(
                        sizing.controlTouchMin,
                        sizing.controlPrimary,
                      ),
                      padding: EdgeInsets.symmetric(horizontal: spacing.space5),
                      textStyle: typography.label,
                      shape: RoundedRectangleBorder(borderRadius: radii.md),
                    ),
                    child: _isSubmitting
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              if (!reduced)
                                SizedBox.square(
                                  dimension: sizing.iconSm,
                                  child: CircularProgressIndicator(
                                    color: colors.danger100,
                                    strokeWidth: sizing.focusRingWidth,
                                  ),
                                )
                              else
                                Icon(
                                  LucideIcons.hourglass,
                                  size: sizing.iconSm,
                                  color: colors.danger100,
                                ),
                              SizedBox(width: spacing.space2),
                              const Text('Working…'),
                            ],
                          )
                        : Text(widget.confirmLabel),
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
