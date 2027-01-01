import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/auth/auth.dart';
import '../core/contracts/contracts.dart';
import '../core/network/network.dart';
import '../core/offline/offline.dart';
import '../core/providers.dart';
import '../core/state/envoy_notifier.dart';
import 'app_routes.dart';
import 'app_shell_status.dart';

/// App-level source for session gates, legal re-acceptance status, personal
/// agent status, and navigation shell badge counts (`C-003`, `C-004`,
/// `C-006`, `C-008`, `C-010`, `C-045`, `C-050`).
final appShellControllerProvider = NotifierProvider<AppShellController, int>(
  AppShellController.new,
);

/// Optional shell controller for screens that can run without a shell in
/// isolated widget tests. The running app provides the controller through a
/// nested [ProviderScope].
final activeAppShellControllerProvider = Provider<AppShellController?>(
  (ref) => null,
);

/// Which top-level surface the app gate currently requires.
enum AppGateStage { loading, signIn, authenticated }

/// Decision returned by the auth gate for a requested route.
class AppGateDecision {
  const AppGateDecision._(this.stage, {this.returnToRoute});

  const AppGateDecision.loading() : this._(AppGateStage.loading);

  const AppGateDecision.signIn({String? returnToRoute})
    : this._(AppGateStage.signIn, returnToRoute: returnToRoute);

  const AppGateDecision.authenticated() : this._(AppGateStage.authenticated);

  final AppGateStage stage;

  /// The protected route to reopen after re-authentication, when one was asked
  /// for while signed out (`docs/Envoy/user-flow.md` § Authentication gate).
  final String? returnToRoute;

  bool get isLoading => stage == AppGateStage.loading;
  bool get requiresSignIn => stage == AppGateStage.signIn;
  bool get isAuthenticated => stage == AppGateStage.authenticated;
}

/// Single app-level source for session gates, legal re-acceptance status,
/// personal agent status, and navigation shell badge counts.
///
/// It reads authentication through [AuthGateway] and account and badge state
/// only through [CoreServiceClient] (`C-003`, `C-004`, `C-006`, `C-008`,
/// `C-010`, `C-045`, `C-050`). The pending approval count refreshes from
/// C-045 on shell load, reconnect, and app resume and is also updated by the
/// Approvals feature after decisions; notifications are read from C-050.
class AppShellController extends EnvoyNotifier {
  late final AuthGateway authGateway;
  late final CoreServiceClient _coreClient;
  late final CoreSessionManager _sessionManager;
  late final ConnectivityMonitor? _connectivity;

  StreamSubscription<CoreSessionChange>? _sessionSubscription;
  StreamSubscription<AuthIdentity?>? _identitySubscription;
  StreamSubscription<ConnectionStatus>? _connectivitySubscription;

  Future<void>? _initializeFuture;
  Future<void>? _refreshInFlight;
  int _sessionEpoch = 0;
  bool _initializing = true;
  bool _disposed = false;
  late ConnectionStatus _connection;
  String? _returnToRoute;
  bool _suppressReturnCapture = false;
  String? _statusMessage;
  AppShellLoadStatus _loadStatus = AppShellLoadStatus.idle;
  PersonalAgent? _personalAgent;
  bool? _onboardingCompleted;
  List<LegalAcceptanceStatus> _legalStatuses = const <LegalAcceptanceStatus>[];
  List<LegalAcceptanceStatus> _pendingLegalDocuments =
      const <LegalAcceptanceStatus>[];
  int _pendingApprovalsCount = 0;
  int _unreadNotificationsCount = 0;

  @override
  int build() {
    final int revision = super.build();
    _disposed = false;
    authGateway = ref.watch(authGatewayProvider);
    _coreClient = ref.watch(coreServiceClientProvider);
    _sessionManager = _coreClient.sessionManager;
    _connectivity = ref.watch(connectivityMonitorProvider);
    _connection = _connectivity?.current ?? ConnectionStatus.online;
    _sessionSubscription = _sessionManager.changes.listen(_onSessionChange);
    _identitySubscription = authGateway.identityChanges.listen(
      _onIdentityChange,
    );
    _connectivitySubscription = _connectivity?.changes.listen(
      _onConnectivityChange,
    );
    ref.onDispose(() {
      _disposed = true;
      markDisposed();
      _sessionSubscription?.cancel();
      _identitySubscription?.cancel();
      _connectivitySubscription?.cancel();
    });
    unawaited(initialize());
    return revision;
  }

  bool get isInitializing => _initializing;
  bool get isAuthenticated => _sessionManager.isAuthenticated;
  AppShellLoadStatus get loadStatus => _loadStatus;
  String? get statusMessage => _statusMessage;
  bool get isOffline =>
      _connection == ConnectionStatus.offline ||
      _loadStatus == AppShellLoadStatus.offline;

  /// The owner's personal agent, or null while provisioning is pending.
  PersonalAgent? get personalAgent => _personalAgent;
  PersonalAgentStatus? get agentStatus => _personalAgent?.status;

  /// Whether onboarding is recorded complete on the account, or null while
  /// C-009 onboarding state is still loading (`FEAT-012`).
  bool? get onboardingCompleted => _onboardingCompleted;

  List<LegalAcceptanceStatus> get legalStatuses => _legalStatuses;

  /// Legal document types whose current published version requires acceptance.
  List<LegalAcceptanceStatus> get pendingLegalDocuments =>
      _pendingLegalDocuments;
  bool get legalReacceptanceRequired => _pendingLegalDocuments.isNotEmpty;

  /// Whether general account and agent mutations may proceed. Legal acceptance
  /// itself stays reachable so the owner can clear the gate.
  bool get accountActionsAllowed =>
      isAuthenticated &&
      _loadStatus == AppShellLoadStatus.ready &&
      !legalReacceptanceRequired;

  /// Pending approval request count from C-045 for the App navigation shell
  /// Approvals badge (`docs/Envoy/screens.md` § App navigation shell;
  /// `FEAT-007`).
  int get pendingApprovalsCount => _pendingApprovalsCount;

  /// Unread notification badge count from C-050.
  int get unreadNotificationsCount => _unreadNotificationsCount;

  /// Whether new personal agent work may start under the current server state.
  bool get agentWorkAllowed => agentWorkRefusalReason == null;

  /// Owner-readable reason why new personal agent work is refused, or null
  /// when it may proceed (`FEAT-001`, `FEAT-014`).
  String? get agentWorkRefusalReason {
    if (!isAuthenticated) {
      return 'Sign in to direct your personal agent.';
    }
    switch (_loadStatus) {
      case AppShellLoadStatus.idle:
      case AppShellLoadStatus.loading:
        return 'Checking your personal agent status before new work can start.';
      case AppShellLoadStatus.offline:
        return "You're offline. Reconnect and refresh before your personal "
            'agent can start new work.';
      case AppShellLoadStatus.error:
        return "Your personal agent's status couldn't be confirmed. Try again "
            'before starting new work.';
      case AppShellLoadStatus.ready:
        break;
    }
    if (legalReacceptanceRequired) {
      return 'Accept the updated legal documents in Settings before your '
          'personal agent can start new work.';
    }
    final PersonalAgent? agent = _personalAgent;
    if (agent == null) {
      return 'Your personal agent is still being set up.';
    }
    switch (agent.status) {
      case PersonalAgentStatus.active:
        return null;
      case PersonalAgentStatus.paused:
        return 'Your personal agent is paused and cannot start new work.';
      case PersonalAgentStatus.suspended:
        return 'Your personal agent is suspended and cannot start new work.';
    }
  }

  /// Route to reopen after successful re-authentication, if any.
  String? get returnToRoute => _returnToRoute;

  /// Whether a fresh sign-in should ignore any previously requested route.
  ///
  /// Explicit sign-out, deactivation, deletion, and recovery clear the return
  /// route so the next sign-in opens the normal landing destination instead of
  /// the screen the owner just left.
  bool get suppressesReturnToRoute => _suppressReturnCapture;

  /// Returns the auth gate decision for [route] and remembers it when the
  /// requested destination is protected and the owner is signed out.
  AppGateDecision gateFor(String route) {
    final bool signedOutOrBooting =
        _initializing || !_sessionManager.isAuthenticated;
    if (signedOutOrBooting &&
        !_suppressReturnCapture &&
        route.isNotEmpty &&
        route != AppRoutes.launch &&
        _returnToRoute == null) {
      // Store the destination for the sign-in screen without notifying
      // listeners: the router calls this while resolving a redirect, and a
      // synchronous refresh there can interrupt the initial route match.
      _returnToRoute = route;
    }
    if (_initializing) {
      return const AppGateDecision.loading();
    }
    if (!_sessionManager.isAuthenticated) {
      return AppGateDecision.signIn(returnToRoute: _returnToRoute);
    }
    return const AppGateDecision.authenticated();
  }

  /// Current gate decision without requesting a new destination.
  AppGateDecision get gate {
    if (_initializing) {
      return const AppGateDecision.loading();
    }
    if (!_sessionManager.isAuthenticated) {
      return AppGateDecision.signIn(returnToRoute: _returnToRoute);
    }
    return const AppGateDecision.authenticated();
  }

  /// Consumes the route remembered across a sign-in interruption.
  String? consumeReturnToRoute() {
    final String? route = _returnToRoute;
    _returnToRoute = null;
    return route;
  }

  /// Clears any remembered destination without consuming it for navigation.
  void clearReturnToRoute() {
    _returnToRoute = null;
  }

  /// Consumes the one-shot suppression of return-route capture after an
  /// explicit sign-out, deactivation, deletion, or recovery completion.
  bool takeReturnToRouteSuppression() {
    final bool suppressed = _suppressReturnCapture;
    _suppressReturnCapture = false;
    return suppressed;
  }

  /// Records local onboarding completion after C-009 confirms it so the
  /// onboarding gate opens without waiting for another status refresh.
  void markOnboardingCompleted() {
    if (_onboardingCompleted == true) {
      return;
    }
    _onboardingCompleted = true;
    _notify();
  }

  /// Loads or reloads account gates and badges from the Core Service.
  Future<void> initialize() => _initializeFuture ??= _runInitialize();

  Future<void> _runInitialize() async {
    try {
      await authGateway.currentIdentity();
    } catch (_) {
      // The provider check is advisory; the Core session remains the auth
      // source when the provider is temporarily unavailable.
    }
    if (_disposed) {
      return;
    }
    _initializing = false;
    _notify();
    if (_sessionManager.isAuthenticated) {
      await refreshStatus();
    }
  }

  /// Refreshes legal acceptances, personal agent status, unread count, and
  /// pending approval count from the Core Service.
  ///
  /// Concurrent calls share one in-flight refresh. Results from a session that
  /// ended while the request was in flight are discarded.
  Future<void> refreshStatus() {
    if (!isAuthenticated) {
      return Future<void>.value();
    }
    final Future<void>? existing = _refreshInFlight;
    if (existing != null) {
      return existing;
    }
    late final Future<void> future;
    future = _performRefresh().whenComplete(() {
      if (identical(_refreshInFlight, future)) {
        _refreshInFlight = null;
      }
    });
    _refreshInFlight = future;
    return future;
  }

  /// Refreshes shell state after the app returns to the foreground.
  ///
  /// The app lifecycle observer calls this on resume so legal, agent, unread,
  /// and pending-approval state reconcile with the server (C-008, C-010,
  /// C-045, C-050).
  Future<void> refreshOnResume() {
    if (_disposed || !isAuthenticated) {
      return Future<void>.value();
    }
    return refreshStatus();
  }

  Future<void> _performRefresh() async {
    if (_connection == ConnectionStatus.offline) {
      _loadStatus = AppShellLoadStatus.offline;
      _statusMessage = null;
      _notify();
      return;
    }
    final int epoch = _sessionEpoch;
    _loadStatus = AppShellLoadStatus.loading;
    _statusMessage = null;
    _notify();
    try {
      final List<Object?> results = await Future.wait<Object?>(
        <Future<Object?>>[
          _coreClient.listLegalAcceptances(),
          _loadPersonalAgent(),
          _coreClient.listNotifications(limit: 1),
          _coreClient.getOnboardingState(),
          _loadPendingApprovalsCount(),
        ],
      );
      if (_disposed || epoch != _sessionEpoch) {
        return;
      }
      final List<LegalAcceptanceStatus> legal =
          results[0]! as List<LegalAcceptanceStatus>;
      final PersonalAgent? agent = results[1] as PersonalAgent?;
      final NotificationPage notifications = results[2]! as NotificationPage;
      final OnboardingState onboarding = results[3]! as OnboardingState;
      final int? pendingApprovals = results[4] as int?;
      _legalStatuses = List<LegalAcceptanceStatus>.unmodifiable(legal);
      _pendingLegalDocuments = List<LegalAcceptanceStatus>.unmodifiable(
        legal.where(
          (LegalAcceptanceStatus status) => status.requiresAcceptance,
        ),
      );
      _personalAgent = agent;
      _onboardingCompleted = onboarding.onboardingCompletedAt != null;
      _unreadNotificationsCount = notifications.unreadCount;
      if (pendingApprovals != null) {
        _pendingApprovalsCount = pendingApprovals;
      }
      _loadStatus = AppShellLoadStatus.ready;
      _statusMessage = null;
      _notify();
    } on CoreApiException catch (error) {
      if (_disposed || epoch != _sessionEpoch) {
        return;
      }
      if (error.isUnauthorized || error.sessionEnded) {
        if (_sessionManager.isAuthenticated) {
          _sessionManager.revoke(reason: CoreSessionEndReason.expired);
        }
        return;
      }
      _loadStatus = AppShellLoadStatus.error;
      _statusMessage = _messageFor(error);
      _notify();
    } on CoreTransportException {
      if (_disposed || epoch != _sessionEpoch) {
        return;
      }
      _loadStatus = AppShellLoadStatus.offline;
      _statusMessage = null;
      _notify();
    } on CoreProtocolException {
      if (_disposed || epoch != _sessionEpoch) {
        return;
      }
      _loadStatus = AppShellLoadStatus.error;
      _statusMessage =
          'The service returned an unexpected response. Try again.';
      _notify();
    } catch (_) {
      if (_disposed || epoch != _sessionEpoch) {
        return;
      }
      _loadStatus = AppShellLoadStatus.error;
      _statusMessage = "We couldn't refresh your account status. Try again.";
      _notify();
    }
  }

  Future<PersonalAgent?> _loadPersonalAgent() async {
    try {
      return await _coreClient.getPersonalAgent();
    } on CoreApiException catch (error) {
      if (error.isNotFound) {
        return null;
      }
      rethrow;
    }
  }

  /// Reads the C-045 pending approval count for the shell badge.
  ///
  /// A missing approvals endpoint leaves the last known count in place while
  /// keeping the rest of the shell status usable; session failures still
  /// propagate so the auth gate reacts to a 401.
  Future<int?> _loadPendingApprovalsCount() async {
    try {
      final ApprovalRequestPage page = await _coreClient.listApprovals();
      return page.pendingCount;
    } on CoreApiException catch (error) {
      if (error.isNotFound) {
        return null;
      }
      rethrow;
    }
  }

  String _messageFor(CoreApiException error) {
    if (error.isForbidden) {
      return error.message.isEmpty
          ? "You don't have permission to view this account status."
          : error.message;
    }
    if (error.isThrottled) {
      final int? wait = error.retryAfterSeconds;
      return wait == null
          ? 'Too many attempts. Wait a moment and try again.'
          : 'Too many attempts. Try again in $wait seconds.';
    }
    if (error.isRetryable) {
      return "We couldn't refresh your account status. Try again.";
    }
    return error.message.isEmpty
        ? "We couldn't refresh your account status. Try again."
        : error.message;
  }

  /// Updates the Approvals badge after an Approvals feature load or decision.
  void updatePendingApprovalsCount(int count) {
    if (count < 0) {
      throw ArgumentError.value(count, 'count', 'Must not be negative.');
    }
    if (_pendingApprovalsCount == count) {
      return;
    }
    _pendingApprovalsCount = count;
    _notify();
  }

  /// Updates the unread notification badge after a read-state mutation.
  void updateUnreadNotificationsCount(int count) {
    if (count < 0) {
      throw ArgumentError.value(count, 'count', 'Must not be negative.');
    }
    if (_unreadNotificationsCount == count) {
      return;
    }
    _unreadNotificationsCount = count;
    _notify();
  }

  void _onSessionChange(CoreSessionChange change) {
    switch (change.kind) {
      case CoreSessionChangeKind.established:
        _sessionEpoch++;
        _refreshInFlight = null;
        _suppressReturnCapture = false;
        _clearAccountData();
        _notify();
        unawaited(refreshStatus());
      case CoreSessionChangeKind.rotated:
        break;
      case CoreSessionChangeKind.revoked:
        _sessionEpoch++;
        _refreshInFlight = null;
        _clearAccountData();
        _returnToRoute = null;
        switch (change.reason) {
          case CoreSessionEndReason.signedOut:
          case CoreSessionEndReason.accountDeleted:
          case CoreSessionEndReason.accountDeactivated:
          case CoreSessionEndReason.recoveryCompleted:
            _suppressReturnCapture = true;
          case CoreSessionEndReason.expired:
          case CoreSessionEndReason.rotationRejected:
          case null:
            _suppressReturnCapture = false;
        }
        _notify();
    }
  }

  void _onIdentityChange(AuthIdentity? identity) {
    if (identity == null && _sessionManager.isAuthenticated) {
      _sessionManager.revoke(reason: CoreSessionEndReason.signedOut);
    }
  }

  void _onConnectivityChange(ConnectionStatus status) {
    _connection = status;
    if (status == ConnectionStatus.offline) {
      if (_sessionManager.isAuthenticated) {
        _loadStatus = AppShellLoadStatus.offline;
        _statusMessage = null;
        _notify();
      }
      return;
    }
    if (_sessionManager.isAuthenticated) {
      unawaited(refreshStatus());
    }
  }

  void _clearAccountData() {
    _loadStatus = AppShellLoadStatus.idle;
    _statusMessage = null;
    _personalAgent = null;
    _onboardingCompleted = null;
    _legalStatuses = const <LegalAcceptanceStatus>[];
    _pendingLegalDocuments = const <LegalAcceptanceStatus>[];
    _pendingApprovalsCount = 0;
    _unreadNotificationsCount = 0;
  }

  void _notify() {
    if (!_disposed) {
      notifyChanged();
    }
  }
}
