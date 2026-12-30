/// State controller for Screen 16 `/safety`
/// (`docs/Envoy/screens/16-safety-help.md`; `FEAT-011`;
/// `C-011`, `C-022`, `C-054`;
/// `docs/Envoy/user-flow/06-manage-account-and-safety.md` Flow 6 and
/// `docs/Envoy/user-flow/05-review-activity-notifications.md` Flow 5).
///
/// Reads the owner account locale (`C-011`), blocked accounts (`C-019`
/// `view=blocked`), and report history (`C-054`), clears a block through
/// `C-022`, and opens the device mail composer or copies the support address
/// through the platform boundary. Server-owned writes wait for the Core
/// Service response and never confirm optimistically; offline keeps cached
/// lists readable, disables unblock, and keeps crisis resources and Contact
/// support available.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../core/contracts/contracts.dart';
import '../../core/network/network.dart';
import '../../core/offline/offline.dart';
import '../../core/platform/platform.dart';
import 'safety_crisis_resources.dart';

/// Structured failure categories rendered with feature-local copy.
enum SafetyIssueKind {
  offline,
  awaitingRefresh,
  reconciliationFailed,
  network,
  serviceUnavailable,
  unexpectedResponse,
  unauthorized,
  permissionDenied,
  notFound,
  conflict,
  throttled,
  busy,
  clipboardUnavailable,
  generic,
}

/// One failure surfaced inline on the Safety & Help screen.
@immutable
class SafetyIssue {
  const SafetyIssue(this.kind, {this.retryAfterSeconds});

  final SafetyIssueKind kind;
  final int? retryAfterSeconds;
}

/// Result of one server-owned Safety action.
@immutable
class SafetyActionResult {
  const SafetyActionResult.success() : isSuccess = true, issue = null;

  const SafetyActionResult.failure(this.issue) : isSuccess = false;

  final bool isSuccess;
  final SafetyIssue? issue;
}

/// Success feedback queued for presentation after the server confirms it.
enum SafetyFeedbackKind { unblocked }

/// One queued success feedback item naming the affected owner.
@immutable
class SafetyFeedback {
  const SafetyFeedback(this.kind, {required this.name});

  final SafetyFeedbackKind kind;
  final String name;
}

/// Outcome of the Contact support action (`MailComposerGateway`, `C-011`).
enum ContactSupportOutcome { mailComposerOpened, addressCopied, failed }

/// Drives every Screen 16 state without navigation.
class SafetyController extends ChangeNotifier {
  SafetyController({
    required this.coreClient,
    MailComposerGateway? mailComposerGateway,
    ConnectivityMonitor? connectivityMonitor,
    this.offlineCache,
    Future<void> Function(String address)? copyToClipboard,
  }) : mailComposerGateway =
           mailComposerGateway ?? MethodChannelMailComposerGateway(),
       _copyToClipboard = copyToClipboard ?? _writeClipboard,
       _connection = connectivityMonitor?.current ?? ConnectionStatus.online,
       _reconciliationState =
           (connectivityMonitor?.current ?? ConnectionStatus.online) ==
               ConnectionStatus.offline
           ? OfflineReconciliationState.offline
           : OfflineReconciliationState.reconciling {
    _connectivitySubscription = connectivityMonitor?.changes.listen(
      _onConnectivityChanged,
    );
  }

  static const String _cacheKey = 'safety.help.v1';

  final CoreServiceClient coreClient;
  final MailComposerGateway mailComposerGateway;
  final OfflineCache? offlineCache;
  final Future<void> Function(String address) _copyToClipboard;
  final OfflinePolicy _offlinePolicy = const OfflinePolicy();

  StreamSubscription<ConnectionStatus>? _connectivitySubscription;
  bool _disposed = false;
  ConnectionStatus _connection;
  OfflineReconciliationState _reconciliationState;
  Future<void>? _initializeFuture;

  String? _accountLocale;
  List<FriendshipView> _blockedAccounts = <FriendshipView>[];
  List<SafetyReport> _reports = <SafetyReport>[];
  bool _hasLoaded = false;
  bool _isLoading = false;
  SafetyIssue? _activityIssue;

  String? _busyFriendshipId;
  SafetyIssue? _unblockIssue;
  String? _unblockErrorFriendshipId;
  String? _unblockErrorName;
  final List<SafetyFeedback> _feedbackQueue = <SafetyFeedback>[];

  bool _isContactingSupport = false;
  bool _handlerUnavailable = false;
  SafetyIssue? _contactSupportIssue;

  // ---------------------------------------------------------------------------
  // Read-only state for the screen
  // ---------------------------------------------------------------------------

  bool get isOffline => _connection == ConnectionStatus.offline;
  bool get hasLoaded => _hasLoaded;
  bool get isLoading => _isLoading;
  bool get isInitialLoading =>
      !_hasLoaded && _isLoading && _activityIssue == null && !isOffline;
  bool get isRefreshing => _hasLoaded && _isLoading;
  SafetyIssue? get activityIssue => _activityIssue;
  bool get requiresReauth =>
      _activityIssue?.kind == SafetyIssueKind.unauthorized;

  String? get accountLocale => _accountLocale;

  /// True when the account locale does not match a supported crisis region;
  /// the screen then shows default United States and European Union resources.
  bool get crisisUnavailable => !isCrisisLocaleSupported(_accountLocale);

  /// Region-appropriate crisis resources, defaulting to both regions.
  List<CrisisResource> get crisisResources =>
      crisisResourcesForLocale(_accountLocale);

  List<FriendshipView> get blockedAccounts =>
      List<FriendshipView>.unmodifiable(_blockedAccounts);

  List<SafetyReport> get reports => List<SafetyReport>.unmodifiable(_reports);

  String? get busyFriendshipId => _busyFriendshipId;
  bool isUnblocking(String friendshipId) => _busyFriendshipId == friendshipId;

  SafetyIssue? get unblockIssue => _unblockIssue;
  String? get unblockErrorFriendshipId => _unblockErrorFriendshipId;
  String? get unblockErrorName => _unblockErrorName;

  bool get isContactingSupport => _isContactingSupport;

  /// True after the support address was copied because no mail handler exists.
  bool get handlerUnavailable => _handlerUnavailable;
  SafetyIssue? get contactSupportIssue => _contactSupportIssue;

  /// The acting owner's account id when the session carries it.
  String? get actingAccountId =>
      coreClient.sessionManager.session?.accountSession?.accountId;

  /// Whether the acting owner recorded the block on [view].
  bool blockedByActingOwner(FriendshipView view) {
    final String? blockedBy = view.friendship.blockedByAccountId;
    if (blockedBy == null) {
      return false;
    }
    if (blockedBy == view.otherAccount.id) {
      return false;
    }
    final String? id = actingAccountId;
    if (id != null) {
      return blockedBy == id;
    }
    return true;
  }

  /// Current offline policy decision for one action kind.
  OfflineWriteDecision writeDecision(OfflineActionKind kind) {
    return _offlinePolicy.check(
      kind: kind,
      connection: _connection,
      reconciliation: _reconciliationState,
    );
  }

  bool get canRetryActivity => !_disposed && !_isLoading && !isOffline;

  bool canUnblock(FriendshipView view) {
    return !_disposed &&
        blockedByActingOwner(view) &&
        _busyFriendshipId == null &&
        writeDecision(OfflineActionKind.safetyMutation).isAllowed;
  }

  bool get canRetryUnblock {
    return !_disposed &&
        _unblockIssue != null &&
        _unblockErrorFriendshipId != null &&
        _busyFriendshipId == null &&
        writeDecision(OfflineActionKind.safetyMutation).isAllowed;
  }

  /// Whether Contact support may be opened right now; it is a local action and
  /// stays available offline.
  bool get canContactSupport => !_disposed && !_isContactingSupport;

  /// Consumes one queued feedback item, or null when none is pending.
  SafetyFeedback? takeFeedback() {
    if (_feedbackQueue.isEmpty) {
      return null;
    }
    return _feedbackQueue.removeAt(0);
  }

  // ---------------------------------------------------------------------------
  // Loading, offline cache, reconnect reconciliation
  // ---------------------------------------------------------------------------

  /// Loads account locale, blocked accounts, and reports once.
  Future<void> initialize() {
    return _initializeFuture ??= _load(initial: true);
  }

  /// Reloads from the Core Service (inline retry or reconnect reconciliation).
  Future<void> refresh() {
    if (_disposed || _isLoading) {
      return Future<void>.value();
    }
    return _load(initial: false);
  }

  Future<void> _load({required bool initial}) async {
    if (_disposed) {
      return;
    }
    _isLoading = true;
    if (initial) {
      _activityIssue = null;
    }
    _notify();
    if (_connection == ConnectionStatus.offline) {
      _reconciliationState = OfflineReconciliationState.offline;
      await _loadCache();
      _isLoading = false;
      _notify();
      return;
    }
    _reconciliationState = OfflineReconciliationState.reconciling;
    _notify();
    try {
      final Future<({AccountView? value, SafetyIssue? issue})> accountFuture =
          _capture<AccountView>(coreClient.getAccount);
      final Future<({List<FriendshipView>? value, SafetyIssue? issue})>
      blockedFuture = _capture<List<FriendshipView>>(
        () => coreClient.listFriendships(view: FriendshipViewFilter.blocked),
      );
      final Future<({List<SafetyReport>? value, SafetyIssue? issue})>
      reportsFuture = _capture<List<SafetyReport>>(
        coreClient.listSafetyReports,
      );
      final accountResult = await accountFuture;
      final blockedResult = await blockedFuture;
      final reportsResult = await reportsFuture;
      if (_disposed) {
        return;
      }
      if (accountResult.value != null) {
        _accountLocale = accountResult.value!.locale;
      }
      if (blockedResult.value != null) {
        _blockedAccounts = List<FriendshipView>.of(blockedResult.value!);
      }
      if (reportsResult.value != null) {
        _reports = List<SafetyReport>.of(reportsResult.value!);
      }
      _activityIssue = blockedResult.issue ?? reportsResult.issue;
      if (_activityIssue == null) {
        _hasLoaded = true;
        _reconciliationState = OfflineReconciliationState.ready;
        await _saveCache();
      } else {
        _reconciliationState = OfflineReconciliationState.failed;
      }
      _notify();
    } finally {
      _isLoading = false;
      _notify();
    }
  }

  Future<({T? value, SafetyIssue? issue})> _capture<T>(
    Future<T> Function() request,
  ) async {
    try {
      return (value: await request(), issue: null);
    } on CoreApiException catch (error) {
      return (value: null, issue: _issueForCore(error));
    } on CoreTransportException {
      return (value: null, issue: const SafetyIssue(SafetyIssueKind.network));
    } on CoreProtocolException {
      return (
        value: null,
        issue: const SafetyIssue(SafetyIssueKind.unexpectedResponse),
      );
    } catch (_) {
      return (value: null, issue: const SafetyIssue(SafetyIssueKind.generic));
    }
  }

  Future<void> _loadCache() async {
    final OfflineCache? cache = offlineCache;
    if (cache == null) {
      _hasLoaded = false;
      return;
    }
    final OfflineCacheEntry? entry = await cache.readReadView(_cacheKey);
    if (entry == null) {
      _hasLoaded = false;
      return;
    }
    final Object? rawLocale = entry.payload['locale'];
    final Object? rawBlocked = entry.payload['blockedAccounts'];
    final Object? rawReports = entry.payload['reports'];
    if (rawBlocked is! List || rawReports is! List) {
      _hasLoaded = false;
      return;
    }
    try {
      final List<FriendshipView> blocked = <FriendshipView>[
        for (final Object? item in rawBlocked)
          FriendshipView.fromJson(item, contractId: 'C-019'),
      ];
      final List<SafetyReport> reports = <SafetyReport>[
        for (final Object? item in rawReports)
          SafetyReport.fromJson(item, contractId: 'C-054'),
      ];
      if (rawLocale is String && rawLocale.isNotEmpty) {
        _accountLocale = rawLocale;
      }
      _blockedAccounts = blocked;
      _reports = reports;
      _hasLoaded = true;
      _activityIssue = null;
    } on ContractValidationException {
      _hasLoaded = false;
    }
  }

  Future<void> _saveCache() async {
    final OfflineCache? cache = offlineCache;
    if (cache == null) {
      return;
    }
    try {
      await cache.saveReadView(
        key: _cacheKey,
        payload: <String, Object?>{
          if (_accountLocale != null) 'locale': _accountLocale,
          'blockedAccounts': _blockedAccounts
              .map((FriendshipView view) => view.toJson())
              .toList(growable: false),
          'reports': _reports
              .map((SafetyReport report) => report.toJson())
              .toList(growable: false),
        },
      );
    } catch (_) {
      // The display-only cache is best effort and never blocks a server read.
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
      unawaited(refresh());
    } else {
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // Unblock (C-022)
  // ---------------------------------------------------------------------------

  /// Clears the acting owner's block on one blocked account through `C-022`.
  ///
  /// The account stays in the list until the server confirms; failures keep
  /// the owner blocked and expose an inline retry.
  Future<SafetyActionResult> unblock(String friendshipId) async {
    if (_disposed) {
      return const SafetyActionResult.failure(
        SafetyIssue(SafetyIssueKind.generic),
      );
    }
    if (_busyFriendshipId != null) {
      return const SafetyActionResult.failure(
        SafetyIssue(SafetyIssueKind.busy),
      );
    }
    final FriendshipView? view = _blockedById(friendshipId);
    if (view == null) {
      return const SafetyActionResult.failure(
        SafetyIssue(SafetyIssueKind.notFound),
      );
    }
    if (!blockedByActingOwner(view)) {
      return const SafetyActionResult.failure(
        SafetyIssue(SafetyIssueKind.permissionDenied),
      );
    }
    final OfflineWriteDecision decision = writeDecision(
      OfflineActionKind.safetyMutation,
    );
    if (!decision.isAllowed) {
      return SafetyActionResult.failure(_issueForDecision(decision));
    }
    return _unblockInternal(view);
  }

  /// Retries the last failed unblock once connectivity and server state allow.
  Future<SafetyActionResult> retryUnblock() async {
    final String? id = _unblockErrorFriendshipId;
    if (id == null || _disposed) {
      return const SafetyActionResult.failure(
        SafetyIssue(SafetyIssueKind.generic),
      );
    }
    final FriendshipView? view = _blockedById(id);
    if (view == null) {
      return const SafetyActionResult.failure(
        SafetyIssue(SafetyIssueKind.notFound),
      );
    }
    if (!blockedByActingOwner(view)) {
      return const SafetyActionResult.failure(
        SafetyIssue(SafetyIssueKind.permissionDenied),
      );
    }
    final OfflineWriteDecision decision = writeDecision(
      OfflineActionKind.safetyMutation,
    );
    if (!decision.isAllowed) {
      return SafetyActionResult.failure(_issueForDecision(decision));
    }
    return _unblockInternal(view);
  }

  Future<SafetyActionResult> _unblockInternal(FriendshipView view) async {
    final String friendshipId = view.friendship.id;
    if (_busyFriendshipId != null) {
      return const SafetyActionResult.failure(
        SafetyIssue(SafetyIssueKind.busy),
      );
    }
    final OfflineWriteDecision decision = writeDecision(
      OfflineActionKind.safetyMutation,
    );
    if (!decision.isAllowed) {
      return SafetyActionResult.failure(_issueForDecision(decision));
    }
    _busyFriendshipId = friendshipId;
    _clearUnblockIssue();
    _notify();
    try {
      await coreClient.unblockFriendship(friendshipId);
      if (_disposed) {
        return const SafetyActionResult.failure(
          SafetyIssue(SafetyIssueKind.generic),
        );
      }
      final String name = view.otherAccount.displayName;
      _blockedAccounts.removeWhere(
        (FriendshipView item) => item.friendship.id == friendshipId,
      );
      await _saveCache();
      if (_disposed) {
        return const SafetyActionResult.failure(
          SafetyIssue(SafetyIssueKind.generic),
        );
      }
      _feedbackQueue.add(
        SafetyFeedback(SafetyFeedbackKind.unblocked, name: name),
      );
      _notify();
      return const SafetyActionResult.success();
    } on CoreApiException catch (error) {
      return _failUnblock(view, _issueForCore(error));
    } on CoreTransportException {
      return _failUnblock(view, const SafetyIssue(SafetyIssueKind.network));
    } on CoreProtocolException {
      return _failUnblock(
        view,
        const SafetyIssue(SafetyIssueKind.unexpectedResponse),
      );
    } catch (_) {
      return _failUnblock(view, const SafetyIssue(SafetyIssueKind.generic));
    } finally {
      _busyFriendshipId = null;
      _notify();
    }
  }

  SafetyActionResult _failUnblock(FriendshipView view, SafetyIssue issue) {
    _unblockIssue = issue;
    _unblockErrorFriendshipId = view.friendship.id;
    _unblockErrorName = view.otherAccount.displayName;
    _notify();
    return SafetyActionResult.failure(issue);
  }

  void _clearUnblockIssue() {
    _unblockIssue = null;
    _unblockErrorFriendshipId = null;
    _unblockErrorName = null;
  }

  FriendshipView? _blockedById(String friendshipId) {
    for (final FriendshipView view in _blockedAccounts) {
      if (view.friendship.id == friendshipId) {
        return view;
      }
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Contact support (MailComposerGateway, P1-U2)
  // ---------------------------------------------------------------------------

  /// Opens the device mail composer addressed to `support@envoy.app`.
  ///
  /// When no mail handler exists, copies the address and records the
  /// `handlerUnavailable` feedback state. Local to the device, so it works
  /// while offline.
  Future<ContactSupportOutcome> contactSupport() async {
    if (_disposed || _isContactingSupport) {
      return ContactSupportOutcome.failed;
    }
    _isContactingSupport = true;
    _handlerUnavailable = false;
    _contactSupportIssue = null;
    _notify();
    try {
      MailComposerResult result;
      try {
        result = await mailComposerGateway.openMailComposer(
          address: supportEmailAddress,
        );
      } catch (_) {
        result = MailComposerResult.unavailable;
      }
      if (result == MailComposerResult.opened) {
        _handlerUnavailable = false;
        _contactSupportIssue = null;
        return ContactSupportOutcome.mailComposerOpened;
      }
      try {
        await _copyToClipboard(supportEmailAddress);
        _handlerUnavailable = true;
        _contactSupportIssue = null;
        return ContactSupportOutcome.addressCopied;
      } catch (_) {
        _handlerUnavailable = false;
        _contactSupportIssue = const SafetyIssue(
          SafetyIssueKind.clipboardUnavailable,
        );
        return ContactSupportOutcome.failed;
      }
    } finally {
      _isContactingSupport = false;
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // Shared helpers
  // ---------------------------------------------------------------------------

  SafetyIssue _issueForDecision(OfflineWriteDecision decision) {
    return switch (decision.blockReason) {
      OfflineBlockReason.offline => const SafetyIssue(SafetyIssueKind.offline),
      OfflineBlockReason.awaitingReconciliation => const SafetyIssue(
        SafetyIssueKind.awaitingRefresh,
      ),
      OfflineBlockReason.reconciliationFailed => const SafetyIssue(
        SafetyIssueKind.reconciliationFailed,
      ),
      null => const SafetyIssue(SafetyIssueKind.generic),
    };
  }

  SafetyIssue _issueForCore(CoreApiException error) {
    if (error.isUnauthorized || error.sessionEnded) {
      return const SafetyIssue(SafetyIssueKind.unauthorized);
    }
    if (error.isForbidden) {
      return const SafetyIssue(SafetyIssueKind.permissionDenied);
    }
    if (error.isNotFound) {
      return const SafetyIssue(SafetyIssueKind.notFound);
    }
    if (error.isConflict) {
      return const SafetyIssue(SafetyIssueKind.conflict);
    }
    if (error.isThrottled) {
      return SafetyIssue(
        SafetyIssueKind.throttled,
        retryAfterSeconds: error.retryAfterSeconds,
      );
    }
    if (error.isRetryable) {
      return const SafetyIssue(SafetyIssueKind.serviceUnavailable);
    }
    if (error.isUnprocessable) {
      return const SafetyIssue(SafetyIssueKind.conflict);
    }
    return const SafetyIssue(SafetyIssueKind.generic);
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  static Future<void> _writeClipboard(String address) async {
    await Clipboard.setData(ClipboardData(text: address));
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_connectivitySubscription?.cancel());
    super.dispose();
  }
}
