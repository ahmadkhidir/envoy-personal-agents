/// Screen 8: Approvals (`/approvals`; `docs/Envoy/screens/08-approvals.md`;
/// `FEAT-007`; `C-045`, `C-046`;
/// `docs/Envoy/user-flow/04-approve-and-inspect-connected-action.md`).
///
/// The pending approval request list owns the first view with pending/decided
/// tabs, each request's exact action, counterparty, amount where applicable,
/// requester disclosure, gate reason, and decision time, plus the declared
/// empty, loading, error, offline, and filtered-empty states. Opening a request
/// shows the blocking Approval request overlay.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_routes.dart';
import '../../app/app_shell_controller.dart';
import '../../core/contracts/contracts.dart';
import '../../core/providers.dart';
import '../../l10n/l10n.dart';
import '../../theme/theme.dart';
import '../../widgets/widgets.dart';
import 'approval_formatting.dart';
import 'approval_request_overlay.dart';
import 'approvals_controller.dart';
import 'approvals_messages.dart';
import 'l10n/approvals_l10n.dart';

/// Route builder for `AppRoutes.approvals` (`/approvals`).
Widget approvalsRoute(BuildContext context, Map<String, String> parameters) {
  return const ApprovalsScreen();
}

/// Screen 8 Approvals.
class ApprovalsScreen extends ConsumerStatefulWidget {
  const ApprovalsScreen({super.key, this.controller, this.onNavigate});

  /// Optional injected controller for deterministic widget tests. When null,
  /// the screen builds one from the app providers and owns its lifecycle.
  final ApprovalsController? controller;

  /// Navigation callback for declared routes. Defaults to `go_router` when
  /// present.
  final ValueChanged<String>? onNavigate;

  @override
  ConsumerState<ApprovalsScreen> createState() => _ApprovalsScreenState();
}

class _ApprovalsScreenState extends ConsumerState<ApprovalsScreen> {
  late final ApprovalsController _controller;
  late final bool _ownsController;
  bool _drainScheduled = false;

  @override
  void initState() {
    super.initState();
    final ApprovalsController? injected = widget.controller;
    if (injected != null) {
      _controller = injected;
      _ownsController = false;
    } else {
      _controller = ApprovalsController(
        coreClient: ref.read(coreServiceClientProvider),
        connectivityMonitor: ref.read(connectivityMonitorProvider),
        offlineCache: ref.read(offlineCacheProvider),
      );
      _ownsController = true;
    }
    _controller.addListener(_onControllerChanged);
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      if (!mounted) {
        return;
      }
      unawaited(_initialize());
    });
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  Future<void> _initialize() async {
    await _controller.initialize();
    if (!mounted) {
      return;
    }
    _syncPendingToShell();
    _scheduleDrainFeedback();
  }

  void _onControllerChanged() {
    if (!mounted) {
      return;
    }
    _syncPendingToShell();
    setState(() {});
    _scheduleDrainFeedback();
  }

  void _syncPendingToShell() {
    if (!_controller.hasLoaded) {
      return;
    }
    final AppShellController? shell = ref.read(
      activeAppShellControllerProvider,
    );
    if (shell == null) {
      return;
    }
    if (shell.pendingApprovalsCount == _controller.pendingCount) {
      return;
    }
    shell.updatePendingApprovalsCount(_controller.pendingCount);
  }

  void _scheduleDrainFeedback() {
    if (_drainScheduled) {
      return;
    }
    _drainScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      _drainScheduled = false;
      _drainFeedback();
    });
  }

  void _drainFeedback() {
    if (!mounted) {
      return;
    }
    ApprovalsFeedback? latest;
    while (true) {
      final ApprovalsFeedback? next = _controller.takeFeedback();
      if (next == null) {
        break;
      }
      latest = next;
    }
    if (latest == null) {
      return;
    }
    final ApprovalsLocalizations l10n = context.approvalsL10n;
    ScaffoldMessenger.of(context).clearSnackBars();
    EnvoyFeedback.show(
      context,
      message: approvalsFeedbackMessage(l10n, latest),
      tone: latest.kind == ApprovalsFeedbackKind.approved
          ? EnvoyStatusTone.success
          : EnvoyStatusTone.info,
    );
  }

  void _navigate(String route) {
    final ValueChanged<String>? callback = widget.onNavigate;
    if (callback != null) {
      callback(route);
      return;
    }
    GoRouter.maybeOf(context)?.go(route);
  }

  void _openApproval(ApprovalRequestView view) {
    unawaited(_controller.openApproval(view));
    unawaited(
      showApprovalRequestOverlay(context, _controller, onNavigate: _navigate),
    );
  }

  void _retryLoad() {
    if (_controller.isLoading) {
      return;
    }
    unawaited(_controller.refresh());
  }

  @override
  Widget build(BuildContext context) {
    final ApprovalsLocalizations l10n = context.approvalsL10n;
    return EnvoyNavigationShell(
      title: l10n.approvalsTitle,
      selectedRoute: AppRoutes.approvals,
      onNavigate: _navigate,
      scrollable: true,
      child: _buildContent(context, l10n),
    );
  }

  Widget _buildContent(BuildContext context, ApprovalsLocalizations l10n) {
    final EnvoyLocalizations sharedL10n = context.l10n;
    final EnvoySpacing spacing = context.spacing;

    if (_controller.isOffline && !_controller.hasLoaded) {
      return _buildOfflineUnavailable(context, l10n);
    }
    if (!_controller.hasLoaded) {
      final ApprovalsIssue? loadIssue = _controller.loadIssue;
      if (loadIssue != null) {
        return EnvoyCard(
          child: EnvoyErrorView(
            title: l10n.approvalsLoadErrorTitle,
            message: approvalsIssueMessage(l10n, loadIssue),
            retryLabel: sharedL10n.commonRetry,
            onRetry: _controller.isLoading ? null : _retryLoad,
          ),
        );
      }
      return EnvoyCard(child: EnvoyLoadingView(message: l10n.approvalsLoading));
    }

    final ApprovalsIssue? refreshIssue = _controller.isOffline
        ? null
        : _controller.loadIssue;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (_controller.isRefreshing) ...<Widget>[
          Semantics(
            liveRegion: true,
            label: l10n.approvalsLoading,
            child: ExcludeSemantics(
              child: ClipRRect(
                borderRadius: context.radii.full,
                child: const LinearProgressIndicator(),
              ),
            ),
          ),
          SizedBox(height: spacing.space3),
        ],
        if (_controller.isOffline) ...<Widget>[
          EnvoyOfflineNotice(
            title: l10n.approvalsOfflineTitle,
            message: l10n.approvalsOfflineMessage,
            blockedActionsReason: l10n.approvalsOfflineBlockedReason,
          ),
          SizedBox(height: spacing.space4),
        ],
        if (refreshIssue != null) ...<Widget>[
          EnvoyNoticeBanner(
            title: l10n.approvalsRefreshErrorTitle,
            message: approvalsIssueMessage(l10n, refreshIssue),
            tone: EnvoyStatusTone.danger,
            icon: LucideIcons.circleAlert,
            actionLabel: sharedL10n.commonRetry,
            onAction: _controller.isLoading ? null : _retryLoad,
          ),
          SizedBox(height: spacing.space4),
        ],
        if (!_controller.hasAnyRequests)
          _buildEmpty(context, l10n)
        else ...<Widget>[
          _buildTabs(context, l10n),
          SizedBox(height: spacing.space4),
          _buildList(context, l10n),
        ],
      ],
    );
  }

  Widget _buildOfflineUnavailable(
    BuildContext context,
    ApprovalsLocalizations l10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        EnvoyOfflineNotice(
          title: l10n.approvalsOfflineTitle,
          message: l10n.approvalsOfflineMessage,
          blockedActionsReason: l10n.approvalsOfflineBlockedReason,
        ),
        SizedBox(height: spacing.space4),
        EnvoyCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                LucideIcons.wifiOff,
                size: context.sizing.iconLg,
                color: colors.neutral700,
              ),
              SizedBox(height: spacing.space3),
              Text(
                l10n.approvalsOfflineNoCacheMessage,
                textAlign: TextAlign.center,
                style: context.typography.body.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEmpty(BuildContext context, ApprovalsLocalizations l10n) {
    return EnvoyEmptyView(
      illustration: EnvoyRouteAsset.noApprovalRequestsRoute,
      title: l10n.approvalsEmptyTitle,
      message: l10n.approvalsEmptyMessage,
      actionLabel: l10n.approvalsOpenActionLogAction,
      onAction: () => _navigate(AppRoutes.actionLog),
    );
  }

  Widget _buildTabs(BuildContext context, ApprovalsLocalizations l10n) {
    return SegmentedButton<ApprovalsTab>(
      showSelectedIcon: false,
      segments: <ButtonSegment<ApprovalsTab>>[
        ButtonSegment<ApprovalsTab>(
          value: ApprovalsTab.pending,
          label: Text(l10n.approvalsTabPending),
        ),
        ButtonSegment<ApprovalsTab>(
          value: ApprovalsTab.decided,
          label: Text(l10n.approvalsTabDecided),
        ),
      ],
      selected: <ApprovalsTab>{_controller.selectedTab},
      onSelectionChanged: (Set<ApprovalsTab> selected) {
        if (selected.isEmpty) {
          return;
        }
        _controller.selectTab(selected.first);
      },
    );
  }

  Widget _buildList(BuildContext context, ApprovalsLocalizations l10n) {
    final EnvoySpacing spacing = context.spacing;
    final List<ApprovalRequestView> visible = _controller.visibleRequests;
    if (visible.isEmpty) {
      return _buildTabEmpty(context, l10n);
    }
    return Column(
      key: ValueKey<String>('approvals-list-${_controller.selectedTab.name}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (var index = 0; index < visible.length; index++) ...<Widget>[
          _ApprovalRequestCard(
            key: ValueKey<String>(
              'approval-${visible[index].approvalRequest.id}',
            ),
            view: visible[index],
            l10n: l10n,
            onTap: () => _openApproval(visible[index]),
          ),
          if (index < visible.length - 1) SizedBox(height: spacing.space3),
        ],
      ],
    );
  }

  Widget _buildTabEmpty(BuildContext context, ApprovalsLocalizations l10n) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final bool pendingTab = _controller.selectedTab == ApprovalsTab.pending;
    final String title = pendingTab
        ? l10n.approvalsTabEmptyPendingTitle
        : l10n.approvalsTabEmptyDecidedTitle;
    final String message = pendingTab
        ? l10n.approvalsTabEmptyPendingMessage
        : l10n.approvalsTabEmptyDecidedMessage;
    final String action = pendingTab
        ? l10n.approvalsTabEmptyPendingAction
        : l10n.approvalsTabEmptyDecidedAction;
    final ApprovalsTab otherTab = pendingTab
        ? ApprovalsTab.decided
        : ApprovalsTab.pending;
    return EnvoyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ExcludeSemantics(
            child: Icon(
              LucideIcons.inbox,
              size: context.sizing.iconLg,
              color: colors.lagoon700,
            ),
          ),
          SizedBox(height: spacing.space3),
          Text(
            title,
            textAlign: TextAlign.center,
            style: context.typography.heading.copyWith(
              color: colors.textPrimary,
            ),
          ),
          SizedBox(height: spacing.space2),
          Text(
            message,
            textAlign: TextAlign.center,
            style: context.typography.body.copyWith(
              color: colors.textSecondary,
            ),
          ),
          SizedBox(height: spacing.space4),
          EnvoySecondaryButton(
            label: action,
            onPressed: () => _controller.selectTab(otherTab),
            expand: true,
          ),
        ],
      ),
    );
  }
}

class _ApprovalRequestCard extends StatelessWidget {
  const _ApprovalRequestCard({
    super.key,
    required this.view,
    required this.l10n,
    required this.onTap,
  });

  final ApprovalRequestView view;
  final ApprovalsLocalizations l10n;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ApprovalRequest request = view.approvalRequest;
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final bool decided = request.status != ApprovalRequestStatus.pending;
    return EnvoyCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            request.actionSummary,
            style: context.typography.heading.copyWith(
              color: colors.textPrimary,
            ),
          ),
          SizedBox(height: spacing.space3),
          _CardField(
            label: l10n.approvalsFieldCounterparty,
            value: request.counterpartyLabel,
          ),
          if (request.amountMinor != null &&
              request.amountCurrency != null) ...[
            SizedBox(height: spacing.space2),
            _CardField(
              label: l10n.approvalsFieldAmount,
              value: formatApprovalAmount(
                context,
                amountMinor: request.amountMinor!,
                currency: request.amountCurrency!,
              ),
            ),
          ],
          SizedBox(height: spacing.space2),
          EnvoyAgentDisclosure(
            agentId: view.requester.personalAgentId,
            agentOwnerName: view.requester.ownerDisplayName,
          ),
          SizedBox(height: spacing.space2),
          EnvoyRowMeta(
            icon: LucideIcons.shieldAlert,
            text: approvalsGateReasonLabel(l10n, request.approvalReason),
          ),
          if (decided) ...<Widget>[
            SizedBox(height: spacing.space3),
            Wrap(
              spacing: spacing.space2,
              runSpacing: spacing.space1,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                _CardStatusPill(status: request.status),
                if (request.decidedAt != null)
                  Text(
                    l10n.approvalsDecidedAt(
                      context.formats.dateTime(request.decidedAt!),
                    ),
                    style: context.typography.caption.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _CardField extends StatelessWidget {
  const _CardField({required this.label, required this.value});

  final String label;
  final String value;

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
          style: context.typography.caption.copyWith(
            color: colors.textSecondary,
          ),
        ),
        SizedBox(height: spacing.space1),
        Text(
          value,
          style: context.typography.body.copyWith(color: colors.textPrimary),
        ),
      ],
    );
  }
}

class _CardStatusPill extends StatelessWidget {
  const _CardStatusPill({required this.status});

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
