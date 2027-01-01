/// Contextual bottom sheets for Screen 4 `/friends`
/// (`docs/Envoy/screens/04-friend-connections.md`; `FEAT-002`, `FEAT-011`;
/// `C-019`, `C-022`, `C-054`).
///
/// Each sheet owns its submitting lock, inline error with retry, and offline
/// disabled state, keeps safety actions inside the row overflow flow, and
/// closes only after the server confirms the change. No server-owned state is
/// ever confirmed optimistically.
library;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/contracts/contracts.dart';
import '../../core/offline/offline.dart';
import '../../l10n/l10n.dart';
import '../../theme/theme.dart';
import '../../widgets/widgets.dart';
import 'friend_connections_controller.dart';
import 'friends_messages.dart';
import 'l10n/friends_l10n.dart';

const double _sheetMaxHeightFraction = 0.9;

/// Actions reachable from a friendship row overflow sheet.
enum FriendOverflowAction { removeFriend, blockOrWithdraw, reportAndBlock }

/// Opens a modal bottom sheet with the shared surface, radius, and
/// reduced-motion treatment.
Future<T?> showFriendsSheet<T>(BuildContext context, Widget child) {
  final EnvoyColors colors = context.colors;
  final EnvoyRadii radii = context.radii;
  final bool reduced = context.motion.isReduced;
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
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
            maxHeight:
                MediaQuery.sizeOf(sheetContext).height *
                _sheetMaxHeightFraction,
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
    this.blockedReason,
  });

  final String displayName;
  final bool canRemoveFriend;

  /// Stated reason writes are disabled right now, when applicable.
  final String? blockedReason;

  @override
  Widget build(BuildContext context) {
    final FriendsLocalizations l10n = context.friendsL10n;
    final EnvoyLocalizations sharedL10n = context.l10n;
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;

    Widget action({
      required String label,
      required String helper,
      required IconData icon,
      required VoidCallback onTap,
    }) {
      return EnvoyListRow(
        title: label,
        subtitle: helper,
        leading: Icon(icon, color: colors.danger700),
        titleColor: colors.danger700,
        onTap: onTap,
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
                l10n.friendsActionsFor(displayName),
                style: context.typography.title.copyWith(
                  color: colors.textPrimary,
                ),
              ),
            ),
            SizedBox(height: spacing.space3),
            if (blockedReason != null) ...<Widget>[
              EnvoyBlockedActionReason(reason: blockedReason!),
              SizedBox(height: spacing.space3),
            ],
            if (canRemoveFriend) ...<Widget>[
              action(
                label: l10n.friendsOverflowRemoveTitle,
                helper: l10n.friendsOverflowRemoveHelper,
                icon: LucideIcons.userMinus,
                onTap: () =>
                    Navigator.of(context)
                        .pop(FriendOverflowAction.removeFriend),
              ),
              Divider(height: sizing.focusRingWidth),
            ],
            action(
              label: l10n.friendsOverflowBlockWithdrawTitle,
              helper: l10n.friendsOverflowBlockWithdrawHelper,
              icon: LucideIcons.messageCircleOff,
              onTap: () =>
                  Navigator.of(context)
                      .pop(FriendOverflowAction.blockOrWithdraw),
            ),
            Divider(height: sizing.focusRingWidth),
            action(
              label: l10n.friendsOverflowReportTitle,
              helper: l10n.friendsOverflowReportHelper,
              icon: LucideIcons.flag,
              onTap: () =>
                  Navigator.of(context)
                      .pop(FriendOverflowAction.reportAndBlock),
            ),
            SizedBox(height: spacing.space3),
            EnvoyTextButton(
              label: sharedL10n.commonCancel,
              onPressed: () => Navigator.of(context).pop(),
              expand: true,
            ),
          ],
        ),
      ),
    );
  }
}

/// Resend invitation sheet (`C-019`).
///
/// `C-019` resolves the exact email again; the sheet asks for that email even
/// when the screen remembers it from this session so the request never guesses
/// an address from a display name.
class ResendInviteSheet extends StatefulWidget {
  const ResendInviteSheet({
    super.key,
    required this.controller,
    required this.view,
  });

  final FriendConnectionsController controller;
  final FriendshipView view;

  @override
  State<ResendInviteSheet> createState() => _ResendInviteSheetState();
}

class _ResendInviteSheetState extends State<ResendInviteSheet> {
  late final TextEditingController _emailField;
  bool _isSubmitting = false;
  FriendsIssue? _issue;

  bool get _canWrite =>
      widget.controller.canWrite(OfflineActionKind.ordinaryServerMutation);

  @override
  void initState() {
    super.initState();
    _emailField = TextEditingController(
      text:
          widget.controller.rememberedInviteEmail(widget.view.friendship.id) ??
          '',
    );
  }

  @override
  void dispose() {
    _emailField.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting || !_canWrite) {
      return;
    }
    setState(() {
      _isSubmitting = true;
      _issue = null;
    });
    final FriendActionResult result = await widget.controller.resendInvitation(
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
      _issue = result.issue;
    });
  }

  @override
  Widget build(BuildContext context) {
    final FriendsLocalizations l10n = context.friendsL10n;
    final EnvoyLocalizations sharedL10n = context.l10n;
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final String name = widget.view.otherAccount.displayName;
    final OfflineWriteDecision decision = widget.controller.writeDecision(
      OfflineActionKind.ordinaryServerMutation,
    );
    final bool blocked = !decision.isAllowed;
    final String blockedReason = widget.controller.isOffline
        ? l10n.friendsResendOfflineReason
        : friendConnectionsBlockedReason(l10n, decision.blockReason);
    final FriendsIssue? issue = _issue;
    final bool showIssueRetry =
        issue != null && friendConnectionsIssueIsRetryable(issue) && !blocked;

    return _SheetScaffold(
      title: l10n.friendsResendTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            l10n.friendsResendMessage(name),
            style: context.typography.body.copyWith(
              color: colors.textSecondary,
            ),
          ),
          if (blocked) ...<Widget>[
            SizedBox(height: spacing.space4),
            _SheetBlockedNotice(
              isOffline: widget.controller.isOffline,
              reason: blockedReason,
            ),
          ],
          if (issue != null) ...<Widget>[
            SizedBox(height: spacing.space4),
            EnvoyNoticeBanner(
              title: l10n.friendsInviteErrorTitle,
              message: friendConnectionsIssueMessage(l10n, issue),
              tone: EnvoyStatusTone.danger,
              actionLabel: showIssueRetry ? sharedL10n.commonRetry : null,
              onAction: showIssueRetry ? _submit : null,
            ),
          ],
          SizedBox(height: spacing.space4),
          EnvoyTextField(
            key: const ValueKey<String>('friends-resend-email'),
            label: l10n.friendsInviteEmailLabel,
            helper: l10n.friendsInviteEmailHelper,
            controller: _emailField,
            enabled: !_isSubmitting,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            autofillHints: const <String>[AutofillHints.email],
            autocorrect: false,
            onChanged: (_) {
              if (_issue != null) {
                setState(() => _issue = null);
              }
            },
            onSubmitted: (_) => _submit(),
          ),
          if (_isSubmitting) ...<Widget>[
            SizedBox(height: spacing.space3),
            _SheetProgressRow(label: l10n.friendsResendSubmitting),
          ],
          SizedBox(height: spacing.space4),
          EnvoyPrimaryButton(
            label: l10n.friendsResendSubmit,
            loading: _isSubmitting,
            onPressed: blocked || _isSubmitting ? null : _submit,
            expand: true,
          ),
          SizedBox(height: spacing.space2),
          EnvoyTextButton(
            label: sharedL10n.commonCancel,
            onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
            expand: true,
          ),
        ],
      ),
    );
  }
}

enum _BlockWithdrawAction { block, withdraw }

/// Block or withdraw consent sheet (`FEAT-002`, `FEAT-011`; `C-020`, `C-022`).
class BlockOrWithdrawSheet extends StatefulWidget {
  const BlockOrWithdrawSheet({
    super.key,
    required this.controller,
    required this.view,
  });

  final FriendConnectionsController controller;
  final FriendshipView view;

  @override
  State<BlockOrWithdrawSheet> createState() => _BlockOrWithdrawSheetState();
}

class _BlockOrWithdrawSheetState extends State<BlockOrWithdrawSheet> {
  bool _isSubmitting = false;
  FriendsIssue? _issue;
  _BlockWithdrawAction? _failedAction;
  _BlockWithdrawAction? _activeAction;

  OfflineWriteDecision get _decision =>
      widget.controller.writeDecision(OfflineActionKind.safetyMutation);

  Future<void> _run(_BlockWithdrawAction action) async {
    if (_isSubmitting) {
      return;
    }
    if (!_decision.isAllowed) {
      return;
    }
    setState(() {
      _isSubmitting = true;
      _activeAction = action;
      _issue = null;
      _failedAction = null;
    });
    final FriendActionResult result = switch (action) {
      _BlockWithdrawAction.block => await widget.controller.blockFriendship(
        widget.view.friendship.id,
      ),
      _BlockWithdrawAction.withdraw => await widget.controller.withdrawConsent(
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
      _activeAction = null;
      _issue = result.issue;
      _failedAction = action;
    });
  }

  @override
  Widget build(BuildContext context) {
    final FriendsLocalizations l10n = context.friendsL10n;
    final EnvoyLocalizations sharedL10n = context.l10n;
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final String name = widget.view.otherAccount.displayName;
    final OfflineWriteDecision decision = _decision;
    final bool blocked = !decision.isAllowed;
    final String blockedReason = widget.controller.isOffline
        ? l10n.friendsBlockWithdrawOfflineReason
        : friendConnectionsBlockedReason(l10n, decision.blockReason);
    final FriendsIssue? issue = _issue;
    final bool showIssueRetry =
        issue != null && friendConnectionsIssueIsRetryable(issue) && !blocked;
    final String progressLabel = switch (_activeAction) {
      _BlockWithdrawAction.block => l10n.friendsBlocking(name),
      _BlockWithdrawAction.withdraw => l10n.friendsWithdrawing,
      null => l10n.friendsBlockWithdrawWorking,
    };

    return _SheetScaffold(
      title: l10n.friendsBlockWithdrawTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            l10n.friendsBlockWithdrawMessage(name),
            style: context.typography.body.copyWith(
              color: colors.textSecondary,
            ),
          ),
          if (blocked) ...<Widget>[
            SizedBox(height: spacing.space4),
            _SheetBlockedNotice(
              isOffline: widget.controller.isOffline,
              reason: blockedReason,
            ),
          ],
          if (issue != null) ...<Widget>[
            SizedBox(height: spacing.space4),
            EnvoyNoticeBanner(
              title: l10n.friendsActionErrorTitle,
              message: friendConnectionsIssueMessage(l10n, issue),
              tone: EnvoyStatusTone.danger,
              actionLabel: showIssueRetry && _failedAction != null
                  ? sharedL10n.commonRetry
                  : null,
              onAction: showIssueRetry && _failedAction != null
                  ? () => _run(_failedAction!)
                  : null,
            ),
          ],
          if (_isSubmitting) ...<Widget>[
            SizedBox(height: spacing.space4),
            _SheetProgressRow(label: progressLabel),
          ],
          SizedBox(height: spacing.space5),
          EnvoyDestructiveButton(
            label: l10n.friendsBlockAction(name),
            loading: _isSubmitting,
            onPressed: blocked || _isSubmitting
                ? null
                : () => _run(_BlockWithdrawAction.block),
            expand: true,
          ),
          SizedBox(height: spacing.space2),
          EnvoySecondaryButton(
            label: l10n.friendsWithdrawAction,
            loading:
                _isSubmitting && _activeAction == _BlockWithdrawAction.withdraw,
            onPressed: blocked || _isSubmitting
                ? null
                : () => _run(_BlockWithdrawAction.withdraw),
            expand: true,
          ),
          SizedBox(height: spacing.space2),
          EnvoyTextButton(
            label: sharedL10n.commonCancel,
            onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
            expand: true,
          ),
        ],
      ),
    );
  }
}

enum _ReportBlockAction { report, block }

/// Report and block sheet (`FEAT-011`; `C-054`, `C-022`).
class ReportAndBlockSheet extends StatefulWidget {
  const ReportAndBlockSheet({
    super.key,
    required this.controller,
    required this.view,
  });

  final FriendConnectionsController controller;
  final FriendshipView view;

  @override
  State<ReportAndBlockSheet> createState() => _ReportAndBlockSheetState();
}

class _ReportAndBlockSheetState extends State<ReportAndBlockSheet> {
  late final TextEditingController _detailsField;
  ReportReasonChoice _reason = ReportReasonChoice.noReason;
  bool _isSubmitting = false;
  FriendsIssue? _issue;
  _ReportBlockAction? _failedAction;
  _ReportBlockAction? _activeAction;

  OfflineWriteDecision get _decision =>
      widget.controller.writeDecision(OfflineActionKind.safetyMutation);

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
    if (!_decision.isAllowed) {
      return;
    }
    setState(() {
      _isSubmitting = true;
      _activeAction = action;
      _issue = null;
      _failedAction = null;
    });
    final FriendActionResult result = switch (action) {
      _ReportBlockAction.report => await widget.controller.submitSafetyReport(
        widget.view,
        reason: _reason,
        description: _detailsField.text,
      ),
      _ReportBlockAction.block => await widget.controller.blockFriendship(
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
      _activeAction = null;
      _issue = result.issue;
      _failedAction = action;
    });
  }

  String _reasonLabel(FriendsLocalizations l10n, ReportReasonChoice choice) {
    return switch (choice) {
      ReportReasonChoice.noReason => l10n.friendsReportReasonNone,
      ReportReasonChoice.impersonation => l10n.friendsReportReasonImpersonation,
      ReportReasonChoice.unwantedContact =>
        l10n.friendsReportReasonUnwantedContact,
      ReportReasonChoice.harmfulContent =>
        l10n.friendsReportReasonHarmfulContent,
      ReportReasonChoice.spam => l10n.friendsReportReasonSpam,
      ReportReasonChoice.other => l10n.friendsReportReasonOther,
    };
  }

  @override
  Widget build(BuildContext context) {
    final FriendsLocalizations l10n = context.friendsL10n;
    final EnvoyLocalizations sharedL10n = context.l10n;
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final String name = widget.view.otherAccount.displayName;
    final OfflineWriteDecision decision = _decision;
    final bool blocked = !decision.isAllowed;
    final String blockedReason = widget.controller.isOffline
        ? l10n.friendsReportOfflineReason
        : friendConnectionsBlockedReason(l10n, decision.blockReason);
    final FriendsIssue? issue = _issue;
    final bool showIssueRetry =
        issue != null && friendConnectionsIssueIsRetryable(issue) && !blocked;
    final String progressLabel = switch (_activeAction) {
      _ReportBlockAction.report => l10n.friendsReportSubmitting,
      _ReportBlockAction.block => l10n.friendsBlocking(name),
      null => l10n.friendsBlockWithdrawWorking,
    };

    return _SheetScaffold(
      title: l10n.friendsReportTitle(name),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            l10n.friendsReportMessage(name),
            style: context.typography.body.copyWith(
              color: colors.textSecondary,
            ),
          ),
          if (blocked) ...<Widget>[
            SizedBox(height: spacing.space4),
            _SheetBlockedNotice(
              isOffline: widget.controller.isOffline,
              reason: blockedReason,
            ),
          ],
          if (issue != null) ...<Widget>[
            SizedBox(height: spacing.space4),
            EnvoyNoticeBanner(
              title: l10n.friendsActionErrorTitle,
              message: friendConnectionsIssueMessage(l10n, issue),
              tone: EnvoyStatusTone.danger,
              actionLabel: showIssueRetry && _failedAction != null
                  ? sharedL10n.commonRetry
                  : null,
              onAction: showIssueRetry && _failedAction != null
                  ? () => _run(_failedAction!)
                  : null,
            ),
          ],
          if (_isSubmitting) ...<Widget>[
            SizedBox(height: spacing.space4),
            _SheetProgressRow(label: progressLabel),
          ],
          SizedBox(height: spacing.space4),
          Semantics(
            header: true,
            child: Text(
              l10n.friendsReportReasonHeading,
              style: context.typography.label.copyWith(
                color: colors.textPrimary,
              ),
            ),
          ),
          SizedBox(height: spacing.space2),
          Material(
            type: MaterialType.transparency,
            child: RadioGroup<ReportReasonChoice>(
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
                      key: ValueKey<String>(
                        'friends-report-reason-${choice.name}',
                      ),
                      value: choice,
                      enabled: !_isSubmitting,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      dense: true,
                      activeColor: colors.lagoon700,
                      title: Text(
                        _reasonLabel(l10n, choice),
                        style: context.typography.body.copyWith(
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          SizedBox(height: spacing.space3),
          EnvoyTextField(
            key: const ValueKey<String>('friends-report-details'),
            label: l10n.friendsReportDetailsLabel,
            helper: l10n.friendsReportDetailsHelper,
            controller: _detailsField,
            enabled: !_isSubmitting,
            maxLength: 2000,
            minLines: 2,
            maxLines: 4,
          ),
          SizedBox(height: spacing.space4),
          EnvoyPrimaryButton(
            label: l10n.friendsReportSubmit,
            loading:
                _isSubmitting && _activeAction == _ReportBlockAction.report,
            onPressed: blocked || _isSubmitting
                ? null
                : () => _run(_ReportBlockAction.report),
            expand: true,
          ),
          SizedBox(height: spacing.space2),
          EnvoyDestructiveButton(
            label: l10n.friendsBlockAction(name),
            loading: _isSubmitting && _activeAction == _ReportBlockAction.block,
            onPressed: blocked || _isSubmitting
                ? null
                : () => _run(_ReportBlockAction.block),
            expand: true,
          ),
          SizedBox(height: spacing.space2),
          EnvoyTextButton(
            label: sharedL10n.commonCancel,
            onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
            expand: true,
          ),
        ],
      ),
    );
  }
}

class _SheetScaffold extends StatelessWidget {
  const _SheetScaffold({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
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
                style: context.typography.title.copyWith(
                  color: colors.textPrimary,
                ),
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

class _SheetBlockedNotice extends StatelessWidget {
  const _SheetBlockedNotice({required this.isOffline, required this.reason});

  final bool isOffline;
  final String reason;

  @override
  Widget build(BuildContext context) {
    if (!isOffline) {
      return EnvoyBlockedActionReason(reason: reason);
    }
    return EnvoyNoticeBanner(
      title: context.friendsL10n.friendsOfflineTitle,
      message: reason,
      tone: EnvoyStatusTone.warning,
      icon: LucideIcons.wifiOff,
      liveRegion: false,
    );
  }
}

class _SheetProgressRow extends StatelessWidget {
  const _SheetProgressRow({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final EnvoySizing sizing = context.sizing;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyColors colors = context.colors;
    return Semantics(
      container: true,
      liveRegion: true,
      label: label,
      child: ExcludeSemantics(
        child: Row(
          children: <Widget>[
            SizedBox(
              width: sizing.iconSm,
              height: sizing.iconSm,
              child: CircularProgressIndicator(
                strokeWidth: sizing.focusRingWidth,
                color: colors.lagoon700,
              ),
            ),
            SizedBox(width: spacing.space2),
            Expanded(
              child: Text(
                label,
                style: context.typography.caption.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
