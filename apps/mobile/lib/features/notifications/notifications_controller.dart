/// State controller for Screen 12 `/notifications`
/// (`docs/Envoy/screens/12-notifications.md`, `docs/Envoy/features/FEAT-013.md`,
/// `docs/Envoy/user-flow.md` Flow 5).
///
/// Owns the C-050 list/unread filter/cursor pagination/mark-all-read, C-051
/// mark-one-read and source destination resolution, C-052 device registration
/// through [PushRegistrationCoordinator], the shared active registration id
/// used by Settings sign-out (`C-006`), display-only offline cache,
/// connectivity gating, inline failures with retry, and feedback messages.
/// C-051 records `EVT-017` server-side when a notification opens, so the app
/// never duplicates or logs notification summaries. Push permission is optional:
/// a denied permission or failed registration never hides or alters the
/// in-app notification list.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show ValueChanged;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/contracts/contracts.dart';
import '../../../core/network/network.dart';
import '../../../core/offline/offline.dart';
import '../../../core/providers.dart';
import '../../../core/push/push.dart';
import '../../../core/state/envoy_notifier.dart';
import 'device_registration_state.dart';
import 'notification_destination.dart';

/// Per-screen configuration for the Notifications controller.
typedef NotificationsControllerConfig = ({
  Platform platform,
  ValueChanged<int>? onUnreadCountChanged,
  int pageSize,
  DateTime Function()? now,
});

final notificationsControllerConfigProvider =
    Provider<NotificationsControllerConfig>((ref) {
      return (
        platform: Platform.ios,
        onUnreadCountChanged: null,
        pageSize: NotificationsController.defaultPageSize,
        now: null,
      );
    });

final notificationsControllerProvider =
    NotifierProvider<NotificationsController, int>(
      NotificationsController.new,
    );

/// Initial list load state for Screen 12.
enum NotificationsLoadState { idle, loading, ready, error }

/// Push-notification enablement state for the Enable notifications component.
enum NotificationPushState { initial, enabling, denied, registered, error }

/// Which failed action an inline error banner retries.
enum NotificationFailureAction { load, loadMore, markAllRead, openNotification }

/// One inline failure that keeps the current list and read state visible.
class NotificationFailure {
  const NotificationFailure({
    required this.message,
    required this.action,
    this.notificationId,
  });

  final String message;
  final NotificationFailureAction action;
  final String? notificationId;
}

/// Result of an attempt to open a notification from the list.
class NotificationOpenOutcome {
  const NotificationOpenOutcome.opened(
    NotificationDestination this.destination,
  );

  const NotificationOpenOutcome.unavailable() : destination = null;

  const NotificationOpenOutcome.failed() : destination = null;

  const NotificationOpenOutcome.ignored() : destination = null;

  /// The resolved source screen to open, or null when no navigation should
  /// happen.
  final NotificationDestination? destination;

  bool get shouldNavigate => destination != null;
}

/// Drives every Screen 12 state without navigation or widgets.
class NotificationsController extends EnvoyNotifier {
  static const int defaultPageSize = 20;

  late final CoreServiceClient coreClient;
  late final PushGateway pushGateway;
  late final Platform platform;
  late final int pageSize;
  late final ValueChanged<int>? onUnreadCountChanged;

  late final PushRegistrationCoordinator _pushCoordinator;
  late final ActiveDeviceRegistrationController _activeDeviceRegistration;
  late final OfflineCache? cache;
  late final DateTime Function() _now;

  StreamSubscription<ConnectionStatus>? _connectivitySubscription;
  bool _disposed = false;
  bool _initialized = false;
  late bool _isOffline;

  @override
  int build() {
    final int revision = super.build();
    _disposed = false;
    _initialized = false;
    final NotificationsControllerConfig config = ref.watch(
      notificationsControllerConfigProvider,
    );
    coreClient = ref.watch(coreServiceClientProvider);
    pushGateway = ref.watch(pushGatewayProvider);
    final ConnectivityMonitor connectivity = ref.watch(
      connectivityMonitorProvider,
    );
    platform = config.platform;
    onUnreadCountChanged = config.onUnreadCountChanged;
    pageSize = config.pageSize;
    cache = ref.watch(offlineCacheProvider);
    _now = config.now ?? DateTime.now;
    _isOffline = connectivity.current == ConnectionStatus.offline;
    _pushCoordinator = PushRegistrationCoordinator(
      pushGateway: pushGateway,
      client: coreClient,
    );
    _activeDeviceRegistration = ref.read(
      activeDeviceRegistrationProvider.notifier,
    );
    if (pageSize < 1) {
      throw ArgumentError.value(
        pageSize,
        'pageSize',
        'Must be at least 1 (C-050 limit).',
      );
    }
    _connectivitySubscription = connectivity.changes.listen(
      _onConnectivityChanged,
    );
    ref.onDispose(() {
      _disposed = true;
      markDisposed();
      unawaited(_connectivitySubscription?.cancel());
    });
    return revision;
  }

  NotificationsLoadState _loadState = NotificationsLoadState.idle;
  NotificationFilter _filter = NotificationFilter.all;
  List<Notification> _items = const <Notification>[];
  String? _nextCursor;
  int _unreadCount = 0;
  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _isMarkingAll = false;
  String? _openingNotificationId;
  int _generation = 0;

  NotificationFailure? _failure;
  String? _sourceUnavailableMessage;
  String? _pendingFeedback;

  NotificationPushState _pushState = NotificationPushState.initial;
  PushPermissionStatus? _pushPermission;
  DeviceRegistrationView? _deviceRegistration;
  String? _pushErrorMessage;

  // ---------------------------------------------------------------------------
  // Read-only state exposed to the screen
  // ---------------------------------------------------------------------------

  NotificationsLoadState get loadState => _loadState;
  NotificationFilter get filter => _filter;
  List<Notification> get items => _items;
  String? get nextCursor => _nextCursor;
  int get unreadCount => _unreadCount;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  bool get isMarkingAll => _isMarkingAll;
  bool get isEnablingPush => _pushState == NotificationPushState.enabling;
  String? get openingNotificationId => _openingNotificationId;
  bool get isOffline => _isOffline;
  NotificationFailure? get failure => _failure;
  String? get sourceUnavailableMessage => _sourceUnavailableMessage;
  bool get hasCachedNotifications => _items.isNotEmpty;

  bool get isInitialLoading =>
      _isLoading &&
      _items.isEmpty &&
      _loadState != NotificationsLoadState.ready;
  bool get isMutating => _isMarkingAll || _openingNotificationId != null;
  bool get isRefreshingWithItems => _isLoading && _items.isNotEmpty;

  bool get canChangeFilter => !_isLoading && !isMutating;
  bool get canMarkAllRead =>
      !_isOffline &&
      !_isLoading &&
      !isMutating &&
      _unreadCount > 0 &&
      _items.isNotEmpty;
  bool get canOpenNotification => !_isOffline && !_isLoading && !isMutating;
  bool get canLoadMore =>
      !_isOffline &&
      !_isLoading &&
      !isMutating &&
      !_isLoadingMore &&
      _nextCursor != null;

  bool get canEnablePush =>
      !_isOffline &&
      _pushState != NotificationPushState.registered &&
      !isEnablingPush;

  NotificationPushState get pushState => _pushState;
  PushPermissionStatus? get pushPermission => _pushPermission;
  DeviceRegistrationView? get deviceRegistration => _deviceRegistration;
  String? get pushErrorMessage => _pushErrorMessage;

  /// Consumes the one-shot feedback message shown by the screen snackbar.
  String? takeFeedback() {
    final String? feedback = _pendingFeedback;
    _pendingFeedback = null;
    return feedback;
  }

  // ---------------------------------------------------------------------------
  // Lifecycle and loading
  // ---------------------------------------------------------------------------

  /// Loads the first page or the cached view when started offline.
  Future<void> initialize() async {
    if (_initialized) {
      return;
    }
    _initialized = true;
    await _readPushPermission();
    if (_disposed) {
      return;
    }
    if (_isOffline) {
      await _loadCachedView();
    } else {
      await _loadFirstPage();
    }
  }

  /// Dismisses the source-unavailable explanation shown after opening a
  /// notification whose related record was deleted.
  void dismissSourceUnavailable() {
    if (_sourceUnavailableMessage == null) {
      return;
    }
    _sourceUnavailableMessage = null;
    _notify();
  }

  /// Retries the failed load, load-more, mark-all-read, or open action.
  Future<NotificationOpenOutcome?> retryFailure() async {
    final NotificationFailure? failure = _failure;
    if (failure == null || _isOffline) {
      return null;
    }
    switch (failure.action) {
      case NotificationFailureAction.load:
        await _loadFirstPage();
        return null;
      case NotificationFailureAction.loadMore:
        await loadMore();
        return null;
      case NotificationFailureAction.markAllRead:
        await markAllRead();
        return null;
      case NotificationFailureAction.openNotification:
        final String? id = failure.notificationId;
        if (id == null) {
          return null;
        }
        return _openNotification(id);
    }
  }

  /// Switches between all and unread notifications from the tabs.
  Future<void> setFilter(NotificationFilter filter) async {
    if (_filter == filter || !canChangeFilter) {
      return;
    }
    _filter = filter;
    _items = const <Notification>[];
    _nextCursor = null;
    _failure = null;
    _sourceUnavailableMessage = null;
    _generation++;
    if (_isOffline) {
      await _loadCachedView();
      return;
    }
    await _loadFirstPage();
  }

  /// Loads older notifications below the current list without duplicates.
  Future<void> loadMore() async {
    if (!canLoadMore) {
      return;
    }
    final String cursor = _nextCursor!;
    final NotificationFilter filter = _filter;
    final int generation = _generation;
    _isLoadingMore = true;
    _failure = null;
    _notify();
    try {
      final NotificationPage page = await coreClient.listNotifications(
        filter: filter,
        cursor: cursor,
        limit: pageSize,
      );
      if (_disposed || generation != _generation) {
        return;
      }
      final List<Notification> merged = _mergeOlder(_items, page.items);
      _items = List<Notification>.unmodifiable(merged);
      _nextCursor = page.nextCursor;
      _setUnreadCount(page.unreadCount);
      await _saveCacheFor(
        filter,
        NotificationPage(
          items: _items,
          nextCursor: _nextCursor,
          unreadCount: _unreadCount,
        ),
      );
    } catch (error) {
      if (_disposed || generation != _generation) {
        return;
      }
      _failure = NotificationFailure(
        message: _failureMessage(
          error,
          fallback: "We couldn't load older notifications. Try again.",
          action: NotificationFailureAction.loadMore,
        ),
        action: NotificationFailureAction.loadMore,
      );
    } finally {
      _isLoadingMore = false;
      _notify();
    }
  }

  Future<void> _loadFirstPage() async {
    final int generation = ++_generation;
    final NotificationFilter filter = _filter;
    _isLoading = true;
    _failure = null;
    if (_items.isEmpty) {
      _loadState = NotificationsLoadState.loading;
    }
    _notify();
    try {
      final NotificationPage page = await coreClient.listNotifications(
        filter: filter,
        limit: pageSize,
      );
      if (_disposed || generation != _generation) {
        return;
      }
      final List<Notification> ordered = _dedupeAndSort(page.items);
      _items = List<Notification>.unmodifiable(ordered);
      _nextCursor = page.nextCursor;
      _setUnreadCount(page.unreadCount);
      _loadState = NotificationsLoadState.ready;
      _failure = null;
      await _saveCacheFor(filter, page);
    } catch (error) {
      if (_disposed || generation != _generation) {
        return;
      }
      _loadState = _items.isEmpty
          ? NotificationsLoadState.error
          : NotificationsLoadState.ready;
      _failure = NotificationFailure(
        message: _failureMessage(
          error,
          fallback: "We couldn't load your notifications. Try again.",
          action: NotificationFailureAction.load,
        ),
        action: NotificationFailureAction.load,
      );
    } finally {
      _isLoading = false;
      _notify();
    }
  }

  Future<void> _loadCachedView() async {
    final int generation = ++_generation;
    final NotificationFilter filter = _filter;
    _isLoading = true;
    _failure = null;
    _loadState = NotificationsLoadState.loading;
    _notify();
    final NotificationPage? page = await _readCacheFor(filter);
    if (_disposed || generation != _generation) {
      return;
    }
    if (page != null) {
      _items = List<Notification>.unmodifiable(_dedupeAndSort(page.items));
      _nextCursor = null;
      _setUnreadCount(page.unreadCount);
    } else {
      _items = const <Notification>[];
      _nextCursor = null;
    }
    _loadState = NotificationsLoadState.ready;
    _isLoading = false;
    _notify();
  }

  // ---------------------------------------------------------------------------
  // Mark all read (C-050)
  // ---------------------------------------------------------------------------

  /// Marks every unread notification read, then refreshes the list before
  /// reporting success so the server-owned read state is confirmed.
  Future<void> markAllRead() async {
    if (_isOffline || _isLoading || isMutating || _unreadCount == 0) {
      return;
    }
    final int generation = _generation;
    final NotificationFilter filter = _filter;
    _isMarkingAll = true;
    _failure = null;
    _sourceUnavailableMessage = null;
    _notify();
    try {
      await coreClient.markAllNotificationsRead();
      if (_disposed) {
        return;
      }
      final NotificationPage page = await coreClient.listNotifications(
        filter: filter,
        limit: pageSize,
      );
      if (_disposed || generation != _generation) {
        return;
      }
      _items = List<Notification>.unmodifiable(_dedupeAndSort(page.items));
      _nextCursor = page.nextCursor;
      _setUnreadCount(page.unreadCount);
      await _applyMarkAllToCachedViews();
      _pendingFeedback = 'All notifications are marked as read.';
    } catch (error) {
      if (_disposed || generation != _generation) {
        return;
      }
      _failure = NotificationFailure(
        message: _failureMessage(
          error,
          fallback: "We couldn't mark your notifications as read. Try again.",
          action: NotificationFailureAction.markAllRead,
        ),
        action: NotificationFailureAction.markAllRead,
      );
    } finally {
      _isMarkingAll = false;
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // Open one notification and mark it read (C-051)
  // ---------------------------------------------------------------------------

  /// Marks [notificationId] read through C-051 and resolves its source screen.
  /// The source opens only after the server confirms the read state.
  Future<NotificationOpenOutcome> openNotification(String notificationId) {
    return _openNotification(notificationId);
  }

  Future<NotificationOpenOutcome> _openNotification(
    String notificationId,
  ) async {
    if (_isOffline || _isLoading || isMutating) {
      return const NotificationOpenOutcome.ignored();
    }
    final int index = _items.indexWhere(
      (Notification item) => item.id == notificationId,
    );
    if (index < 0) {
      return const NotificationOpenOutcome.ignored();
    }
    final Notification current = _items[index];
    final int generation = _generation;
    final bool wasUnread = current.readAt == null;
    _openingNotificationId = notificationId;
    _failure = null;
    _sourceUnavailableMessage = null;
    _notify();
    try {
      final Notification updated = await coreClient.markNotificationRead(
        notificationId,
      );
      if (_disposed) {
        return const NotificationOpenOutcome.ignored();
      }
      if (generation != _generation) {
        return const NotificationOpenOutcome.ignored();
      }
      final bool confirmedUnreadNow = wasUnread && updated.readAt != null;
      if (confirmedUnreadNow && _unreadCount > 0) {
        _setUnreadCount(_unreadCount - 1);
      }
      _applyReadUpdate(updated, filter: _filter);
      await _applyReadToCachedViews(updated, wasUnread: wasUnread);
      final NotificationSourceResolution resolution =
          resolveNotificationDestination(updated);
      if (!resolution.isAvailable) {
        _sourceUnavailableMessage =
            "That notification's source is no longer available. It's marked "
            'as read.';
        return const NotificationOpenOutcome.unavailable();
      }
      if (confirmedUnreadNow) {
        _pendingFeedback = 'Notification marked as read.';
      }
      return NotificationOpenOutcome.opened(resolution.destination!);
    } catch (error) {
      if (_disposed) {
        return const NotificationOpenOutcome.failed();
      }
      if (generation != _generation) {
        return const NotificationOpenOutcome.ignored();
      }
      _failure = NotificationFailure(
        message: _failureMessage(
          error,
          fallback: "We couldn't open that notification. Try again.",
          action: NotificationFailureAction.openNotification,
        ),
        action: NotificationFailureAction.openNotification,
        notificationId: notificationId,
      );
      return const NotificationOpenOutcome.failed();
    } finally {
      if (_openingNotificationId == notificationId) {
        _openingNotificationId = null;
      }
      _notify();
    }
  }

  void _applyReadUpdate(
    Notification updated, {
    required NotificationFilter filter,
  }) {
    if (filter == NotificationFilter.unread) {
      _items = List<Notification>.unmodifiable(
        _items.where((Notification item) => item.id != updated.id),
      );
      return;
    }
    final List<Notification> next = List<Notification>.of(_items);
    final int index = next.indexWhere(
      (Notification item) => item.id == updated.id,
    );
    if (index >= 0) {
      next[index] = updated;
    }
    _items = List<Notification>.unmodifiable(next);
  }

  // ---------------------------------------------------------------------------
  // Enable notifications (C-052)
  // ---------------------------------------------------------------------------

  /// Requests device push permission, obtains the provider token, and saves
  /// the active DeviceRegistration through C-052. Denied permission or failure
  /// never changes the in-app notification list.
  Future<void> enableNotifications() async {
    if (!canEnablePush) {
      return;
    }
    _pushState = NotificationPushState.enabling;
    _pushErrorMessage = null;
    _notify();
    try {
      final PushRegistrationResult result = await _pushCoordinator
          .enableNotifications(platform: platform);
      if (_disposed) {
        return;
      }
      _pushPermission = result.permission;
      final DeviceRegistrationView? registration = result.registration;
      if (!result.permission.isAuthorized) {
        _setDeviceRegistration(null);
        _pushState = NotificationPushState.denied;
        return;
      }
      if (registration == null ||
          registration.status != DeviceRegistrationStatus.active) {
        _setDeviceRegistration(null);
        _pushState = NotificationPushState.error;
        _pushErrorMessage =
            "We couldn't save this device for push notifications. Your "
            'in-app list is still complete. Try again.';
        return;
      }
      _setDeviceRegistration(registration);
      _pushState = NotificationPushState.registered;
      _pendingFeedback = 'Push notifications are on for this device.';
    } on PushGatewayException catch (error) {
      if (_disposed) {
        return;
      }
      _setDeviceRegistration(null);
      if (error.code == PushGatewayErrorCode.permissionDenied) {
        _pushPermission = PushPermissionStatus.denied;
        _pushState = NotificationPushState.denied;
      } else {
        _pushState = NotificationPushState.error;
        _pushErrorMessage =
            "We couldn't turn on push notifications. Your in-app list is "
            'still complete. Try again.';
      }
    } catch (_) {
      if (_disposed) {
        return;
      }
      _setDeviceRegistration(null);
      _pushState = NotificationPushState.error;
      _pushErrorMessage =
          "We couldn't save this device for push notifications. Your "
          'in-app list is still complete. Try again.';
    } finally {
      _notify();
    }
  }

  /// Keeps Screen 12 state and the shared app-level registration in sync so
  /// Settings sign-out can pass the active id to C-006.
  void _setDeviceRegistration(DeviceRegistrationView? registration) {
    _deviceRegistration = registration;
    _activeDeviceRegistration.setRegistration(registration);
  }

  Future<void> _readPushPermission() async {
    try {
      final PushPermissionStatus permission = await pushGateway
          .getPermissionStatus();
      if (_disposed) {
        return;
      }
      _pushPermission = permission;
      if (permission == PushPermissionStatus.denied ||
          permission == PushPermissionStatus.deniedPermanently) {
        _pushState = NotificationPushState.denied;
      }
    } on PushGatewayException catch (error) {
      if (_disposed) {
        return;
      }
      if (error.code == PushGatewayErrorCode.permissionDenied) {
        _pushPermission = PushPermissionStatus.denied;
        _pushState = NotificationPushState.denied;
      }
      // Provider unavailability leaves the optional push card retryable
      // without disturbing the in-app notification list.
    }
  }

  // ---------------------------------------------------------------------------
  // Offline cache
  // ---------------------------------------------------------------------------

  static String cacheKeyFor(NotificationFilter filter) =>
      'notifications.${filter.wire}';

  Future<NotificationPage?> _readCacheFor(NotificationFilter filter) async {
    final OfflineCache? offlineCache = cache;
    if (offlineCache == null) {
      return null;
    }
    try {
      final OfflineCacheEntry? entry = await offlineCache.readReadView(
        cacheKeyFor(filter),
      );
      if (entry == null) {
        return null;
      }
      return NotificationPage.fromJson(
        entry.payload,
        contractId: 'C-050',
        path: 'notificationPage',
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveCacheFor(
    NotificationFilter filter,
    NotificationPage page,
  ) async {
    final OfflineCache? offlineCache = cache;
    if (offlineCache == null) {
      return;
    }
    try {
      await offlineCache.saveReadView(
        key: cacheKeyFor(filter),
        payload: NotificationPage(
          items: _dedupeAndSort(page.items),
          nextCursor: page.nextCursor,
          unreadCount: page.unreadCount,
        ).toJson(),
      );
    } catch (_) {
      // The offline cache is display-only; cache failure never blocks the list.
    }
  }

  Future<void> _applyReadToCachedViews(
    Notification updated, {
    required bool wasUnread,
  }) async {
    final OfflineCache? offlineCache = cache;
    if (offlineCache == null) {
      return;
    }
    for (final NotificationFilter filter in NotificationFilter.values) {
      final NotificationPage? page = await _readCacheFor(filter);
      if (page == null) {
        continue;
      }
      final int index = page.items.indexWhere(
        (Notification item) => item.id == updated.id,
      );
      if (index < 0) {
        continue;
      }
      final List<Notification> items = List<Notification>.of(page.items);
      if (filter == NotificationFilter.unread) {
        items.removeAt(index);
      } else {
        items[index] = updated;
      }
      final int unreadCount = wasUnread && page.unreadCount > 0
          ? page.unreadCount - 1
          : page.unreadCount;
      await _saveCacheFor(
        filter,
        NotificationPage(
          items: items,
          nextCursor: page.nextCursor,
          unreadCount: unreadCount,
        ),
      );
    }
  }

  Future<void> _applyMarkAllToCachedViews() async {
    final OfflineCache? offlineCache = cache;
    if (offlineCache == null) {
      return;
    }
    final DateTime readAt = _now().toUtc();
    for (final NotificationFilter filter in NotificationFilter.values) {
      final NotificationPage? page = await _readCacheFor(filter);
      if (page == null) {
        continue;
      }
      if (filter == NotificationFilter.unread) {
        await _saveCacheFor(
          filter,
          const NotificationPage(items: <Notification>[], unreadCount: 0),
        );
        continue;
      }
      await _saveCacheFor(
        filter,
        NotificationPage(
          items: <Notification>[
            for (final Notification item in page.items)
              item.readAt != null ? item : _withReadAt(item, readAt),
          ],
          nextCursor: page.nextCursor,
          unreadCount: 0,
        ),
      );
    }
  }

  Notification _withReadAt(Notification item, DateTime readAt) {
    return Notification(
      id: item.id,
      accountId: item.accountId,
      kind: item.kind,
      summary: item.summary,
      actingPersonalAgentId: item.actingPersonalAgentId,
      friendshipId: item.friendshipId,
      friendThreadId: item.friendThreadId,
      approvalRequestId: item.approvalRequestId,
      connectedActionId: item.connectedActionId,
      safetyReportId: item.safetyReportId,
      readAt: readAt,
      createdAt: item.createdAt,
    );
  }

  // ---------------------------------------------------------------------------
  // Connectivity and failure mapping
  // ---------------------------------------------------------------------------

  void _onConnectivityChanged(ConnectionStatus status) {
    final bool offline = status == ConnectionStatus.offline;
    if (_isOffline == offline) {
      return;
    }
    _isOffline = offline;
    _failure = null;
    if (offline) {
      // Keep the in-memory list readable; cached state stays display-only.
      _notify();
      return;
    }
    // Reconnect refreshes and reconciles before writes become available.
    unawaited(_loadFirstPage());
  }

  String _failureMessage(
    Object error, {
    required String fallback,
    required NotificationFailureAction action,
  }) {
    if (error is CoreTransportException) {
      return "Couldn't connect to Envoy. Check your connection and try again.";
    }
    if (error is CoreProtocolException) {
      return 'Envoy returned an unexpected response. Try again.';
    }
    if (error is CoreApiException) {
      if (error.isUnauthorized) {
        return 'Your session ended. Sign in again to view notifications.';
      }
      if (error.isForbidden) {
        return error.message.isEmpty
            ? "You don't have permission to do that with notifications."
            : error.message;
      }
      if (error.isNotFound &&
          action == NotificationFailureAction.openNotification) {
        return 'That notification is no longer available.';
      }
      if (error.isThrottled) {
        final int? wait = error.retryAfterSeconds;
        return wait == null
            ? 'Too many attempts. Wait a moment and try again.'
            : 'Too many attempts. Try again in $wait seconds.';
      }
      if (error.isServerError || error.statusCode == 408) {
        return 'Envoy is having trouble right now. Try again in a moment.';
      }
      if (error.message.isNotEmpty) {
        return error.message;
      }
    }
    return fallback;
  }

  // ---------------------------------------------------------------------------
  // List helpers
  // ---------------------------------------------------------------------------

  List<Notification> _dedupeAndSort(Iterable<Notification> input) {
    final Map<String, Notification> byId = <String, Notification>{};
    for (final Notification item in input) {
      byId.putIfAbsent(item.id, () => item);
    }
    final List<Notification> sorted = byId.values.toList();
    sorted.sort((Notification a, Notification b) {
      final int byTime = b.createdAt.compareTo(a.createdAt);
      if (byTime != 0) {
        return byTime;
      }
      return b.id.compareTo(a.id);
    });
    return sorted;
  }

  List<Notification> _mergeOlder(
    List<Notification> existing,
    List<Notification> older,
  ) {
    final Set<String> ids = existing
        .map((Notification item) => item.id)
        .toSet();
    return _dedupeAndSort(<Notification>[
      ...existing,
      ...older.where((Notification item) => ids.add(item.id)),
    ]);
  }

  void _setUnreadCount(int count) {
    final int safe = count < 0 ? 0 : count;
    if (_unreadCount == safe) {
      return;
    }
    _unreadCount = safe;
    onUnreadCountChanged?.call(safe);
  }

  void _notify() {
    if (!_disposed) {
      notifyChanged();
    }
  }
}
