/// Contextual bottom sheets for Screen 4 `/friends`
/// (`docs/Envoy/screens/04-friend-connections.md`; `FEAT-011`).
///
/// Each sheet owns its submitting lock, inline error with retry, and offline
/// disabled state, keeps safety actions inside the row overflow flow, and
/// closes only after the server confirms the change.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/contracts/contracts.dart';
import '../../../core/offline/offline.dart';
import '../../../theme/theme.dart';
import '../../../widgets/notice_banner.dart';
import 'friend_connections_controller.dart';

/// Actions reachable from a friendship row overflow sheet.
enum FriendOverflowAction { removeFriend, blockOrWithdraw, reportOrBlock }

/// Opens a modal bottom sheet with the shared surface, radius, and
/// reduced-motion treatment.
Future<T?> showFriendSheet<T>(BuildContext context, Widget child) {
  final colors = context.colors;
  final radii = context.radii;
  final bool reduced = context.motion.isReduced;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: colors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(radii.radiusLg)),
    ),
    sheetAnimationStyle: reduced ? AnimationStyle.noAnimation : null,
    builder: (BuildContext sheetContext) {
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.9,
          ),
          child: child,
        ),
      );
    },
  );
}

/// Row overflow menu; safety actions stay inside the row sheet.
class FriendOverflowSheet extends StatelessWidget {
  const FriendOverflowSheet({
    super.key,
    required this.displayName,
    required this.canRemoveFriend,
    this.offlineNotice,
  });

  final String displayName;
  final bool canRemoveFriend;
  final String? offlineNotice;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final typography = context.typography;

    Widget tile({
      required Key key,
      required IconData icon,
      required String label,
      required String helper,
      required FriendOverflowAction action,
      bool destructive = false,
    }) {
      final Color foreground = destructive
          ? colors.danger700
          : colors.textPrimary;
      return ListTile(
        key: key,
        minTileHeight: sizing.controlTouchMin,
        contentPadding: EdgeInsets.symmetric(horizontal: spacing.space2),
        leading: Icon(icon, size: sizing.iconMd, color: foreground),
        title: Text(
          label,
          style: typography.body.copyWith(
            color: foreground,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          helper,
          style: typography.caption.copyWith(color: colors.textSecondary),
        ),
        onTap: () => Navigator.of(context).pop(action),
      );
    }

    return SingleChildScrollView(
      padding: EdgeInsets.all(spacing.space4),
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Semantics(
              header: true,
              child: Text(
                'Actions for $displayName',
                style: typography.title.copyWith(color: colors.textPrimary),
              ),
            ),
            SizedBox(height: spacing.space2),
            if (offlineNotice != null) ...<Widget>[
              EnvoyNoticeBanner(
                tone: EnvoyNoticeTone.neutral,
                icon: LucideIcons.cloudOff,
                message: offlineNotice!,
                liveRegion: false,
              ),
              SizedBox(height: spacing.space3),
            ],
            if (canRemoveFriend)
              tile(
                key: const ValueKey<String>('friend-overflow-remove'),
                icon: LucideIcons.userMinus,
                label: 'Remove friend',
                helper: 'Stops future personal agent contact for this pair.',
                action: FriendOverflowAction.removeFriend,
                destructive: true,
              ),
            tile(
              key: const ValueKey<String>('friend-overflow-block-withdraw'),
              icon: LucideIcons.circlePause,
              label: 'Block or withdraw consent',
              helper: 'Stops personal agent contact now or withdraws consent.',
              action: FriendOverflowAction.blockOrWithdraw,
              destructive: true,
            ),
            tile(
              key: const ValueKey<String>('friend-overflow-report'),
              icon: LucideIcons.flag,
              label: 'Report or block friend',
              helper: 'File a safety report or block this owner.',
              action: FriendOverflowAction.reportOrBlock,
              destructive: true,
            ),
            SizedBox(height: spacing.space3),
            _SheetTextButton(
              key: const ValueKey<String>('friend-overflow-cancel'),
              label: 'Cancel',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}

enum _BlockWithdrawAction { block, withdraw }

/// Block or withdraw consent sheet (`FEAT-002`, `FEAT-011`).
class BlockOrWithdrawSheet extends ConsumerStatefulWidget {
  const BlockOrWithdrawSheet({
    super.key,
    required this.view,
  });

  final FriendshipView view;

  @override
  ConsumerState<BlockOrWithdrawSheet> createState() => _BlockOrWithdrawSheetState();
}

class _BlockOrWithdrawSheetState extends ConsumerState<BlockOrWithdrawSheet> {
  FriendConnectionsController get controller =>
      ref.read(friendConnectionsControllerProvider.notifier);
  bool _isSubmitting = false;
  String? _errorMessage;
  _BlockWithdrawAction? _failedAction;

  bool get _offline =>
      !controller.canWrite(OfflineActionKind.safetyMutation);

  String get _disabledReason =>
      controller.writeBlockReason(OfflineActionKind.safetyMutation) ??
      "You're offline. Reconnect to change this connection.";

  Future<void> _run(_BlockWithdrawAction action) async {
    if (_isSubmitting) {
      return;
    }
    if (_offline) {
      setState(() {
        _errorMessage = _disabledReason;
        _failedAction = null;
      });
      return;
    }
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
      _failedAction = null;
    });
    final FriendActionResult result = switch (action) {
      _BlockWithdrawAction.block => await controller.blockFriendship(
        widget.view.friendship.id,
      ),
      _BlockWithdrawAction.withdraw => await controller.withdrawConsent(
        widget.view.friendship.id,
      ),
    };
    if (!mounted) {
      return;
    }
    if (result.isSuccess) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _isSubmitting = false;
      _errorMessage = result.message;
      _failedAction = action;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final typography = context.typography;
    final String name = widget.view.otherAccount.displayName;

    ref.watch(friendConnectionsControllerProvider);
    return Builder(
      builder: (BuildContext context) {
        final bool offline = _offline;
        return _SheetScaffold(
          title: 'Block or withdraw consent',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                'Blocking stops all personal agent contact with $name right '
                'away. Withdrawing consent stops future personal agent '
                'contact until you and $name both consent again.',
                style: typography.body.copyWith(color: colors.textSecondary),
              ),
              if (offline) ...<Widget>[
                SizedBox(height: spacing.space4),
                EnvoyNoticeBanner(
                  tone: EnvoyNoticeTone.neutral,
                  icon: LucideIcons.cloudOff,
                  message: _disabledReason,
                  liveRegion: false,
                ),
              ],
              if (_errorMessage != null) ...<Widget>[
                SizedBox(height: spacing.space4),
                EnvoyNoticeBanner(
                  tone: EnvoyNoticeTone.danger,
                  icon: LucideIcons.circleAlert,
                  message: _errorMessage!,
                  actionLabel: _failedAction == null ? null : 'Try again',
                  onAction: _failedAction == null
                      ? null
                      : () => _run(_failedAction!),
                ),
              ],
              SizedBox(height: spacing.space5),
              _SheetPrimaryButton(
                key: const ValueKey<String>('block-withdraw-block'),
                label: 'Block $name',
                destructive: true,
                busy: _isSubmitting,
                onPressed: offline || _isSubmitting
                    ? null
                    : () => _run(_BlockWithdrawAction.block),
              ),
              SizedBox(height: spacing.space2),
              _SheetSecondaryButton(
                key: const ValueKey<String>('block-withdraw-withdraw'),
                label: 'Withdraw consent',
                onPressed: offline || _isSubmitting
                    ? null
                    : () => _run(_BlockWithdrawAction.withdraw),
              ),
              SizedBox(height: spacing.space2),
              _SheetTextButton(
                key: const ValueKey<String>('block-withdraw-cancel'),
                label: 'Cancel',
                onPressed: _isSubmitting
                    ? null
                    : () => Navigator.of(context).pop(),
              ),
            ],
          ),
        );
      },
    );
  }
}

enum _ReportBlockAction { report, block }

/// Report and block sheet (`FEAT-011`; `C-054`, `C-022`).
class ReportAndBlockSheet extends ConsumerStatefulWidget {
  const ReportAndBlockSheet({
    super.key,
    required this.view,
  });

  final FriendshipView view;

  @override
  ConsumerState<ReportAndBlockSheet> createState() => _ReportAndBlockSheetState();
}

class _ReportAndBlockSheetState extends ConsumerState<ReportAndBlockSheet> {
  FriendConnectionsController get controller =>
      ref.read(friendConnectionsControllerProvider.notifier);
  late final TextEditingController _detailsField;
  ReportReasonChoice _reason = ReportReasonChoice.noReason;
  bool _isSubmitting = false;
  String? _errorMessage;
  _ReportBlockAction? _failedAction;

  bool get _offline =>
      !controller.canWrite(OfflineActionKind.safetyMutation);

  String get _disabledReason =>
      controller.writeBlockReason(OfflineActionKind.safetyMutation) ??
      "You're offline. Reconnect to report or block.";

  @override
  void initState() {
    super.initState();
    _detailsField = TextEditingController();
  }

  @override
  void dispose() {
    _detailsField.dispose();
    super.dispose();
  }

  Future<void> _run(_ReportBlockAction action) async {
    if (_isSubmitting) {
      return;
    }
    if (_offline) {
      setState(() {
        _errorMessage = _disabledReason;
        _failedAction = null;
      });
      return;
    }
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
      _failedAction = null;
    });
    final FriendActionResult result = switch (action) {
      _ReportBlockAction.report => await controller.submitSafetyReport(
        widget.view,
        reason: _reason,
        description: _detailsField.text,
      ),
      _ReportBlockAction.block => await controller.blockFriendship(
        widget.view.friendship.id,
      ),
    };
    if (!mounted) {
      return;
    }
    if (result.isSuccess) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _isSubmitting = false;
      _errorMessage = result.message;
      _failedAction = action;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final typography = context.typography;
    final String name = widget.view.otherAccount.displayName;

    ref.watch(friendConnectionsControllerProvider);
    return Builder(
      builder: (BuildContext context) {
        final bool offline = _offline;
        return _SheetScaffold(
          title: 'Report or block $name',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                "Reports go to Envoy's trust and safety team and are handled "
                'for this connection only. Blocking stops personal agent '
                'contact with $name right away.',
                style: typography.body.copyWith(color: colors.textSecondary),
              ),
              if (offline) ...<Widget>[
                SizedBox(height: spacing.space4),
                EnvoyNoticeBanner(
                  tone: EnvoyNoticeTone.neutral,
                  icon: LucideIcons.cloudOff,
                  message: _disabledReason,
                  liveRegion: false,
                ),
              ],
              if (_errorMessage != null) ...<Widget>[
                SizedBox(height: spacing.space4),
                EnvoyNoticeBanner(
                  tone: EnvoyNoticeTone.danger,
                  icon: LucideIcons.circleAlert,
                  message: _errorMessage!,
                  actionLabel: _failedAction == null ? null : 'Try again',
                  onAction: _failedAction == null
                      ? null
                      : () => _run(_failedAction!),
                ),
              ],
              SizedBox(height: spacing.space5),
              Semantics(
                header: true,
                child: Text(
                  'What happened?',
                  style: typography.label.copyWith(color: colors.textPrimary),
                ),
              ),
              SizedBox(height: spacing.space2),
              RadioGroup<ReportReasonChoice>(
                groupValue: _reason,
                onChanged: (ReportReasonChoice? value) {
                  if (_isSubmitting || value == null) {
                    return;
                  }
                  setState(() => _reason = value);
                },
                child: Column(
                  children: <Widget>[
                    for (final ReportReasonChoice choice
                        in ReportReasonChoice.values)
                      RadioListTile<ReportReasonChoice>(
                        key: ValueKey<String>('report-reason-${choice.name}'),
                        value: choice,
                        enabled: !_isSubmitting,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        dense: true,
                        activeColor: colors.lagoon700,
                        title: Text(
                          _reportReasonLabel(choice),
                          style: typography.body.copyWith(
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(height: spacing.space3),
              TextField(
                key: const ValueKey<String>('report-details'),
                controller: _detailsField,
                enabled: !_isSubmitting,
                maxLength: 2000,
                minLines: 2,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                style: typography.body.copyWith(color: colors.textPrimary),
                decoration: InputDecoration(
                  labelText: 'Details (optional)',
                  helperText: "Don't include passwords or payment details.",
                  helperMaxLines: 2,
                  labelStyle: typography.body.copyWith(
                    color: colors.textSecondary,
                  ),
                  helperStyle: typography.caption.copyWith(
                    color: colors.textSecondary,
                  ),
                  counterStyle: typography.caption.copyWith(
                    color: colors.textSecondary,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: radii.md,
                    borderSide: BorderSide(
                      color: colors.border,
                      width: sizing.focusRingWidth,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: radii.md,
                    borderSide: BorderSide(
                      color: colors.lagoon500,
                      width: sizing.focusRingWidth,
                    ),
                  ),
                  disabledBorder: OutlineInputBorder(
                    borderRadius: radii.md,
                    borderSide: BorderSide(
                      color: colors.neutral300,
                      width: sizing.focusRingWidth,
                    ),
                  ),
                ),
              ),
              SizedBox(height: spacing.space4),
              _SheetPrimaryButton(
                key: const ValueKey<String>('report-submit'),
                label: 'Submit report',
                busy: _isSubmitting,
                onPressed: offline || _isSubmitting
                    ? null
                    : () => _run(_ReportBlockAction.report),
              ),
              SizedBox(height: spacing.space2),
              _SheetSecondaryButton(
                key: const ValueKey<String>('report-block-owner'),
                label: 'Block $name',
                destructive: true,
                onPressed: offline || _isSubmitting
                    ? null
                    : () => _run(_ReportBlockAction.block),
              ),
              SizedBox(height: spacing.space2),
              _SheetTextButton(
                key: const ValueKey<String>('report-cancel'),
                label: 'Cancel',
                onPressed: _isSubmitting
                    ? null
                    : () => Navigator.of(context).pop(),
              ),
            ],
          ),
        );
      },
    );
  }

  static String _reportReasonLabel(ReportReasonChoice choice) {
    return switch (choice) {
      ReportReasonChoice.noReason => 'No reason given',
      ReportReasonChoice.impersonation => 'Impersonation',
      ReportReasonChoice.unwantedContact => 'Unwanted contact',
      ReportReasonChoice.harmfulContent => 'Harmful content',
      ReportReasonChoice.spam => 'Spam',
      ReportReasonChoice.other => 'Something else',
    };
  }
}

/// Resend invitation sheet (`C-019`).
///
/// `C-019` resolves the exact email again; the sheet asks for that email even
/// when the screen remembers it from this session so the request never guesses
/// an address from a display name.
class ResendInviteSheet extends ConsumerStatefulWidget {
  const ResendInviteSheet({
    super.key,
    required this.view,
  });

  final FriendshipView view;

  @override
  ConsumerState<ResendInviteSheet> createState() => _ResendInviteSheetState();
}

class _ResendInviteSheetState extends ConsumerState<ResendInviteSheet> {
  FriendConnectionsController get controller =>
      ref.read(friendConnectionsControllerProvider.notifier);
  late final TextEditingController _emailField;
  bool _isSubmitting = false;
  String? _errorMessage;

  bool get _offline =>
      !controller.canWrite(OfflineActionKind.ordinaryServerMutation);

  String get _disabledReason =>
      controller.writeBlockReason(
        OfflineActionKind.ordinaryServerMutation,
      ) ??
      "You're offline. Reconnect to resend this invitation.";

  @override
  void initState() {
    super.initState();
    _emailField = TextEditingController(
      text:
          controller.rememberedInviteEmail(widget.view.friendship.id) ??
          '',
    );
  }

  @override
  void dispose() {
    _emailField.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) {
      return;
    }
    if (_offline) {
      setState(() => _errorMessage = _disabledReason);
      return;
    }
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    final FriendActionResult result = await controller.resendInvitation(
      widget.view.friendship.id,
      _emailField.text,
    );
    if (!mounted) {
      return;
    }
    if (result.isSuccess) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _isSubmitting = false;
      _errorMessage = result.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final typography = context.typography;
    final String name = widget.view.otherAccount.displayName;

    ref.watch(friendConnectionsControllerProvider);
    return Builder(
      builder: (BuildContext context) {
        final bool offline = _offline;
        return _SheetScaffold(
          title: 'Resend invitation',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                'Enter the exact email address you invited for $name. Envoy '
                'uses it to find the same account and re-send the invitation.',
                style: typography.body.copyWith(color: colors.textSecondary),
              ),
              if (offline) ...<Widget>[
                SizedBox(height: spacing.space4),
                EnvoyNoticeBanner(
                  tone: EnvoyNoticeTone.neutral,
                  icon: LucideIcons.cloudOff,
                  message: _disabledReason,
                  liveRegion: false,
                ),
              ],
              if (_errorMessage != null) ...<Widget>[
                SizedBox(height: spacing.space4),
                EnvoyNoticeBanner(
                  tone: EnvoyNoticeTone.danger,
                  icon: LucideIcons.circleAlert,
                  message: _errorMessage!,
                  actionLabel: 'Try again',
                  onAction: _submit,
                ),
              ],
              SizedBox(height: spacing.space4),
              TextField(
                key: const ValueKey<String>('resend-email'),
                controller: _emailField,
                enabled: !_isSubmitting,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                autofillHints: const <String>[AutofillHints.email],
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                style: typography.body.copyWith(color: colors.textPrimary),
                decoration: InputDecoration(
                  labelText: "Friend's email",
                  labelStyle: typography.body.copyWith(
                    color: colors.textSecondary,
                  ),
                  helperText: 'Use the exact address they signed up with.',
                  helperStyle: typography.caption.copyWith(
                    color: colors.textSecondary,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: radii.md,
                    borderSide: BorderSide(
                      color: colors.border,
                      width: sizing.focusRingWidth,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: radii.md,
                    borderSide: BorderSide(
                      color: colors.lagoon500,
                      width: sizing.focusRingWidth,
                    ),
                  ),
                  disabledBorder: OutlineInputBorder(
                    borderRadius: radii.md,
                    borderSide: BorderSide(
                      color: colors.neutral300,
                      width: sizing.focusRingWidth,
                    ),
                  ),
                ),
              ),
              SizedBox(height: spacing.space4),
              _SheetPrimaryButton(
                key: const ValueKey<String>('resend-submit'),
                label: 'Resend invite',
                busy: _isSubmitting,
                onPressed: offline || _isSubmitting ? null : _submit,
              ),
              SizedBox(height: spacing.space2),
              _SheetTextButton(
                key: const ValueKey<String>('resend-cancel'),
                label: 'Cancel',
                onPressed: _isSubmitting
                    ? null
                    : () => Navigator.of(context).pop(),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SheetScaffold extends StatelessWidget {
  const _SheetScaffold({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final typography = context.typography;
    return SingleChildScrollView(
      padding: EdgeInsets.all(spacing.space4),
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Semantics(
              header: true,
              child: Text(
                title,
                style: typography.title.copyWith(color: colors.textPrimary),
              ),
            ),
            SizedBox(height: spacing.space3),
            child,
          ],
        ),
      ),
    );
  }
}

class _SheetPrimaryButton extends StatelessWidget {
  const _SheetPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.destructive = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final typography = context.typography;
    final bool reduced = context.motion.isReduced;
    final Color background = destructive ? colors.danger700 : colors.lagoon700;
    final Color foreground = destructive ? colors.danger100 : colors.lagoon100;
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        disabledBackgroundColor: colors.neutral300,
        disabledForegroundColor: colors.neutral500,
        minimumSize: Size(sizing.controlTouchMin, sizing.controlPrimary),
        padding: EdgeInsets.symmetric(horizontal: spacing.space5),
        textStyle: typography.label,
        shape: RoundedRectangleBorder(borderRadius: radii.md),
      ),
      child: busy
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (!reduced)
                  SizedBox.square(
                    dimension: sizing.iconSm,
                    child: CircularProgressIndicator(
                      color: foreground,
                      strokeWidth: sizing.focusRingWidth,
                    ),
                  )
                else
                  Icon(
                    LucideIcons.hourglass,
                    size: sizing.iconSm,
                    color: foreground,
                  ),
                SizedBox(width: spacing.space2),
                const Text('Working…'),
              ],
            )
          : Text(label),
    );
  }
}

class _SheetSecondaryButton extends StatelessWidget {
  const _SheetSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.destructive = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final typography = context.typography;
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: destructive ? colors.danger700 : colors.lagoon700,
        disabledForegroundColor: colors.neutral500,
        side: BorderSide(color: destructive ? colors.danger300 : colors.border),
        minimumSize: Size(sizing.controlTouchMin, sizing.controlPrimary),
        padding: EdgeInsets.symmetric(horizontal: spacing.space5),
        textStyle: typography.label,
        shape: RoundedRectangleBorder(borderRadius: radii.md),
      ),
      child: Text(label),
    );
  }
}

class _SheetTextButton extends StatelessWidget {
  const _SheetTextButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final typography = context.typography;
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: colors.lagoon700,
        disabledForegroundColor: colors.neutral500,
        minimumSize: Size(sizing.controlTouchMin, sizing.controlTouchMin),
        padding: EdgeInsets.symmetric(horizontal: spacing.space3),
        textStyle: typography.label,
        shape: RoundedRectangleBorder(borderRadius: radii.md),
      ),
      child: Text(label),
    );
  }
}
