/// Screen 11 `/onboarding` state and setup checklist flow
/// (`docs/Envoy/screens/11-onboarding.md`; `FEAT-012`, `FEAT-001`;
/// `C-009`, `C-010`; `docs/Envoy/user-flow/01-prepare-personal-agent.md`
/// Flow 1).
///
/// The controller owns the Screen 11 checklist state machine: C-009 onboarding
/// state loading with per-step read errors, the declared setup destinations,
/// offline handling that keeps cached checklist content read-only, and C-009
/// onboarding completion. Server-owned state is never confirmed optimistically
/// and completion is only reported after the C-009 Account projection carries
/// `onboardingCompletedAt`.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/app_routes.dart';
import '../../../core/contracts/contracts.dart';
import '../../../core/network/network.dart';
import '../../../core/offline/offline.dart';

/// Owner-readable failure categories rendered with feature-local copy.
enum OnboardingIssueKind {
  network,
  serviceUnavailable,
  unexpectedResponse,
  unauthorized,
  permissionDenied,
  throttled,
  generic,
}

/// One failure surfaced inline, with optional server retry-after seconds.
@immutable
class OnboardingIssue {
  const OnboardingIssue(this.kind, {this.retryAfterSeconds});

  final OnboardingIssueKind kind;
  final int? retryAfterSeconds;
}

/// State machine for Screen 11 `/onboarding`.
class OnboardingController extends ChangeNotifier {
  OnboardingController({
    required this.coreClient,
    ConnectivityMonitor? connectivityMonitor,
  }) {
    if (connectivityMonitor != null) {
      _offline = connectivityMonitor.current == ConnectionStatus.offline;
      _connectivitySubscription = connectivityMonitor.changes.listen(
        _onConnectivityChange,
      );
    }
  }

  final CoreServiceClient coreClient;
  StreamSubscription<ConnectionStatus>? _connectivitySubscription;

  bool _disposed = false;
  bool _offline = false;
  bool _loading = false;
  bool _loadedOnce = false;
  bool _completing = false;
  bool _completed = false;
  OnboardingIssue? _loadIssue;
  OnboardingIssue? _completeIssue;
  final Map<OnboardingStepKey, bool> _steps = <OnboardingStepKey, bool>{};
  final Set<OnboardingStepKey> _stepErrors = <OnboardingStepKey>{};
  DateTime? _onboardingCompletedAt;
  AccountView? _completedAccount;

  bool get isOffline => _offline;

  /// True while the C-009 checklist request is in flight.
  bool get isLoadingChecklist => _loading;

  /// True after a successful C-009 checklist read, including an empty list.
  bool get hasLoadedOnce => _loadedOnce;

  /// True while the C-009 completion request is in flight.
  bool get isCompleting => _completing;

  /// True once the Core Service confirmed onboarding completion.
  bool get isCompleted => _completed;

  OnboardingIssue? get loadIssue => _loadIssue;
  OnboardingIssue? get completeIssue => _completeIssue;

  /// Server-recorded completion time from the C-009 Account projection.
  DateTime? get onboardingCompletedAt => _onboardingCompletedAt;

  /// The C-009 Account projection returned when completion was recorded.
  AccountView? get completedAccount => _completedAccount;

  /// Checklist order from `OnboardingStepKey`.
  List<OnboardingStepKey> get steps => OnboardingStepKey.values;

  /// Whether any setup step state was returned by C-009.
  bool get hasAnyStepState => _steps.isNotEmpty;

  /// True when C-009 answered with no recorded step state and nothing failed.
  bool get isEmptyChecklist =>
      _loadedOnce &&
      _steps.isEmpty &&
      _stepErrors.isEmpty &&
      _loadIssue == null;

  /// How many returned steps are complete.
  int get completedCount =>
      _steps.values.where((bool complete) => complete).length;

  /// Total declared setup steps.
  int get totalSteps => OnboardingStepKey.values.length;

  /// True when every setup step is loaded and complete.
  bool get isAllComplete =>
      _stepErrors.isEmpty &&
      OnboardingStepKey.values.every(
        (OnboardingStepKey key) => _steps[key] == true,
      );

  bool hasStepState(OnboardingStepKey step) => _steps.containsKey(step);

  bool isStepComplete(OnboardingStepKey step) => _steps[step] ?? false;

  /// True when C-009 did not return a state for [step].
  bool isStepError(OnboardingStepKey step) => _stepErrors.contains(step);

  /// Declared destination route for one setup step.
  String destinationForStep(OnboardingStepKey step) {
    switch (step) {
      case OnboardingStepKey.ownerProfile:
        return AppRoutes.ownerProfile;
      case OnboardingStepKey.agentControls:
        return AppRoutes.agentControls;
      case OnboardingStepKey.memory:
        return AppRoutes.memory;
      case OnboardingStepKey.friendConnections:
        return AppRoutes.friendConnections;
      case OnboardingStepKey.paymentMethods:
        return AppRoutes.paymentMethods;
    }
  }

  /// Start setup opens Agent Controls as the first declared step.
  String get startSetupDestination =>
      destinationForStep(OnboardingStepKey.agentControls);

  /// Setup navigation stays disabled offline and while completion is in flight.
  bool get canNavigateSteps =>
      !_disposed && !_offline && !_completing && !_completed;

  bool get canStartSetup => canNavigateSteps && !_loading;

  /// Continue to Owner Sessions stays available online, including after a
  /// checklist load or step error. Offline disables the write.
  bool get canContinue =>
      !_disposed && !_offline && !_completing && !_completed;

  bool get canRetryLoad => !_disposed && !_offline && !_loading;

  bool canRetryStep(OnboardingStepKey step) =>
      !_disposed &&
      !_offline &&
      !_loading &&
      !_completed &&
      _stepErrors.contains(step);

  /// Loads or retries C-009 onboarding state and setup checklist steps.
  ///
  /// Offline never calls the Core Service; reconnecting reloads the checklist.
  Future<void> loadChecklist() async {
    if (_disposed || _loading || _offline || _completed) {
      return;
    }
    _loading = true;
    _loadIssue = null;
    _notify();
    try {
      final OnboardingState state = await coreClient.getOnboardingState();
      if (_disposed) {
        return;
      }
      _applyState(state);
      _loadedOnce = true;
      _loadIssue = null;
    } on CoreApiException catch (error) {
      if (_disposed) {
        return;
      }
      _loadIssue = _mapCoreException(error);
    } on CoreTransportException {
      if (_disposed) {
        return;
      }
      _loadIssue = const OnboardingIssue(OnboardingIssueKind.network);
    } on CoreProtocolException {
      if (_disposed) {
        return;
      }
      _loadIssue = const OnboardingIssue(
        OnboardingIssueKind.unexpectedResponse,
      );
    } catch (_) {
      if (_disposed) {
        return;
      }
      _loadIssue = const OnboardingIssue(OnboardingIssueKind.generic);
    } finally {
      if (!_disposed) {
        _loading = false;
        _notify();
      }
    }
  }

  /// Retries reading one setup step's state without disturbing other steps.
  Future<void> retryStep(OnboardingStepKey step) async {
    if (!canRetryStep(step)) {
      return;
    }
    await loadChecklist();
  }

  /// Records onboarding completion through C-009 and accepts the returned
  /// Account projection only when `onboardingCompletedAt` is present.
  ///
  /// Repeated calls while in flight or after completion are ignored so a
  /// duplicate completion cannot fire.
  Future<void> completeOnboarding() async {
    if (!canContinue) {
      return;
    }
    _completing = true;
    _completeIssue = null;
    _notify();
    try {
      final AccountView account = await coreClient.completeOnboarding();
      if (_disposed) {
        return;
      }
      _completing = false;
      if (account.onboardingCompletedAt == null) {
        _completeIssue = const OnboardingIssue(
          OnboardingIssueKind.unexpectedResponse,
        );
      } else {
        _completedAccount = account;
        _onboardingCompletedAt = account.onboardingCompletedAt;
        _completed = true;
        _completeIssue = null;
      }
      _notify();
    } on CoreApiException catch (error) {
      if (_disposed) {
        return;
      }
      _completing = false;
      _completeIssue = _mapCoreException(error);
      _notify();
    } on CoreTransportException {
      if (_disposed) {
        return;
      }
      _completing = false;
      _completeIssue = const OnboardingIssue(OnboardingIssueKind.network);
      _notify();
    } on CoreProtocolException {
      if (_disposed) {
        return;
      }
      _completing = false;
      _completeIssue = const OnboardingIssue(
        OnboardingIssueKind.unexpectedResponse,
      );
      _notify();
    } catch (_) {
      if (_disposed) {
        return;
      }
      _completing = false;
      _completeIssue = const OnboardingIssue(OnboardingIssueKind.generic);
      _notify();
    }
  }

  void _applyState(OnboardingState state) {
    _steps.clear();
    _stepErrors.clear();
    for (final OnboardingStepState entry in state.steps) {
      _steps[entry.step] = entry.complete;
    }
    // An empty checklist means no setup step has a recorded state yet. Once a
    // checklist exists, a declared step missing from the response is a step
    // read error naming that step.
    if (state.steps.isNotEmpty) {
      for (final OnboardingStepKey key in OnboardingStepKey.values) {
        if (!_steps.containsKey(key)) {
          _stepErrors.add(key);
        }
      }
    }
  }

  OnboardingIssue _mapCoreException(CoreApiException error) {
    if (error.isUnauthorized || error.sessionEnded) {
      return const OnboardingIssue(OnboardingIssueKind.unauthorized);
    }
    if (error.isForbidden) {
      return const OnboardingIssue(OnboardingIssueKind.permissionDenied);
    }
    if (error.isThrottled) {
      return OnboardingIssue(
        OnboardingIssueKind.throttled,
        retryAfterSeconds: error.retryAfterSeconds,
      );
    }
    if (error.isServerError || error.statusCode == 408) {
      return const OnboardingIssue(OnboardingIssueKind.serviceUnavailable);
    }
    return const OnboardingIssue(OnboardingIssueKind.generic);
  }

  void _onConnectivityChange(ConnectionStatus status) {
    final bool offline = status == ConnectionStatus.offline;
    if (_offline == offline) {
      return;
    }
    _offline = offline;
    _notify();
    if (!offline && !_disposed && !_completed && !_loading) {
      // Reconnect refreshes the display-only cached checklist before writes
      // and setup navigation are enabled again.
      unawaited(loadChecklist());
    }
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
