/// Shared app navigation shell
/// (`docs/Envoy/screens.md` § App navigation shell, screens 2–13;
/// `.contracts/api/paths/C-008-account-legal-acceptances.yaml`, C-010, C-050;
/// NFR-027).
///
/// Exposes the six declared authenticated destinations with pending-approval
/// and unread-notification badges, and renders the paused/suspended personal
/// agent status notice with Open Settings plus the pending legal
/// re-acceptance notice. It reads app shell state only through
/// [activeAppShellControllerProvider] / [AppShellController] and performs no
/// reads of its own.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_navigation.dart';
import '../app/app_routes.dart';
import '../app/app_shell_controller.dart';
import '../core/contracts/contracts.dart';
import '../l10n/l10n.dart';
import '../theme/theme.dart';
import 'buttons.dart';
import 'cards.dart';
import 'notice_banner.dart';
import 'screen_scaffold.dart';
import 'status_pills.dart';

/// One authenticated destination exposed by [EnvoyNavigationShell].
class EnvoyShellDestination {
  const EnvoyShellDestination({
    required this.route,
    required this.icon,
    required this.label,
  });

  final String route;
  final IconData icon;
  final String label;
}

/// Persistent navigation shell wrapping an authenticated screen.
class EnvoyNavigationShell extends ConsumerWidget {
  const EnvoyNavigationShell({
    super.key,
    required this.title,
    required this.selectedRoute,
    required this.child,
    this.actions = const <Widget>[],
    this.onNavigate,
    this.scrollable = false,
    this.showBackButton = false,
  });

  final String title;
  final String selectedRoute;
  final Widget child;
  final List<Widget> actions;

  /// Navigation callback; defaults to the active `go_router` when present.
  final ValueChanged<String>? onNavigate;
  final bool scrollable;
  final bool showBackButton;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final AppShellController? shell = _watchActiveShell(ref);
    final List<EnvoyShellDestination> destinations = <EnvoyShellDestination>[
      EnvoyShellDestination(
        route: AppRoutes.ownerSessions,
        icon: LucideIcons.messagesSquare,
        label: l10n.navOwnerSessions,
      ),
      EnvoyShellDestination(
        route: AppRoutes.friendConnections,
        icon: LucideIcons.users,
        label: l10n.navFriendConnections,
      ),
      EnvoyShellDestination(
        route: AppRoutes.approvals,
        icon: LucideIcons.shieldCheck,
        label: l10n.navApprovals,
      ),
      EnvoyShellDestination(
        route: AppRoutes.actionLog,
        icon: LucideIcons.clipboardList,
        label: l10n.navActionLog,
      ),
      EnvoyShellDestination(
        route: AppRoutes.notifications,
        icon: LucideIcons.bell,
        label: l10n.navNotifications,
      ),
      EnvoyShellDestination(
        route: AppRoutes.settings,
        icon: LucideIcons.settings,
        label: l10n.navSettings,
      ),
    ];
    final Widget? notices = buildShellStatusNotices(
      context,
      shell,
      onNavigate: (String route) => _navigate(context, route),
    );
    return EnvoyScreenScaffold(
      title: title,
      actions: actions,
      showBackButton: showBackButton,
      scrollable: scrollable,
      header: notices,
      drawer: Builder(
        builder: (BuildContext drawerContext) {
          return _EnvoyNavigationDrawer(
            destinations: destinations,
            selectedRoute: selectedRoute,
            approvalsCount: shell?.pendingApprovalsCount ?? 0,
            unreadCount: shell?.unreadNotificationsCount ?? 0,
            onSelected: (String route) {
              Scaffold.maybeOf(drawerContext)?.closeDrawer();
              _navigate(context, route);
            },
          );
        },
      ),
      child: child,
    );
  }

  void _navigate(BuildContext context, String route) {
    final ValueChanged<String>? onNavigate = this.onNavigate;
    if (onNavigate != null) {
      onNavigate(route);
      return;
    }
    final GoRouter? router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go(route);
    }
  }
}

AppShellController? _watchActiveShell(WidgetRef ref) {
  final AppShellController? active = ref.watch(
    activeAppShellControllerProvider,
  );
  if (active == null) {
    return null;
  }
  try {
    final AppShellController bound = ref.watch(
      appShellControllerProvider.notifier,
    );
    if (identical(bound, active)) {
      ref.watch(appShellControllerProvider);
    }
  } catch (_) {
    // A caller may inject a standalone controller in isolated widget tests;
    // it still supplies the current shell state on build.
  }
  return active;
}

/// Shared paused/suspended and pending-legal notices used by the shell and
/// nested screens outside the main shell.
Widget? buildShellStatusNotices(
  BuildContext context,
  AppShellController? shell, {
  ValueChanged<String>? onNavigate,
}) {
  if (shell == null) {
    return null;
  }
  void openSettings() {
    final ValueChanged<String>? callback = onNavigate;
    if (callback != null) {
      callback(AppRoutes.settings);
      return;
    }
    openAppRoute(context, AppRoutes.settings);
  }

  final l10n = context.l10n;
  final List<Widget> notices = <Widget>[];
  switch (shell.agentStatus) {
    case PersonalAgentStatus.paused:
      notices.add(
        EnvoyNoticeBanner(
          title: l10n.agentPausedTitle,
          message: l10n.agentPausedMessage,
          tone: EnvoyStatusTone.warning,
          icon: LucideIcons.circlePause,
          actionLabel: l10n.openSettings,
          onAction: openSettings,
        ),
      );
    case PersonalAgentStatus.suspended:
      notices.add(
        EnvoyNoticeBanner(
          title: l10n.agentSuspendedTitle,
          message: l10n.agentSuspendedMessage,
          tone: EnvoyStatusTone.danger,
          icon: LucideIcons.ban,
          actionLabel: l10n.openSettings,
          onAction: openSettings,
        ),
      );
    case PersonalAgentStatus.active:
    case null:
      break;
  }
  final List<LegalAcceptanceStatus> pending = shell.pendingLegalDocuments;
  if (pending.isNotEmpty) {
    final String title;
    final String message;
    if (pending.length == 1) {
      title = l10n.legalReacceptanceTitleSingle;
      message = l10n.legalReacceptanceMessageSingle(
        _legalDocumentTypeLabel(
          l10n,
          pending.single.currentDocument.documentType,
        ),
      );
    } else {
      title = l10n.legalReacceptanceTitleMultiple;
      message = l10n.legalReacceptanceMessageMultiple(pending.length);
    }
    notices.add(
      EnvoyNoticeBanner(
        title: title,
        message: message,
        tone: EnvoyStatusTone.warning,
        icon: LucideIcons.scrollText,
        actionLabel: l10n.legalReacceptanceOpen,
        onAction: openSettings,
      ),
    );
  }
  if (notices.isEmpty) {
    return null;
  }
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var index = 0; index < notices.length; index++) ...[
        if (index > 0) SizedBox(height: context.spacing.space2),
        notices[index],
      ],
    ],
  );
}

/// Scaffold for nested destinations rendered outside the main shell
/// (`docs/Envoy/screens.md` § Navigation Map shell vs nested placement).
class EnvoyNestedScreenScaffold extends ConsumerWidget {
  const EnvoyNestedScreenScaffold({
    super.key,
    required this.title,
    required this.child,
    required this.fallbackRoute,
    this.actions = const <Widget>[],
    this.scrollable = false,
  });

  final String title;
  final Widget child;
  final String fallbackRoute;
  final List<Widget> actions;
  final bool scrollable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppShellController? shell = _watchActiveShell(ref);
    return EnvoyScreenScaffold(
      title: title,
      actions: actions,
      scrollable: scrollable,
      header: buildShellStatusNotices(context, shell),
      leading: EnvoyBackButton(
        key: const ValueKey<String>('nested-screen-back'),
        onPressed: () => navigateBackOrFallback(context, fallbackRoute),
      ),
      child: child,
    );
  }
}

String _legalDocumentTypeLabel(
  EnvoyLocalizations l10n,
  LegalDocumentType type,
) {
  return switch (type) {
    LegalDocumentType.terms => l10n.legalDocumentTypeTerms,
    LegalDocumentType.privacy => l10n.legalDocumentTypePrivacy,
    LegalDocumentType.aiDisclosure => l10n.legalDocumentTypeAiDisclosure,
  };
}

class _EnvoyNavigationDrawer extends StatelessWidget {
  const _EnvoyNavigationDrawer({
    required this.destinations,
    required this.selectedRoute,
    required this.approvalsCount,
    required this.unreadCount,
    required this.onSelected,
  });

  final List<EnvoyShellDestination> destinations;
  final String selectedRoute;
  final int approvalsCount;
  final int unreadCount;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    final colors = context.colors;
    return Drawer(
      backgroundColor: colors.surface,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                spacing.space5,
                spacing.space5,
                spacing.space5,
                spacing.space4,
              ),
              child: Row(
                children: [
                  Image.asset(
                    'assets/brand/master.png',
                    width: context.sizing.controlPrimary,
                    height: context.sizing.controlPrimary,
                    fit: BoxFit.contain,
                    semanticLabel: l10n.appName,
                    errorBuilder:
                        (
                          BuildContext context,
                          Object error,
                          StackTrace? stack,
                        ) {
                          return Icon(
                            LucideIcons.messageSquare,
                            size: context.sizing.iconLg,
                            color: colors.lagoon700,
                          );
                        },
                  ),
                  SizedBox(width: spacing.space3),
                  Expanded(
                    child: Text(
                      l10n.appName,
                      style: context.typography.title.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  EnvoyIconButton(
                    icon: LucideIcons.x,
                    label: l10n.navCloseMenu,
                    onPressed: () => Scaffold.maybeOf(context)?.closeDrawer(),
                  ),
                ],
              ),
            ),
            Divider(height: context.sizing.focusRingWidth),
            Expanded(
              child: Semantics(
                label: l10n.navDestinationsLabel,
                child: ListView(
                  padding: EdgeInsets.symmetric(vertical: spacing.space2),
                  children: [
                    for (final EnvoyShellDestination destination
                        in destinations)
                      _DestinationRow(
                        destination: destination,
                        selected: destination.route == selectedRoute,
                        badge: switch (destination.route) {
                          AppRoutes.approvals when approvalsCount > 0 =>
                            _ShellBadge(
                              count: approvalsCount,
                              semanticLabel: l10n.navApprovalsBadge(
                                approvalsCount,
                              ),
                            ),
                          AppRoutes.notifications when unreadCount > 0 =>
                            _ShellBadge(
                              count: unreadCount,
                              semanticLabel: l10n.navNotificationsBadge(
                                unreadCount,
                              ),
                            ),
                          _ => null,
                        },
                        onTap: () => onSelected(destination.route),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DestinationRow extends StatelessWidget {
  const _DestinationRow({
    required this.destination,
    required this.selected,
    required this.onTap,
    this.badge,
  });

  final EnvoyShellDestination destination;
  final bool selected;
  final VoidCallback onTap;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: context.spacing.space2),
      child: EnvoyListRow(
        title: destination.label,
        leading: Icon(destination.icon),
        trailing: badge,
        selected: selected,
        onTap: onTap,
      ),
    );
  }
}

class _ShellBadge extends StatelessWidget {
  const _ShellBadge({required this.count, required this.semanticLabel});

  final int count;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final String display = context.formats.badgeCount(
      count,
      overflowLabel: l10n.navBadgeOverflow,
    );
    return Semantics(
      label: semanticLabel,
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.lagoon700,
            borderRadius: context.radii.full,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: context.spacing.space2,
              vertical: context.spacing.space1,
            ),
            child: Text(
              display,
              style: context.typography.label.copyWith(color: colors.lagoon100),
            ),
          ),
        ),
      ),
    );
  }
}
