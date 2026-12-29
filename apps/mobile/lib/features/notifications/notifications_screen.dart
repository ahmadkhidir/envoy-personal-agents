import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart' hide Notification;

import '../../../app/app_routes.dart';
import '../../../app/app_navigation.dart';
import '../../../app/app_shell_status.dart';
import '../../../core/contracts/contracts.dart';
import '../../../theme/theme.dart';
import '../../../widgets/envoy_app_navigation_shell.dart';
import '../../../widgets/notice_banner.dart';
import '../../../widgets/route_illustration.dart';
import '../../../widgets/state_views.dart';
import 'notification_destination.dart';
import 'notification_presentation.dart';
import 'notifications_controller.dart';

/// Screen 12: Notifications (`/notifications`;
/// `docs/Envoy/screens/12-notifications.md`, `FEAT-013`, Flow 5).
///
/// The notification list owns the screen with unread state, kind, summary,
/// time, and the acting personal agent named and marked as AI when one acted.
/// The optional push card stays secondary: denied permission or registration
/// failure never hides or changes the in-app list. Every declared state is
/// composed, themed through `lib/theme/`, and navigates only after the server
/// confirms the read state (`C-050`, `C-051`, `C-052`).
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({
    super.key,
    this.wrapInNavigationShell = true,
    this.onDestinationSelected,
    this.onOpenDestination,
    this.onOpenDeviceSettings,
    this.onOpenSettings,
    this.onRetryShellStatus,
    this.pendingApprovalsCount = 0,
    this.agentStatus,
    this.legalNotices = const <EnvoyLegalNotice>[],
    this.shellStatus = AppShellLoadStatus.ready,
    this.shellStatusMessage,
    this.resolvePersonalAgentLabel,
  });

  /// Wraps the screen in the shared authenticated navigation shell. Route
  /// wiring that supplies its own shell can turn this off.
  final bool wrapInNavigationShell;
  final ValueChanged<EnvoyShellDestination>? onDestinationSelected;

  /// Receives the resolved source destination after C-051 confirms the read
  /// state. When omitted, the declared source route is pushed by name.
  final ValueChanged<NotificationDestination>? onOpenDestination;

  /// Opens the platform notification settings for Envoy when permission is
  /// denied. Provided by route wiring; denied guidance stays visible without
  /// it.
  final VoidCallback? onOpenDeviceSettings;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onRetryShellStatus;
  final int pendingApprovalsCount;
  final PersonalAgentStatus? agentStatus;
  final List<EnvoyLegalNotice> legalNotices;
  final AppShellLoadStatus shellStatus;
  final String? shellStatusMessage;

  /// Optional display-name resolver for the acting personal agent. The default
  /// names the acting personal agent by id with the `(AI)` marker.
  final String Function(String personalAgentId)? resolvePersonalAgentLabel;

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  Object? _lastController;
  NotificationsController get _controller =>
      ref.read(notificationsControllerProvider.notifier);

  @override
  void initState() {
    super.initState();
  }

  void _onControllerChanged() {
    if (!mounted) {
      return;
    }
    final String? feedback = _controller.takeFeedback();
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
      final colors = context.colors;
      final spacing = context.spacing;
      final radii = context.radii;
      final typography = context.typography;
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

  void _openDestination(NotificationDestination destination) {
    final ValueChanged<NotificationDestination>? callback =
        widget.onOpenDestination;
    if (callback != null) {
      callback(destination);
      return;
    }
    _pushRoute(destination.route);
  }

  void _pushRoute(String route) {
    if (!mounted) {
      return;
    }
    unawaited(appPush<void>(context, route));
  }

  void _handleOpenOutcome(NotificationOpenOutcome? outcome) {
    if (!mounted) {
      return;
    }
    final NotificationDestination? destination = outcome?.destination;
    if (destination != null) {
      _openDestination(destination);
    }
  }

  Future<void> _openNotification(String notificationId) async {
    final NotificationOpenOutcome outcome = await _controller
        .openNotification(notificationId);
    _handleOpenOutcome(outcome);
  }

  Future<void> _retryFailure() async {
    final NotificationOpenOutcome? outcome = await _controller
        .retryFailure();
    _handleOpenOutcome(outcome);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(notificationsControllerProvider);
    final notificationsController = ref.read(notificationsControllerProvider.notifier);
    if (!identical(notificationsController, _lastController)) {
      _lastController = notificationsController;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        _controller.initialize();
      });
    }
    ref.listen<int>(
      notificationsControllerProvider,
      (int? previous, int next) => _onControllerChanged(),
    );
    return Builder(
      builder: (BuildContext context) {
        final Widget content = _NotificationsContent(
          controller: _controller,
          resolvePersonalAgentLabel: widget.resolvePersonalAgentLabel,
          onOpenNotification: _openNotification,
          onRetryFailure: _retryFailure,
          onOpenSessions: () => _pushRoute(AppRoutes.ownerSessions),
          onOpenDeviceSettings: widget.onOpenDeviceSettings,
          onDismissSourceUnavailable:
              _controller.dismissSourceUnavailable,
        );
        if (!widget.wrapInNavigationShell) {
          final colors = context.colors;
          final sizing = context.sizing;
          return Scaffold(
            backgroundColor: colors.surface,
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: sizing.controlPrimary * 14,
                  ),
                  child: content,
                ),
              ),
            ),
          );
        }
        return EnvoyAppNavigationShell(
          selectedDestination: EnvoyShellDestination.notifications,
          onDestinationSelected:
              widget.onDestinationSelected ?? _onShellDestinationSelected,
          onOpenSettings:
              widget.onOpenSettings ?? () => _pushRoute(AppRoutes.settings),
          onRetryStatus: widget.onRetryShellStatus,
          agentStatus: widget.agentStatus,
          legalNotices: widget.legalNotices,
          pendingApprovalsCount: widget.pendingApprovalsCount,
          unreadNotificationsCount: _controller.unreadCount,
          status: widget.shellStatus,
          statusMessage: widget.shellStatusMessage,
          child: content,
        );
      },
    );
  }

  void _onShellDestinationSelected(EnvoyShellDestination destination) {
    _pushRoute(destination.route);
  }
}

class _NotificationsContent extends StatelessWidget {
  const _NotificationsContent({
    required this.controller,
    required this.resolvePersonalAgentLabel,
    required this.onOpenNotification,
    required this.onRetryFailure,
    required this.onOpenSessions,
    required this.onOpenDeviceSettings,
    required this.onDismissSourceUnavailable,
  });

  final NotificationsController controller;
  final String Function(String personalAgentId)? resolvePersonalAgentLabel;
  final Future<void> Function(String notificationId) onOpenNotification;
  final Future<void> Function() onRetryFailure;
  final VoidCallback onOpenSessions;
  final VoidCallback? onOpenDeviceSettings;
  final VoidCallback onDismissSourceUnavailable;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final List<Widget> slivers = <Widget>[
      SliverPadding(
        padding: EdgeInsets.only(
          left: spacing.space4,
          top: spacing.space4,
          right: spacing.space4,
        ),
        sliver: SliverToBoxAdapter(child: _buildHeader(context)),
      ),
    ];

    final _ListPresentation presentation = _presentation();
    switch (presentation) {
      case _ListPresentation.initialLoading:
        slivers.add(
          SliverToBoxAdapter(
            child: SizedBox(
              height: context.sizing.controlPrimary * 10,
              child: const EnvoyStateView.loading(
                key: ValueKey<String>('notifications-loading'),
                title: 'Loading notifications',
                message: 'Checking for new activity from your personal agent.',
              ),
            ),
          ),
        );
      case _ListPresentation.fullError:
        slivers.add(
          SliverToBoxAdapter(
            child: SizedBox(
              height: context.sizing.controlPrimary * 10,
              child: EnvoyStateView.error(
                key: const ValueKey<String>('notifications-error'),
                title: "Couldn't load notifications",
                message:
                    controller.failure?.message ??
                    "We couldn't load your notifications. Try again.",
                onRetry: () => unawaited(onRetryFailure()),
              ),
            ),
          ),
        );
      case _ListPresentation.offlineEmpty:
        slivers.add(
          SliverToBoxAdapter(
            child: SizedBox(
              height: context.sizing.controlPrimary * 10,
              child: const EnvoyStateView.offline(
                key: ValueKey<String>('notifications-offline-empty'),
                message:
                    'Reconnect to load your notifications. Opening a '
                    'notification and marking it read need a connection.',
              ),
            ),
          ),
        );
      case _ListPresentation.empty:
        slivers.add(
          SliverToBoxAdapter(
            child: SizedBox(
              height: context.sizing.controlPrimary * 10,
              child: EnvoyStateView.empty(
                key: const ValueKey<String>('notifications-empty'),
                illustration: RouteIllustration.noNotificationsRoute,
                title: 'No notifications yet',
                message:
                    'Invitations, joining requests, approvals, and action '
                    'outcomes will appear here. Your personal agent names '
                    'itself whenever it acts.',
                actionLabel: 'Open sessions',
                onAction: onOpenSessions,
              ),
            ),
          ),
        );
      case _ListPresentation.filteredEmpty:
        slivers.add(
          SliverToBoxAdapter(
            child: SizedBox(
              height: context.sizing.controlPrimary * 10,
              child: _FilteredEmptyView(
                key: const ValueKey<String>('notifications-filtered-empty'),
                onShowAll: () =>
                    unawaited(controller.setFilter(NotificationFilter.all)),
              ),
            ),
          ),
        );
      case _ListPresentation.list:
        slivers.add(
          SliverPadding(
            padding: EdgeInsets.only(
              left: spacing.space4,
              top: spacing.space3,
              right: spacing.space4,
            ),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate((
                BuildContext context,
                int index,
              ) {
                final Notification notification = controller.items[index];
                return Padding(
                  padding: EdgeInsets.only(bottom: spacing.space3),
                  child: _NotificationRow(
                    key: ValueKey<String>(
                      'notification-row-${notification.id}',
                    ),
                    notification: notification,
                    agentLabel: notificationActingAgentLabel(
                      notification,
                      resolve: resolvePersonalAgentLabel,
                    ),
                    enabled: controller.canOpenNotification,
                    isOpening:
                        controller.openingNotificationId == notification.id,
                    disabledHint: _rowDisabledHint(),
                    timeLabel: formatNotificationTimestamp(
                      context,
                      notification.createdAt,
                    ),
                    onTap: () => unawaited(onOpenNotification(notification.id)),
                  ),
                );
              }, childCount: controller.items.length),
            ),
          ),
        );
        if (controller.nextCursor != null && !controller.isOffline) {
          slivers.add(
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.only(
                  left: spacing.space4,
                  top: spacing.space2,
                  right: spacing.space4,
                ),
                child: _LoadMoreButton(
                  key: const ValueKey<String>('notifications-load-more'),
                  enabled: controller.canLoadMore,
                  isLoading: controller.isLoadingMore,
                  onPressed: () => unawaited(controller.loadMore()),
                ),
              ),
            ),
          );
        }
    }

    slivers.add(
      SliverPadding(
        padding: EdgeInsets.only(
          left: spacing.space4,
          right: spacing.space4,
          top: spacing.space5,
        ),
        sliver: SliverToBoxAdapter(child: _buildPushSection(context)),
      ),
    );
    slivers.add(SliverToBoxAdapter(child: SizedBox(height: spacing.space6)));
    return CustomScrollView(slivers: slivers);
  }

  _ListPresentation _presentation() {
    if (controller.isInitialLoading) {
      return _ListPresentation.initialLoading;
    }
    if (controller.loadState == NotificationsLoadState.error &&
        controller.items.isEmpty) {
      return _ListPresentation.fullError;
    }
    if (controller.isOffline && controller.items.isEmpty) {
      return _ListPresentation.offlineEmpty;
    }
    if (controller.items.isEmpty) {
      return controller.filter == NotificationFilter.unread
          ? _ListPresentation.filteredEmpty
          : _ListPresentation.empty;
    }
    return _ListPresentation.list;
  }

  String _rowDisabledHint() {
    if (controller.isOffline) {
      return 'Reconnect to open this notification.';
    }
    if (controller.isLoading) {
      return 'Waiting for the latest notifications.';
    }
    if (controller.openingNotificationId != null) {
      return 'Opening another notification.';
    }
    return 'Wait for the current update to finish.';
  }

  Widget _buildHeader(BuildContext context) {
    final spacing = context.spacing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (controller.isOffline) ...<Widget>[
          SizedBox(height: spacing.space3),
          EnvoyNoticeBanner(
            key: const ValueKey<String>('notifications-offline'),
            title: "You're offline",
            message: controller.items.isEmpty
                ? 'Reconnect to load your notifications. Opening and marking '
                      'read need a connection.'
                : 'Showing saved notifications. Reconnect to open a '
                      'notification or mark it as read.',
            tone: EnvoyNoticeTone.warning,
            icon: LucideIcons.cloudOff,
          ),
        ],
        if (controller.sourceUnavailableMessage != null) ...<Widget>[
          SizedBox(height: spacing.space3),
          EnvoyNoticeBanner(
            key: const ValueKey<String>('notifications-source-unavailable'),
            title: 'Source no longer available',
            message: controller.sourceUnavailableMessage!,
            tone: EnvoyNoticeTone.info,
            icon: LucideIcons.info,
            actionLabel: 'Dismiss',
            onAction: onDismissSourceUnavailable,
          ),
        ],
        if (controller.failure != null &&
            controller.items.isNotEmpty) ...<Widget>[
          SizedBox(height: spacing.space3),
          _FailureBanner(
            key: const ValueKey<String>('notifications-failure'),
            failure: controller.failure!,
            enabled: !controller.isOffline,
            onRetry: () => unawaited(onRetryFailure()),
          ),
        ],
        if (controller.isRefreshingWithItems) ...<Widget>[
          SizedBox(height: spacing.space3),
          const _RefreshingIndicator(
            key: ValueKey<String>('notifications-refreshing'),
          ),
        ],
        SizedBox(height: spacing.space4),
        _FilterBar(
          controller: controller,
          onFilterSelected: (NotificationFilter filter) =>
              unawaited(controller.setFilter(filter)),
          onMarkAllRead: () => unawaited(controller.markAllRead()),
        ),
      ],
    );
  }

  Widget _buildPushSection(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final elevation = context.elevation;
    final typography = context.typography;
    final NotificationPushState state = controller.pushState;

    switch (state) {
      case NotificationPushState.registered:
        return const EnvoyNoticeBanner(
          key: ValueKey<String>('notifications-push-registered'),
          title: 'Push notifications are on',
          message:
              'This device can receive push alerts. Your in-app list remains '
              'the complete record of every notification.',
          tone: EnvoyNoticeTone.info,
          icon: LucideIcons.bellRing,
        );
      case NotificationPushState.denied:
        return EnvoyNoticeBanner(
          key: const ValueKey<String>('notifications-push-denied'),
          title: 'Notifications are off for Envoy',
          message:
              'Your in-app list is still complete. To get push alerts, allow '
              'notifications for Envoy in your device settings.',
          tone: EnvoyNoticeTone.warning,
          icon: LucideIcons.bellOff,
          actionLabel: onOpenDeviceSettings == null
              ? null
              : 'Open device settings',
          onAction: onOpenDeviceSettings,
        );
      case NotificationPushState.error:
        return EnvoyNoticeBanner(
          key: const ValueKey<String>('notifications-push-error'),
          title: "Push notifications couldn't be turned on",
          message:
              controller.pushErrorMessage ??
              "We couldn't save this device for push notifications. Your "
                  'in-app list is still complete. Try again.',
          tone: EnvoyNoticeTone.danger,
          icon: LucideIcons.circleAlert,
          actionLabel: 'Try again',
          actionEnabled: controller.canEnablePush,
          onAction: () => unawaited(controller.enableNotifications()),
        );
      case NotificationPushState.enabling:
      case NotificationPushState.initial:
        final bool enabled = controller.canEnablePush;
        return Container(
          key: const ValueKey<String>('notifications-push-card'),
          padding: EdgeInsets.all(spacing.space4),
          decoration: elevation.shadow1.decoration(
            color: colors.surface,
            borderRadius: radii.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  ExcludeSemantics(
                    child: Icon(
                      LucideIcons.bellRing,
                      size: sizing.iconMd,
                      color: colors.lagoon700,
                    ),
                  ),
                  SizedBox(width: spacing.space3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Push notifications',
                          style: typography.label.copyWith(
                            color: colors.textPrimary,
                          ),
                        ),
                        SizedBox(height: spacing.space1),
                        Text(
                          controller.isOffline
                              ? 'Reconnect to enable push notifications. Your '
                                    'in-app list stays complete without them.'
                              : 'Optional. Your in-app list stays complete '
                                    'without them.',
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
              OutlinedButton(
                key: const ValueKey<String>('notifications-enable-push'),
                onPressed: enabled
                    ? () => unawaited(controller.enableNotifications())
                    : null,
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.lagoon700,
                  disabledForegroundColor: colors.neutral500,
                  side: BorderSide(
                    color: enabled ? colors.lagoon700 : colors.neutral300,
                  ),
                  minimumSize: Size(
                    sizing.controlTouchMin,
                    sizing.controlPrimary,
                  ),
                  padding: EdgeInsets.symmetric(horizontal: spacing.space4),
                  textStyle: typography.label,
                  shape: RoundedRectangleBorder(borderRadius: radii.md),
                ),
                child: controller.isEnablingPush
                    ? _BusyLabel(
                        label: 'Turning on notifications…',
                        color: enabled ? colors.lagoon700 : colors.neutral500,
                      )
                    : const Text('Enable notifications'),
              ),
            ],
          ),
        );
    }
  }
}

enum _ListPresentation {
  initialLoading,
  fullError,
  offlineEmpty,
  empty,
  filteredEmpty,
  list,
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.controller,
    required this.onFilterSelected,
    required this.onMarkAllRead,
  });

  final NotificationsController controller;
  final ValueChanged<NotificationFilter> onFilterSelected;
  final VoidCallback onMarkAllRead;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final typography = context.typography;
    final bool filterEnabled = controller.canChangeFilter;
    final bool markAllEnabled = controller.canMarkAllRead;

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: spacing.space3,
      runSpacing: spacing.space2,
      children: <Widget>[
        SegmentedButton<NotificationFilter>(
          key: const ValueKey<String>('notifications-filter-tabs'),
          segments: const <ButtonSegment<NotificationFilter>>[
            ButtonSegment<NotificationFilter>(
              value: NotificationFilter.all,
              label: Text('All'),
            ),
            ButtonSegment<NotificationFilter>(
              value: NotificationFilter.unread,
              label: Text('Unread'),
            ),
          ],
          selected: <NotificationFilter>{controller.filter},
          onSelectionChanged: filterEnabled
              ? (Set<NotificationFilter> selection) =>
                    onFilterSelected(selection.first)
              : null,
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            foregroundColor: colors.textPrimary,
            backgroundColor: colors.surface,
            selectedForegroundColor: colors.lagoon900,
            selectedBackgroundColor: colors.lagoon100,
            disabledForegroundColor: colors.neutral500,
            disabledBackgroundColor: colors.surface,
            side: BorderSide(color: colors.border),
            minimumSize: Size(sizing.controlTouchMin, sizing.controlTouchMin),
            padding: EdgeInsets.symmetric(
              horizontal: spacing.space3,
              vertical: spacing.space2,
            ),
            textStyle: typography.label,
            shape: RoundedRectangleBorder(borderRadius: radii.md),
          ),
        ),
        TextButton.icon(
          key: const ValueKey<String>('notifications-mark-all-read'),
          onPressed: markAllEnabled ? onMarkAllRead : null,
          style: TextButton.styleFrom(
            foregroundColor: colors.lagoon700,
            disabledForegroundColor: colors.neutral500,
            minimumSize: Size(sizing.controlTouchMin, sizing.controlTouchMin),
            padding: EdgeInsets.symmetric(horizontal: spacing.space3),
            textStyle: typography.label,
            shape: RoundedRectangleBorder(borderRadius: radii.md),
          ),
          icon: controller.isMarkingAll
              ? _InlineSpinner(
                  color: markAllEnabled ? colors.lagoon700 : colors.neutral500,
                )
              : Icon(
                  LucideIcons.checkCheck,
                  size: sizing.iconSm,
                  color: markAllEnabled ? colors.lagoon700 : colors.neutral500,
                ),
          label: Text(
            controller.isMarkingAll ? 'Marking all read…' : 'Mark all read',
          ),
        ),
      ],
    );
  }
}

class _NotificationRow extends StatelessWidget {
  const _NotificationRow({
    super.key,
    required this.notification,
    required this.agentLabel,
    required this.enabled,
    required this.isOpening,
    required this.disabledHint,
    required this.timeLabel,
    required this.onTap,
  });

  final Notification notification;
  final String? agentLabel;
  final bool enabled;
  final bool isOpening;
  final String disabledHint;
  final String timeLabel;
  final VoidCallback onTap;

  bool get _isUnread => notification.readAt == null;

  String get _semanticsLabel {
    final List<String> parts = <String>[
      notification.kind.label,
      if (_isUnread) 'Unread' else 'Read',
      notification.summary,
      ?agentLabel,
      timeLabel,
    ];
    return parts.join('. ');
  }

  String get _semanticsHint {
    if (isOpening) {
      return 'Opening notification.';
    }
    return enabled ? 'Opens source screen.' : disabledHint;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final elevation = context.elevation;
    final typography = context.typography;
    final Color background = _isUnread
        ? colors.surfaceSecondary
        : colors.surface;
    final TextStyle summaryStyle = _isUnread
        ? typography.body.copyWith(
            color: colors.textPrimary,
            fontWeight: FontWeight.w600,
          )
        : typography.body.copyWith(color: colors.textPrimary);

    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      selected: _isUnread,
      label: _semanticsLabel,
      hint: _semanticsHint,
      onTap: enabled ? onTap : null,
      excludeSemantics: true,
      child: Container(
        decoration: elevation.shadow1.decoration(
          color: background,
          borderRadius: radii.md,
        ),
        child: ClipRRect(
          borderRadius: radii.md,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: enabled ? onTap : null,
              borderRadius: radii.md,
              child: Padding(
                padding: EdgeInsets.all(spacing.space4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Container(
                      width: sizing.controlTouchMin,
                      height: sizing.controlTouchMin,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _isUnread
                            ? colors.surface
                            : colors.surfaceSecondary,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        notification.kind.icon,
                        size: sizing.iconMd,
                        color: colors.lagoon700,
                      ),
                    ),
                    SizedBox(width: spacing.space3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Wrap(
                            spacing: spacing.space2,
                            runSpacing: spacing.space1,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: <Widget>[
                              Text(
                                notification.kind.label,
                                style: typography.label.copyWith(
                                  color: colors.textPrimary,
                                ),
                              ),
                              if (_isUnread) const _UnreadBadge(),
                            ],
                          ),
                          SizedBox(height: spacing.space1),
                          Text(
                            notification.summary,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: summaryStyle,
                          ),
                          if (agentLabel != null) ...<Widget>[
                            SizedBox(height: spacing.space2),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                ExcludeSemantics(
                                  child: Icon(
                                    LucideIcons.bot,
                                    size: sizing.iconSm,
                                    color: colors.textSecondary,
                                  ),
                                ),
                                SizedBox(width: spacing.space1),
                                Expanded(
                                  child: Text(
                                    agentLabel!,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: typography.caption.copyWith(
                                      color: colors.textSecondary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          SizedBox(height: spacing.space2),
                          Text(
                            timeLabel,
                            style: typography.caption.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: spacing.space2),
                    Padding(
                      padding: EdgeInsets.only(top: spacing.space3),
                      child: _RowTrailing(
                        enabled: enabled,
                        isOpening: isOpening,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RowTrailing extends StatelessWidget {
  const _RowTrailing({required this.enabled, required this.isOpening});

  final bool enabled;
  final bool isOpening;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final sizing = context.sizing;
    if (isOpening) {
      return _InlineSpinner(
        color: enabled ? colors.lagoon700 : colors.neutral500,
      );
    }
    return Icon(
      LucideIcons.chevronRight,
      size: sizing.iconMd,
      color: enabled ? colors.textSecondary : colors.neutral500,
    );
  }
}

class _UnreadBadge extends StatelessWidget {
  const _UnreadBadge();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final typography = context.typography;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: spacing.space2,
        vertical: spacing.space1,
      ),
      decoration: BoxDecoration(
        color: colors.lagoon700,
        borderRadius: radii.full,
      ),
      child: Text(
        'Unread',
        style: typography.caption.copyWith(
          color: colors.lagoon100,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _LoadMoreButton extends StatelessWidget {
  const _LoadMoreButton({
    super.key,
    required this.enabled,
    required this.isLoading,
    required this.onPressed,
  });

  final bool enabled;
  final bool isLoading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final typography = context.typography;
    final Color foreground = enabled ? colors.lagoon700 : colors.neutral500;
    return Center(
      child: OutlinedButton(
        onPressed: enabled ? onPressed : null,
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.lagoon700,
          disabledForegroundColor: colors.neutral500,
          side: BorderSide(
            color: enabled ? colors.lagoon700 : colors.neutral300,
          ),
          minimumSize: Size(sizing.controlTouchMin, sizing.controlPrimary),
          padding: EdgeInsets.symmetric(horizontal: spacing.space5),
          textStyle: typography.label,
          shape: RoundedRectangleBorder(borderRadius: radii.md),
        ),
        child: isLoading
            ? _BusyLabel(
                label: 'Loading older notifications…',
                color: foreground,
              )
            : const Text('Load more notifications'),
      ),
    );
  }
}

class _FilteredEmptyView extends StatelessWidget {
  const _FilteredEmptyView({super.key, required this.onShowAll});

  final VoidCallback onShowAll;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final typography = context.typography;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(spacing.space5),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: sizing.controlPrimary * 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: sizing.controlTouchMin,
                  height: sizing.controlTouchMin,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.surfaceSecondary,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    LucideIcons.mailCheck,
                    size: sizing.iconMd,
                    color: colors.lagoon700,
                  ),
                ),
                SizedBox(height: spacing.space4),
                Semantics(
                  header: true,
                  child: Text(
                    'No unread notifications',
                    textAlign: TextAlign.center,
                    style: typography.heading.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                SizedBox(height: spacing.space2),
                Text(
                  'You are all caught up. Switch to all notifications to '
                  'review earlier updates.',
                  textAlign: TextAlign.center,
                  style: typography.bodyLarge.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
                SizedBox(height: spacing.space5),
                FilledButton(
                  key: const ValueKey<String>('notifications-show-all'),
                  onPressed: onShowAll,
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.lagoon700,
                    foregroundColor: colors.lagoon100,
                    minimumSize: Size(
                      sizing.controlTouchMin,
                      sizing.controlPrimary,
                    ),
                    padding: EdgeInsets.symmetric(horizontal: spacing.space5),
                    textStyle: typography.label,
                    shape: RoundedRectangleBorder(borderRadius: radii.md),
                  ),
                  child: const Text('Show all notifications'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FailureBanner extends StatelessWidget {
  const _FailureBanner({
    super.key,
    required this.failure,
    required this.enabled,
    required this.onRetry,
  });

  final NotificationFailure failure;
  final bool enabled;
  final VoidCallback onRetry;

  String get _title => switch (failure.action) {
    NotificationFailureAction.load => "Couldn't load notifications",
    NotificationFailureAction.loadMore => "Couldn't load older notifications",
    NotificationFailureAction.markAllRead =>
      "Couldn't mark notifications as read",
    NotificationFailureAction.openNotification => "Couldn't open notification",
  };

  @override
  Widget build(BuildContext context) {
    return EnvoyNoticeBanner(
      title: _title,
      message: failure.message,
      tone: EnvoyNoticeTone.danger,
      icon: LucideIcons.circleAlert,
      actionLabel: 'Try again',
      actionEnabled: enabled,
      onAction: onRetry,
    );
  }
}

class _RefreshingIndicator extends StatelessWidget {
  const _RefreshingIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final typography = context.typography;
    if (context.motion.isReduced) {
      return Semantics(
        liveRegion: true,
        child: Row(
          children: <Widget>[
            ExcludeSemantics(
              child: Icon(
                LucideIcons.hourglass,
                size: sizing.iconSm,
                color: colors.lagoon700,
              ),
            ),
            SizedBox(width: spacing.space2),
            Expanded(
              child: Text(
                'Refreshing notifications…',
                style: typography.caption.copyWith(color: colors.textSecondary),
              ),
            ),
          ],
        ),
      );
    }
    return Semantics(
      liveRegion: true,
      label: 'Refreshing notifications',
      child: ClipRRect(
        borderRadius: context.radii.full,
        child: LinearProgressIndicator(
          minHeight: spacing.space1,
          color: colors.lagoon700,
          backgroundColor: colors.lagoon100,
        ),
      ),
    );
  }
}

class _InlineSpinner extends StatelessWidget {
  const _InlineSpinner({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    final sizing = context.sizing;
    if (context.motion.isReduced) {
      return ExcludeSemantics(
        child: Icon(
          LucideIcons.hourglass,
          size: sizing.iconSm,
          color: color,
        ),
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

class _BusyLabel extends StatelessWidget {
  const _BusyLabel({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: spacing.space2,
      runSpacing: spacing.space1,
      children: <Widget>[
        _InlineSpinner(color: color),
        Text(label),
      ],
    );
  }
}
