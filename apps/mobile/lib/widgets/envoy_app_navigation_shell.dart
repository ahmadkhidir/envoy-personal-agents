import 'package:material_ui/material_ui.dart';

import '../app/app_routes.dart';
import '../app/app_shell_status.dart';
import '../core/contracts/contract_enums.dart';
import '../theme/theme.dart';
import 'envoy_brand_mark.dart';
import 'notice_banner.dart';

/// Authenticated navigation destinations from `docs/Envoy/screens.md`
/// § Component Library: App navigation shell.
enum EnvoyShellDestination {
  sessions(
    route: AppRoutes.ownerSessions,
    label: 'Sessions',
    title: 'Owner Sessions',
    semanticLabel: 'Owner Sessions',
    icon: Icons.chat_bubble_outline_rounded,
    selectedIcon: Icons.chat_bubble_rounded,
  ),
  friends(
    route: AppRoutes.friendConnections,
    label: 'Friends',
    title: 'Friend Connections',
    semanticLabel: 'Friend Connections',
    icon: Icons.people_outline_rounded,
    selectedIcon: Icons.people_rounded,
  ),
  approvals(
    route: AppRoutes.approvals,
    label: 'Approvals',
    title: 'Approvals',
    semanticLabel: 'Approvals',
    badgeNoun: 'pending',
    icon: Icons.fact_check_outlined,
    selectedIcon: Icons.fact_check_rounded,
  ),
  actionLog(
    route: AppRoutes.actionLog,
    label: 'Action Log',
    title: 'Action Log',
    semanticLabel: 'Action Log',
    icon: Icons.history_rounded,
    selectedIcon: Icons.history_rounded,
  ),
  notifications(
    route: AppRoutes.notifications,
    label: 'Notifications',
    title: 'Notifications',
    semanticLabel: 'Notifications',
    badgeNoun: 'unread',
    icon: Icons.notifications_none_rounded,
    selectedIcon: Icons.notifications_rounded,
  ),
  settings(
    route: AppRoutes.settings,
    label: 'Settings',
    title: 'Settings',
    semanticLabel: 'Settings',
    icon: Icons.settings_outlined,
    selectedIcon: Icons.settings_rounded,
  );

  const EnvoyShellDestination({
    required this.route,
    required this.label,
    required this.title,
    required this.semanticLabel,
    required this.icon,
    required this.selectedIcon,
    this.badgeNoun,
  });

  /// Route path this destination opens.
  final String route;

  /// Short visible drawer label that fits the narrowest mobile target.
  final String label;

  /// Full screen title for the shell app bar.
  final String title;

  /// Full destination name for screen readers.
  final String semanticLabel;

  /// Noun appended to a non-zero badge count for screen readers.
  final String? badgeNoun;
  final IconData icon;
  final IconData selectedIcon;
}

/// One pending legal document shown in the shell legal notice.
class EnvoyLegalNotice {
  const EnvoyLegalNotice({required this.documentLabel, this.acceptedVersion});

  /// Legal document type label, such as Terms or Privacy Policy.
  final String documentLabel;

  /// Latest accepted version that is no longer current, or null when none was
  /// accepted yet.
  final String? acceptedVersion;
}

/// Shared app navigation shell for authenticated screens.
///
/// Owns the mobile drawer destinations, approval and notification badges, the
/// agent status notice, the legal re-acceptance notice, and the shell status
/// treatment. It is purely presentational so the app shell controller stays
/// the single source of state (`docs/Envoy/screens.md` § App navigation shell;
/// `FEAT-001`, `FEAT-014`).
class EnvoyAppNavigationShell extends StatelessWidget {
  const EnvoyAppNavigationShell({
    super.key,
    required this.child,
    required this.onDestinationSelected,
    this.selectedDestination,
    this.title,
    this.agentStatus,
    this.legalNotices = const <EnvoyLegalNotice>[],
    this.pendingApprovalsCount = 0,
    this.unreadNotificationsCount = 0,
    this.status = AppShellLoadStatus.ready,
    this.statusMessage,
    this.onRetryStatus,
    this.onOpenSettings,
  });

  final Widget child;
  final EnvoyShellDestination? selectedDestination;
  final String? title;
  final ValueChanged<EnvoyShellDestination> onDestinationSelected;
  final PersonalAgentStatus? agentStatus;
  final List<EnvoyLegalNotice> legalNotices;
  final int pendingApprovalsCount;
  final int unreadNotificationsCount;
  final AppShellLoadStatus status;
  final String? statusMessage;
  final VoidCallback? onRetryStatus;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final typography = context.typography;

    final String resolvedTitle = title ?? selectedDestination?.title ?? 'Envoy';
    final int? selectedIndex = selectedDestination == null
        ? null
        : EnvoyShellDestination.values.indexOf(selectedDestination!);

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        backgroundColor: colors.surface,
        surfaceTintColor: colors.surface,
        foregroundColor: colors.textPrimary,
        title: Text(
          resolvedTitle,
          overflow: TextOverflow.ellipsis,
          style: typography.heading.copyWith(color: colors.textPrimary),
        ),
        leading: Builder(
          builder: (BuildContext context) {
            return IconButton(
              tooltip: 'Open navigation',
              icon: Icon(Icons.menu_rounded, color: colors.textPrimary),
              constraints: BoxConstraints(
                minWidth: sizing.controlTouchMin,
                minHeight: sizing.controlTouchMin,
              ),
              onPressed: () => Scaffold.of(context).openDrawer(),
            );
          },
        ),
      ),
      drawer: NavigationDrawer(
        backgroundColor: colors.surface,
        surfaceTintColor: colors.surface,
        tilePadding: EdgeInsets.symmetric(horizontal: spacing.space4),
        selectedIndex: selectedIndex,
        onDestinationSelected: (int index) {
          final EnvoyShellDestination destination =
              EnvoyShellDestination.values[index];
          Navigator.of(context).pop();
          onDestinationSelected(destination);
        },
        children: <Widget>[
          Padding(
            padding: EdgeInsets.fromLTRB(
              spacing.space5,
              spacing.space5,
              spacing.space5,
              spacing.space4,
            ),
            child: Row(
              children: <Widget>[
                EnvoyBrandMark(size: sizing.iconLg),
                SizedBox(width: spacing.space3),
                Expanded(
                  child: Text(
                    'Envoy',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: typography.title.copyWith(color: colors.textPrimary),
                  ),
                ),
              ],
            ),
          ),
          for (final EnvoyShellDestination destination
              in EnvoyShellDestination.values)
            NavigationDrawerDestination(
              icon: _destinationIcon(
                context,
                destination.icon,
                count: _badgeCount(destination),
                selected: false,
              ),
              selectedIcon: _destinationIcon(
                context,
                destination.selectedIcon,
                count: _badgeCount(destination),
                selected: true,
              ),
              label: _destinationLabel(destination),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: sizing.controlPrimary * 14),
            child: Column(
              children: <Widget>[
                if (_hasNotices) _NoticeRegion(notices: _buildNotices(context)),
                Expanded(child: child),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool get _hasNotices =>
      status != AppShellLoadStatus.ready ||
      agentStatus == PersonalAgentStatus.paused ||
      agentStatus == PersonalAgentStatus.suspended ||
      legalNotices.isNotEmpty;

  int _badgeCount(EnvoyShellDestination destination) {
    switch (destination) {
      case EnvoyShellDestination.approvals:
        return pendingApprovalsCount;
      case EnvoyShellDestination.notifications:
        return unreadNotificationsCount;
      case EnvoyShellDestination.sessions:
      case EnvoyShellDestination.friends:
      case EnvoyShellDestination.actionLog:
      case EnvoyShellDestination.settings:
        return 0;
    }
  }

  Widget _destinationIcon(
    BuildContext context,
    IconData icon, {
    required int count,
    required bool selected,
  }) {
    final colors = context.colors;
    final sizing = context.sizing;
    final spacing = context.spacing;
    final typography = context.typography;
    final Color color = selected ? colors.lagoon700 : colors.neutral700;
    final Widget child = Icon(icon, size: sizing.iconMd, color: color);
    if (count <= 0) {
      return ExcludeSemantics(child: child);
    }
    return ExcludeSemantics(
      child: Badge.count(
        count: count,
        maxCount: 99,
        backgroundColor: colors.danger700,
        textColor: colors.danger100,
        textStyle: typography.caption.copyWith(color: colors.danger100),
        largeSize: sizing.iconSm,
        padding: EdgeInsets.symmetric(horizontal: spacing.space1),
        child: child,
      ),
    );
  }

  Widget _destinationLabel(EnvoyShellDestination destination) {
    final int count = _badgeCount(destination);
    final String semanticLabel = count > 0
        ? '${destination.semanticLabel}, $count '
              '${destination.badgeNoun ?? 'pending'}'
        : destination.semanticLabel;
    return Flexible(
      child: Semantics(
        label: semanticLabel,
        excludeSemantics: true,
        child: Text(
          destination.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }

  List<Widget> _buildNotices(BuildContext context) {
    final List<Widget> notices = <Widget>[];

    switch (status) {
      case AppShellLoadStatus.loading:
        notices.add(
          const EnvoyNoticeBanner(
            tone: EnvoyNoticeTone.info,
            icon: Icons.hourglass_empty_rounded,
            message: 'Checking your account and personal agent status…',
          ),
        );
      case AppShellLoadStatus.offline:
        notices.add(
          const EnvoyNoticeBanner(
            tone: EnvoyNoticeTone.neutral,
            icon: Icons.cloud_off_outlined,
            title: "You're offline",
            message:
                'Showing saved details. Reconnect to refresh and make changes.',
          ),
        );
      case AppShellLoadStatus.error:
        notices.add(
          EnvoyNoticeBanner(
            tone: EnvoyNoticeTone.danger,
            icon: Icons.error_outline_rounded,
            title: "Couldn't refresh your account status",
            message:
                statusMessage ??
                'Try again to check your legal documents and personal agent.',
            actionLabel: onRetryStatus == null ? null : 'Try again',
            onAction: onRetryStatus,
          ),
        );
      case AppShellLoadStatus.idle:
      case AppShellLoadStatus.ready:
        break;
    }

    if (agentStatus == PersonalAgentStatus.paused) {
      notices.add(
        EnvoyNoticeBanner(
          tone: EnvoyNoticeTone.warning,
          icon: Icons.pause_circle_outline_rounded,
          title: 'Your personal agent is paused',
          message:
              "It won't start new work until it's active again. Open Settings "
              'to review its status.',
          actionLabel: onOpenSettings == null ? null : 'Open Settings',
          onAction: onOpenSettings,
        ),
      );
    } else if (agentStatus == PersonalAgentStatus.suspended) {
      notices.add(
        EnvoyNoticeBanner(
          tone: EnvoyNoticeTone.danger,
          icon: Icons.block_rounded,
          title: 'Your personal agent is suspended',
          message:
              "It can't act while suspended. Open Settings to review its "
              'status.',
          actionLabel: onOpenSettings == null ? null : 'Open Settings',
          onAction: onOpenSettings,
        ),
      );
    }

    if (legalNotices.isNotEmpty) {
      notices.add(
        EnvoyNoticeBanner(
          tone: EnvoyNoticeTone.warning,
          icon: Icons.description_outlined,
          title: legalNotices.length == 1
              ? 'Updated legal document needs your review'
              : 'Updated legal documents need your review',
          message:
              'Account and agent actions are paused until you review and '
              'accept the current version in Settings.',
          details: <String>[
            for (final EnvoyLegalNotice notice in legalNotices)
              notice.acceptedVersion == null
                  ? '${notice.documentLabel}: no version accepted yet.'
                  : '${notice.documentLabel}: you accepted version '
                        '${notice.acceptedVersion}.',
          ],
          actionLabel: onOpenSettings == null ? null : 'Open Settings',
          onAction: onOpenSettings,
        ),
      );
    }

    return notices;
  }
}

class _NoticeRegion extends StatelessWidget {
  const _NoticeRegion({required this.notices});

  final List<Widget> notices;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: sizing.controlPrimary * 6),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          spacing.space4,
          spacing.space3,
          spacing.space4,
          spacing.space1,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (var index = 0; index < notices.length; index++) ...<Widget>[
              notices[index],
              if (index < notices.length - 1) SizedBox(height: spacing.space2),
            ],
          ],
        ),
      ),
    );
  }
}
