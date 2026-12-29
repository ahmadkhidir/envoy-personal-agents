/// State controller for Screen 11 `/onboarding`
/// (`docs/Envoy/screens/11-onboarding.md`).
///
/// Reads the setup checklist and onboarding completion from `C-009`, reads the
/// owner's personal agent state from `C-010`, and records completion through
/// `C-009` before continuing to Owner Sessions (`FEAT-012`, `FEAT-001`,
/// `EVT-016`). Every server-owned state change is confirmed by the Core
/// Service; the controller never optimistically completes onboarding and never
/// retries a write automatically.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_routes.dart';
import '../../../core/contracts/contracts.dart';
import '../../../core/network/network.dart';
import '../../../core/offline/offline.dart';
import '../../../core/providers.dart';
import '../../../core/state/envoy_notifier.dart';

final onboardingControllerProvider =
    NotifierProvider<OnboardingController, int>(OnboardingController.new);

/// Checklist order declared by `docs/Envoy/screens/11-onboarding.md`.
const List<OnboardingStepKey> onboardingStepOrder = <OnboardingStepKey>[
  OnboardingStepKey.ownerProfile,
  OnboardingStepKey.agentControls,
  OnboardingStepKey.memory,
  OnboardingStepKey.friendConnections,
  OnboardingStepKey.paymentMethods,
];

/// Owner-facing step names for Screen 11.
const Map<OnboardingStepKey, String> onboardingStepTitles =
    <OnboardingStepKey, String>{
      OnboardingStepKey.ownerProfile: 'Owner Profile',
      OnboardingStepKey.agentControls: 'Agent Controls',
      OnboardingStepKey.memory: 'Memory',
      OnboardingStepKey.friendConnections: 'Friend Connections',
      OnboardingStepKey.paymentMethods: 'Payment Methods',
    };

/// Declared route destination for each setup step
/// (`docs/Envoy/screens.md` Navigation Map).
const Map<OnboardingStepKey, String> onboardingStepRoutes =
    <OnboardingStepKey, String>{
      OnboardingStepKey.ownerProfile: AppRoutes.ownerProfile,
      OnboardingStepKey.agentControls: AppRoutes.agentControls,
      OnboardingStepKey.memory: AppRoutes.memory,
      OnboardingStepKey.friendConnections: AppRoutes.friendConnections,
      OnboardingStepKey.paymentMethods: AppRoutes.paymentMethods,
    };

/// Confirmed onboarding completion returned by `C-009` `POST /account/onboarding`.
class OnboardingCompletion {
  const OnboardingCompletion({required this.account, required this.nextRoute});

  final AccountView account;

  /// Declared destination after onboarding (`docs/Envoy/screens.md`
  /// Navigation Map: Onboarding -> Owner Sessions).
  final String nextRoute;
}

/// Drives every Screen 11 state and Core Service exchange without navigation.
class OnboardingController extends EnvoyNotifier {
  late final CoreServiceClient coreClient;

  StreamSubscription<ConnectionStatus>? _connectivitySubscription;
  bool _disposed = false;
  bool _initialized = false;
  late bool _isOffline;

  @override
  int build() {
    final int revision = super.build();
    _disposed = false;
    _initialized = false;
    coreClient = ref.watch(coreServiceClientProvider);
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

  // C-009 checklist state.
  Future<void>? _checklistInFlight;
  bool _isLoadingChecklist = false;
  bool _hasLoadedChecklist = false;
  String? _checklistError;
  Set<OnboardingStepKey> _reportedSteps = <OnboardingStepKey>{};
  Map<OnboardingStepKey, bool> _stepCompletion = <OnboardingStepKey, bool>{};
  Map<OnboardingStepKey, String> _stepErrors = <OnboardingStepKey, String>{};
  OnboardingStepKey? _retryingStep;
  DateTime? _onboardingCompletedAt;

  // C-010 personal agent state.
  Future<void>? _agentInFlight;
  bool _isLoadingPersonalAgent = false;
  PersonalAgent? _personalAgent;
  bool _personalAgentMissing = false;
  String? _personalAgentError;
  bool _isProvisioningAgent = false;
  Future<void>? _provisioningInFlight;

  // C-009 completion state.
  bool _isCompleting = false;
  String? _completionError;
  bool _completionErrorRetryable = false;
  OnboardingCompletion? _completion;

  bool get isOffline => _isOffline;
  bool get isLoadingChecklist => _isLoadingChecklist;
  bool get hasLoadedChecklist => _hasLoadedChecklist;
  bool get hasChecklistData => _stepCompletion.isNotEmpty;

  /// True when a successful checklist response carried no steps at all.
  bool get isEmptyChecklist =>
      _hasLoadedChecklist && _stepCompletion.isEmpty && _checklistError == null;
  String? get checklistError => _checklistError;

  /// Transport-only completion timestamp from C-009 when already recorded.
  DateTime? get onboardingCompletedAt => _onboardingCompletedAt;

  bool get isLoadingPersonalAgent => _isLoadingPersonalAgent;
  PersonalAgent? get personalAgent => _personalAgent;
  bool get isPersonalAgentMissing => _personalAgentMissing;
  String? get personalAgentError => _personalAgentError;
  bool get isProvisioningAgent => _isProvisioningAgent;

  bool get isCompleting => _isCompleting;
  String? get completionError => _completionError;
  bool get completionErrorRetryable => _completionErrorRetryable;
  OnboardingCompletion? get completion => _completion;

  /// Declared route for Start setup: Agent Controls is the first setup step.
  String get startSetupRoute => AppRoutes.agentControls;

  /// Declared destination for one checklist step.
  String destinationForStep(OnboardingStepKey step) =>
      onboardingStepRoutes[step]!;

  bool isStepComplete(OnboardingStepKey step) => _stepCompletion[step] == true;

  /// True when the server supplied checklist data but omitted this step, so
  /// this step's state could not be read while the other steps remain usable.
  bool isStepUnreadable(OnboardingStepKey step) =>
      _hasLoadedChecklist &&
      _reportedSteps.isNotEmpty &&
      !_reportedSteps.contains(step);

  String? stepError(OnboardingStepKey step) {
    if (!isStepUnreadable(step)) {
      return null;
    }
    final String? detail = _stepErrors[step];
    if (detail != null && detail.isNotEmpty) {
      return detail;
    }
    return "We couldn't load the ${onboardingStepTitles[step]} setup state. "
        'Try again.';
  }

  bool isRetryingStep(OnboardingStepKey step) => _retryingStep == step;
  bool get isRetryingAnyStep => _retryingStep != null;

  int get completedStepCount =>
      _stepCompletion.values.where((bool complete) => complete).length;
  int get totalStepCount => OnboardingStepKey.values.length;

  /// True when every declared step was read and reported complete.
  bool get allStepsComplete =>
      hasChecklistData &&
      _reportedSteps.length == onboardingStepOrder.length &&
      onboardingStepOrder.every(isStepComplete);

  bool get canStartSetup => !_isOffline && !_isCompleting;
  bool get canOpenSetupStep => !_isOffline && !_isCompleting;
  bool get canComplete =>
      !_isOffline && !_isCompleting && !_isProvisioningAgent;
  bool get canRetryChecklist =>
      !_isOffline && !_isLoadingChecklist && !_isCompleting;
  bool get canRetryPersonalAgent =>
      !_isOffline &&
      !_isLoadingPersonalAgent &&
      !_isProvisioningAgent &&
      !_isCompleting;

  bool canRetryStep(OnboardingStepKey step) =>
      !_isOffline &&
      !_isCompleting &&
      !_isLoadingChecklist &&
      _retryingStep == null &&
      isStepUnreadable(step);

  /// Loads the checklist and personal agent state once for this screen visit.
  Future<void> initialize() async {
    if (_initialized) {
      return;
    }
    _initialized = true;
    await Future.wait<void>(<Future<void>>[
      loadChecklist(),
      loadPersonalAgent(),
    ]);
  }

  /// Reads the setup checklist through `C-009`.
  Future<void> loadChecklist() {
    if (_isOffline) {
      _isLoadingChecklist = false;
      _notify();
      return Future<void>.value();
    }
    final Future<void>? existing = _checklistInFlight;
    if (existing != null) {
      return existing;
    }
    late final Future<void> future;
    future = _performLoadChecklist().whenComplete(() {
      if (identical(_checklistInFlight, future)) {
        _checklistInFlight = null;
      }
    });
    _checklistInFlight = future;
    return future;
  }

  Future<void> _performLoadChecklist() async {
    _isLoadingChecklist = true;
    _checklistError = null;
    _stepErrors.clear();
    _notify();
    try {
      final OnboardingState state = await coreClient.getOnboardingState();
      if (_disposed) {
        return;
      }
      _applyChecklistState(state);
      _checklistError = null;
    } on CoreApiException catch (error) {
      if (_disposed) {
        return;
      }
      _checklistError = _coreMessage(
        error,
        fallback: "We couldn't load your setup checklist. Try again.",
      );
    } on CoreTransportException {
      if (_disposed) {
        return;
      }
      _checklistError = _connectionMessage;
    } on CoreProtocolException {
      if (_disposed) {
        return;
      }
      _checklistError = _unexpectedResponseMessage;
    } catch (_) {
      if (_disposed) {
        return;
      }
      _checklistError = "We couldn't load your setup checklist. Try again.";
    } finally {
      _isLoadingChecklist = false;
      _notify();
    }
  }

  /// Retries one unreadable setup step without hiding the other steps.
  Future<void> retryStep(OnboardingStepKey step) async {
    if (!canRetryStep(step)) {
      return;
    }
    _retryingStep = step;
    _stepErrors.remove(step);
    _notify();
    try {
      final OnboardingState state = await coreClient.getOnboardingState();
      if (_disposed) {
        return;
      }
      _applyChecklistState(state);
      _checklistError = null;
    } on CoreApiException catch (error) {
      if (_disposed) {
        return;
      }
      _setStepError(
        step,
        _coreMessage(
          error,
          fallback: "We couldn't read this step's setup state. Try again.",
        ),
      );
    } on CoreTransportException {
      if (_disposed) {
        return;
      }
      _setStepError(step, _connectionMessage);
    } on CoreProtocolException {
      if (_disposed) {
        return;
      }
      _setStepError(step, _unexpectedResponseMessage);
    } catch (_) {
      if (_disposed) {
        return;
      }
      _setStepError(
        step,
        "We couldn't read this step's setup state. Try again.",
      );
    } finally {
      _retryingStep = null;
      _notify();
    }
  }

  /// Reads the personal agent belonging to the owner through `C-010`.
  Future<void> loadPersonalAgent() {
    if (_isOffline) {
      _isLoadingPersonalAgent = false;
      _notify();
      return Future<void>.value();
    }
    final Future<void>? existing = _agentInFlight;
    if (existing != null) {
      return existing;
    }
    late final Future<void> future;
    future = _performLoadPersonalAgent().whenComplete(() {
      if (identical(_agentInFlight, future)) {
        _agentInFlight = null;
      }
    });
    _agentInFlight = future;
    return future;
  }

  Future<void> _performLoadPersonalAgent() async {
    _isLoadingPersonalAgent = true;
    _personalAgentError = null;
    _notify();
    try {
      final PersonalAgent agent = await coreClient.getPersonalAgent();
      if (_disposed) {
        return;
      }
      _personalAgent = agent;
      _personalAgentMissing = false;
      _personalAgentError = null;
    } on CoreApiException catch (error) {
      if (_disposed) {
        return;
      }
      if (error.isNotFound) {
        _personalAgent = null;
        _personalAgentMissing = true;
        _personalAgentError = null;
      } else {
        _personalAgentError = _coreMessage(
          error,
          fallback: "We couldn't check your personal agent. Try again.",
        );
      }
    } on CoreTransportException {
      if (_disposed) {
        return;
      }
      _personalAgentError = _connectionMessage;
    } on CoreProtocolException {
      if (_disposed) {
        return;
      }
      _personalAgentError = _unexpectedResponseMessage;
    } catch (_) {
      if (_disposed) {
        return;
      }
      _personalAgentError = "We couldn't check your personal agent. Try again.";
    } finally {
      _isLoadingPersonalAgent = false;
      _notify();
    }
  }

  /// Retries personal agent provisioning through `C-010` `POST
  /// /account/personal-agent`, returning the one agent without a duplicate
  /// (`FEAT-001`, `FEAT-012`).
  Future<void> provisionPersonalAgent() {
    if (_isOffline || _isProvisioningAgent || _isCompleting) {
      return Future<void>.value();
    }
    final Future<void>? existing = _provisioningInFlight;
    if (existing != null) {
      return existing;
    }
    late final Future<void> future;
    future = _performProvisionPersonalAgent().whenComplete(() {
      if (identical(_provisioningInFlight, future)) {
        _provisioningInFlight = null;
      }
    });
    _provisioningInFlight = future;
    return future;
  }

  Future<void> _performProvisionPersonalAgent() async {
    _isProvisioningAgent = true;
    _personalAgentError = null;
    _notify();
    try {
      final PersonalAgent agent = await coreClient.provisionPersonalAgent();
      if (_disposed) {
        return;
      }
      _personalAgent = agent;
      _personalAgentMissing = false;
      _personalAgentError = null;
    } on CoreApiException catch (error) {
      if (_disposed) {
        return;
      }
      _personalAgentError = _coreMessage(
        error,
        fallback:
            "We couldn't finish setting up your personal agent. Try again.",
      );
    } on CoreTransportException {
      if (_disposed) {
        return;
      }
      _personalAgentError = _connectionMessage;
    } on CoreProtocolException {
      if (_disposed) {
        return;
      }
      _personalAgentError = _unexpectedResponseMessage;
    } catch (_) {
      if (_disposed) {
        return;
      }
      _personalAgentError =
          "We couldn't finish setting up your personal agent. Try again.";
    } finally {
      _isProvisioningAgent = false;
      _notify();
    }
  }

  /// Records onboarding completion through `C-009` `POST /account/onboarding`.
  ///
  /// A duplicate call while submitting is ignored so only one completion
  /// request is sent; the screen's primary action is also disabled while
  /// [isCompleting] is true.
  Future<void> completeOnboarding() async {
    if (_isOffline || _isCompleting || _isProvisioningAgent) {
      return;
    }
    _isCompleting = true;
    _completionError = null;
    _completionErrorRetryable = false;
    _notify();
    try {
      final AccountView account = await coreClient.completeOnboarding();
      if (_disposed) {
        return;
      }
      _onboardingCompletedAt =
          account.onboardingCompletedAt ?? _onboardingCompletedAt;
      _completion = OnboardingCompletion(
        account: account,
        nextRoute: AppRoutes.ownerSessions,
      );
      _completionError = null;
      _completionErrorRetryable = false;
    } on CoreApiException catch (error) {
      if (_disposed) {
        return;
      }
      _completionError = _completionMessage(error);
      _completionErrorRetryable = error.isRetryable || error.statusCode == 408;
    } on CoreTransportException {
      if (_disposed) {
        return;
      }
      _completionError = _connectionMessage;
      _completionErrorRetryable = true;
    } on CoreProtocolException {
      if (_disposed) {
        return;
      }
      _completionError = _unexpectedResponseMessage;
      _completionErrorRetryable = true;
    } catch (_) {
      if (_disposed) {
        return;
      }
      _completionError = "We couldn't finish onboarding. Try again.";
      _completionErrorRetryable = true;
    } finally {
      _isCompleting = false;
      _notify();
    }
  }

  void _applyChecklistState(OnboardingState state) {
    final Set<OnboardingStepKey> reported = <OnboardingStepKey>{};
    final Map<OnboardingStepKey, bool> completion = <OnboardingStepKey, bool>{};
    for (final OnboardingStepState step in state.steps) {
      reported.add(step.step);
      completion[step.step] = step.complete;
    }
    _reportedSteps = reported;
    _stepCompletion = completion;
    _stepErrors = <OnboardingStepKey, String>{};
    _hasLoadedChecklist = true;
    _onboardingCompletedAt = state.onboardingCompletedAt;
  }

  void _setStepError(OnboardingStepKey step, String detail) {
    _stepErrors[step] =
        "We couldn't load the ${onboardingStepTitles[step]} setup state. "
        '$detail';
  }

  String _completionMessage(CoreApiException error) {
    if (error.isUnauthorized) {
      return 'Your session ended. Sign in again to finish onboarding.';
    }
    if (error.isForbidden) {
      return error.message.isNotEmpty
          ? error.message
          : "You don't have permission to finish onboarding right now.";
    }
    if (error.isConflict) {
      return error.message.isNotEmpty
          ? error.message
          : 'Your onboarding state changed. Refresh and try again.';
    }
    return _coreMessage(
      error,
      fallback: "We couldn't finish onboarding. Try again.",
    );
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

  void _onConnectivityChanged(ConnectionStatus status) {
    if (_disposed) {
      return;
    }
    final bool offline = status == ConnectionStatus.offline;
    if (_isOffline == offline) {
      return;
    }
    _isOffline = offline;
    _notify();
    if (offline || !_initialized) {
      return;
    }
    // Reconnect refreshes reads before writes; completion is never retried
    // automatically because its server outcome may be unknown.
    unawaited(loadChecklist());
    unawaited(loadPersonalAgent());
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
