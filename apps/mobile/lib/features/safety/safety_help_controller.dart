/// State controller for Screen 16 `/safety`
/// (`docs/Envoy/screens/16-safety-help.md`, `docs/Envoy/features/FEAT-011.md`,
/// `docs/Envoy/user-flow.md` Flow 6).
///
/// Reads blocked owners through C-019 (`view=blocked`), report history through
/// C-054, and the owner's locale through C-011 for regional crisis resources.
/// Unblocking writes through C-022 and refreshes the blocked list only after
/// the Core Service confirms the block cleared. Cached reads stay display-only,
/// unblock pauses offline, Contact support stays available offline through the
/// mail composer or copied address, and no write is retried automatically.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/contracts/contracts.dart';
import '../../../core/network/network.dart';
import '../../../core/offline/offline.dart';
import '../../../core/providers.dart';
import '../../../core/state/envoy_notifier.dart';
import 'safety_help_resources.dart';
import 'safety_platform.dart';

/// Per-screen configuration for the Safety & Help controller.
typedef SafetyHelpControllerConfig = ({
  SafetySupportContactOpener? supportContactOpener,
  String supportContactAddress,
});

final safetyHelpControllerConfigProvider =
    Provider<SafetyHelpControllerConfig>((ref) {
      return (
        supportContactOpener: openPlatformMailComposer,
        supportContactAddress: safetySupportAddress,
      );
    });

final safetyHelpControllerProvider =
    NotifierProvider<SafetyHelpController, int>(SafetyHelpController.new);

/// Load state for one independent Screen 16 read region.
enum SafetyHelpListState { idle, loading, ready, error }

/// Opens the support contact destination for [supportAddress].
typedef SafetySupportContactOpener = Future<void> Function(
  String supportAddress,
);

/// Drives every Screen 16 state without navigation or widgets.
class SafetyHelpController extends EnvoyNotifier {
  /// Display-only cache keys owned by Screen 16.
  static const String blockedCacheKey = 'safety.blockedOwners';
  static const String reportsCacheKey = 'safety.reportHistory';
  static const String localeCacheKey = 'safety.accountLocale';

  late final CoreServiceClient coreClient;
  late final OfflineCache? cache;
  late final SafetySupportContactOpener? supportContactOpener;
  late final String supportContactAddress;

  StreamSubscription<ConnectionStatus>? _connectivitySubscription;
  bool _disposed = false;
  bool _initialized = false;
  late bool _isOffline;
  bool _isReconciling = false;

  @override
  int build() {
    final int revision = super.build();
    _disposed = false;
    _initialized = false;
    final SafetyHelpControllerConfig config = ref.watch(
      safetyHelpControllerConfigProvider,
    );
    coreClient = ref.watch(coreServiceClientProvider);
    cache = ref.watch(offlineCacheProvider);
    supportContactOpener = config.supportContactOpener;
    supportContactAddress = config.supportContactAddress;
    final ConnectivityMonitor connectivity = ref.watch(
      connectivityMonitorProvider,
    );
    _isOffline = connectivity.current == ConnectionStatus.offline;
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

  Future<void>? _blockedInFlight;
  Future<void>? _reportsInFlight;
  Future<void>? _localeInFlight;

  SafetyHelpListState _blockedState = SafetyHelpListState.idle;
  SafetyHelpListState _reportsState = SafetyHelpListState.idle;
  List<FriendshipView> _blockedOwners = const <FriendshipView>[];
  List<SafetyReport> _reports = const <SafetyReport>[];
  bool _blockedLoaded = false;
  bool _reportsLoaded = false;
  String? _blockedError;
  String? _reportsError;

  String? _unblockingFriendshipId;
  final Map<String, String> _unblockErrors = <String, String>{};
  bool _isContactingSupport = false;

  String? _accountLocale;
  bool _isLoadingLocale = false;

  String? _pendingFeedback;

  bool get isOffline => _isOffline;
  bool get isReconciling => _isReconciling;
  bool get isEmptySafetyData =>
      _blockedLoaded &&
      _reportsLoaded &&
      _blockedOwners.isEmpty &&
      _reports.isEmpty;

  SafetyHelpListState get blockedState => _blockedState;
  SafetyHelpListState get reportsState => _reportsState;
  bool get hasBlockedData => _blockedLoaded;
  bool get hasReportData => _reportsLoaded;
  List<FriendshipView> get blockedOwners => _blockedOwners;
  List<SafetyReport> get reports => _reports;
  String? get blockedError => _blockedError;
  String? get reportsError => _reportsError;

  String? get unblockingFriendshipId => _unblockingFriendshipId;
  bool get isUnblocking => _unblockingFriendshipId != null;
  String? unblockErrorFor(String friendshipId) => _unblockErrors[friendshipId];

  bool get isContactingSupport => _isContactingSupport;
  bool get isLoadingLocale => _isLoadingLocale;
  bool get isResolvingLocale => _isLoadingLocale && _accountLocale == null;
  SafetyCrisisResources get crisisResources =>
      resolveSafetyCrisisResources(_accountLocale);

  bool get canRetryBlocked =>
      !_isOffline && _blockedState != SafetyHelpListState.loading;
  bool get canRetryReports =>
      !_isOffline && _reportsState != SafetyHelpListState.loading;
  bool get canUnblockOwner =>
      !_isOffline &&
      !_isReconciling &&
      _blockedState == SafetyHelpListState.ready &&
      _unblockingFriendshipId == null;
  bool get canContactSupport => !_isContactingSupport;

  /// Loads blocked owners, report history, and the account locale once for
  /// this screen visit. Offline starts read from the display-only cache.
  Future<void> initialize() async {
    if (_initialized) {
      return;
    }
    _initialized = true;
    await Future.wait<void>(<Future<void>>[
      loadBlockedOwners(),
      loadReportHistory(),
      loadAccountLocale(),
    ]);
  }

  /// Returns queued action feedback once for the screen to show as a snackbar.
  String? takeFeedback() {
    final String? message = _pendingFeedback;
    _pendingFeedback = null;
    return message;
  }

  /// Reads blocked owners through C-019 `GET /friendships?view=blocked`.
  Future<void> loadBlockedOwners() {
    final Future<void>? existing = _blockedInFlight;
    if (existing != null) {
      return existing;
    }
    late final Future<void> future;
    future = _performLoadBlockedOwners().whenComplete(() {
      if (identical(_blockedInFlight, future)) {
        _blockedInFlight = null;
      }
    });
    _blockedInFlight = future;
    return future;
  }

  Future<void> _performLoadBlockedOwners() async {
    if (_isOffline) {
      await _loadBlockedOwnersFromCache();
      return;
    }
    _blockedState = SafetyHelpListState.loading;
    _blockedError = null;
    _notify();
    try {
      final List<FriendshipView> response = await coreClient.listFriendships(
        view: FriendshipViewFilter.blocked,
      );
      if (_disposed) {
        return;
      }
      _blockedOwners = List<FriendshipView>.unmodifiable(
        response.where(
          (FriendshipView item) =>
              item.friendship.status == FriendshipStatus.blocked,
        ),
      );
      _blockedLoaded = true;
      _blockedState = SafetyHelpListState.ready;
      _blockedError = null;
      await _saveBlockedOwnersCache();
    } on CoreApiException catch (error) {
      if (_disposed) {
        return;
      }
      _blockedState = SafetyHelpListState.error;
      _blockedError = _loadMessage(
        error,
        fallback: "We couldn't load your blocked accounts. Try again.",
        unauthorized:
            'Your session ended. Sign in again to view blocked accounts.',
        forbidden:
            "You don't have permission to view blocked accounts right now.",
      );
      _queueFeedback(_blockedError!);
    } on CoreTransportException {
      if (_disposed) {
        return;
      }
      _blockedState = SafetyHelpListState.error;
      _blockedError = _connectionMessage;
      _queueFeedback(_connectionMessage);
    } on CoreProtocolException {
      if (_disposed) {
        return;
      }
      _blockedState = SafetyHelpListState.error;
      _blockedError = _unexpectedResponseMessage;
      _queueFeedback(_unexpectedResponseMessage);
    } catch (_) {
      if (_disposed) {
        return;
      }
      _blockedState = SafetyHelpListState.error;
      _blockedError = "We couldn't load your blocked accounts. Try again.";
      _queueFeedback(_blockedError!);
    } finally {
      if (!_disposed) {
        _notify();
      }
    }
  }

  /// Reads report history through C-054 `GET /safety-reports`.
  Future<void> loadReportHistory() {
    final Future<void>? existing = _reportsInFlight;
    if (existing != null) {
      return existing;
    }
    late final Future<void> future;
    future = _performLoadReportHistory().whenComplete(() {
      if (identical(_reportsInFlight, future)) {
        _reportsInFlight = null;
      }
    });
    _reportsInFlight = future;
    return future;
  }

  Future<void> _performLoadReportHistory() async {
    if (_isOffline) {
      await _loadReportsFromCache();
      return;
    }
    _reportsState = SafetyHelpListState.loading;
    _reportsError = null;
    _notify();
    try {
      final List<SafetyReport> response = await coreClient.listSafetyReports();
      if (_disposed) {
        return;
      }
      _reports = List<SafetyReport>.unmodifiable(response);
      _reportsLoaded = true;
      _reportsState = SafetyHelpListState.ready;
      _reportsError = null;
      await _saveReportsCache();
    } on CoreApiException catch (error) {
      if (_disposed) {
        return;
      }
      _reportsState = SafetyHelpListState.error;
      _reportsError = _loadMessage(
        error,
        fallback: "We couldn't load your report history. Try again.",
        unauthorized: 'Your session ended. Sign in again to view your reports.',
        forbidden:
            "You don't have permission to view report history right now.",
      );
      _queueFeedback(_reportsError!);
    } on CoreTransportException {
      if (_disposed) {
        return;
      }
      _reportsState = SafetyHelpListState.error;
      _reportsError = _connectionMessage;
      _queueFeedback(_connectionMessage);
    } on CoreProtocolException {
      if (_disposed) {
        return;
      }
      _reportsState = SafetyHelpListState.error;
      _reportsError = _unexpectedResponseMessage;
      _queueFeedback(_unexpectedResponseMessage);
    } catch (_) {
      if (_disposed) {
        return;
      }
      _reportsState = SafetyHelpListState.error;
      _reportsError = "We couldn't load your report history. Try again.";
      _queueFeedback(_reportsError!);
    } finally {
      if (!_disposed) {
        _notify();
      }
    }
  }

  /// Reads the account locale through C-011 for regional crisis resources.
  /// A failure falls back to the default regions without blocking the screen.
  Future<void> loadAccountLocale() {
    final Future<void>? existing = _localeInFlight;
    if (existing != null) {
      return existing;
    }
    late final Future<void> future;
    future = _performLoadAccountLocale().whenComplete(() {
      if (identical(_localeInFlight, future)) {
        _localeInFlight = null;
      }
    });
    _localeInFlight = future;
    return future;
  }

  Future<void> _performLoadAccountLocale() async {
    if (_isOffline) {
      await _loadLocaleFromCache();
      return;
    }
    _isLoadingLocale = true;
    _notify();
    try {
      final AccountView account = await coreClient.getAccount();
      if (_disposed) {
        return;
      }
      _accountLocale = account.locale;
      await _saveLocaleCache(account.locale);
    } catch (_) {
      // Crisis resources stay available: an unresolved locale uses the
      // United States and European Union defaults (FEAT-011).
    } finally {
      _isLoadingLocale = false;
      if (!_disposed) {
        _notify();
      }
    }
  }

  /// Unblocks [friendshipId] through C-022 `DELETE /friendships/{id}/block`.
  ///
  /// The owner stays blocked until the server confirms the change; a failed
  /// save keeps the row and exposes an inline retry.
  Future<void> unblockOwner(String friendshipId) async {
    if (!_blockedLoaded) {
      return;
    }
    final int index = _blockedOwners.indexWhere(
      (FriendshipView item) => item.friendship.id == friendshipId,
    );
    if (index < 0) {
      return;
    }
    final FriendshipView target = _blockedOwners[index];
    if (_isOffline) {
      _queueFeedback(
        "You're offline. Reconnect to unblock ${target.otherAccount.displayName}.",
      );
      _notify();
      return;
    }
    if (!canUnblockOwner) {
      return;
    }
    final String displayName = target.otherAccount.displayName;
    _unblockingFriendshipId = friendshipId;
    _unblockErrors.remove(friendshipId);
    _notify();
    try {
      final FriendshipView updated = await coreClient.unblockFriendship(
        friendshipId,
      );
      if (_disposed) {
        return;
      }
      if (updated.friendship.status == FriendshipStatus.blocked ||
          updated.friendship.blockedByAccountId != null) {
        final String message =
            "Envoy didn't clear $displayName's block. "
            '$displayName is still blocked. Try again.';
        _unblockErrors[friendshipId] = message;
        _queueFeedback(message);
        return;
      }
      _blockedOwners = List<FriendshipView>.unmodifiable(
        _blockedOwners
            .where((FriendshipView item) => item.friendship.id != friendshipId)
            .toList(growable: false),
      );
      _blockedLoaded = true;
      _blockedState = SafetyHelpListState.ready;
      await _saveBlockedOwnersCache();
      _queueFeedback(
        'Unblocked $displayName. Both of you must consent again before '
        'agent contact can resume.',
      );
    } on CoreApiException catch (error) {
      if (_disposed) {
        return;
      }
      final String message = _unblockMessage(error, displayName);
      _unblockErrors[friendshipId] = message;
      _queueFeedback(message);
    } on CoreTransportException {
      if (_disposed) {
        return;
      }
      final String message =
          "Couldn't connect to Envoy. $displayName is still blocked. Try again.";
      _unblockErrors[friendshipId] = message;
      _queueFeedback(message);
    } on CoreProtocolException {
      if (_disposed) {
        return;
      }
      final String message =
          'Envoy returned an unexpected response. $displayName is still '
          'blocked. Try again.';
      _unblockErrors[friendshipId] = message;
      _queueFeedback(message);
    } catch (_) {
      if (_disposed) {
        return;
      }
      final String message =
          "We couldn't unblock $displayName. $displayName is still blocked. "
          'Try again.';
      _unblockErrors[friendshipId] = message;
      _queueFeedback(message);
    } finally {
      _unblockingFriendshipId = null;
      if (!_disposed) {
        _notify();
      }
    }
  }

  /// Contacts support for reports, safety concerns, or account help.
  ///
  /// Works offline: opens the device mail composer when a handler is
  /// available, otherwise copies the static address and states that it was
  /// copied (`docs/Envoy/screens/16-safety-help.md` Contact support
  /// `handlerUnavailable`).
  Future<void> contactSupport() async {
    if (_isContactingSupport) {
      return;
    }
    _isContactingSupport = true;
    _notify();
    try {
      final SafetySupportContactOpener? opener = supportContactOpener;
      if (opener != null) {
        try {
          await opener(supportContactAddress);
          _queueFeedback('Opening support…');
          return;
        } catch (_) {
          // No mail handler is available; fall back to copying the address.
        }
      }
      await Clipboard.setData(ClipboardData(text: supportContactAddress));
      _queueFeedback(
        'Support email copied: $supportContactAddress. Write to us from '
        'your email app.',
      );
    } catch (_) {
      _queueFeedback("We couldn't open support. Try again.");
    } finally {
      _isContactingSupport = false;
      if (!_disposed) {
        _notify();
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Offline cache
  // ---------------------------------------------------------------------------

  Future<void> _loadBlockedOwnersFromCache() async {
    bool loaded = false;
    final OfflineCache? offlineCache = cache;
    if (offlineCache != null) {
      try {
        final OfflineCacheEntry? entry = await offlineCache.readReadView(
          blockedCacheKey,
        );
        if (entry != null) {
          final Object? rawItems = entry.payload['items'];
          if (rawItems is List) {
            final List<FriendshipView> items = <FriendshipView>[
              for (final Object? raw in rawItems)
                FriendshipView.fromJson(raw, contractId: 'C-019'),
            ];
            _blockedOwners = List<FriendshipView>.unmodifiable(
              items.where(
                (FriendshipView item) =>
                    item.friendship.status == FriendshipStatus.blocked,
              ),
            );
            _blockedLoaded = true;
            _blockedState = SafetyHelpListState.ready;
            _blockedError = null;
            loaded = true;
          }
        }
      } catch (_) {
        loaded = false;
      }
    }
    if (!loaded) {
      _blockedOwners = const <FriendshipView>[];
      _blockedLoaded = false;
      _blockedState = SafetyHelpListState.idle;
      _blockedError = null;
    }
    _notify();
  }

  Future<void> _saveBlockedOwnersCache() async {
    final OfflineCache? offlineCache = cache;
    if (offlineCache == null) {
      return;
    }
    try {
      await offlineCache.saveReadView(
        key: blockedCacheKey,
        payload: <String, Object?>{
          'items': <Map<String, Object?>>[
            for (final FriendshipView item in _blockedOwners) item.toJson(),
          ],
        },
      );
    } catch (_) {
      // The offline cache is display-only; cache failure never blocks the list.
    }
  }

  Future<void> _loadReportsFromCache() async {
    bool loaded = false;
    final OfflineCache? offlineCache = cache;
    if (offlineCache != null) {
      try {
        final OfflineCacheEntry? entry = await offlineCache.readReadView(
          reportsCacheKey,
        );
        if (entry != null) {
          final Object? rawItems = entry.payload['items'];
          if (rawItems is List) {
            _reports = List<SafetyReport>.unmodifiable(<SafetyReport>[
              for (final Object? raw in rawItems)
                SafetyReport.fromJson(raw, contractId: 'C-054'),
            ]);
            _reportsLoaded = true;
            _reportsState = SafetyHelpListState.ready;
            _reportsError = null;
            loaded = true;
          }
        }
      } catch (_) {
        loaded = false;
      }
    }
    if (!loaded) {
      _reports = const <SafetyReport>[];
      _reportsLoaded = false;
      _reportsState = SafetyHelpListState.idle;
      _reportsError = null;
    }
    _notify();
  }

  Future<void> _saveReportsCache() async {
    final OfflineCache? offlineCache = cache;
    if (offlineCache == null) {
      return;
    }
    try {
      await offlineCache.saveReadView(
        key: reportsCacheKey,
        payload: <String, Object?>{
          'items': <Map<String, Object?>>[
            for (final SafetyReport report in _reports) report.toJson(),
          ],
        },
      );
    } catch (_) {
      // The offline cache is display-only; cache failure never blocks history.
    }
  }

  Future<void> _loadLocaleFromCache() async {
    final OfflineCache? offlineCache = cache;
    if (offlineCache == null || _accountLocale != null) {
      return;
    }
    try {
      final OfflineCacheEntry? entry = await offlineCache.readReadView(
        localeCacheKey,
      );
      final Object? locale = entry?.payload['locale'];
      if (locale is String && locale.isNotEmpty) {
        _accountLocale = locale;
        if (!_disposed) {
          _notify();
        }
      }
    } catch (_) {
      // Unresolved locale falls back to the default crisis regions.
    }
  }

  Future<void> _saveLocaleCache(String locale) async {
    final OfflineCache? offlineCache = cache;
    if (offlineCache == null) {
      return;
    }
    try {
      await offlineCache.saveReadView(
        key: localeCacheKey,
        payload: <String, Object?>{'locale': locale},
      );
    } catch (_) {
      // Cache failure never blocks crisis resources.
    }
  }

  // ---------------------------------------------------------------------------
  // Connectivity and messages
  // ---------------------------------------------------------------------------

  void _onConnectivityChanged(ConnectionStatus status) {
    if (_disposed) {
      return;
    }
    final bool offline = status == ConnectionStatus.offline;
    if (_isOffline == offline) {
      return;
    }
    _isOffline = offline;
    if (offline) {
      _isReconciling = false;
      if (_initialized) {
        _queueFeedback(
          "You're offline. Saved safety details stay readable; unblocking is "
          'paused.',
        );
      }
      _notify();
      return;
    }
    _isReconciling = true;
    _notify();
    unawaited(_reconcileAfterReconnect());
  }

  Future<void> _reconcileAfterReconnect() async {
    try {
      await Future.wait<void>(<Future<void>>[
        loadBlockedOwners(),
        loadReportHistory(),
        loadAccountLocale(),
      ]);
    } finally {
      if (!_disposed) {
        _isReconciling = false;
        _notify();
      }
    }
  }

  String _loadMessage(
    CoreApiException error, {
    required String fallback,
    required String unauthorized,
    required String forbidden,
  }) {
    if (error.isUnauthorized) {
      return unauthorized;
    }
    if (error.isForbidden) {
      return error.message.isNotEmpty ? error.message : forbidden;
    }
    return _coreMessage(error, fallback: fallback);
  }

  String _unblockMessage(CoreApiException error, String displayName) {
    if (error.isUnauthorized) {
      return 'Your session ended. Sign in again to unblock $displayName.';
    }
    if (error.isForbidden) {
      return error.message.isNotEmpty
          ? error.message
          : "You don't have permission to unblock $displayName.";
    }
    if (error.isConflict) {
      return 'That block is no longer active. Refresh your blocked accounts.';
    }
    if (error.isNotFound) {
      return 'That blocked account is no longer available. Refresh your '
          'blocked accounts.';
    }
    if (error.isThrottled) {
      final int? wait = error.retryAfterSeconds;
      final String waitMessage = wait == null
          ? 'Wait a moment and try again.'
          : 'Try again in $wait seconds.';
      return 'Too many attempts. $waitMessage $displayName is still blocked.';
    }
    if (error.isServerError || error.statusCode == 408) {
      return 'The service is having trouble right now. $displayName is still '
          'blocked. Try again in a moment.';
    }
    if (error.isUnprocessable || error.statusCode == 400) {
      return error.message.isNotEmpty
          ? error.message
          : "We couldn't unblock $displayName. Try again.";
    }
    if (error.message.isNotEmpty) {
      return error.message;
    }
    return "We couldn't unblock $displayName. Try again.";
  }

  String _coreMessage(CoreApiException error, {required String fallback}) {
    if (error.isThrottled) {
      final int? wait = error.retryAfterSeconds;
      return wait == null
          ? 'Too many attempts. Wait a moment and try again.'
          : 'Too many attempts. Try again in $wait seconds.';
    }
    if (error.isUnauthorized) {
      return 'Your session ended. Sign in again to continue.';
    }
    if (error.isForbidden) {
      return error.message.isNotEmpty
          ? error.message
          : "You don't have permission to do that right now.";
    }
    if (error.isUnprocessable || error.statusCode == 400) {
      return error.message.isNotEmpty ? error.message : fallback;
    }
    if (error.isServerError || error.statusCode == 408) {
      return 'The service is having trouble right now. Try again in a moment.';
    }
    if (error.isNotFound) {
      return error.message.isNotEmpty ? error.message : fallback;
    }
    if (error.message.isNotEmpty) {
      return error.message;
    }
    return fallback;
  }

  void _queueFeedback(String message) {
    _pendingFeedback = message;
  }

  void _notify() {
    if (!_disposed) {
      notifyChanged();
    }
  }

  static const String _connectionMessage =
      "Couldn't connect to Envoy. Check your connection and try again.";
  static const String _unexpectedResponseMessage =
      'Envoy returned an unexpected response. Try again.';
}
