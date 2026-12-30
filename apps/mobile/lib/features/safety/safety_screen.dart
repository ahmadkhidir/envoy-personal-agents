/// Screen 16: Safety & Help (`/safety`;
/// `docs/Envoy/screens/16-safety-help.md`; `FEAT-011`;
/// `C-011`, `C-019`, `C-022`, `C-054`;
/// `docs/Envoy/user-flow/06-manage-account-and-safety.md` Flow 6 and
/// `docs/Envoy/user-flow/05-review-activity-notifications.md` Flow 5).
///
/// Blocked accounts own the top of the screen as the declared Visual Focus,
/// with report history following, then support guidance, region-appropriate
/// crisis resources, and Contact support. Crisis resources and Contact
/// support stay available across loading, error, offline, and fallback
/// states. Every declared state composes shared theme tokens, the navigation
/// shell, shared state views, notices, and feature-local copy.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart' hide Notification;

import '../../app/app_routes.dart';
import '../../core/contracts/contracts.dart';
import '../../core/offline/offline.dart';
import '../../core/platform/platform.dart';
import '../../core/providers.dart';
import '../../l10n/l10n.dart';
import '../../theme/theme.dart';
import '../../widgets/widgets.dart';
import 'l10n/safety_l10n.dart';
import 'safety_controller.dart';
import 'safety_crisis_resources.dart';
import 'safety_messages.dart';

/// Route builder for `AppRoutes.safetyHelp` (`/safety`).
Widget safetyRoute(BuildContext context, Map<String, String> parameters) {
  return const SafetyScreen();
}

/// Screen 16 Safety & Help.
class SafetyScreen extends ConsumerStatefulWidget {
  const SafetyScreen({
    super.key,
    this.controller,
    this.onNavigate,
    this.mailComposerGateway,
  });

  /// Optional injected controller for deterministic widget tests. When null,
  /// the screen builds one from the app providers and owns its lifecycle.
  final SafetyController? controller;

  /// Navigation callback for declared routes. Defaults to `go_router` when
  /// present.
  final ValueChanged<String>? onNavigate;

  /// Optional mail-composer boundary for the screen-owned controller; tests
  /// normally inject a controller instead.
  final MailComposerGateway? mailComposerGateway;

  @override
  ConsumerState<SafetyScreen> createState() => _SafetyScreenState();
}

class _SafetyScreenState extends ConsumerState<SafetyScreen> {
  late final SafetyController _controller;
  late final bool _ownsController;
  bool _drainScheduled = false;

  @override
  void initState() {
    super.initState();
    final SafetyController? injected = widget.controller;
    if (injected != null) {
      _controller = injected;
      _ownsController = false;
    } else {
      _controller = SafetyController(
        coreClient: ref.read(coreServiceClientProvider),
        mailComposerGateway: widget.mailComposerGateway,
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
      unawaited(_controller.initialize());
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

  void _onControllerChanged() {
    if (!mounted) {
      return;
    }
    setState(() {});
    _scheduleDrainFeedback();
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
    SafetyFeedback? latest;
    while (true) {
      final SafetyFeedback? next = _controller.takeFeedback();
      if (next == null) {
        break;
      }
      latest = next;
    }
    if (latest == null) {
      return;
    }
    final SafetyLocalizations l10n = context.safetyL10n;
    ScaffoldMessenger.of(context).clearSnackBars();
    EnvoyFeedback.show(
      context,
      message: safetyFeedbackMessage(l10n, latest),
      tone: EnvoyStatusTone.success,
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

  Future<void> _contactSupport() async {
    final SafetyLocalizations l10n = context.safetyL10n;
    final ContactSupportOutcome outcome = await _controller.contactSupport();
    if (!mounted) {
      return;
    }
    switch (outcome) {
      case ContactSupportOutcome.mailComposerOpened:
        break;
      case ContactSupportOutcome.addressCopied:
        ScaffoldMessenger.of(context).clearSnackBars();
        EnvoyFeedback.show(
          context,
          message: l10n.safetyContactSupportCopiedMessage(supportEmailAddress),
          tone: EnvoyStatusTone.success,
        );
      case ContactSupportOutcome.failed:
        final SafetyIssue issue =
            _controller.contactSupportIssue ??
            const SafetyIssue(SafetyIssueKind.generic);
        ScaffoldMessenger.of(context).clearSnackBars();
        EnvoyFeedback.show(
          context,
          message: safetyIssueMessage(l10n, issue),
          tone: EnvoyStatusTone.danger,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final SafetyLocalizations l10n = context.safetyL10n;
    final EnvoyLocalizations sharedL10n = context.l10n;
    final EnvoySpacing spacing = context.spacing;

    return EnvoyNavigationShell(
      title: l10n.safetyTitle,
      selectedRoute: AppRoutes.safetyHelp,
      onNavigate: _navigate,
      scrollable: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ..._buildStatusNotices(context, l10n, sharedL10n),
          _buildActivity(context, l10n, sharedL10n),
          SizedBox(height: spacing.space5),
          _buildSupportResources(context, l10n),
        ],
      ),
    );
  }

  List<Widget> _buildStatusNotices(
    BuildContext context,
    SafetyLocalizations l10n,
    EnvoyLocalizations sharedL10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    final List<Widget> notices = <Widget>[];
    if (_controller.isOffline) {
      notices.add(
        EnvoyOfflineNotice(
          key: const ValueKey<String>('safety-offline-notice'),
          title: l10n.safetyOfflineTitle,
          message: _controller.hasLoaded
              ? l10n.safetyOfflineMessageCached
              : l10n.safetyOfflineMessageNoCache,
          blockedActionsReason: l10n.safetyOfflineBlockedReason,
        ),
      );
      notices.add(SizedBox(height: spacing.space4));
    }
    final SafetyIssue? activityIssue = _controller.activityIssue;
    if (_controller.hasLoaded && activityIssue != null) {
      notices.add(
        EnvoyNoticeBanner(
          key: const ValueKey<String>('safety-refresh-error'),
          title: l10n.safetyActivityRefreshErrorTitle,
          message: safetyIssueMessage(l10n, activityIssue),
          tone: EnvoyStatusTone.danger,
          actionLabel: _controller.canRetryActivity
              ? sharedL10n.commonRetry
              : null,
          onAction: _controller.canRetryActivity
              ? () => unawaited(_controller.refresh())
              : null,
        ),
      );
      notices.add(SizedBox(height: spacing.space3));
    }
    return notices;
  }

  // ---------------------------------------------------------------------------
  // Safety activity: blocked accounts and report history
  // ---------------------------------------------------------------------------

  Widget _buildActivity(
    BuildContext context,
    SafetyLocalizations l10n,
    EnvoyLocalizations sharedL10n,
  ) {
    if (_controller.isInitialLoading) {
      return _buildLoadingSections(context, l10n);
    }
    if (_controller.isOffline && !_controller.hasLoaded) {
      return _buildOfflineNoCacheCard(context, l10n);
    }
    if (!_controller.hasLoaded) {
      final SafetyIssue issue =
          _controller.activityIssue ??
          const SafetyIssue(SafetyIssueKind.generic);
      return EnvoyCard(
        key: const ValueKey<String>('safety-activity-error'),
        child: EnvoyErrorView(
          title: l10n.safetyActivityLoadErrorTitle,
          message: safetyIssueMessage(l10n, issue),
          retryLabel: sharedL10n.commonRetry,
          onRetry: _controller.canRetryActivity
              ? () => unawaited(_controller.refresh())
              : null,
        ),
      );
    }
    final EnvoySpacing spacing = context.spacing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _buildBlockedAccounts(context, l10n),
        SizedBox(height: spacing.space5),
        _buildReportHistory(context, l10n),
      ],
    );
  }

  Widget _buildLoadingSections(BuildContext context, SafetyLocalizations l10n) {
    final EnvoySpacing spacing = context.spacing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        EnvoyCard(
          key: const ValueKey<String>('safety-blocked-loading'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _SectionHeading(
                title: l10n.safetyBlockedHeading,
                description: l10n.safetyBlockedDescription,
              ),
              SizedBox(height: spacing.space2),
              EnvoyLoadingView(message: l10n.safetyLoadingActivity),
            ],
          ),
        ),
        SizedBox(height: spacing.space5),
        EnvoyCard(
          key: const ValueKey<String>('safety-reports-loading'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _SectionHeading(
                title: l10n.safetyReportsHeading,
                description: l10n.safetyReportsDescription,
              ),
              SizedBox(height: spacing.space2),
              EnvoyLoadingView(message: l10n.safetyLoadingActivity),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildOfflineNoCacheCard(
    BuildContext context,
    SafetyLocalizations l10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    final EnvoyColors colors = context.colors;
    return EnvoyCard(
      key: const ValueKey<String>('safety-offline-no-cache'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          ExcludeSemantics(
            child: Icon(
              LucideIcons.wifiOff,
              size: context.sizing.iconLg,
              color: colors.neutral700,
            ),
          ),
          SizedBox(height: spacing.space3),
          Text(
            l10n.safetyOfflineNoCacheTitle,
            textAlign: TextAlign.center,
            style: typography.heading.copyWith(color: colors.textPrimary),
          ),
          SizedBox(height: spacing.space1),
          Text(
            l10n.safetyOfflineNoCacheMessage,
            textAlign: TextAlign.center,
            style: typography.body.copyWith(color: colors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildBlockedAccounts(BuildContext context, SafetyLocalizations l10n) {
    final EnvoySpacing spacing = context.spacing;
    final List<FriendshipView> accounts = _controller.blockedAccounts;
    final SafetyIssue? unblockIssue = _controller.unblockIssue;
    final OfflineWriteDecision decision = _controller.writeDecision(
      OfflineActionKind.safetyMutation,
    );
    final bool hasUnblockable = accounts.any(_controller.blockedByActingOwner);

    return EnvoyCard(
      key: const ValueKey<String>('safety-blocked-section'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _SectionHeading(
            title: l10n.safetyBlockedHeading,
            description: l10n.safetyBlockedDescription,
          ),
          SizedBox(height: spacing.space3),
          if (unblockIssue != null) ...<Widget>[
            EnvoyNoticeBanner(
              key: const ValueKey<String>('safety-unblock-error'),
              title: l10n.safetyUnblockErrorTitle(
                _controller.unblockErrorName ?? '',
              ),
              message: safetyIssueMessage(l10n, unblockIssue),
              tone: EnvoyStatusTone.danger,
              actionLabel: _controller.canRetryUnblock
                  ? context.l10n.commonRetry
                  : null,
              onAction: _controller.canRetryUnblock
                  ? () => unawaited(_controller.retryUnblock())
                  : null,
            ),
            SizedBox(height: spacing.space3),
          ],
          if (accounts.isEmpty)
            EnvoyEmptyView(
              key: const ValueKey<String>('safety-blocked-empty'),
              illustration: EnvoyRouteAsset.noSafetyActivityRoute,
              title: l10n.safetyBlockedEmptyTitle,
              message: l10n.safetyBlockedEmptyMessage,
              actionLabel: l10n.safetyContactSupportAction,
              onAction: _controller.canContactSupport
                  ? () => unawaited(_contactSupport())
                  : null,
            )
          else ...<Widget>[
            for (var index = 0; index < accounts.length; index++) ...<Widget>[
              _BlockedAccountRow(
                key: ValueKey<String>(
                  'safety-blocked-${accounts[index].friendship.id}',
                ),
                view: accounts[index],
                l10n: l10n,
                blockedByActingOwner: _controller.blockedByActingOwner(
                  accounts[index],
                ),
                isBusy: _controller.isUnblocking(accounts[index].friendship.id),
                canUnblock: _controller.canUnblock(accounts[index]),
                onUnblock: () => unawaited(
                  _controller.unblock(accounts[index].friendship.id),
                ),
              ),
              if (index < accounts.length - 1)
                Divider(height: context.sizing.focusRingWidth),
            ],
            if (hasUnblockable &&
                !decision.isAllowed &&
                !_controller.isOffline) ...<Widget>[
              SizedBox(height: spacing.space3),
              EnvoyBlockedActionReason(
                key: const ValueKey<String>('safety-unblock-blocked-reason'),
                reason: safetyBlockedReason(l10n, decision.blockReason),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildReportHistory(BuildContext context, SafetyLocalizations l10n) {
    final EnvoySpacing spacing = context.spacing;
    final List<SafetyReport> reports = _controller.reports;
    return EnvoyCard(
      key: const ValueKey<String>('safety-reports-section'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _SectionHeading(
            title: l10n.safetyReportsHeading,
            description: l10n.safetyReportsDescription,
          ),
          SizedBox(height: spacing.space3),
          if (reports.isEmpty)
            EnvoyNoticeBanner(
              key: const ValueKey<String>('safety-reports-empty'),
              title: l10n.safetyReportsEmptyTitle,
              message: l10n.safetyReportsEmptyMessage,
              tone: EnvoyStatusTone.neutral,
              icon: LucideIcons.flag,
              liveRegion: false,
            )
          else
            for (var index = 0; index < reports.length; index++) ...<Widget>[
              _ReportHistoryRow(
                key: ValueKey<String>('safety-report-${reports[index].id}'),
                report: reports[index],
                l10n: l10n,
              ),
              if (index < reports.length - 1)
                Divider(height: context.sizing.focusRingWidth),
            ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Support resources, crisis resources, and Contact support
  // ---------------------------------------------------------------------------

  Widget _buildSupportResources(
    BuildContext context,
    SafetyLocalizations l10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    final List<({String title, String body})> guidance =
        <({String title, String body})>[
          (
            title: l10n.safetyGuidanceDisclosureTitle,
            body: l10n.safetyGuidanceDisclosureBody,
          ),
          (
            title: l10n.safetyGuidanceConsentTitle,
            body: l10n.safetyGuidanceConsentBody,
          ),
          (
            title: l10n.safetyGuidanceBlockingTitle,
            body: l10n.safetyGuidanceBlockingBody,
          ),
          (
            title: l10n.safetyGuidanceReportingTitle,
            body: l10n.safetyGuidanceReportingBody,
          ),
        ];
    final List<CrisisResource> resources = _controller.crisisResources;
    final SafetyIssue? contactIssue = _controller.contactSupportIssue;

    return EnvoyCard(
      key: const ValueKey<String>('safety-support-resources'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _SectionHeading(
            title: l10n.safetySupportHeading,
            description: l10n.safetySupportDescription,
          ),
          SizedBox(height: spacing.space4),
          for (var index = 0; index < guidance.length; index++) ...<Widget>[
            _GuidanceItem(
              title: guidance[index].title,
              body: guidance[index].body,
            ),
            if (index < guidance.length - 1) SizedBox(height: spacing.space4),
          ],
          SizedBox(height: spacing.space5),
          Divider(height: context.sizing.focusRingWidth),
          SizedBox(height: spacing.space4),
          _SubHeading(title: l10n.safetyCrisisHeading),
          SizedBox(height: spacing.space1),
          Text(
            l10n.safetyCrisisDescription,
            style: context.typography.body.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
          SizedBox(height: spacing.space3),
          if (_controller.crisisUnavailable) ...<Widget>[
            EnvoyNoticeBanner(
              key: const ValueKey<String>('safety-crisis-default'),
              title: l10n.safetyCrisisDefaultTitle,
              message: l10n.safetyCrisisDefaultMessage,
              tone: EnvoyStatusTone.info,
              icon: LucideIcons.globe,
              liveRegion: false,
            ),
            SizedBox(height: spacing.space3),
          ],
          for (final CrisisRegion region in CrisisRegion.values)
            if (resources.any(
              (CrisisResource resource) => resource.region == region,
            )) ...<Widget>[
              _CrisisRegionGroup(
                key: ValueKey<String>('safety-crisis-region-${region.name}'),
                region: region,
                resources: resources
                    .where(
                      (CrisisResource resource) => resource.region == region,
                    )
                    .toList(growable: false),
                l10n: l10n,
              ),
              SizedBox(height: spacing.space3),
            ],
          Divider(height: context.sizing.focusRingWidth),
          SizedBox(height: spacing.space4),
          _SubHeading(title: l10n.safetyContactSupportHeading),
          SizedBox(height: spacing.space1),
          Text(
            l10n.safetyContactSupportHelper(supportEmailAddress),
            style: context.typography.body.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
          SizedBox(height: spacing.space3),
          EnvoyPrimaryButton(
            key: const ValueKey<String>('safety-contact-support'),
            label: _controller.isContactingSupport
                ? l10n.safetyContactSupportOpening
                : l10n.safetyContactSupportAction,
            icon: LucideIcons.mail,
            loading: _controller.isContactingSupport,
            onPressed: _controller.canContactSupport
                ? () => unawaited(_contactSupport())
                : null,
            expand: true,
          ),
          if (_controller.handlerUnavailable) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              key: const ValueKey<String>('safety-contact-copied'),
              title: l10n.safetyContactSupportCopiedTitle,
              message: l10n.safetyContactSupportCopiedMessage(
                supportEmailAddress,
              ),
              tone: EnvoyStatusTone.success,
              icon: LucideIcons.copyCheck,
            ),
          ],
          if (contactIssue != null) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              key: const ValueKey<String>('safety-contact-error'),
              title: l10n.safetyContactSupportErrorTitle,
              message: safetyIssueMessage(l10n, contactIssue),
              tone: EnvoyStatusTone.danger,
              actionLabel: _controller.canContactSupport
                  ? context.l10n.commonRetry
                  : null,
              onAction: _controller.canContactSupport
                  ? () => unawaited(_contactSupport())
                  : null,
            ),
          ],
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Screen-specific composition pieces
// -----------------------------------------------------------------------------

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, this.description});

  final String title;
  final String? description;

  @override
  Widget build(BuildContext context) {
    final EnvoySpacing spacing = context.spacing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(
            title,
            style: context.typography.heading.copyWith(
              color: context.colors.textPrimary,
            ),
          ),
        ),
        if (description != null) ...<Widget>[
          SizedBox(height: spacing.space1),
          Text(
            description!,
            style: context.typography.caption.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
        ],
      ],
    );
  }
}

class _SubHeading extends StatelessWidget {
  const _SubHeading({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(
        title,
        style: context.typography.body.copyWith(
          color: context.colors.textPrimary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _BlockedAccountRow extends StatelessWidget {
  const _BlockedAccountRow({
    super.key,
    required this.view,
    required this.l10n,
    required this.blockedByActingOwner,
    required this.isBusy,
    required this.canUnblock,
    required this.onUnblock,
  });

  final FriendshipView view;
  final SafetyLocalizations l10n;
  final bool blockedByActingOwner;
  final bool isBusy;
  final bool canUnblock;
  final VoidCallback onUnblock;

  @override
  Widget build(BuildContext context) {
    final EnvoySpacing spacing = context.spacing;
    final String name = view.otherAccount.displayName;
    return Semantics(
      container: true,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: spacing.space2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    name,
                    style: context.typography.body.copyWith(
                      color: context.colors.textPrimary,
                    ),
                  ),
                  SizedBox(height: spacing.space2),
                  EnvoyStatusPill(
                    label: blockedByActingOwner
                        ? l10n.safetyBlockedStateByYou
                        : l10n.safetyBlockedStateByThem,
                    tone: blockedByActingOwner
                        ? EnvoyStatusTone.warning
                        : EnvoyStatusTone.neutral,
                    icon: LucideIcons.ban,
                  ),
                  if (!blockedByActingOwner) ...<Widget>[
                    SizedBox(height: spacing.space2),
                    Text(
                      l10n.safetyBlockedOtherCannotUnblock,
                      style: context.typography.caption.copyWith(
                        color: context.colors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (blockedByActingOwner) ...<Widget>[
              SizedBox(width: spacing.space3),
              Semantics(
                container: true,
                button: true,
                enabled: canUnblock,
                label: l10n.safetyBlockedUnblockSemantics(name),
                onTap: canUnblock ? onUnblock : null,
                excludeSemantics: true,
                child: EnvoySecondaryButton(
                  label: isBusy
                      ? l10n.safetyBlockedUnblocking
                      : l10n.safetyBlockedUnblockAction,
                  loading: isBusy,
                  onPressed: canUnblock ? onUnblock : null,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReportHistoryRow extends StatelessWidget {
  const _ReportHistoryRow({
    super.key,
    required this.report,
    required this.l10n,
  });

  final SafetyReport report;
  final SafetyLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    final EnvoyColors colors = context.colors;
    final String reasonLabel = safetyReportReasonLabel(l10n, report.reasonCode);
    final String statusLabel = safetyReportStatusLabel(l10n, report.status);
    final (EnvoyStatusTone tone, IconData? icon) = switch (report.status) {
      SafetyReportStatus.open => (EnvoyStatusTone.info, LucideIcons.clock),
      SafetyReportStatus.actioned => (
        EnvoyStatusTone.success,
        LucideIcons.shieldCheck,
      ),
      SafetyReportStatus.dismissed => (EnvoyStatusTone.neutral, null),
    };
    return MergeSemantics(
      child: Semantics(
        container: true,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: spacing.space2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                reasonLabel,
                style: typography.body.copyWith(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              SizedBox(height: spacing.space2),
              EnvoyStatusPill(label: statusLabel, tone: tone, icon: icon),
              SizedBox(height: spacing.space2),
              _MetaLine(
                icon: LucideIcons.clock,
                text: l10n.safetyReportFiledAt(
                  context.formats.dateTime(report.createdAt),
                ),
              ),
              if (report.closedAt != null) ...<Widget>[
                SizedBox(height: spacing.space1),
                _MetaLine(
                  icon: LucideIcons.circleCheck,
                  text: l10n.safetyReportClosedAt(
                    context.formats.dateTime(report.closedAt!),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MetaLine extends StatelessWidget {
  const _MetaLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(
          icon,
          size: context.sizing.iconSm,
          color: context.colors.textSecondary,
        ),
        SizedBox(width: context.spacing.space2),
        Expanded(
          child: Text(
            text,
            style: context.typography.caption.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

class _GuidanceItem extends StatelessWidget {
  const _GuidanceItem({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final EnvoySpacing spacing = context.spacing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          title,
          style: context.typography.label.copyWith(
            color: context.colors.textPrimary,
          ),
        ),
        SizedBox(height: spacing.space1),
        Text(
          body,
          style: context.typography.body.copyWith(
            color: context.colors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _CrisisRegionGroup extends StatelessWidget {
  const _CrisisRegionGroup({
    super.key,
    required this.region,
    required this.resources,
    required this.l10n,
  });

  final CrisisRegion region;
  final List<CrisisResource> resources;
  final SafetyLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final EnvoySpacing spacing = context.spacing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          safetyCrisisRegionLabel(l10n, region),
          style: context.typography.label.copyWith(
            color: context.colors.textSecondary,
          ),
        ),
        SizedBox(height: spacing.space2),
        for (var index = 0; index < resources.length; index++) ...<Widget>[
          _CrisisResourceRow(resource: resources[index], l10n: l10n),
          if (index < resources.length - 1) SizedBox(height: spacing.space2),
        ],
      ],
    );
  }
}

class _CrisisResourceRow extends StatelessWidget {
  const _CrisisResourceRow({required this.resource, required this.l10n});

  final CrisisResource resource;
  final SafetyLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final EnvoySpacing spacing = context.spacing;
    return MergeSemantics(
      child: Semantics(
        container: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(
              LucideIcons.phone,
              size: context.sizing.iconSm,
              color: context.colors.lagoon700,
            ),
            SizedBox(width: spacing.space2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    safetyCrisisResourceName(l10n, resource.id),
                    style: context.typography.label.copyWith(
                      color: context.colors.textPrimary,
                    ),
                  ),
                  SizedBox(height: spacing.space1),
                  Text(
                    safetyCrisisResourceContact(l10n, resource.id),
                    style: context.typography.body.copyWith(
                      color: context.colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
