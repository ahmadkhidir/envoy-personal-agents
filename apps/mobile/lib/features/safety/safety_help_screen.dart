import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/app_routes.dart';
import '../../../app/app_shell_status.dart';
import '../../../core/contracts/contracts.dart';
import '../../../theme/theme.dart';
import '../../../widgets/envoy_app_navigation_shell.dart';
import '../../../widgets/notice_banner.dart';
import '../../../widgets/route_illustration.dart';
import '../../../widgets/state_views.dart';
import 'safety_help_controller.dart';
import 'safety_help_resources.dart';

/// Screen 16: Safety & Help (`/safety`;
/// `docs/Envoy/screens/16-safety-help.md`, `FEAT-011`, Flow 6).
///
/// The blocked accounts list owns the first view, followed by report history,
/// crisis resources, Contact support, and safety guidance. Unblocking goes
/// through C-022 and report history through C-054. Every declared state is
/// composed, themed through `lib/theme/`, and navigates only through the
/// declared routes from `docs/Envoy/screens.md`.
class SafetyHelpScreen extends StatefulWidget {
  const SafetyHelpScreen({
    super.key,
    required this.controller,
    this.wrapInNavigationShell = true,
    this.onDestinationSelected,
    this.onOpenSettings,
    this.onRetryShellStatus,
    this.pendingApprovalsCount = 0,
    this.unreadNotificationsCount = 0,
    this.agentStatus,
    this.legalNotices = const <EnvoyLegalNotice>[],
    this.shellStatus = AppShellLoadStatus.ready,
    this.shellStatusMessage,
  });

  final SafetyHelpController controller;

  /// Wraps the screen in the shared authenticated navigation shell. Route
  /// wiring that supplies its own shell can turn this off.
  final bool wrapInNavigationShell;
  final ValueChanged<EnvoyShellDestination>? onDestinationSelected;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onRetryShellStatus;
  final int pendingApprovalsCount;
  final int unreadNotificationsCount;
  final PersonalAgentStatus? agentStatus;
  final List<EnvoyLegalNotice> legalNotices;
  final AppShellLoadStatus shellStatus;
  final String? shellStatusMessage;

  static const String route = AppRoutes.safetyHelp;

  @override
  State<SafetyHelpScreen> createState() => _SafetyHelpScreenState();
}

class _SafetyHelpScreenState extends State<SafetyHelpScreen> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
    unawaited(widget.controller.initialize());
  }

  @override
  void didUpdateWidget(SafetyHelpScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      unawaited(widget.controller.initialize());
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
    final String? feedback = widget.controller.takeFeedback();
    if (feedback == null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
        context,
      );
      if (messenger == null) {
        return;
      }
      final EnvoyColors colors = context.colors;
      final EnvoySpacing spacing = context.spacing;
      final EnvoyRadii radii = context.radii;
      final EnvoyTypography typography = context.typography;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: colors.neutral900,
            margin: EdgeInsets.all(spacing.space4),
            shape: RoundedRectangleBorder(borderRadius: radii.md),
            content: Text(
              feedback,
              style: typography.body.copyWith(color: colors.neutral100),
            ),
          ),
        );
    });
  }

  void _pushRoute(String route) {
    if (!mounted) {
      return;
    }
    unawaited(Navigator.of(context).pushNamed(route));
  }

  void _onShellDestinationSelected(EnvoyShellDestination destination) {
    _pushRoute(destination.route);
  }

  void _retryBlocked() {
    unawaited(widget.controller.loadBlockedOwners());
  }

  void _retryReports() {
    unawaited(widget.controller.loadReportHistory());
  }

  void _unblock(String friendshipId) {
    unawaited(widget.controller.unblockOwner(friendshipId));
  }

  void _contactSupport() {
    unawaited(widget.controller.contactSupport());
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (BuildContext context, Widget? _) {
        final Widget content = _SafetyHelpContent(
          controller: widget.controller,
          onRetryBlocked: _retryBlocked,
          onRetryReports: _retryReports,
          onUnblock: _unblock,
          onContactSupport: _contactSupport,
        );
        if (!widget.wrapInNavigationShell) {
          final EnvoyColors colors = context.colors;
          final EnvoyTypography typography = context.typography;
          return Scaffold(
            backgroundColor: colors.surface,
            appBar: AppBar(
              backgroundColor: colors.surface,
              surfaceTintColor: colors.surface,
              foregroundColor: colors.textPrimary,
              title: Text(
                'Safety & Help',
                overflow: TextOverflow.ellipsis,
                style: typography.heading.copyWith(color: colors.textPrimary),
              ),
            ),
            body: SafeArea(top: false, child: content),
          );
        }
        return EnvoyAppNavigationShell(
          title: 'Safety & Help',
          onDestinationSelected:
              widget.onDestinationSelected ?? _onShellDestinationSelected,
          onOpenSettings:
              widget.onOpenSettings ?? () => _pushRoute(AppRoutes.settings),
          onRetryStatus: widget.onRetryShellStatus,
          agentStatus: widget.agentStatus,
          legalNotices: widget.legalNotices,
          pendingApprovalsCount: widget.pendingApprovalsCount,
          unreadNotificationsCount: widget.unreadNotificationsCount,
          status: widget.shellStatus,
          statusMessage: widget.shellStatusMessage,
          child: content,
        );
      },
    );
  }
}

class _SafetyHelpContent extends StatelessWidget {
  const _SafetyHelpContent({
    required this.controller,
    required this.onRetryBlocked,
    required this.onRetryReports,
    required this.onUnblock,
    required this.onContactSupport,
  });

  final SafetyHelpController controller;
  final VoidCallback onRetryBlocked;
  final VoidCallback onRetryReports;
  final ValueChanged<String> onUnblock;
  final VoidCallback onContactSupport;

  @override
  Widget build(BuildContext context) {
    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: sizing.controlPrimary * 14),
        child: SingleChildScrollView(
          key: const ValueKey<String>('safety-help-scroll'),
          padding: EdgeInsets.fromLTRB(
            spacing.space4,
            spacing.space4,
            spacing.space4,
            spacing.space8,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (controller.isOffline) ...<Widget>[
                const EnvoyNoticeBanner(
                  key: ValueKey<String>('safety-offline-notice'),
                  title: "You're offline",
                  message:
                      'Saved blocked accounts and report history stay '
                      'readable. Reconnect to unblock an owner or contact '
                      'support.',
                  tone: EnvoyNoticeTone.warning,
                  icon: Icons.cloud_off_outlined,
                ),
                SizedBox(height: spacing.space4),
              ],
              _BlockedAccountsSection(
                controller: controller,
                onRetry: onRetryBlocked,
                onUnblock: onUnblock,
              ),
              SizedBox(height: spacing.space4),
              _ReportHistorySection(
                controller: controller,
                onRetry: onRetryReports,
              ),
              SizedBox(height: spacing.space4),
              _CrisisResourcesCard(controller: controller),
              SizedBox(height: spacing.space4),
              _ContactSupportSection(
                controller: controller,
                onContactSupport: onContactSupport,
              ),
              SizedBox(height: spacing.space4),
              const _SafetyGuidanceSection(),
            ],
          ),
        ),
      ),
    );
  }
}

class _BlockedAccountsSection extends StatelessWidget {
  const _BlockedAccountsSection({
    required this.controller,
    required this.onRetry,
    required this.onUnblock,
  });

  final SafetyHelpController controller;
  final VoidCallback onRetry;
  final ValueChanged<String> onUnblock;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;
    final EnvoyRadii radii = context.radii;
    final EnvoyElevation elevation = context.elevation;

    return Container(
      key: const ValueKey<String>('safety-blocked-section'),
      padding: EdgeInsets.all(spacing.space4),
      decoration: elevation.shadow2.decoration(
        color: colors.surface,
        borderRadius: radii.lg,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _SectionHeader(
              icon: Icons.block_outlined,
              iconColor: colors.danger700,
              title: 'Blocked accounts',
              subtitle:
                  'Blocked owners cannot contact your personal agent. Review '
                  'or unblock them here.',
            ),
            SizedBox(height: spacing.space3),
            _buildRegion(context, sizing),
          ],
        ),
      ),
    );
  }

  Widget _buildRegion(BuildContext context, EnvoySizing sizing) {
    if (!controller.hasBlockedData) {
      if (controller.isOffline) {
        return const EnvoyStateView.offline(
          key: ValueKey<String>('safety-blocked-offline'),
          title: 'Blocked accounts unavailable offline',
          message:
              'Reconnect to load your blocked accounts. Saved accounts stay '
              'readable here when available.',
        );
      }
      if (controller.blockedState == SafetyHelpListState.error) {
        return EnvoyStateView.error(
          key: const ValueKey<String>('safety-blocked-error'),
          title: "Couldn't load blocked accounts",
          message:
              controller.blockedError ??
              "We couldn't load your blocked accounts. Try again.",
          onRetry: controller.canRetryBlocked ? onRetry : null,
        );
      }
      return const EnvoyStateView.loading(
        key: ValueKey<String>('safety-blocked-loading'),
        title: 'Loading blocked accounts',
        message: 'Checking who is blocked from personal agent contact.',
      );
    }

    final List<Widget> children = <Widget>[];
    if (controller.blockedError != null) {
      children.addAll(<Widget>[
        EnvoyNoticeBanner(
          key: const ValueKey<String>('safety-blocked-refresh-error'),
          message: controller.blockedError!,
          tone: EnvoyNoticeTone.danger,
          icon: Icons.error_outline_rounded,
          actionLabel: 'Try again',
          actionEnabled: controller.canRetryBlocked,
          onAction: controller.canRetryBlocked ? onRetry : null,
        ),
        SizedBox(height: context.spacing.space3),
      ]);
    }
    if (controller.blockedState == SafetyHelpListState.loading) {
      children.addAll(<Widget>[
        const _RefreshingRow(
          key: ValueKey<String>('safety-blocked-refreshing'),
          message: 'Refreshing blocked accounts…',
        ),
        SizedBox(height: context.spacing.space3),
      ]);
    }
    if (controller.blockedOwners.isEmpty) {
      children.add(const _BlockedAccountsEmpty());
    } else {
      for (var index = 0; index < controller.blockedOwners.length; index++) {
        final FriendshipView owner = controller.blockedOwners[index];
        final String friendshipId = owner.friendship.id;
        if (index > 0) {
          children.add(
            Divider(
              height: context.spacing.space5,
              thickness: context.sizing.focusRingWidth / 2,
              color: context.colors.border,
            ),
          );
        }
        children.add(
          _BlockedOwnerRow(
            owner: owner,
            busy: controller.unblockingFriendshipId == friendshipId,
            canUnblock:
                controller.canUnblockOwner &&
                controller.unblockingFriendshipId != friendshipId,
            error: controller.unblockErrorFor(friendshipId),
            canRetry:
                controller.canUnblockOwner &&
                controller.unblockingFriendshipId != friendshipId,
            onUnblock: () => onUnblock(friendshipId),
          ),
        );
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}

class _BlockedAccountsEmpty extends StatelessWidget {
  const _BlockedAccountsEmpty();

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;
    final EnvoyTypography typography = context.typography;
    return Column(
      key: const ValueKey<String>('safety-blocked-empty'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: sizing.controlPrimary * 4),
            child: const AspectRatio(
              aspectRatio: 1,
              child: EnvoyRouteIllustration(
                illustration: RouteIllustration.noSafetyActivityRoute,
              ),
            ),
          ),
        ),
        SizedBox(height: spacing.space4),
        Semantics(
          header: true,
          child: Text(
            'No blocked accounts',
            textAlign: TextAlign.center,
            style: typography.heading.copyWith(color: colors.textPrimary),
          ),
        ),
        SizedBox(height: spacing.space2),
        Text(
          "When you block an owner, they'll show up here so you can review "
          'the block or unblock them. Unblocking clears the block, but both '
          'owners must consent again before agent contact can resume.',
          textAlign: TextAlign.center,
          style: typography.body.copyWith(color: colors.textSecondary),
        ),
        SizedBox(height: spacing.space2),
        Text(
          'If you need help with a report or safety concern, use Contact '
          'support below.',
          textAlign: TextAlign.center,
          style: typography.caption.copyWith(color: colors.textSecondary),
        ),
      ],
    );
  }
}

class _BlockedOwnerRow extends StatelessWidget {
  const _BlockedOwnerRow({
    required this.owner,
    required this.busy,
    required this.canUnblock,
    required this.error,
    required this.canRetry,
    required this.onUnblock,
  });

  final FriendshipView owner;
  final bool busy;
  final bool canUnblock;
  final String? error;
  final bool canRetry;
  final VoidCallback onUnblock;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;
    final EnvoyTypography typography = context.typography;
    final String id = owner.friendship.id;
    final String displayName = owner.otherAccount.displayName;
    final String hint = busy
        ? 'Unblocking $displayName.'
        : canUnblock
        ? 'Clears the block. Both owners must consent again before agent '
              'contact resumes.'
        : "Reconnect to unblock $displayName.";

    return Column(
      key: ValueKey<String>('safety-blocked-row-$id'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            ExcludeSemantics(
              child: Container(
                width: sizing.controlPrimary,
                height: sizing.controlPrimary,
                decoration: BoxDecoration(
                  color: colors.danger100,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.block_rounded,
                  size: sizing.iconSm,
                  color: colors.danger700,
                ),
              ),
            ),
            SizedBox(width: spacing.space3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    displayName,
                    style: typography.bodyLarge.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                  SizedBox(height: spacing.space1),
                  const _StatusChip(
                    label: 'Blocked',
                    tone: _StatusTone.danger,
                    icon: Icons.block_rounded,
                  ),
                  SizedBox(height: spacing.space1),
                  Text(
                    'Your personal agent cannot contact this owner.',
                    style: typography.caption.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        SizedBox(height: spacing.space2),
        Align(
          alignment: Alignment.centerRight,
          child: _SecondaryButton(
            key: ValueKey<String>('safety-unblock-$id'),
            label: busy ? 'Unblocking…' : 'Unblock',
            busy: busy,
            hint: hint,
            onPressed: canUnblock ? onUnblock : null,
          ),
        ),
        if (error != null) ...<Widget>[
          SizedBox(height: spacing.space2),
          _InlineActionError(
            key: ValueKey<String>('safety-unblock-error-$id'),
            message: error!,
            retryKey: ValueKey<String>('safety-unblock-retry-$id'),
            retryLabel: 'Try again',
            canRetry: canRetry,
            onRetry: onUnblock,
          ),
        ],
      ],
    );
  }
}

class _ReportHistorySection extends StatelessWidget {
  const _ReportHistorySection({
    required this.controller,
    required this.onRetry,
  });

  final SafetyHelpController controller;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyRadii radii = context.radii;
    final EnvoyElevation elevation = context.elevation;

    return Container(
      key: const ValueKey<String>('safety-reports-section'),
      padding: EdgeInsets.all(spacing.space4),
      decoration: elevation.shadow1.decoration(
        color: colors.surface,
        borderRadius: radii.lg,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _SectionHeader(
              icon: Icons.flag_outlined,
              iconColor: colors.lagoon700,
              title: 'Report history',
              subtitle:
                  'Each report you filed with its reason, status, and dates.',
            ),
            SizedBox(height: spacing.space3),
            _buildRegion(context),
          ],
        ),
      ),
    );
  }

  Widget _buildRegion(BuildContext context) {
    if (!controller.hasReportData) {
      if (controller.isOffline) {
        return const EnvoyStateView.offline(
          key: ValueKey<String>('safety-reports-offline'),
          title: 'Report history unavailable offline',
          message:
              'Reconnect to load your reports. Saved reports stay readable '
              'here when available.',
        );
      }
      if (controller.reportsState == SafetyHelpListState.error) {
        return EnvoyStateView.error(
          key: const ValueKey<String>('safety-reports-error'),
          title: "Couldn't load report history",
          message:
              controller.reportsError ??
              "We couldn't load your report history. Try again.",
          onRetry: controller.canRetryReports ? onRetry : null,
        );
      }
      return const EnvoyStateView.loading(
        key: ValueKey<String>('safety-reports-loading'),
        title: 'Loading report history',
        message: 'Checking the reports you filed and their status.',
      );
    }

    final List<Widget> children = <Widget>[];
    if (controller.reportsError != null) {
      children.addAll(<Widget>[
        EnvoyNoticeBanner(
          key: const ValueKey<String>('safety-reports-refresh-error'),
          message: controller.reportsError!,
          tone: EnvoyNoticeTone.danger,
          icon: Icons.error_outline_rounded,
          actionLabel: 'Try again',
          actionEnabled: controller.canRetryReports,
          onAction: controller.canRetryReports ? onRetry : null,
        ),
        SizedBox(height: context.spacing.space3),
      ]);
    }
    if (controller.reportsState == SafetyHelpListState.loading) {
      children.addAll(<Widget>[
        const _RefreshingRow(
          key: ValueKey<String>('safety-reports-refreshing'),
          message: 'Refreshing report history…',
        ),
        SizedBox(height: context.spacing.space3),
      ]);
    }
    if (controller.reports.isEmpty) {
      children.add(const _ReportsEmpty());
    } else {
      for (var index = 0; index < controller.reports.length; index++) {
        final SafetyReport report = controller.reports[index];
        if (index > 0) {
          children.add(
            Divider(
              height: context.spacing.space5,
              thickness: context.sizing.focusRingWidth / 2,
              color: context.colors.border,
            ),
          );
        }
        children.add(_ReportRow(report: report));
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}

class _ReportsEmpty extends StatelessWidget {
  const _ReportsEmpty();

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;
    final EnvoyTypography typography = context.typography;
    return Padding(
      key: const ValueKey<String>('safety-reports-empty'),
      padding: EdgeInsets.symmetric(vertical: spacing.space3),
      child: Column(
        children: <Widget>[
          ExcludeSemantics(
            child: Container(
              width: sizing.controlPrimary * 1.5,
              height: sizing.controlPrimary * 1.5,
              decoration: BoxDecoration(
                color: colors.surfaceSecondary,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.flag_outlined,
                size: sizing.iconMd,
                color: colors.lagoon700,
              ),
            ),
          ),
          SizedBox(height: spacing.space3),
          Semantics(
            header: true,
            child: Text(
              'No reports yet',
              textAlign: TextAlign.center,
              style: typography.heading.copyWith(color: colors.textPrimary),
            ),
          ),
          SizedBox(height: spacing.space2),
          Text(
            'Filed reports appear here with their reason, status, filing '
            'time, and closure time. Only the item you reported is included.',
            textAlign: TextAlign.center,
            style: typography.body.copyWith(color: colors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _ReportRow extends StatelessWidget {
  const _ReportRow({required this.report});

  final SafetyReport report;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    final String reason = safetyReportReasonLabel(report.reasonCode);
    final String status = safetyReportStatusLabel(report.status);
    final String filed = _formatDateTime(context, report.createdAt);
    final String closure = report.closedAt == null
        ? 'Not closed yet'
        : 'Closed ${_formatDateTime(context, report.closedAt!)}';

    return Container(
      key: ValueKey<String>('safety-report-${report.id}'),
      padding: EdgeInsets.symmetric(vertical: spacing.space1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: spacing.space2,
            runSpacing: spacing.space2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text(
                reason,
                style: typography.bodyLarge.copyWith(color: colors.textPrimary),
              ),
              _StatusChip(
                label: status,
                tone: _statusTone(report.status),
                icon: _statusIcon(report.status),
              ),
            ],
          ),
          SizedBox(height: spacing.space2),
          Text(
            'Filed $filed',
            style: typography.caption.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.space1),
          Text(
            closure,
            style: typography.caption.copyWith(color: colors.textSecondary),
          ),
        ],
      ),
    );
  }

  static _StatusTone _statusTone(SafetyReportStatus status) {
    switch (status) {
      case SafetyReportStatus.open:
        return _StatusTone.info;
      case SafetyReportStatus.actioned:
        return _StatusTone.success;
      case SafetyReportStatus.dismissed:
        return _StatusTone.neutral;
    }
  }

  static IconData _statusIcon(SafetyReportStatus status) {
    switch (status) {
      case SafetyReportStatus.open:
        return Icons.schedule_rounded;
      case SafetyReportStatus.actioned:
        return Icons.check_circle_outline_rounded;
      case SafetyReportStatus.dismissed:
        return Icons.remove_circle_outline_rounded;
    }
  }
}

class _CrisisResourcesCard extends StatelessWidget {
  const _CrisisResourcesCard({required this.controller});

  final SafetyHelpController controller;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;
    final EnvoyRadii radii = context.radii;
    final EnvoyTypography typography = context.typography;
    final SafetyCrisisResources resources = controller.crisisResources;

    return Container(
      key: const ValueKey<String>('safety-crisis-card'),
      padding: EdgeInsets.all(spacing.space4),
      decoration: BoxDecoration(
        color: colors.surfaceSecondary,
        borderRadius: radii.lg,
        border: Border.all(color: colors.lagoon300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ExcludeSemantics(
                child: Icon(
                  Icons.health_and_safety_outlined,
                  size: sizing.iconMd,
                  color: colors.lagoon700,
                ),
              ),
              SizedBox(width: spacing.space3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Semantics(
                      header: true,
                      child: Text(
                        controller.isResolvingLocale
                            ? 'Crisis resources'
                            : resources.heading,
                        style: typography.heading.copyWith(
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                    SizedBox(height: spacing.space1),
                    Text(
                      'If you are in immediate danger, contact your local '
                      'emergency services now.',
                      style: typography.body.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: spacing.space3),
          if (controller.isResolvingLocale)
            const _RefreshingRow(
              key: ValueKey<String>('safety-crisis-loading'),
              message: 'Loading regional crisis resources…',
            )
          else ...<Widget>[
            if (resources.isDefaultFallback) ...<Widget>[
              Container(
                key: const ValueKey<String>('safety-crisis-unavailable'),
                padding: EdgeInsets.all(spacing.space3),
                decoration: BoxDecoration(
                  color: colors.warning100,
                  borderRadius: radii.md,
                  border: Border.all(color: colors.warning300),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    ExcludeSemantics(
                      child: Icon(
                        Icons.info_outline_rounded,
                        size: sizing.iconSm,
                        color: colors.warning700,
                      ),
                    ),
                    SizedBox(width: spacing.space2),
                    Expanded(
                      child: Text(
                        "We couldn't match your account locale to a supported "
                        'region, so the United States and European Union '
                        'defaults are shown. Contact support below if you need '
                        'help finding local services.',
                        style: typography.body.copyWith(
                          color: colors.warning900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: spacing.space3),
            ],
            for (
              var groupIndex = 0;
              groupIndex < resources.groups.length;
              groupIndex++
            ) ...<Widget>[
              if (groupIndex > 0) SizedBox(height: spacing.space3),
              _CrisisGroupBlock(group: resources.groups[groupIndex]),
            ],
          ],
        ],
      ),
    );
  }
}

class _CrisisGroupBlock extends StatelessWidget {
  const _CrisisGroupBlock({required this.group});

  final SafetyCrisisGroup group;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          group.heading,
          style: typography.label.copyWith(color: colors.lagoon900),
        ),
        for (final SafetyCrisisLine line in group.lines) ...<Widget>[
          SizedBox(height: spacing.space2),
          Text(
            line.label,
            style: typography.caption.copyWith(color: colors.lagoon900),
          ),
          SizedBox(height: spacing.space1),
          Text(
            line.detail,
            style: typography.body.copyWith(color: colors.textPrimary),
          ),
        ],
      ],
    );
  }
}

class _ContactSupportSection extends StatelessWidget {
  const _ContactSupportSection({
    required this.controller,
    required this.onContactSupport,
  });

  final SafetyHelpController controller;
  final VoidCallback onContactSupport;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyRadii radii = context.radii;
    final EnvoyElevation elevation = context.elevation;
    final EnvoyTypography typography = context.typography;
    final String? hint = controller.canContactSupport
        ? null
        : controller.isContactingSupport
        ? 'Opening support.'
        : 'Reconnect to contact support.';

    return Container(
      key: const ValueKey<String>('safety-contact-support-section'),
      padding: EdgeInsets.all(spacing.space4),
      decoration: elevation.shadow1.decoration(
        color: colors.surface,
        borderRadius: radii.lg,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _SectionHeader(
              icon: Icons.support_agent_outlined,
              iconColor: colors.lagoon700,
              title: 'Need help from a person?',
              subtitle:
                  'Reach support for reports, safety concerns, or account '
                  'help.',
            ),
            SizedBox(height: spacing.space4),
            Align(
              alignment: Alignment.centerLeft,
              child: _PrimaryButton(
                key: const ValueKey<String>('safety-contact-support'),
                label: controller.isContactingSupport
                    ? 'Opening support…'
                    : 'Contact support',
                busy: controller.isContactingSupport,
                hint: hint,
                onPressed: controller.canContactSupport
                    ? onContactSupport
                    : null,
              ),
            ),
            SizedBox(height: spacing.space2),
            Text(
              'Email ${controller.supportContactAddress} for reports, safety '
              'concerns, or account help.',
              style: typography.caption.copyWith(color: colors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _SafetyGuidanceSection extends StatelessWidget {
  const _SafetyGuidanceSection();

  static const List<IconData> _icons = <IconData>[
    Icons.verified_user_outlined,
    Icons.handshake_outlined,
    Icons.block_outlined,
    Icons.flag_outlined,
  ];

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyRadii radii = context.radii;
    final EnvoyElevation elevation = context.elevation;

    return Container(
      key: const ValueKey<String>('safety-help-resources'),
      padding: EdgeInsets.all(spacing.space4),
      decoration: elevation.shadow1.decoration(
        color: colors.surface,
        borderRadius: radii.lg,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _SectionHeader(
              icon: Icons.menu_book_outlined,
              iconColor: colors.lagoon700,
              title: 'Safety guidance',
              subtitle:
                  'How agent disclosure, consent, blocking, and reporting '
                  'work.',
            ),
            for (var index = 0; index < safetyHelpArticles.length; index++)
              _GuidanceArticle(
                article: safetyHelpArticles[index],
                icon: _icons[index],
                isFirst: index == 0,
              ),
          ],
        ),
      ),
    );
  }
}

class _GuidanceArticle extends StatelessWidget {
  const _GuidanceArticle({
    required this.article,
    required this.icon,
    required this.isFirst,
  });

  final SafetyHelpArticle article;
  final IconData icon;
  final bool isFirst;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;
    final EnvoyTypography typography = context.typography;
    final double top = isFirst ? spacing.space4 : spacing.space3;
    return Padding(
      padding: EdgeInsets.only(top: top),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ExcludeSemantics(
            child: Container(
              width: sizing.controlTouchMin,
              height: sizing.controlTouchMin,
              decoration: BoxDecoration(
                color: colors.surfaceSecondary,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: sizing.iconSm, color: colors.lagoon700),
            ),
          ),
          SizedBox(width: spacing.space3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  article.title,
                  style: typography.label.copyWith(color: colors.textPrimary),
                ),
                SizedBox(height: spacing.space1),
                Text(
                  article.body,
                  style: typography.body.copyWith(color: colors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;
    final EnvoyTypography typography = context.typography;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ExcludeSemantics(
          child: Icon(icon, size: sizing.iconMd, color: iconColor),
        ),
        SizedBox(width: spacing.space3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: typography.title.copyWith(color: colors.textPrimary),
                ),
              ),
              SizedBox(height: spacing.space1),
              Text(
                subtitle,
                style: typography.caption.copyWith(color: colors.textSecondary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

enum _StatusTone { info, success, neutral, danger }

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.label,
    required this.tone,
    required this.icon,
  });

  final String label;
  final _StatusTone tone;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;
    final EnvoyRadii radii = context.radii;
    final EnvoyTypography typography = context.typography;

    final ({Color background, Color foreground, Color border}) palette =
        switch (tone) {
          _StatusTone.info => (
            background: colors.surfaceSecondary,
            foreground: colors.lagoon900,
            border: colors.lagoon300,
          ),
          _StatusTone.success => (
            background: colors.success100,
            foreground: colors.success900,
            border: colors.success300,
          ),
          _StatusTone.neutral => (
            background: colors.neutral100,
            foreground: colors.neutral700,
            border: colors.neutral300,
          ),
          _StatusTone.danger => (
            background: colors.danger100,
            foreground: colors.danger900,
            border: colors.danger300,
          ),
        };

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: spacing.space2,
        vertical: spacing.space1,
      ),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: radii.full,
        border: Border.all(color: palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ExcludeSemantics(
            child: Icon(icon, size: sizing.iconSm, color: palette.foreground),
          ),
          SizedBox(width: spacing.space1),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: typography.label.copyWith(color: palette.foreground),
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineActionError extends StatelessWidget {
  const _InlineActionError({
    super.key,
    required this.message,
    required this.retryKey,
    required this.retryLabel,
    required this.canRetry,
    required this.onRetry,
  });

  final String message;
  final Key retryKey;
  final String retryLabel;
  final bool canRetry;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;
    final EnvoyRadii radii = context.radii;
    final EnvoyTypography typography = context.typography;
    return Container(
      padding: EdgeInsets.all(spacing.space3),
      decoration: BoxDecoration(
        color: colors.danger100,
        borderRadius: radii.md,
        border: Border.all(color: colors.danger300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ExcludeSemantics(
                child: Icon(
                  Icons.error_outline_rounded,
                  size: sizing.iconSm,
                  color: colors.danger700,
                ),
              ),
              SizedBox(width: spacing.space2),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    message,
                    style: typography.body.copyWith(color: colors.danger900),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: spacing.space1),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              key: retryKey,
              onPressed: canRetry ? onRetry : null,
              style: TextButton.styleFrom(
                foregroundColor: colors.danger700,
                disabledForegroundColor: colors.neutral500,
                minimumSize: Size(
                  sizing.controlTouchMin,
                  sizing.controlTouchMin,
                ),
                padding: EdgeInsets.symmetric(horizontal: spacing.space3),
                textStyle: typography.label,
                shape: RoundedRectangleBorder(borderRadius: radii.md),
              ),
              child: Text(retryLabel),
            ),
          ),
        ],
      ),
    );
  }
}

class _RefreshingRow extends StatelessWidget {
  const _RefreshingRow({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    return Semantics(
      liveRegion: true,
      child: Row(
        children: <Widget>[
          _BusyIndicator(color: colors.lagoon700),
          SizedBox(width: spacing.space2),
          Expanded(
            child: Text(
              message,
              style: typography.caption.copyWith(color: colors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

class _BusyIndicator extends StatelessWidget {
  const _BusyIndicator({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    final EnvoySizing sizing = context.sizing;
    if (context.motion.isReduced) {
      return Icon(
        Icons.hourglass_empty_rounded,
        size: sizing.iconSm,
        color: color,
      );
    }
    return SizedBox.square(
      dimension: sizing.iconSm,
      child: CircularProgressIndicator(
        color: color,
        strokeWidth: sizing.focusRingWidth,
      ),
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    super.key,
    required this.label,
    required this.busy,
    required this.onPressed,
    this.hint,
  });

  final String label;
  final bool busy;
  final VoidCallback? onPressed;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;
    final EnvoyRadii radii = context.radii;
    final EnvoyTypography typography = context.typography;
    final bool enabled = onPressed != null;
    final Widget button = FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: colors.lagoon700,
        foregroundColor: colors.lagoon100,
        disabledBackgroundColor: colors.neutral300,
        disabledForegroundColor: colors.neutral500,
        minimumSize: Size(sizing.controlTouchMin, sizing.controlPrimary),
        padding: EdgeInsets.symmetric(horizontal: spacing.space5),
        textStyle: typography.label,
        shape: RoundedRectangleBorder(borderRadius: radii.md),
      ),
      child: busy
          ? Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: spacing.space2,
              runSpacing: spacing.space1,
              children: <Widget>[
                _BusyIndicator(
                  color: enabled ? colors.lagoon100 : colors.neutral500,
                ),
                Text(label),
              ],
            )
          : Text(label),
    );
    return _withHint(button, hint);
  }
}

class _SecondaryButton extends StatelessWidget {
  const _SecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.hint,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;
    final EnvoyRadii radii = context.radii;
    final EnvoyTypography typography = context.typography;
    final Widget button = OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: colors.lagoon700,
        disabledForegroundColor: colors.neutral500,
        side: BorderSide(
          color: onPressed == null ? colors.neutral300 : colors.lagoon700,
          width: sizing.focusRingWidth / 2,
        ),
        minimumSize: Size(sizing.controlTouchMin, sizing.controlPrimary),
        padding: EdgeInsets.symmetric(horizontal: spacing.space5),
        textStyle: typography.label,
        shape: RoundedRectangleBorder(borderRadius: radii.md),
      ),
      child: busy
          ? Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: spacing.space2,
              runSpacing: spacing.space1,
              children: <Widget>[
                _BusyIndicator(
                  color: onPressed == null
                      ? colors.neutral500
                      : colors.lagoon700,
                ),
                Text(label),
              ],
            )
          : Text(label),
    );
    return _withHint(button, hint);
  }
}

Widget _withHint(Widget button, String? hint) {
  if (hint == null) {
    return button;
  }
  return Semantics(hint: hint, child: button);
}

String _formatDateTime(BuildContext context, DateTime value) {
  final MaterialLocalizations localizations = MaterialLocalizations.of(context);
  final DateTime local = value.toLocal();
  final String date = localizations.formatMediumDate(local);
  final String time = localizations.formatTimeOfDay(
    TimeOfDay.fromDateTime(local),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  return '$date, $time';
}
