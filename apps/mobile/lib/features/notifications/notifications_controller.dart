/// State controller for Screen 12 `/notifications`
/// (`docs/Envoy/screens/12-notifications.md`; `FEAT-013`;
/// `C-050`–`C-053`; `docs/Envoy/user-flow/05-review-activity-notifications.md`
/// Flow 5).
///
/// Owns the all/unread inbox pages, cursor pagination with duplicate
/// suppression, read-state mutations, source-destination resolution, push
/// permission and device registration setup, display-only offline cache, and
/// reconnect reconciliation. Every server-owned change waits for a Core
/// Service response and never confirms optimistically.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../app/app_routes.dart';
import '../../core/contracts/contracts.dart';
import '../../core/network/network.dart';
import '../../core/offline/offline.dart';
import '../../core/platform/platform.dart';
import '../../core/push/push.dart';

/// Structured failure categories rendered with feature-local copy.
enum NotificationsIssueKind {
  offline,
  awaitingRefresh,
  reconciliationFailed,
  network,
  serviceUnavailable,
  unexpectedResponse,
  unauthorized,
  permissionDenied,
  notFound,
  throttled,
  busy,
  generic,
}

/// One failure surfaced inline on the Notifications screen.
@immutable
class NotificationsIssue {
  const NotificationsIssue(this.kind, {this.retryAfterSeconds});

  final NotificationsIssueKind kind;
  final int? retryAfterSeconds;
}

/// Result of one read-state or push mutation. Failures never mutate
/// server-owned state.
@immutable
class NotificationsActionResult {
  const NotificationsActionResult.success() : isSuccess = true, issue = null;

  const NotificationsActionResult.failure(this.issue) : isSuccess = false;

  final bool isSuccess;
  final NotificationsIssue? issue;
}

/// Outcome categories when the owner opens one notification.
enum NotificationOpenOutcome { opened, sourceUnavailable, failed }

/// Result of opening one notification and resolving its destination.
@immutable
class NotificationOpenResult {
  const NotificationOpenResult.opened(this.notification, this.route)
    : outcome = NotificationOpenOutcome.opened,
      issue = null;

  const NotificationOpenResult.sourceUnavailable(this.notification)
    : outcome = NotificationOpenOutcome.sourceUnavailable,
      route = null,
      issue = null;

  const NotificationOpenResult.failed(this.issue)
    : outcome = NotificationOpenOutcome.failed,
      notification = null,
      route = null;

  final NotificationOpenOutcome outcome;
  final Notification? notification;
  final String? route;
  final NotificationsIssue? issue;

  bool get opensSource =>
      outcome == NotificationOpenOutcome.opened && route != null;

  bool get isSourceUnavailable =>
      outcome == NotificationOpenOutcome.sourceUnavailable;
}

/// Push setup failure categories rendered with feature-local copy.
enum PushSetupIssueKind {
  permissionUnavailable,
  tokenUnavailable,
  unavailable,
  registrationFailed,
  revocationFailed,
  settingsUnavailable,
}

/// Retry action paired with a push setup failure.
enum PushSetupRetryAction { checkPermission, enable, revoke, openSettings }

/// One push setup failure and the action that retries it.
@immutable
class PushSetupIssue {
  const PushSetupIssue(this.kind, {required this.retryAction});

  final PushSetupIssueKind kind;
  final PushSetupRetryAction retryAction;
}

class _FilterPageState {
  _FilterPageState(this.filter);

  final NotificationFilter filter;
  List<Notification> items = <Notification>[];
  String? nextCursor;
  bool hasLoaded = false;
  bool isLoading = false;
  bool isLoadingMore = false;
  NotificationsIssue? loadIssue;
  NotificationsIssue? loadMoreIssue;
  Future<void>? inFlight;
}

/// Drives every Screen 12 state without navigation.
class NotificationsController extends ChangeNotifier {
  NotificationsController({
    required this.coreClient,
    required this.pushGateway,
    NotificationSettingsGateway? settingsGateway,
    ConnectivityMonitor? connectivityMonitor,
    this.offlineCache,
    this.devicePlatform,
    DateTime Function()? clock,
  }) : settingsGateway =
           settingsGateway ?? AppSettingsNotificationSettingsGateway(),
       _connection = connectivityMonitor?.current ?? ConnectionStatus.online,
       _reconciliationState =
           (connectivityMonitor?.current ?? ConnectionStatus.online) ==
               ConnectionStatus.offline
           ? OfflineReconciliationState.offline
           : OfflineReconciliationState.reconciling,
       _clock = clock ?? DateTime.now {
    _pushCoordinator = PushRegistrationCoordinator(
      pushGateway: pushGateway,
      client: coreClient,
    );
    _connectivitySubscription = connectivityMonitor?.changes.listen(
      _onConnectivityChanged,
    );
  }

  static const String _cacheKey = 'notifications.inbox.v1';

  final CoreServiceClient coreClient;
  final PushGateway pushGateway;
  final NotificationSettingsGateway settingsGateway;
  final OfflineCache? offlineCache;
  final Platform? devicePlatform;
  final OfflinePolicy _offlinePolicy = const OfflinePolicy();
  final DateTime Function() _clock;
  late final PushRegistrationCoordinator _pushCoordinator;

  final Map<NotificationFilter, _FilterPageState> _pages =
      <NotificationFilter, _FilterPageState>{
        NotificationFilter.all: _FilterPageState(NotificationFilter.all)
          ..isLoading = true,
        NotificationFilter.unread: _FilterPageState(NotificationFilter.unread),
      };

  StreamSubscription<ConnectionStatus>? _connectivitySubscription;
  bool _disposed = false;
  ConnectionStatus _connection;
  OfflineReconciliationState _reconciliationState;
  Future<void>? _initializeFuture;

  NotificationFilter _selectedFilter = NotificationFilter.all;
  int _unreadCount = 0;
  bool _requiresReauth = false;

  bool _isMarkingAll = false;
  NotificationsIssue? _markAllIssue;

  final Set<String> _busyNotificationIds = <String>{};
  NotificationsIssue? _openIssue;
  String? _openIssueNotificationId;
  Notification? _sourceUnavailableNotification;

  bool _pushPermissionLoaded = false;
  bool _isCheckingPermission = false;
  PushPermissionStatus? _pushPermission;
  DeviceRegistrationView? _registration;
  bool _isEnablingPush = false;
  bool _isRevokingPush = false;
  PushSetupIssue? _pushIssue;

  // ---------------------------------------------------------------------------
  // Read-only state for the screen
  // ---------------------------------------------------------------------------

  NotificationFilter get selectedFilter => _selectedFilter;
  _FilterPageState get _activePage => _pages[_selectedFilter]!;

  bool get isOffline => _connection == ConnectionStatus.offline;
  bool get isInitialLoading => !_activePage.hasLoaded && _activePage.isLoading;
  bool get isRefreshing => _activePage.hasLoaded && _activePage.isLoading;
  bool get isLoading => _activePage.isLoading;
  bool get hasLoaded => _activePage.hasLoaded;
  bool get requiresReauth => _requiresReauth;
  NotificationsIssue? get loadIssue => _activePage.loadIssue;
  NotificationsIssue? get loadMoreIssue => _activePage.loadMoreIssue;
  bool get isLoadingMore => _activePage.isLoadingMore;
  bool get hasMore => _activePage.nextCursor != null;

  /// Visible notifications for the selected filter, newest first.
  List<Notification> get notifications =>
      List<Notification>.unmodifiable(_activePage.items);

  /// All loaded notifications, used for deep-link lookup and tests.
  List<Notification> get allNotifications =>
      List<Notification>.unmodifiable(_pages[NotificationFilter.all]!.items);

  /// Server-reported unread count, updated after confirmed mutations.
  int get unreadCount => _unreadCount;

  /// Whether any unread notification exists locally or in the server count.
  bool get hasUnread =>
      _unreadCount > 0 ||
      _pages.values.any(
        (_FilterPageState page) =>
            page.items.any((Notification item) => item.readAt == null),
      );

  bool get isMarkingAll => _isMarkingAll;
  NotificationsIssue? get markAllIssue => _markAllIssue;

  bool get isOpeningAny => _busyNotificationIds.isNotEmpty;
  NotificationsIssue? get openIssue => _openIssue;
  String? get openIssueNotificationId => _openIssueNotificationId;
  Notification? get sourceUnavailableNotification =>
      _sourceUnavailableNotification;

  bool get isCheckingPermission => _isCheckingPermission;
  bool get hasCheckedPushPermission => _pushPermissionLoaded;
  PushPermissionStatus? get pushPermission => _pushPermission;
  DeviceRegistrationView? get activeRegistration => _registration;
  bool get isPushEnabled =>
      _registration != null &&
      _registration!.status == DeviceRegistrationStatus.active;
  bool get isEnablingPush => _isEnablingPush;
  bool get isRevokingPush => _isRevokingPush;
  PushSetupIssue? get pushIssue => _pushIssue;
  bool get pushDenied =>
      _pushPermission == PushPermissionStatus.denied ||
      _pushPermission == PushPermissionStatus.deniedPermanently;
  bool get isPushBusy =>
      _isCheckingPermission || _isEnablingPush || _isRevokingPush;

  /// True while any server-owned write is in flight; disables duplicate actions.
  bool get isSubmitting =>
      _isMarkingAll ||
      _busyNotificationIds.isNotEmpty ||
      _isEnablingPush ||
      _isRevokingPush;

  bool isOpeningNotification(String notificationId) =>
      _busyNotificationIds.contains(notificationId);

  bool isUnread(Notification notification) => notification.readAt == null;

  OfflineWriteDecision writeDecision(OfflineActionKind kind) {
    return _offlinePolicy.check(
      kind: kind,
      connection: _connection,
      reconciliation: _reconciliationState,
    );
  }

  OfflineWriteDecision get notificationStateDecision =>
      writeDecision(OfflineActionKind.notificationStateChange);

  OfflineWriteDecision get deviceRegistrationDecision =>
      writeDecision(OfflineActionKind.deviceRegistration);

  bool get canWriteNotificationState => notificationStateDecision.isAllowed;
  bool get canWriteDeviceRegistration => deviceRegistrationDecision.isAllowed;

  /// Finds one notification across loaded filters by id.
  Notification? notificationById(String notificationId) {
    for (final NotificationFilter filter in NotificationFilter.values) {
      final _FilterPageState? page = _pages[filter];
      if (page == null) {
        continue;
      }
      for (final Notification item in page.items) {
        if (item.id == notificationId) {
          return item;
        }
      }
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Loading, offline cache, reconnect reconciliation
  // ---------------------------------------------------------------------------

  /// Loads the first all-notifications page and checks push permission once.
  Future<void> initialize() => _initializeFuture ??= _initialize();

  Future<void> _initialize() async {
    await Future.wait<void>(<Future<void>>[
      _loadFilter(NotificationFilter.all),
      refreshPushPermission(),
    ]);
  }

  /// Reloads the selected filter from the Core Service.
  Future<void> refresh() => _loadFilter(_selectedFilter);

  Future<void> _loadFilter(NotificationFilter filter) {
    final _FilterPageState page = _pages[filter]!;
    final Future<void>? existing = page.inFlight;
    if (existing != null) {
      return existing;
    }
    late final Future<void> future;
    future = _performLoad(page).whenComplete(() {
      if (identical(page.inFlight, future)) {
        page.inFlight = null;
      }
    });
    page.inFlight = future;
    return future;
  }

  Future<void> _performLoad(_FilterPageState page) async {
    if (_disposed) {
      return;
    }
    page.isLoading = true;
    page.loadIssue = null;
    page.loadMoreIssue = null;
    _notify();
    if (_connection == ConnectionStatus.offline) {
      _reconciliationState = OfflineReconciliationState.offline;
      await _loadCache();
      page.isLoading = false;
      _notify();
      return;
    }
    _reconciliationState = OfflineReconciliationState.reconciling;
    _notify();
    try {
      final NotificationPage result = await coreClient.listNotifications(
        filter: page.filter,
      );
      if (_disposed) {
        return;
      }
      page.items = _dedupeSorted(
        result.items.where(
          (Notification item) =>
              page.filter == NotificationFilter.all || item.readAt == null,
        ),
      );
      page.nextCursor = result.nextCursor;
      page.hasLoaded = true;
      page.loadIssue = null;
      page.loadMoreIssue = null;
      _unreadCount = result.unreadCount;
      _requiresReauth = false;
      _reconciliationState = OfflineReconciliationState.ready;
      await _saveCache();
    } on CoreApiException catch (error) {
      _handleLoadFailure(page, _issueForCore(error));
    } on CoreTransportException {
      _handleLoadFailure(
        page,
        const NotificationsIssue(NotificationsIssueKind.network),
      );
    } on CoreProtocolException {
      _handleLoadFailure(
        page,
        const NotificationsIssue(NotificationsIssueKind.unexpectedResponse),
      );
    } catch (_) {
      _handleLoadFailure(
        page,
        const NotificationsIssue(NotificationsIssueKind.generic),
      );
    } finally {
      page.isLoading = false;
      _notify();
    }
  }

  void _handleLoadFailure(_FilterPageState page, NotificationsIssue issue) {
    if (_disposed) {
      return;
    }
    page.loadIssue = issue;
    if (issue.kind == NotificationsIssueKind.unauthorized) {
      _requiresReauth = true;
    }
    _reconciliationState = OfflineReconciliationState.failed;
  }

  Future<void> _loadCache() async {
    final OfflineCache? cache = offlineCache;
    if (cache == null) {
      return;
    }
    final OfflineCacheEntry? entry = await cache.readReadView(_cacheKey);
    if (entry == null) {
      return;
    }
    try {
      final Object? rawItems = entry.payload['notifications'];
      if (rawItems is! List) {
        return;
      }
      final List<Notification> parsed = <Notification>[
        for (final Object? raw in rawItems)
          Notification.fromJson(raw, contractId: 'C-050'),
      ];
      final List<Notification> items = _dedupeSorted(parsed);
      final List<Notification> unread = items
          .where((Notification item) => item.readAt == null)
          .toList(growable: false);
      final _FilterPageState allPage = _pages[NotificationFilter.all]!;
      allPage
        ..items = items
        ..hasLoaded = true
        ..nextCursor = null
        ..loadIssue = null
        ..loadMoreIssue = null;
      final _FilterPageState unreadPage = _pages[NotificationFilter.unread]!;
      unreadPage
        ..items = unread
        ..hasLoaded = true
        ..nextCursor = null
        ..loadIssue = null
        ..loadMoreIssue = null;
      final Object? rawUnread = entry.payload['unreadCount'];
      _unreadCount = rawUnread is int && rawUnread >= 0
          ? rawUnread
          : unread.length;
      _requiresReauth = false;
    } on ContractValidationException {
      return;
    } catch (_) {
      return;
    }
  }

  Future<void> _saveCache() async {
    final OfflineCache? cache = offlineCache;
    if (cache == null) {
      return;
    }
    final Map<String, Notification> union = <String, Notification>{};
    for (final _FilterPageState page in _pages.values) {
      for (final Notification item in page.items) {
        union[item.id] = item;
      }
    }
    final List<Notification> items = _dedupeSorted(union.values);
    try {
      await cache.saveReadView(
        key: _cacheKey,
        payload: <String, Object?>{
          'notifications': items
              .map((Notification item) => item.toJson())
              .toList(growable: false),
          'unreadCount': _unreadCount,
        },
      );
    } catch (_) {
      // The display-only cache is best effort and never blocks server state.
    }
  }

  void _onConnectivityChanged(ConnectionStatus status) {
    if (_disposed) {
      return;
    }
    final bool changed = _connection != status;
    _connection = status;
    if (status == ConnectionStatus.offline) {
      _reconciliationState = OfflineReconciliationState.offline;
      _notify();
      return;
    }
    if (changed || _reconciliationState != OfflineReconciliationState.ready) {
      _reconciliationState = OfflineReconciliationState.reconciling;
      _notify();
      unawaited(refresh());
    } else {
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // Filters and cursor pagination
  // ---------------------------------------------------------------------------

  /// Switches between all and unread notifications, loading the filter once.
  Future<void> selectFilter(NotificationFilter filter) async {
    if (_selectedFilter == filter) {
      return;
    }
    _selectedFilter = filter;
    _notify();
    final _FilterPageState page = _pages[filter]!;
    if (!page.hasLoaded && page.inFlight == null) {
      await _loadFilter(filter);
    }
  }

  /// Loads the next older page for the selected filter without duplicates.
  Future<NotificationsActionResult> loadOlder() {
    return _loadOlderForPage(_activePage);
  }

  Future<NotificationsActionResult> _loadOlderForPage(
    _FilterPageState page,
  ) async {
    if (page.isLoadingMore) {
      return const NotificationsActionResult.failure(
        NotificationsIssue(NotificationsIssueKind.busy),
      );
    }
    final String? cursor = page.nextCursor;
    if (!page.hasLoaded || cursor == null) {
      return const NotificationsActionResult.success();
    }
    if (page.isLoading) {
      return const NotificationsActionResult.failure(
        NotificationsIssue(NotificationsIssueKind.busy),
      );
    }
    final OfflineWriteDecision decision = notificationStateDecision;
    if (!decision.isAllowed) {
      return NotificationsActionResult.failure(_issueForDecision(decision));
    }
    page.isLoadingMore = true;
    page.loadMoreIssue = null;
    _notify();
    try {
      final NotificationPage result = await coreClient.listNotifications(
        filter: page.filter,
        cursor: cursor,
      );
      if (_disposed) {
        return const NotificationsActionResult.failure(
          NotificationsIssue(NotificationsIssueKind.generic),
        );
      }
      _mergePage(page, result.items);
      page.nextCursor = result.nextCursor;
      _unreadCount = result.unreadCount;
      await _saveCache();
      return const NotificationsActionResult.success();
    } on CoreApiException catch (error) {
      final NotificationsIssue issue = _issueForCore(error);
      page.loadMoreIssue = issue;
      if (issue.kind == NotificationsIssueKind.unauthorized) {
        _requiresReauth = true;
      }
      return NotificationsActionResult.failure(issue);
    } on CoreTransportException {
      const NotificationsIssue issue = NotificationsIssue(
        NotificationsIssueKind.network,
      );
      page.loadMoreIssue = issue;
      return const NotificationsActionResult.failure(issue);
    } on CoreProtocolException {
      const NotificationsIssue issue = NotificationsIssue(
        NotificationsIssueKind.unexpectedResponse,
      );
      page.loadMoreIssue = issue;
      return const NotificationsActionResult.failure(issue);
    } catch (_) {
      const NotificationsIssue issue = NotificationsIssue(
        NotificationsIssueKind.generic,
      );
      page.loadMoreIssue = issue;
      return const NotificationsActionResult.failure(issue);
    } finally {
      page.isLoadingMore = false;
      _notify();
    }
  }

  void _mergePage(_FilterPageState page, Iterable<Notification> incoming) {
    final Map<String, Notification> byId = <String, Notification>{
      for (final Notification item in page.items) item.id: item,
    };
    for (final Notification item in incoming) {
      if (page.filter == NotificationFilter.unread && item.readAt != null) {
        byId.remove(item.id);
        continue;
      }
      byId[item.id] = item;
    }
    page.items = _dedupeSorted(byId.values);
  }

  List<Notification> _dedupeSorted(Iterable<Notification> items) {
    final Map<String, Notification> byId = <String, Notification>{};
    for (final Notification item in items) {
      byId[item.id] = item;
    }
    final List<Notification> list = byId.values.toList();
    list.sort((Notification a, Notification b) {
      final int byTime = b.createdAt.compareTo(a.createdAt);
      if (byTime != 0) {
        return byTime;
      }
      return a.id.compareTo(b.id);
    });
    return list;
  }

  // ---------------------------------------------------------------------------
  // Mark read and open source
  // ---------------------------------------------------------------------------

  /// Marks one notification read through `C-051` and resolves its destination.
  ///
  /// On failure the notification stays unread and no source opens. When the
  /// response confirms a deleted source, the notification is marked read and
  /// the list stays visible with the source-unavailable notice.
  Future<NotificationOpenResult> openNotification(
    Notification notification,
  ) async {
    if (_disposed) {
      return const NotificationOpenResult.failed(
        NotificationsIssue(NotificationsIssueKind.generic),
      );
    }
    if (isSubmitting) {
      return const NotificationOpenResult.failed(
        NotificationsIssue(NotificationsIssueKind.busy),
      );
    }
    final OfflineWriteDecision decision = notificationStateDecision;
    if (!decision.isAllowed) {
      return NotificationOpenResult.failed(_issueForDecision(decision));
    }
    _openIssue = null;
    _openIssueNotificationId = null;
    _sourceUnavailableNotification = null;
    _busyNotificationIds.add(notification.id);
    _notify();
    try {
      final Notification updated = await coreClient.markNotificationRead(
        notification.id,
      );
      if (_disposed) {
        return const NotificationOpenResult.failed(
          NotificationsIssue(NotificationsIssueKind.generic),
        );
      }
      final Notification previous =
          notificationById(notification.id) ?? notification;
      _applyNotificationUpdate(previous, updated);
      final String? route = _destinationFor(updated);
      if (route == null) {
        _sourceUnavailableNotification = updated;
        _openIssue = null;
        _openIssueNotificationId = null;
        await _saveCache();
        return NotificationOpenResult.sourceUnavailable(updated);
      }
      _openIssue = null;
      _openIssueNotificationId = null;
      await _saveCache();
      return NotificationOpenResult.opened(updated, route);
    } on CoreApiException catch (error) {
      final NotificationsIssue issue = _issueForCore(error);
      _openIssue = issue;
      _openIssueNotificationId = notification.id;
      _requiresReauth = issue.kind == NotificationsIssueKind.unauthorized;
      return NotificationOpenResult.failed(issue);
    } on CoreTransportException {
      const NotificationsIssue issue = NotificationsIssue(
        NotificationsIssueKind.network,
      );
      _openIssue = issue;
      _openIssueNotificationId = notification.id;
      return const NotificationOpenResult.failed(issue);
    } on CoreProtocolException {
      const NotificationsIssue issue = NotificationsIssue(
        NotificationsIssueKind.unexpectedResponse,
      );
      _openIssue = issue;
      _openIssueNotificationId = notification.id;
      return const NotificationOpenResult.failed(issue);
    } catch (_) {
      const NotificationsIssue issue = NotificationsIssue(
        NotificationsIssueKind.generic,
      );
      _openIssue = issue;
      _openIssueNotificationId = notification.id;
      return const NotificationOpenResult.failed(issue);
    } finally {
      _busyNotificationIds.remove(notification.id);
      _notify();
    }
  }

  /// Opens a notification by id, loading older pages when needed for a deep
  /// link; the same notification is never opened twice.
  Future<NotificationOpenResult> openNotificationById(
    String notificationId,
  ) async {
    final String id = notificationId.trim();
    if (id.isEmpty) {
      return const NotificationOpenResult.failed(
        NotificationsIssue(NotificationsIssueKind.notFound),
      );
    }
    Notification? found = notificationById(id);
    NotificationsIssue? lookupIssue;
    if (found == null) {
      final _FilterPageState page = _pages[NotificationFilter.all]!;
      if (!page.hasLoaded) {
        await _loadFilter(NotificationFilter.all);
        lookupIssue = page.loadIssue;
      }
      found = notificationById(id);
      final Set<String> seenCursors = <String>{};
      while (found == null &&
          lookupIssue == null &&
          page.nextCursor != null &&
          _connection == ConnectionStatus.online &&
          !isSubmitting) {
        final String cursor = page.nextCursor!;
        if (!seenCursors.add(cursor)) {
          break;
        }
        final NotificationsActionResult result = await _loadOlderForPage(page);
        if (!result.isSuccess) {
          lookupIssue = result.issue;
          break;
        }
        found = notificationById(id);
      }
      if (found == null && lookupIssue == null) {
        lookupIssue = _connection == ConnectionStatus.offline
            ? const NotificationsIssue(NotificationsIssueKind.offline)
            : const NotificationsIssue(NotificationsIssueKind.notFound);
      }
    }
    if (found == null) {
      final NotificationsIssue issue = lookupIssue!;
      _openIssue = issue;
      _openIssueNotificationId = id;
      _notify();
      return NotificationOpenResult.failed(issue);
    }
    return openNotification(found);
  }

  /// Retries the notification whose open failed, or looks up a missing deep
  /// link target again.
  Future<NotificationOpenResult> retryOpenNotification() async {
    final String? id = _openIssueNotificationId;
    if (id == null) {
      return const NotificationOpenResult.failed(
        NotificationsIssue(NotificationsIssueKind.generic),
      );
    }
    final Notification? existing = notificationById(id);
    if (existing != null) {
      return openNotification(existing);
    }
    return openNotificationById(id);
  }

  void dismissOpenIssue() {
    if (_openIssue == null && _openIssueNotificationId == null) {
      return;
    }
    _openIssue = null;
    _openIssueNotificationId = null;
    _notify();
  }

  void dismissSourceUnavailableNotice() {
    if (_sourceUnavailableNotification == null) {
      return;
    }
    _sourceUnavailableNotification = null;
    _notify();
  }

  String? _destinationFor(Notification notification) {
    switch (notification.kind) {
      case NotificationKind.friendInvitation:
        if (notification.friendshipId == null ||
            notification.friendshipId!.isEmpty) {
          return null;
        }
        return AppRoutes.friendConnections;
      case NotificationKind.joinRequest:
        final bool hasSource =
            (notification.friendshipId != null &&
                notification.friendshipId!.isNotEmpty) ||
            (notification.friendThreadId != null &&
                notification.friendThreadId!.isNotEmpty);
        return hasSource ? AppRoutes.friendConnections : null;
      case NotificationKind.negotiationOutcome:
        if (notification.friendThreadId == null ||
            notification.friendThreadId!.isEmpty) {
          return null;
        }
        return AppRoutes.friendThread(notification.friendThreadId!);
      case NotificationKind.approvalRequest:
        if (notification.approvalRequestId == null ||
            notification.approvalRequestId!.isEmpty) {
          return null;
        }
        return AppRoutes.approvals;
      case NotificationKind.actionResult:
        if (notification.connectedActionId == null ||
            notification.connectedActionId!.isEmpty) {
          return null;
        }
        return AppRoutes.actionLog;
      case NotificationKind.safety:
        if (notification.safetyReportId == null ||
            notification.safetyReportId!.isEmpty) {
          return null;
        }
        return AppRoutes.safetyHelp;
      case NotificationKind.system:
        return AppRoutes.settings;
    }
  }

  void _applyNotificationUpdate(Notification previous, Notification updated) {
    final bool wasUnread = previous.readAt == null;
    final bool isNowRead = updated.readAt != null;
    if (wasUnread && isNowRead && _unreadCount > 0) {
      _unreadCount--;
    }
    for (final _FilterPageState page in _pages.values) {
      final int index = page.items.indexWhere(
        (Notification item) => item.id == updated.id,
      );
      if (page.filter == NotificationFilter.unread && isNowRead) {
        if (index >= 0) {
          page.items.removeAt(index);
        }
        continue;
      }
      if (index >= 0) {
        page.items[index] = updated;
      } else if (page.filter == NotificationFilter.all) {
        page.items.add(updated);
      }
      page.items = _dedupeSorted(page.items);
    }
  }

  /// Marks every unread notification read through `C-050`.
  Future<NotificationsActionResult> markAllRead() async {
    if (_disposed) {
      return const NotificationsActionResult.failure(
        NotificationsIssue(NotificationsIssueKind.generic),
      );
    }
    if (isSubmitting) {
      return const NotificationsActionResult.failure(
        NotificationsIssue(NotificationsIssueKind.busy),
      );
    }
    final OfflineWriteDecision decision = notificationStateDecision;
    if (!decision.isAllowed) {
      return NotificationsActionResult.failure(_issueForDecision(decision));
    }
    if (!hasUnread) {
      _markAllIssue = null;
      return const NotificationsActionResult.success();
    }
    _isMarkingAll = true;
    _markAllIssue = null;
    _notify();
    try {
      await coreClient.markAllNotificationsRead();
      if (_disposed) {
        return const NotificationsActionResult.failure(
          NotificationsIssue(NotificationsIssueKind.generic),
        );
      }
      final DateTime readAt = _clock().toUtc();
      _applyMarkAllRead(readAt);
      _openIssue = null;
      _openIssueNotificationId = null;
      await _saveCache();
      return const NotificationsActionResult.success();
    } on CoreApiException catch (error) {
      final NotificationsIssue issue = _issueForCore(error);
      _markAllIssue = issue;
      _requiresReauth = issue.kind == NotificationsIssueKind.unauthorized;
      return NotificationsActionResult.failure(issue);
    } on CoreTransportException {
      const NotificationsIssue issue = NotificationsIssue(
        NotificationsIssueKind.network,
      );
      _markAllIssue = issue;
      return const NotificationsActionResult.failure(issue);
    } on CoreProtocolException {
      const NotificationsIssue issue = NotificationsIssue(
        NotificationsIssueKind.unexpectedResponse,
      );
      _markAllIssue = issue;
      return const NotificationsActionResult.failure(issue);
    } catch (_) {
      const NotificationsIssue issue = NotificationsIssue(
        NotificationsIssueKind.generic,
      );
      _markAllIssue = issue;
      return const NotificationsActionResult.failure(issue);
    } finally {
      _isMarkingAll = false;
      _notify();
    }
  }

  void _applyMarkAllRead(DateTime readAt) {
    for (final NotificationFilter filter in NotificationFilter.values) {
      final _FilterPageState page = _pages[filter]!;
      if (filter == NotificationFilter.unread) {
        page
          ..items = <Notification>[]
          ..nextCursor = null
          ..hasLoaded = true
          ..loadIssue = null
          ..loadMoreIssue = null;
        continue;
      }
      page.items = page.items
          .map(
            (Notification item) =>
                item.readAt == null ? _withReadAt(item, readAt) : item,
          )
          .toList(growable: false);
    }
    _unreadCount = 0;
  }

  Notification _withReadAt(Notification item, DateTime readAt) {
    return Notification(
      id: item.id,
      accountId: item.accountId,
      kind: item.kind,
      summary: item.summary,
      createdAt: item.createdAt,
      actingPersonalAgentId: item.actingPersonalAgentId,
      friendshipId: item.friendshipId,
      friendThreadId: item.friendThreadId,
      approvalRequestId: item.approvalRequestId,
      connectedActionId: item.connectedActionId,
      safetyReportId: item.safetyReportId,
      readAt: readAt,
    );
  }

  // ---------------------------------------------------------------------------
  // Push notification setup and device revocation
  // ---------------------------------------------------------------------------

  /// Reads the current device push permission without prompting.
  Future<void> refreshPushPermission() async {
    if (_disposed) {
      return;
    }
    _isCheckingPermission = true;
    if (_pushIssue?.retryAction == PushSetupRetryAction.checkPermission) {
      _pushIssue = null;
    }
    _notify();
    try {
      final PushPermissionStatus permission = await pushGateway
          .getPermissionStatus();
      if (_disposed) {
        return;
      }
      _pushPermission = permission;
      _pushPermissionLoaded = true;
      if (_pushIssue?.retryAction == PushSetupRetryAction.checkPermission) {
        _pushIssue = null;
      }
    } on PushGatewayException {
      if (_disposed) {
        return;
      }
      _pushIssue = const PushSetupIssue(
        PushSetupIssueKind.permissionUnavailable,
        retryAction: PushSetupRetryAction.checkPermission,
      );
    } catch (_) {
      if (_disposed) {
        return;
      }
      _pushIssue = const PushSetupIssue(
        PushSetupIssueKind.permissionUnavailable,
        retryAction: PushSetupRetryAction.checkPermission,
      );
    } finally {
      _isCheckingPermission = false;
      _notify();
    }
  }

  /// Requests push permission, retrieves the provider token, and registers the
  /// device through `C-052`. Denied permission leaves no active registration
  /// and keeps the in-app list complete.
  Future<NotificationsActionResult> enablePush() async {
    if (_disposed) {
      return const NotificationsActionResult.failure(
        NotificationsIssue(NotificationsIssueKind.generic),
      );
    }
    if (isSubmitting) {
      return const NotificationsActionResult.failure(
        NotificationsIssue(NotificationsIssueKind.busy),
      );
    }
    final OfflineWriteDecision decision = deviceRegistrationDecision;
    if (!decision.isAllowed) {
      return NotificationsActionResult.failure(_issueForDecision(decision));
    }
    _isEnablingPush = true;
    _pushIssue = null;
    _notify();
    try {
      final PushRegistrationResult result = await _pushCoordinator
          .enableNotifications(platform: _resolvePlatform());
      if (_disposed) {
        return const NotificationsActionResult.failure(
          NotificationsIssue(NotificationsIssueKind.generic),
        );
      }
      _pushPermission = result.permission;
      _pushPermissionLoaded = true;
      if (!result.permission.isAuthorized) {
        _registration = null;
        _pushIssue = null;
        return const NotificationsActionResult.success();
      }
      final DeviceRegistrationView? registration = result.registration;
      if (registration == null) {
        _registration = null;
        _pushIssue = const PushSetupIssue(
          PushSetupIssueKind.tokenUnavailable,
          retryAction: PushSetupRetryAction.enable,
        );
        return const NotificationsActionResult.failure(
          NotificationsIssue(NotificationsIssueKind.generic),
        );
      }
      if (registration.status != DeviceRegistrationStatus.active) {
        _registration = null;
        _pushIssue = const PushSetupIssue(
          PushSetupIssueKind.registrationFailed,
          retryAction: PushSetupRetryAction.enable,
        );
        return const NotificationsActionResult.failure(
          NotificationsIssue(NotificationsIssueKind.generic),
        );
      }
      _registration = registration;
      _pushIssue = null;
      return const NotificationsActionResult.success();
    } on PushGatewayException catch (error) {
      if (_disposed) {
        return const NotificationsActionResult.failure(
          NotificationsIssue(NotificationsIssueKind.generic),
        );
      }
      if (error.code == PushGatewayErrorCode.permissionDenied) {
        _pushPermission = PushPermissionStatus.denied;
        _pushPermissionLoaded = true;
        _registration = null;
        _pushIssue = null;
        return const NotificationsActionResult.success();
      }
      _registration = null;
      _pushIssue = PushSetupIssue(switch (error.code) {
        PushGatewayErrorCode.tokenUnavailable =>
          PushSetupIssueKind.tokenUnavailable,
        PushGatewayErrorCode.permissionDenied =>
          PushSetupIssueKind.permissionUnavailable,
        PushGatewayErrorCode.unavailable => PushSetupIssueKind.unavailable,
        PushGatewayErrorCode.unknown => PushSetupIssueKind.unavailable,
      }, retryAction: PushSetupRetryAction.enable);
      return const NotificationsActionResult.failure(
        NotificationsIssue(NotificationsIssueKind.generic),
      );
    } on CoreApiException catch (_) {
      if (_disposed) {
        return const NotificationsActionResult.failure(
          NotificationsIssue(NotificationsIssueKind.generic),
        );
      }
      _registration = null;
      _pushIssue = const PushSetupIssue(
        PushSetupIssueKind.registrationFailed,
        retryAction: PushSetupRetryAction.enable,
      );
      return const NotificationsActionResult.failure(
        NotificationsIssue(NotificationsIssueKind.generic),
      );
    } on CoreTransportException {
      if (_disposed) {
        return const NotificationsActionResult.failure(
          NotificationsIssue(NotificationsIssueKind.generic),
        );
      }
      _registration = null;
      _pushIssue = const PushSetupIssue(
        PushSetupIssueKind.registrationFailed,
        retryAction: PushSetupRetryAction.enable,
      );
      return const NotificationsActionResult.failure(
        NotificationsIssue(NotificationsIssueKind.generic),
      );
    } on CoreProtocolException {
      if (_disposed) {
        return const NotificationsActionResult.failure(
          NotificationsIssue(NotificationsIssueKind.generic),
        );
      }
      _registration = null;
      _pushIssue = const PushSetupIssue(
        PushSetupIssueKind.registrationFailed,
        retryAction: PushSetupRetryAction.enable,
      );
      return const NotificationsActionResult.failure(
        NotificationsIssue(NotificationsIssueKind.generic),
      );
    } catch (_) {
      if (_disposed) {
        return const NotificationsActionResult.failure(
          NotificationsIssue(NotificationsIssueKind.generic),
        );
      }
      _registration = null;
      _pushIssue = const PushSetupIssue(
        PushSetupIssueKind.registrationFailed,
        retryAction: PushSetupRetryAction.enable,
      );
      return const NotificationsActionResult.failure(
        NotificationsIssue(NotificationsIssueKind.generic),
      );
    } finally {
      _isEnablingPush = false;
      _notify();
    }
  }

  /// Revokes this device's push registration through `C-053` and deletes the
  /// provider token so no further push is delivered to this device.
  Future<NotificationsActionResult> disablePush() async {
    if (_disposed) {
      return const NotificationsActionResult.failure(
        NotificationsIssue(NotificationsIssueKind.generic),
      );
    }
    if (isSubmitting) {
      return const NotificationsActionResult.failure(
        NotificationsIssue(NotificationsIssueKind.busy),
      );
    }
    final OfflineWriteDecision decision = deviceRegistrationDecision;
    if (!decision.isAllowed) {
      return NotificationsActionResult.failure(_issueForDecision(decision));
    }
    final DeviceRegistrationView? registration = _registration;
    if (registration == null) {
      return const NotificationsActionResult.success();
    }
    _isRevokingPush = true;
    _pushIssue = null;
    _notify();
    try {
      await _pushCoordinator.disableNotifications(registration.id);
      if (_disposed) {
        return const NotificationsActionResult.failure(
          NotificationsIssue(NotificationsIssueKind.generic),
        );
      }
      _registration = null;
      _pushIssue = null;
      return const NotificationsActionResult.success();
    } on CoreApiException catch (error) {
      if (_disposed) {
        return const NotificationsActionResult.failure(
          NotificationsIssue(NotificationsIssueKind.generic),
        );
      }
      if (error.isNotFound) {
        // The registration is already gone; drop the local provider token too.
        try {
          await pushGateway.deleteToken();
        } catch (_) {
          // The server already holds no registration for this device.
        }
        _registration = null;
        _pushIssue = null;
        return const NotificationsActionResult.success();
      }
      _pushIssue = const PushSetupIssue(
        PushSetupIssueKind.revocationFailed,
        retryAction: PushSetupRetryAction.revoke,
      );
      return const NotificationsActionResult.failure(
        NotificationsIssue(NotificationsIssueKind.generic),
      );
    } on PushGatewayException {
      if (_disposed) {
        return const NotificationsActionResult.failure(
          NotificationsIssue(NotificationsIssueKind.generic),
        );
      }
      _pushIssue = const PushSetupIssue(
        PushSetupIssueKind.revocationFailed,
        retryAction: PushSetupRetryAction.revoke,
      );
      return const NotificationsActionResult.failure(
        NotificationsIssue(NotificationsIssueKind.generic),
      );
    } catch (_) {
      if (_disposed) {
        return const NotificationsActionResult.failure(
          NotificationsIssue(NotificationsIssueKind.generic),
        );
      }
      _pushIssue = const PushSetupIssue(
        PushSetupIssueKind.revocationFailed,
        retryAction: PushSetupRetryAction.revoke,
      );
      return const NotificationsActionResult.failure(
        NotificationsIssue(NotificationsIssueKind.generic),
      );
    } finally {
      _isRevokingPush = false;
      _notify();
    }
  }

  /// Opens the platform notification settings for a denied push permission.
  Future<NotificationsActionResult> openPushSettings() async {
    if (_disposed) {
      return const NotificationsActionResult.failure(
        NotificationsIssue(NotificationsIssueKind.generic),
      );
    }
    try {
      final NotificationSettingsResult result = await settingsGateway
          .openNotificationSettings();
      if (_disposed) {
        return const NotificationsActionResult.failure(
          NotificationsIssue(NotificationsIssueKind.generic),
        );
      }
      if (result == NotificationSettingsResult.opened) {
        if (_pushIssue?.kind == PushSetupIssueKind.settingsUnavailable) {
          _pushIssue = null;
          _notify();
        }
        return const NotificationsActionResult.success();
      }
      _pushIssue = const PushSetupIssue(
        PushSetupIssueKind.settingsUnavailable,
        retryAction: PushSetupRetryAction.openSettings,
      );
      _notify();
      return const NotificationsActionResult.failure(
        NotificationsIssue(NotificationsIssueKind.generic),
      );
    } catch (_) {
      if (_disposed) {
        return const NotificationsActionResult.failure(
          NotificationsIssue(NotificationsIssueKind.generic),
        );
      }
      _pushIssue = const PushSetupIssue(
        PushSetupIssueKind.settingsUnavailable,
        retryAction: PushSetupRetryAction.openSettings,
      );
      _notify();
      return const NotificationsActionResult.failure(
        NotificationsIssue(NotificationsIssueKind.generic),
      );
    }
  }

  /// Retries the failed push setup action.
  Future<NotificationsActionResult> retryPushIssue() async {
    final PushSetupIssue? issue = _pushIssue;
    if (issue == null) {
      return const NotificationsActionResult.success();
    }
    switch (issue.retryAction) {
      case PushSetupRetryAction.checkPermission:
        await refreshPushPermission();
        return const NotificationsActionResult.success();
      case PushSetupRetryAction.enable:
        return enablePush();
      case PushSetupRetryAction.revoke:
        return disablePush();
      case PushSetupRetryAction.openSettings:
        return openPushSettings();
    }
  }

  void dismissPushIssue() {
    if (_pushIssue == null) {
      return;
    }
    _pushIssue = null;
    _notify();
  }

  Platform _resolvePlatform() {
    final Platform? explicit = devicePlatform;
    if (explicit != null) {
      return explicit;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
        return Platform.ios;
      case TargetPlatform.android:
      case TargetPlatform.fuchsia:
      case TargetPlatform.linux:
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
        return Platform.android;
    }
  }

  // ---------------------------------------------------------------------------
  // Shared helpers
  // ---------------------------------------------------------------------------

  NotificationsIssue _issueForCore(CoreApiException error) {
    if (error.isUnauthorized || error.sessionEnded) {
      return const NotificationsIssue(NotificationsIssueKind.unauthorized);
    }
    if (error.isForbidden) {
      return const NotificationsIssue(NotificationsIssueKind.permissionDenied);
    }
    if (error.isThrottled) {
      return NotificationsIssue(
        NotificationsIssueKind.throttled,
        retryAfterSeconds: error.retryAfterSeconds,
      );
    }
    if (error.isNotFound) {
      return const NotificationsIssue(NotificationsIssueKind.notFound);
    }
    if (error.isServerError || error.isRetryable) {
      return const NotificationsIssue(
        NotificationsIssueKind.serviceUnavailable,
      );
    }
    return const NotificationsIssue(NotificationsIssueKind.generic);
  }

  NotificationsIssue _issueForDecision(OfflineWriteDecision decision) {
    return switch (decision.blockReason) {
      OfflineBlockReason.offline => const NotificationsIssue(
        NotificationsIssueKind.offline,
      ),
      OfflineBlockReason.awaitingReconciliation => const NotificationsIssue(
        NotificationsIssueKind.awaitingRefresh,
      ),
      OfflineBlockReason.reconciliationFailed => const NotificationsIssue(
        NotificationsIssueKind.reconciliationFailed,
      ),
      null => const NotificationsIssue(NotificationsIssueKind.generic),
    };
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _connectivitySubscription?.cancel();
    _connectivitySubscription = null;
    super.dispose();
  }
}
