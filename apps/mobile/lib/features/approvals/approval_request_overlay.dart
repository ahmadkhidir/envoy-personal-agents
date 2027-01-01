/// Approval request overlay for Screen 8 `/approvals`
/// (`docs/Envoy/screens/08-approvals.md`; `FEAT-007`; `C-045`, `C-046`;
/// `docs/Envoy/user-flow/04-approve-and-inspect-connected-action.md`).
///
/// Opens from the approval request list and blocks until the owner approves,
/// denies, or cancels the exact presented action. Loading, detail error,
/// offline, deciding, decision error, source-unavailable, and latest
/// connected-action outcome states stay inside the overlay.
library;

import 'dart:async';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/contracts/contracts.dart';
import '../../l10n/l10n.dart';
import '../../theme/theme.dart';
import '../../widgets/widgets.dart';
import 'approval_formatting.dart';
import 'approvals_controller.dart';
import 'approvals_messages.dart';
import 'l10n/approvals_l10n.dart';

const double _overlayMaxHeightFraction = 0.9;

/// Opens the blocking approval request overlay as a contextual bottom sheet.
Future<void> showApprovalRequestOverlay(
  BuildContext context,
  ApprovalsController controller, {
  required ValueChanged<String> onNavigate,
}) {
  final EnvoyColors colors = context.colors;
  final EnvoyRadii radii = context.radii;
  final bool reduced = context.motion.isReduced;
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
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
                _overlayMaxHeightFraction,
          ),
          child: ApprovalRequestOverlay(
            controller: controller,
            onNavigate: onNavigate,
          ),
        ),
      );
    },
  );
}

/// Blocking approval request overlay bound to one [ApprovalsController].
class ApprovalRequestOverlay extends StatefulWidget {
  const ApprovalRequestOverlay({
    super.key,
    required this.controller,
    required this.onNavigate,
  });

  final ApprovalsController controller;
  final ValueChanged<String> onNavigate;

  @override
  State<ApprovalRequestOverlay> createState() => _ApprovalRequestOverlayState();
}

class _ApprovalRequestOverlayState extends State<ApprovalRequestOverlay> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant ApprovalRequestOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) {
      return;
    }
    if (!widget.controller.isOverlayOpen) {
      // The controller resolved the overlay (decision recorded or cancel).
      // Force-pop the route so the blocking PopScope never traps the sheet.
      final bool active = ModalRoute.of(context)?.isActive ?? false;
      if (active) {
        Navigator.of(context).pop();
      }
      return;
    }
    setState(() {});
  }

  void _openSource(String route) {
    if (widget.controller.isDeciding) {
      return;
    }
    widget.controller.closeOverlay();
    widget.onNavigate(route);
  }

  @override
  Widget build(BuildContext context) {
    final ApprovalsLocalizations l10n = context.approvalsL10n;
    final EnvoyLocalizations sharedL10n = context.l10n;
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;
    final ApprovalsController controller = widget.controller;
    final ApprovalRequestView? view = controller.overlayView;
    final bool showDecisionButtons =
        controller.isDetailLoading ||
        controller.detailIssue != null ||
        view == null ||
        view.approvalRequest.status == ApprovalRequestStatus.pending;
    final bool approveLoading =
        controller.isDeciding &&
        controller.decidingDecision == ApprovalDecision.approve;
    final bool denyLoading =
        controller.isDeciding &&
        controller.decidingDecision == ApprovalDecision.deny;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) {
          return;
        }
        if (!controller.isDeciding) {
          controller.closeOverlay();
        }
      },
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.all(spacing.space4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Semantics(
                          header: true,
                          child: Text(
                            l10n.approvalsOverlayTitle,
                            style: context.typography.title.copyWith(
                              color: colors.textPrimary,
                            ),
                          ),
                        ),
                        if (view != null) ...<Widget>[
                          SizedBox(height: spacing.space2),
                          _StatusPill(status: view.approvalRequest.status),
                        ],
                      ],
                    ),
                  ),
                  SizedBox(width: spacing.space2),
                  EnvoyIconButton(
                    icon: LucideIcons.x,
                    label: l10n.approvalsOverlayCancel,
                    onPressed: controller.isDeciding
                        ? null
                        : controller.closeOverlay,
                  ),
                ],
              ),
              SizedBox(height: spacing.space3),
              Divider(height: sizing.focusRingWidth),
              SizedBox(height: spacing.space3),
              if (controller.isDetailLoading)
                EnvoyLoadingView(message: l10n.approvalsOverlayLoading)
              else if (controller.detailIssue != null)
                EnvoyErrorView(
                  title: l10n.approvalsOverlayLoadErrorTitle,
                  message: approvalsIssueMessage(l10n, controller.detailIssue!),
                  retryLabel: l10n.approvalsOverlayDetailRetry,
                  onRetry: controller.isDeciding
                      ? null
                      : () => unawaited(controller.retryDetail()),
                )
              else if (view != null)
                _ApprovalDetail(
                  view: view,
                  l10n: l10n,
                  sharedL10n: sharedL10n,
                  onOpenSource: _openSource,
                ),
              if (view != null &&
                  !controller.isDetailLoading &&
                  controller.detailIssue == null) ...<Widget>[
                _DecisionIssueNotice(controller: controller),
                _BlockedDecisionNotice(controller: controller),
              ],
              SizedBox(height: spacing.space4),
              if (showDecisionButtons) ...<Widget>[
                EnvoyPrimaryButton(
                  key: const ValueKey<String>('approval-approve'),
                  label: l10n.approvalsApproveAction,
                  icon: LucideIcons.check,
                  loading: approveLoading,
                  onPressed: controller.canSubmitDecision
                      ? () => unawaited(
                          controller.submitDecision(ApprovalDecision.approve),
                        )
                      : null,
                  expand: true,
                ),
                SizedBox(height: spacing.space2),
                EnvoySecondaryButton(
                  key: const ValueKey<String>('approval-deny'),
                  label: l10n.approvalsDenyAction,
                  icon: LucideIcons.x,
                  loading: denyLoading,
                  onPressed: controller.canSubmitDecision
                      ? () => unawaited(
                          controller.submitDecision(ApprovalDecision.deny),
                        )
                      : null,
                  expand: true,
                ),
                SizedBox(height: spacing.space2),
                EnvoyTextButton(
                  key: const ValueKey<String>('approval-cancel'),
                  label: l10n.approvalsOverlayCancel,
                  onPressed: controller.isDeciding
                      ? null
                      : controller.closeOverlay,
                  expand: true,
                ),
              ] else ...<Widget>[
                EnvoySecondaryButton(
                  key: const ValueKey<String>('approval-close'),
                  label: l10n.approvalsOverlayClose,
                  onPressed: controller.isDeciding
                      ? null
                      : controller.closeOverlay,
                  expand: true,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ApprovalDetail extends StatelessWidget {
  const _ApprovalDetail({
    required this.view,
    required this.l10n,
    required this.sharedL10n,
    required this.onOpenSource,
  });

  final ApprovalRequestView view;
  final ApprovalsLocalizations l10n;
  final EnvoyLocalizations sharedL10n;
  final ValueChanged<String> onOpenSource;

  @override
  Widget build(BuildContext context) {
    final ApprovalRequest request = view.approvalRequest;
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final List<Widget> sections = <Widget>[
      _DetailField(
        label: l10n.approvalsFieldAction,
        child: Text(
          request.actionSummary,
          style: context.typography.bodyLarge.copyWith(
            color: colors.textPrimary,
          ),
        ),
      ),
      _DetailField(
        label: l10n.approvalsFieldCounterparty,
        child: Text(
          request.counterpartyLabel,
          style: context.typography.body.copyWith(color: colors.textPrimary),
        ),
      ),
      _DetailField(
        label: l10n.approvalsFieldRequester,
        child: EnvoyAgentDisclosure(
          agentId: view.requester.personalAgentId,
          agentOwnerName: view.requester.ownerDisplayName,
        ),
      ),
      if (request.amountMinor != null && request.amountCurrency != null)
        _DetailField(
          label: l10n.approvalsFieldAmount,
          child: Text(
            formatApprovalAmount(
              context,
              amountMinor: request.amountMinor!,
              currency: request.amountCurrency!,
            ),
            style: context.typography.body.copyWith(color: colors.textPrimary),
          ),
        ),
      _DetailField(
        label: l10n.approvalsFieldGateReason,
        child: Text(
          approvalsGateReasonLabel(l10n, request.approvalReason),
          style: context.typography.body.copyWith(color: colors.textPrimary),
        ),
      ),
      _DetailField(
        label: l10n.approvalsFieldRequested,
        child: Text(
          context.formats.dateTime(request.createdAt),
          style: context.typography.body.copyWith(color: colors.textSecondary),
        ),
      ),
      if (request.decidedAt != null)
        _DetailField(
          label: l10n.approvalsFieldDecided,
          child: Text(
            context.formats.dateTime(request.decidedAt!),
            style: context.typography.body.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ),
      _DetailField(
        label: l10n.approvalsFieldSource,
        child: _SourceContext(view: view, l10n: l10n, onOpen: onOpenSource),
      ),
      if (view.connectedAction != null)
        _DetailField(
          label: l10n.approvalsFieldOutcome,
          child: _ConnectedActionOutcome(
            action: view.connectedAction!,
            l10n: l10n,
          ),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var index = 0; index < sections.length; index++) ...<Widget>[
          if (index > 0) SizedBox(height: spacing.space4),
          sections[index],
        ],
      ],
    );
  }
}

class _DetailField extends StatelessWidget {
  const _DetailField({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          label,
          style: context.typography.label.copyWith(color: colors.textSecondary),
        ),
        SizedBox(height: spacing.space1),
        child,
      ],
    );
  }
}

class _SourceContext extends StatelessWidget {
  const _SourceContext({
    required this.view,
    required this.l10n,
    required this.onOpen,
  });

  final ApprovalRequestView view;
  final ApprovalsLocalizations l10n;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    if (!view.sourceAvailable) {
      return EnvoyNoticeBanner(
        title: l10n.approvalsSourceUnavailableTitle,
        message: l10n.approvalsSourceUnavailableMessage,
        tone: EnvoyStatusTone.warning,
        icon: LucideIcons.unlink,
        liveRegion: false,
      );
    }
    final String? ownerSessionRoute = approvalOwnerSessionRoute(view);
    final String? friendThreadRoute = approvalFriendThreadRoute(view);
    if (ownerSessionRoute == null && friendThreadRoute == null) {
      return Text(
        l10n.approvalsSourceNone,
        style: context.typography.body.copyWith(color: colors.textSecondary),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (ownerSessionRoute != null)
          _SourceLink(
            label: l10n.approvalsSourceOwnerSessionAction,
            icon: LucideIcons.messagesSquare,
            route: ownerSessionRoute,
            onOpen: onOpen,
          ),
        if (ownerSessionRoute != null && friendThreadRoute != null)
          SizedBox(height: spacing.space2),
        if (friendThreadRoute != null)
          _SourceLink(
            label: l10n.approvalsSourceFriendThreadAction,
            icon: LucideIcons.users,
            route: friendThreadRoute,
            onOpen: onOpen,
          ),
      ],
    );
  }
}

class _SourceLink extends StatelessWidget {
  const _SourceLink({
    required this.label,
    required this.icon,
    required this.route,
    required this.onOpen,
  });

  final String label;
  final IconData icon;
  final String route;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: EnvoyTextButton(
        label: label,
        icon: icon,
        onPressed: () => onOpen(route),
      ),
    );
  }
}

class _ConnectedActionOutcome extends StatelessWidget {
  const _ConnectedActionOutcome({required this.action, required this.l10n});

  final ConnectedAction action;
  final ApprovalsLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyStatusTone tone = switch (action.status) {
      ConnectedActionStatus.executed => EnvoyStatusTone.success,
      ConnectedActionStatus.failed => EnvoyStatusTone.danger,
      ConnectedActionStatus.denied => EnvoyStatusTone.neutral,
      ConnectedActionStatus.unknown => EnvoyStatusTone.warning,
      ConnectedActionStatus.proposed => EnvoyStatusTone.info,
    };
    final String? resultSummary = action.resultSummary;
    final bool hasSummary =
        resultSummary != null && resultSummary.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        EnvoyStatusPill(
          label: approvalsOutcomeLabel(l10n, action.status),
          tone: tone,
          icon: switch (action.status) {
            ConnectedActionStatus.executed => LucideIcons.circleCheck,
            ConnectedActionStatus.failed => LucideIcons.circleAlert,
            ConnectedActionStatus.denied => LucideIcons.ban,
            ConnectedActionStatus.unknown => LucideIcons.circleHelp,
            ConnectedActionStatus.proposed => LucideIcons.clock,
          },
        ),
        if (hasSummary || action.status == ConnectedActionStatus.unknown) ...[
          SizedBox(height: spacing.space2),
          Text(
            hasSummary ? resultSummary : l10n.approvalsOutcomeUnknownDetail,
            style: context.typography.body.copyWith(color: colors.textPrimary),
          ),
        ],
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final ApprovalRequestStatus status;

  @override
  Widget build(BuildContext context) {
    final ApprovalsLocalizations l10n = context.approvalsL10n;
    final EnvoyStatusTone tone = switch (status) {
      ApprovalRequestStatus.pending => EnvoyStatusTone.warning,
      ApprovalRequestStatus.approved => EnvoyStatusTone.success,
      ApprovalRequestStatus.denied => EnvoyStatusTone.danger,
    };
    return EnvoyStatusPill(
      label: approvalsStatusLabel(l10n, status),
      tone: tone,
      icon: switch (status) {
        ApprovalRequestStatus.pending => LucideIcons.clock,
        ApprovalRequestStatus.approved => LucideIcons.circleCheck,
        ApprovalRequestStatus.denied => LucideIcons.x,
      },
    );
  }
}

class _DecisionIssueNotice extends StatelessWidget {
  const _DecisionIssueNotice({required this.controller});

  final ApprovalsController controller;

  @override
  Widget build(BuildContext context) {
    final ApprovalsIssue? issue = controller.decisionIssue;
    if (issue == null) {
      return const SizedBox.shrink();
    }
    final ApprovalsLocalizations l10n = context.approvalsL10n;
    final EnvoyLocalizations sharedL10n = context.l10n;
    final bool canRetry = controller.canRetryDecision;
    return Padding(
      padding: EdgeInsets.only(top: context.spacing.space4),
      child: EnvoyNoticeBanner(
        title: l10n.approvalsDecisionErrorTitle,
        message: approvalsIssueMessage(l10n, issue),
        tone: EnvoyStatusTone.danger,
        icon: LucideIcons.circleAlert,
        actionLabel: canRetry ? sharedL10n.commonRetry : null,
        onAction: canRetry ? () => unawaited(controller.retryDecision()) : null,
      ),
    );
  }
}

class _BlockedDecisionNotice extends StatelessWidget {
  const _BlockedDecisionNotice({required this.controller});

  final ApprovalsController controller;

  @override
  Widget build(BuildContext context) {
    final ApprovalsLocalizations l10n = context.approvalsL10n;
    final String? reason = approvalsDecisionBlockedReason(l10n, controller);
    if (reason == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: EdgeInsets.only(top: context.spacing.space3),
      child: EnvoyBlockedActionReason(reason: reason),
    );
  }
}
