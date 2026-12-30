/// Screen 12: Notifications (`/notifications`;
/// `docs/Envoy/screens/12-notifications.md`; `FEAT-013`;
/// `C-050`–`C-053`; `docs/Envoy/user-flow/05-review-activity-notifications.md`
/// Flow 5).
///
/// The notification inbox owns the first view with unread state, all/unread
/// filters, mark-all-read, cursor pagination, and source navigation. Push
/// notification setup stays a quieter secondary card with permission guidance,
/// registration retry, and device revocation. Every declared state composes
/// the shared theme, shell, state views, notices, and feature-local copy.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart' hide Notification;

import '../../app/app_deep_links.dart';
import '../../app/app_routes.dart';
import '../../app/app_shell_controller.dart';
import '../../core/contracts/contracts.dart';
import '../../core/offline/offline.dart';
import '../../core/platform/platform.dart';
import '../../core/providers.dart';
import '../../l10n/l10n.dart';
import '../../theme/theme.dart';
import '../../widgets/widgets.dart';
import 'l10n/notifications_l10n.dart';
import 'notifications_controller.dart';
import 'notifications_messages.dart';

/// Route builder for `AppRoutes.notifications` (`/notifications`).
///
/// Parses the notification deep-link query parameter through [AppDeepLinks]
/// so the identified notification opens once the authenticated screen loads.
Widget notificationsRoute(
  BuildContext context,
  Map<String, String> parameters,
) {
  String? initialNotificationId;
  try {
    initialNotificationId = AppDeepLinks.notificationIdFrom(
      GoRouterState.of(context).uri,
    );
  } catch (_) {
    initialNotificationId = null;
  }
  return NotificationsScreen(initialNotificationId: initialNotificationId);
}

/// Screen 12 Notifications.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({
    super.key,
    this.controller,
    this.onNavigate,
    this.initialNotificationId,
    this.settingsGateway,
    this.devicePlatform,
  });

  /// Optional injected controller for deterministic widget tests. When null,
  /// the screen builds one from the app providers and owns its lifecycle.
  final NotificationsController? controller;

  /// Navigation callback for declared routes. Defaults to `go_router` when
  /// present.
  final ValueChanged<String>? onNavigate;

  /// Notification identifier carried by an [AppDeepLinks] notification link.
  final String? initialNotificationId;

  /// Optional platform notification-settings boundary for tests.
  final NotificationSettingsGateway? settingsGateway;

  /// Optional device platform override for deterministic push registration.
  final Platform? devicePlatform;

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  late final NotificationsController _controller;
  late final bool _ownsController;
  bool _deepLinkHandled = false;

  @override
  void initState() {
    super.initState();
    final NotificationsController? injected = widget.controller;
    if (injected != null) {
      _controller = injected;
      _ownsController = false;
    } else {
      _controller = NotificationsController(
        coreClient: ref.read(coreServiceClientProvider),
        pushGateway: ref.read(pushGatewayProvider),
        settingsGateway:
            widget.settingsGateway ?? AppSettingsNotificationSettingsGateway(),
        connectivityMonitor: ref.read(connectivityMonitorProvider),
        offlineCache: ref.read(offlineCacheProvider),
        devicePlatform: widget.devicePlatform,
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
    _syncUnreadToShell();
    await _maybeOpenDeepLinkedNotification();
  }

  void _onControllerChanged() {
    if (!mounted) {
      return;
    }
    _syncUnreadToShell();
    setState(() {});
  }

  void _syncUnreadToShell() {
    final AppShellController? shell = ref.read(
      activeAppShellControllerProvider,
    );
    if (shell == null) {
      return;
    }
    if (shell.unreadNotificationsCount == _controller.unreadCount) {
      return;
    }
    shell.updateUnreadNotificationsCount(_controller.unreadCount);
  }

  Future<void> _maybeOpenDeepLinkedNotification() async {
    final String? id = widget.initialNotificationId?.trim();
    if (_deepLinkHandled || id == null || id.isEmpty) {
      return;
    }
    _deepLinkHandled = true;
    final NotificationOpenResult result = await _controller
        .openNotificationById(id);
    if (!mounted) {
      return;
    }
    _handleOpenResult(result);
  }

  void _navigate(String route) {
    final ValueChanged<String>? callback = widget.onNavigate;
    if (callback != null) {
      callback(route);
      return;
    }
    GoRouter.maybeOf(context)?.go(route);
  }

  Future<void> _openNotification(Notification notification) async {
    final NotificationOpenResult result = await _controller.openNotification(
      notification,
    );
    if (!mounted) {
      return;
    }
    _handleOpenResult(result);
  }

  Future<void> _retryOpenNotification() async {
    final NotificationOpenResult result = await _controller
        .retryOpenNotification();
    if (!mounted) {
      return;
    }
    _handleOpenResult(result);
  }

  void _handleOpenResult(NotificationOpenResult result) {
    final String? route = result.route;
    if (result.opensSource && route != null) {
      _navigate(route);
    }
  }

  @override
  Widget build(BuildContext context) {
    final NotificationsLocalizations l10n = context.notificationsL10n;
    final EnvoyLocalizations sharedL10n = context.l10n;
    final EnvoySpacing spacing = context.spacing;

    return EnvoyNavigationShell(
      title: l10n.notificationsTitle,
      selectedRoute: AppRoutes.notifications,
      onNavigate: _navigate,
      scrollable: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ..._buildStatusNotices(context, l10n, sharedL10n),
          _buildPushSetupCard(context, l10n, sharedL10n),
          SizedBox(height: spacing.space4),
          _buildInboxControls(context, l10n, sharedL10n),
          SizedBox(height: spacing.space3),
          _buildContent(context, l10n, sharedL10n),
        ],
      ),
    );
  }

  List<Widget> _buildStatusNotices(
    BuildContext context,
    NotificationsLocalizations l10n,
    EnvoyLocalizations sharedL10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    final List<Widget> notices = <Widget>[];
    if (_controller.isOffline) {
      notices.add(
        EnvoyOfflineNotice(
          title: l10n.notificationsOfflineTitle,
          message: _controller.hasLoaded
              ? l10n.notificationsOfflineMessage
              : l10n.notificationsOfflineNoCacheMessage,
          blockedActionsReason: l10n.notificationsOfflineBlockedReason,
        ),
      );
      notices.add(SizedBox(height: spacing.space4));
    } else if (_controller.hasLoaded &&
        !_controller.isLoading &&
        !_controller.canWriteNotificationState) {
      final OfflineWriteDecision decision =
          _controller.notificationStateDecision;
      notices.add(
        EnvoyBlockedActionReason(
          reason: notificationsBlockedReason(l10n, decision.blockReason),
        ),
      );
      notices.add(SizedBox(height: spacing.space3));
    }

    final NotificationsIssue? loadIssue = _controller.loadIssue;
    if (loadIssue != null && _controller.hasLoaded) {
      notices.add(
        EnvoyNoticeBanner(
          title: l10n.notificationsRefreshErrorTitle,
          message: notificationsIssueMessage(l10n, loadIssue),
          tone: EnvoyStatusTone.danger,
          actionLabel: !_controller.isLoading && !_controller.isOffline
              ? sharedL10n.commonRetry
              : null,
          onAction: !_controller.isLoading && !_controller.isOffline
              ? () => unawaited(_controller.refresh())
              : null,
        ),
      );
      notices.add(SizedBox(height: spacing.space3));
    }

    final NotificationsIssue? markAllIssue = _controller.markAllIssue;
    if (markAllIssue != null) {
      final bool canRetry = !_controller.isSubmitting && !_controller.isOffline;
      notices.add(
        EnvoyNoticeBanner(
          title: l10n.notificationsMarkAllErrorTitle,
          message: notificationsIssueMessage(l10n, markAllIssue),
          tone: EnvoyStatusTone.danger,
          actionLabel: canRetry ? sharedL10n.commonRetry : null,
          onAction: canRetry
              ? () => unawaited(_controller.markAllRead())
              : null,
        ),
      );
      notices.add(SizedBox(height: spacing.space3));
    }

    final NotificationsIssue? openIssue = _controller.openIssue;
    if (openIssue != null) {
      final bool canRetry = !_controller.isSubmitting && !_controller.isOffline;
      notices.add(
        EnvoyNoticeBanner(
          title: l10n.notificationsOpenErrorTitle,
          message: notificationsIssueMessage(l10n, openIssue),
          tone: EnvoyStatusTone.danger,
          actionLabel: canRetry ? sharedL10n.commonRetry : null,
          onAction: canRetry ? () => unawaited(_retryOpenNotification()) : null,
        ),
      );
      notices.add(SizedBox(height: spacing.space3));
    }

    if (_controller.sourceUnavailableNotification != null) {
      notices.add(
        EnvoyNoticeBanner(
          title: l10n.notificationsSourceUnavailableTitle,
          message: l10n.notificationsSourceUnavailableMessage,
          tone: EnvoyStatusTone.warning,
          icon: LucideIcons.link2Off,
          actionLabel: sharedL10n.commonDismiss,
          onAction: _controller.dismissSourceUnavailableNotice,
        ),
      );
      notices.add(SizedBox(height: spacing.space3));
    }
    return notices;
  }

  Widget _buildPushSetupCard(
    BuildContext context,
    NotificationsLocalizations l10n,
    EnvoyLocalizations sharedL10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final bool offline = _controller.isOffline;
    final OfflineWriteDecision decision =
        _controller.deviceRegistrationDecision;
    final bool submitting = _controller.isSubmitting;
    final bool isBusy = _controller.isPushBusy;
    final bool canEnable =
        _controller.canWriteDeviceRegistration &&
        !submitting &&
        !_controller.isCheckingPermission;
    final bool canRevoke =
        _controller.canWriteDeviceRegistration && !submitting;
    final bool enabled = _controller.isPushEnabled;
    final bool denied = _controller.pushDenied;
    final PushSetupIssue? pushIssue = _controller.pushIssue;

    final String statusLabel;
    final EnvoyStatusTone statusTone;
    if (_controller.isCheckingPermission) {
      statusLabel = l10n.notificationsPushStatusChecking;
      statusTone = EnvoyStatusTone.neutral;
    } else if (denied) {
      statusLabel = l10n.notificationsPushStatusDenied;
      statusTone = EnvoyStatusTone.warning;
    } else if (enabled) {
      statusLabel = l10n.notificationsPushStatusOn;
      statusTone = EnvoyStatusTone.success;
    } else if (_controller.hasCheckedPushPermission) {
      statusLabel = l10n.notificationsPushStatusOff;
      statusTone = EnvoyStatusTone.neutral;
    } else {
      statusLabel = l10n.notificationsPushStatusNotSet;
      statusTone = EnvoyStatusTone.neutral;
    }

    final bool canRetryPush =
        pushIssue != null &&
        !isBusy &&
        !submitting &&
        (!offline || pushIssue.kind == PushSetupIssueKind.settingsUnavailable);

    return EnvoyCard(
      key: const ValueKey<String>('notifications-push-setup'),
      padding: EdgeInsets.all(spacing.space3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ExcludeSemantics(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: enabled
                        ? colors.success100
                        : colors.surfaceSecondary,
                    shape: BoxShape.circle,
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(spacing.space2),
                    child: Icon(
                      LucideIcons.bell,
                      size: context.sizing.iconMd,
                      color: enabled ? colors.success700 : colors.lagoon700,
                    ),
                  ),
                ),
              ),
              SizedBox(width: spacing.space3),
              Expanded(
                child: Text(
                  l10n.notificationsPushTitle,
                  style: context.typography.label.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: spacing.space2),
          // A stacked status row keeps the status readable at enlarged text
          // without turning into a full-radius capsule that crowds the card
          // (Screen 12, /notifications; branding.md § Accessibility).
          _PushSetupStatusRow(
            key: const ValueKey<String>('notifications-push-status'),
            label: statusLabel,
            tone: statusTone,
            icon: enabled
                ? LucideIcons.circleCheck
                : denied
                ? LucideIcons.bell
                : null,
          ),
          SizedBox(height: spacing.space1),
          Text(
            l10n.notificationsPushDescription,
            style: context.typography.caption.copyWith(
              color: colors.textSecondary,
            ),
          ),
          if (denied) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              title: l10n.notificationsPushDeniedTitle,
              message: l10n.notificationsPushDeniedMessage,
              tone: EnvoyStatusTone.warning,
              icon: LucideIcons.bell,
              actionLabel: l10n.notificationsPushOpenSettingsAction,
              onAction: submitting
                  ? null
                  : () => unawaited(_controller.openPushSettings()),
              liveRegion: false,
            ),
          ],
          if (pushIssue != null) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              title: notificationsPushIssueTitle(l10n, pushIssue),
              message: notificationsPushIssueMessage(l10n, pushIssue),
              tone: EnvoyStatusTone.danger,
              actionLabel: canRetryPush ? sharedL10n.commonRetry : null,
              onAction: canRetryPush
                  ? () => unawaited(_controller.retryPushIssue())
                  : null,
              liveRegion: false,
            ),
          ],
          SizedBox(height: spacing.space3),
          Wrap(
            spacing: spacing.space2,
            runSpacing: spacing.space2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              if (enabled)
                EnvoySecondaryButton(
                  key: const ValueKey<String>('notifications-push-disable'),
                  label: l10n.notificationsPushDisableAction,
                  loading: _controller.isRevokingPush,
                  onPressed: canRevoke
                      ? () => unawaited(_controller.disablePush())
                      : null,
                )
              else
                EnvoySecondaryButton(
                  key: const ValueKey<String>('notifications-push-enable'),
                  label: l10n.notificationsPushEnableAction,
                  loading: _controller.isEnablingPush,
                  icon: LucideIcons.bell,
                  onPressed: canEnable
                      ? () => unawaited(_controller.enablePush())
                      : null,
                ),
              if (denied)
                EnvoyTextButton(
                  key: const ValueKey<String>('notifications-push-settings'),
                  label: l10n.notificationsPushOpenSettingsAction,
                  icon: LucideIcons.settings,
                  onPressed: submitting
                      ? null
                      : () => unawaited(_controller.openPushSettings()),
                ),
            ],
          ),
          if (!decision.isAllowed) ...<Widget>[
            SizedBox(height: spacing.space2),
            EnvoyBlockedActionReason(
              reason: offline
                  ? l10n.notificationsPushOfflineBlocked
                  : notificationsBlockedReason(l10n, decision.blockReason),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInboxControls(
    BuildContext context,
    NotificationsLocalizations l10n,
    EnvoyLocalizations sharedL10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    final bool canMarkAllRead =
        _controller.hasLoaded &&
        _controller.hasUnread &&
        _controller.canWriteNotificationState &&
        !_controller.isSubmitting &&
        !_controller.isLoading &&
        !_controller.isLoadingMore;
    return Wrap(
      spacing: spacing.space2,
      runSpacing: spacing.space2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        SegmentedButton<NotificationFilter>(
          showSelectedIcon: false,
          segments: <ButtonSegment<NotificationFilter>>[
            ButtonSegment<NotificationFilter>(
              value: NotificationFilter.all,
              label: Text(l10n.notificationsFilterAll),
            ),
            ButtonSegment<NotificationFilter>(
              value: NotificationFilter.unread,
              label: Text(l10n.notificationsFilterUnread),
            ),
          ],
          selected: <NotificationFilter>{_controller.selectedFilter},
          onSelectionChanged: (Set<NotificationFilter> selected) {
            if (selected.isEmpty || _controller.isSubmitting) {
              return;
            }
            unawaited(_controller.selectFilter(selected.first));
          },
        ),
        EnvoyTextButton(
          key: const ValueKey<String>('notifications-mark-all-read'),
          label: l10n.notificationsMarkAllRead,
          loading: _controller.isMarkingAll,
          onPressed: canMarkAllRead
              ? () => unawaited(_controller.markAllRead())
              : null,
        ),
      ],
    );
  }

  Widget _buildContent(
    BuildContext context,
    NotificationsLocalizations l10n,
    EnvoyLocalizations sharedL10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    if (_controller.isOffline && !_controller.hasLoaded) {
      return _buildOfflineUnavailable(context, l10n);
    }
    if (!_controller.hasLoaded) {
      final NotificationsIssue? loadIssue = _controller.loadIssue;
      if (loadIssue != null) {
        return EnvoyCard(
          child: EnvoyErrorView(
            title: l10n.notificationsLoadErrorTitle,
            message: notificationsIssueMessage(l10n, loadIssue),
            retryLabel: sharedL10n.commonRetry,
            onRetry: _controller.isLoading ? null : _retryLoad,
          ),
        );
      }
      return EnvoyCard(
        child: EnvoyLoadingView(message: l10n.notificationsLoading),
      );
    }

    final List<Notification> items = _controller.notifications;
    final bool canOpen =
        _controller.canWriteNotificationState && !_controller.isSubmitting;
    final bool canLoadMore =
        _controller.hasMore &&
        !_controller.isLoading &&
        !_controller.isLoadingMore &&
        _controller.canWriteNotificationState &&
        !_controller.isSubmitting;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (_controller.isRefreshing) ...<Widget>[
          Semantics(
            liveRegion: true,
            label: l10n.notificationsLoading,
            child: ExcludeSemantics(
              child: ClipRRect(
                borderRadius: context.radii.full,
                child: const LinearProgressIndicator(),
              ),
            ),
          ),
          SizedBox(height: spacing.space3),
        ],
        if (items.isEmpty)
          _controller.selectedFilter == NotificationFilter.unread
              ? _buildFilteredEmpty(context, l10n)
              : _buildEmpty(context, l10n)
        else
          for (var index = 0; index < items.length; index++) ...<Widget>[
            _NotificationCard(
              key: ValueKey<String>('notification-${items[index].id}'),
              notification: items[index],
              controller: _controller,
              onTap: canOpen
                  ? () => unawaited(_openNotification(items[index]))
                  : null,
            ),
            if (index < items.length - 1) SizedBox(height: spacing.space3),
          ],
        if (_controller.isLoadingMore) ...<Widget>[
          SizedBox(height: spacing.space4),
          _InlineProgressRow(label: l10n.notificationsLoadingOlder),
        ],
        if (_controller.loadMoreIssue != null) ...<Widget>[
          SizedBox(height: spacing.space4),
          EnvoyNoticeBanner(
            title: l10n.notificationsLoadOlderErrorTitle,
            message: notificationsIssueMessage(
              l10n,
              _controller.loadMoreIssue!,
            ),
            tone: EnvoyStatusTone.danger,
            actionLabel: canLoadMore ? sharedL10n.commonRetry : null,
            onAction: canLoadMore
                ? () => unawaited(_controller.loadOlder())
                : null,
          ),
        ],
        if (_controller.hasMore &&
            _controller.loadMoreIssue == null) ...<Widget>[
          SizedBox(height: spacing.space4),
          EnvoySecondaryButton(
            key: const ValueKey<String>('notifications-load-older'),
            label: l10n.notificationsLoadOlderAction,
            loading: _controller.isLoadingMore,
            onPressed: canLoadMore
                ? () => unawaited(_controller.loadOlder())
                : null,
            expand: true,
          ),
        ],
      ],
    );
  }

  Future<void> _retryLoad() => _controller.refresh();

  Widget _buildOfflineUnavailable(
    BuildContext context,
    NotificationsLocalizations l10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    return EnvoyCard(
      key: const ValueKey<String>('notifications-offline-unavailable'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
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
            l10n.notificationsOfflineTitle,
            textAlign: TextAlign.center,
            style: context.typography.heading.copyWith(
              color: colors.textPrimary,
            ),
          ),
          SizedBox(height: spacing.space1),
          Text(
            l10n.notificationsOfflineNoCacheMessage,
            textAlign: TextAlign.center,
            style: context.typography.body.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty(BuildContext context, NotificationsLocalizations l10n) {
    return EnvoyEmptyView(
      key: const ValueKey<String>('notifications-empty'),
      illustration: EnvoyRouteAsset.noNotificationsRoute,
      title: l10n.notificationsEmptyTitle,
      message: l10n.notificationsEmptyMessage,
      actionLabel: l10n.notificationsOpenSessionsAction,
      onAction: () => _navigate(AppRoutes.ownerSessions),
    );
  }

  Widget _buildFilteredEmpty(
    BuildContext context,
    NotificationsLocalizations l10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    return EnvoyCard(
      key: const ValueKey<String>('notifications-filtered-empty'),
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
            l10n.notificationsFilteredEmptyTitle,
            textAlign: TextAlign.center,
            style: context.typography.heading.copyWith(
              color: colors.textPrimary,
            ),
          ),
          SizedBox(height: spacing.space2),
          Text(
            l10n.notificationsFilteredEmptyMessage,
            textAlign: TextAlign.center,
            style: context.typography.body.copyWith(
              color: colors.textSecondary,
            ),
          ),
          SizedBox(height: spacing.space4),
          EnvoySecondaryButton(
            key: const ValueKey<String>('notifications-view-all'),
            label: l10n.notificationsViewAllAction,
            onPressed: _controller.isSubmitting
                ? null
                : () => unawaited(
                    _controller.selectFilter(NotificationFilter.all),
                  ),
            expand: true,
          ),
        ],
      ),
    );
  }
}

/// Compact stacked status row for the push setup card.
///
/// Keeps the icon, label, and tone readable at enlarged text without painting
/// a full-radius pill that grows into a tall capsule when the label wraps
/// (Screen 12, /notifications; `docs/Envoy/branding.md` § Accessibility).
class _PushSetupStatusRow extends StatelessWidget {
  const _PushSetupStatusRow({
    super.key,
    required this.label,
    required this.tone,
    required this.icon,
  });

  final String label;
  final EnvoyStatusTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final EnvoyTonePalette palette = envoyTonePalette(context, tone);
    final IconData resolvedIcon = icon ?? palette.icon;
    return Semantics(
      container: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ExcludeSemantics(
            child: Icon(
              resolvedIcon,
              size: context.sizing.iconSm,
              color: palette.accent,
            ),
          ),
          SizedBox(width: context.spacing.space1),
          Expanded(
            child: Text(
              label,
              style: context.typography.label.copyWith(
                color: palette.foreground,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    super.key,
    required this.notification,
    required this.controller,
    required this.onTap,
  });

  final Notification notification;
  final NotificationsController controller;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final NotificationsLocalizations l10n = context.notificationsL10n;
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    final bool unread = notification.readAt == null;
    final String? agentId = notification.actingPersonalAgentId;
    final String time = context.formats.dateTime(notification.createdAt);

    return EnvoyCard(
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ExcludeSemantics(
            child: _KindGlyph(kind: notification.kind, unread: unread),
          ),
          SizedBox(width: spacing.space3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Wrap(
                  spacing: spacing.space2,
                  runSpacing: spacing.space1,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    if (unread)
                      EnvoyStatusPill(
                        label: l10n.notificationsUnreadLabel,
                        tone: EnvoyStatusTone.info,
                        icon: LucideIcons.circleDot,
                      ),
                    Text(
                      notificationsKindLabel(l10n, notification.kind),
                      style: typography.label.copyWith(
                        color: unread ? colors.lagoon900 : colors.textSecondary,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: spacing.space2),
                Text(
                  notification.summary,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: typography.body.copyWith(
                    color: colors.textPrimary,
                    fontWeight: unread ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
                SizedBox(height: spacing.space2),
                Wrap(
                  spacing: spacing.space2,
                  runSpacing: spacing.space1,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    EnvoyRowMeta(text: time, icon: LucideIcons.clock),
                    if (agentId != null && agentId.isNotEmpty)
                      _AgentDisclosure(agentId: agentId, l10n: l10n),
                  ],
                ),
              ],
            ),
          ),
          if (onTap != null) ...<Widget>[
            SizedBox(width: spacing.space2),
            ExcludeSemantics(
              child: Icon(
                LucideIcons.chevronRight,
                size: context.sizing.iconSm,
                color: colors.neutral700,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _KindGlyph extends StatelessWidget {
  const _KindGlyph({required this.kind, required this.unread});

  final NotificationKind kind;
  final bool unread;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final IconData icon = switch (kind) {
      NotificationKind.friendInvitation => LucideIcons.userPlus,
      NotificationKind.joinRequest => LucideIcons.users,
      NotificationKind.negotiationOutcome => LucideIcons.messagesSquare,
      NotificationKind.approvalRequest => LucideIcons.shieldCheck,
      NotificationKind.actionResult => LucideIcons.clipboardList,
      NotificationKind.safety => LucideIcons.lifeBuoy,
      NotificationKind.system => LucideIcons.settings,
    };
    return SizedBox(
      width: context.sizing.controlTouchMin,
      height: context.sizing.controlTouchMin,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: unread ? colors.surfaceSecondary : colors.neutral300,
          shape: BoxShape.circle,
        ),
        child: Center(
          child: Icon(
            icon,
            size: context.sizing.iconMd,
            color: unread ? colors.lagoon700 : colors.neutral700,
          ),
        ),
      ),
    );
  }
}

class _AgentDisclosure extends StatelessWidget {
  const _AgentDisclosure({required this.agentId, required this.l10n});

  final String agentId;
  final NotificationsLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    return Semantics(
      label: l10n.notificationsActingAgentSemantics(agentId),
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              LucideIcons.bot,
              size: context.sizing.iconSm,
              color: colors.neutral700,
            ),
            SizedBox(width: spacing.space1),
            Flexible(
              child: Text(
                l10n.notificationsActingAgent,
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

class _InlineProgressRow extends StatelessWidget {
  const _InlineProgressRow({required this.label});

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
