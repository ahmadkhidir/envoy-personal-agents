/// State controller for Screen 14 `/profile`
/// (`docs/Envoy/screens/14-owner-profile.md`; `FEAT-006`; `C-018`).
///
/// Owns the C-018 owner profile read and save, field drafts, validation,
/// display-only offline cache, and reconnect reconciliation. The Core Service
/// stays authoritative: a save is confirmed only after the C-018 response
/// arrives, and a failure keeps the previous server values and the owner's
/// unsaved edits with an inline retry.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/contracts/contracts.dart';
import '../../core/network/network.dart';
import '../../core/offline/offline.dart';

/// Structured failure categories rendered with feature-local copy.
enum ProfileIssueKind {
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
  availabilityTooLong,
  preferencesTooLong,
  boundariesTooLong,
  notLoaded,
  generic,
}

/// One failure surfaced inline on the Owner Profile screen.
@immutable
class ProfileIssue {
  const ProfileIssue(this.kind, {this.retryAfterSeconds});

  final ProfileIssueKind kind;
  final int? retryAfterSeconds;
}

/// Result of one server-owned owner profile action.
@immutable
class ProfileActionResult {
  const ProfileActionResult.success() : isSuccess = true, issue = null;

  const ProfileActionResult.failure(this.issue) : isSuccess = false;

  final bool isSuccess;
  final ProfileIssue? issue;
}

/// Drives every Screen 14 Owner Profile state without navigation.
class ProfileController extends ChangeNotifier {
  ProfileController({
    required this.coreClient,
    ConnectivityMonitor? connectivityMonitor,
    this.offlineCache,
  }) : _connection = connectivityMonitor?.current ?? ConnectionStatus.online,
       _reconciliationState =
           (connectivityMonitor?.current ?? ConnectionStatus.online) ==
               ConnectionStatus.offline
           ? OfflineReconciliationState.offline
           : OfflineReconciliationState.reconciling {
    _connectivitySubscription = connectivityMonitor?.changes.listen(
      _onConnectivityChange,
    );
  }

  /// Maximum length of each owner profile field (`C-018` `OwnerProfile`).
  static const int fieldMaxLength = 2000;

  static const String _cacheKey = 'profile.ownerProfile.v1';

  final CoreServiceClient coreClient;
  final OfflineCache? offlineCache;
  final OfflinePolicy _offlinePolicy = const OfflinePolicy();

  StreamSubscription<ConnectionStatus>? _connectivitySubscription;
  bool _disposed = false;
  ConnectionStatus _connection;
  OfflineReconciliationState _reconciliationState;
  Future<void>? _initializeFuture;
  Future<void>? _loadInFlight;

  OwnerProfile? _profile;
  String _availabilityDraft = '';
  String _preferencesDraft = '';
  String _boundariesDraft = '';

  bool _hasLoaded = false;
  bool _isLoading = false;
  bool _isSaving = false;
  ProfileIssue? _loadIssue;
  ProfileIssue? _saveIssue;

  // ---------------------------------------------------------------------------
  // Read-only state for the screen
  // ---------------------------------------------------------------------------

  bool get isOffline => _connection == ConnectionStatus.offline;
  bool get hasLoaded => _hasLoaded;
  bool get isLoading => _isLoading;
  bool get isInitialLoading => !_hasLoaded && _isLoading;
  bool get isSaving => _isSaving;

  /// The last server-confirmed or cached owner profile.
  OwnerProfile? get profile => _profile;

  String get availabilityDraft => _availabilityDraft;
  String get preferencesDraft => _preferencesDraft;
  String get boundariesDraft => _boundariesDraft;

  ProfileIssue? get loadIssue => _loadIssue;
  ProfileIssue? get saveIssue => _saveIssue;

  /// True when the saved profile carries no availability, preferences, or
  /// boundaries (`docs/Envoy/screens/14-owner-profile.md` empty state).
  bool get isProfileEmpty {
    final OwnerProfile? current = _profile;
    if (current == null) {
      return false;
    }
    return current.availabilityText.trim().isEmpty &&
        current.preferencesText.trim().isEmpty &&
        current.boundariesText.trim().isEmpty;
  }

  /// True when the owner's drafts differ from the saved profile values.
  bool get hasUnsavedChanges {
    final OwnerProfile? current = _profile;
    if (current == null) {
      return false;
    }
    return _availabilityDraft.trim() != current.availabilityText.trim() ||
        _preferencesDraft.trim() != current.preferencesText.trim() ||
        _boundariesDraft.trim() != current.boundariesText.trim();
  }

  /// Current offline policy decision for one action kind.
  OfflineWriteDecision writeDecision(OfflineActionKind kind) {
    return _offlinePolicy.check(
      kind: kind,
      connection: _connection,
      reconciliation: _reconciliationState,
    );
  }

  /// Saving is allowed only with a loaded profile, unsaved edits, and
  /// connectivity with reconciled server state (`C-018`).
  bool get canSave =>
      !_disposed &&
      !_isSaving &&
      _profile != null &&
      hasUnsavedChanges &&
      writeDecision(OfflineActionKind.ownerProfileMutation).isAllowed;

  bool get canRetryLoad => !_disposed && !_isLoading && !isOffline;

  bool get canRetrySave => canSave;

  // ---------------------------------------------------------------------------
  // Draft setters
  // ---------------------------------------------------------------------------

  void setAvailabilityDraft(String value) {
    if (_availabilityDraft == value) {
      return;
    }
    _availabilityDraft = value;
    if (_saveIssue?.kind == ProfileIssueKind.availabilityTooLong) {
      _saveIssue = null;
    }
    _notify();
  }

  void setPreferencesDraft(String value) {
    if (_preferencesDraft == value) {
      return;
    }
    _preferencesDraft = value;
    if (_saveIssue?.kind == ProfileIssueKind.preferencesTooLong) {
      _saveIssue = null;
    }
    _notify();
  }

  void setBoundariesDraft(String value) {
    if (_boundariesDraft == value) {
      return;
    }
    _boundariesDraft = value;
    if (_saveIssue?.kind == ProfileIssueKind.boundariesTooLong) {
      _saveIssue = null;
    }
    _notify();
  }

  // ---------------------------------------------------------------------------
  // Loading, offline cache, reconnect reconciliation
  // ---------------------------------------------------------------------------

  /// Loads the owner profile once.
  Future<void> initialize() => _initializeFuture ??= _load();

  /// Reloads the owner profile, or reads the cache while offline.
  Future<void> refresh() {
    final Future<void>? existing = _loadInFlight;
    if (existing != null) {
      return existing;
    }
    return _load();
  }

  Future<void> _load() {
    late final Future<void> future;
    future = _performLoad().whenComplete(() {
      if (identical(_loadInFlight, future)) {
        _loadInFlight = null;
      }
    });
    _loadInFlight = future;
    return future;
  }

  Future<void> _performLoad() async {
    if (_disposed) {
      return;
    }
    _isLoading = true;
    _loadIssue = null;
    _notify();
    if (_connection == ConnectionStatus.offline) {
      _reconciliationState = OfflineReconciliationState.offline;
      await _loadCache();
      _hasLoaded = true;
      _isLoading = false;
      _notify();
      return;
    }
    _reconciliationState = OfflineReconciliationState.reconciling;
    _notify();
    final bool preserveDrafts = _profile != null && hasUnsavedChanges;
    try {
      final OwnerProfile loaded = await coreClient.getOwnerProfile();
      if (_disposed) {
        return;
      }
      _profile = loaded;
      _loadIssue = null;
      if (!preserveDrafts) {
        _syncDraftsFromProfile();
      }
      _reconciliationState = OfflineReconciliationState.ready;
      await _saveCache();
    } on CoreApiException catch (error) {
      if (_disposed) {
        return;
      }
      _loadIssue = _issueForCore(error);
      _reconciliationState = OfflineReconciliationState.failed;
    } on CoreTransportException {
      if (_disposed) {
        return;
      }
      _loadIssue = const ProfileIssue(ProfileIssueKind.network);
      _reconciliationState = OfflineReconciliationState.failed;
    } on CoreProtocolException {
      if (_disposed) {
        return;
      }
      _loadIssue = const ProfileIssue(ProfileIssueKind.unexpectedResponse);
      _reconciliationState = OfflineReconciliationState.failed;
    } catch (_) {
      if (_disposed) {
        return;
      }
      _loadIssue = const ProfileIssue(ProfileIssueKind.generic);
      _reconciliationState = OfflineReconciliationState.failed;
    } finally {
      _hasLoaded = true;
      _isLoading = false;
      _notify();
    }
  }

  void _onConnectivityChange(ConnectionStatus status) {
    final bool offline = status == ConnectionStatus.offline;
    if (_connection == status) {
      return;
    }
    _connection = status;
    if (offline) {
      _reconciliationState = OfflineReconciliationState.offline;
      _notify();
      return;
    }
    _reconciliationState = OfflineReconciliationState.reconciling;
    _notify();
    unawaited(refresh());
  }

  Future<void> _loadCache() async {
    final OfflineCache? cache = offlineCache;
    if (cache == null) {
      return;
    }
    OfflineCacheEntry? entry;
    try {
      entry = await cache.readReadView(_cacheKey);
    } catch (_) {
      entry = null;
    }
    if (_disposed || entry == null) {
      return;
    }
    try {
      final Object? raw = entry.payload['ownerProfile'];
      if (raw is Map) {
        final OwnerProfile cached = OwnerProfile.fromJson(
          raw,
          contractId: 'C-018',
        );
        final bool preserveDrafts = _profile != null && hasUnsavedChanges;
        _profile = cached;
        if (!preserveDrafts) {
          _syncDraftsFromProfile();
        }
      }
    } catch (_) {
      // A malformed display cache is discarded; live reads remain authoritative.
      await _removeCache();
    }
  }

  Future<void> _saveCache() async {
    final OfflineCache? cache = offlineCache;
    final OwnerProfile? current = _profile;
    if (cache == null || current == null) {
      return;
    }
    try {
      await cache.saveReadView(
        key: _cacheKey,
        payload: <String, Object?>{'ownerProfile': current.toJson()},
      );
    } catch (_) {
      // Display cache persistence never blocks a confirmed server operation.
    }
  }

  Future<void> _removeCache() async {
    final OfflineCache? cache = offlineCache;
    if (cache == null) {
      return;
    }
    try {
      await cache.remove(_cacheKey);
    } catch (_) {
      // Cache cleanup is best effort; state is already cleared in memory.
    }
  }

  void _syncDraftsFromProfile() {
    final OwnerProfile? current = _profile;
    if (current == null) {
      return;
    }
    _availabilityDraft = current.availabilityText;
    _preferencesDraft = current.preferencesText;
    _boundariesDraft = current.boundariesText;
  }

  // ---------------------------------------------------------------------------
  // Save (C-018)
  // ---------------------------------------------------------------------------

  /// Saves availability, preferences, and boundaries through C-018.
  ///
  /// Empty drafts are valid and save the profile as empty (`FEAT-006` edge
  /// case). A failed save keeps the previous server values and the unsaved
  /// drafts for retry.
  Future<ProfileActionResult> saveProfile() async {
    if (_disposed) {
      return const ProfileActionResult.failure(
        ProfileIssue(ProfileIssueKind.generic),
      );
    }
    if (_isSaving) {
      return const ProfileActionResult.failure(
        ProfileIssue(ProfileIssueKind.busy),
      );
    }
    final OfflineWriteDecision decision = writeDecision(
      OfflineActionKind.ownerProfileMutation,
    );
    if (!decision.isAllowed) {
      final ProfileIssue issue = _issueForDecision(decision);
      _saveIssue = issue;
      _notify();
      return ProfileActionResult.failure(issue);
    }
    if (_profile == null) {
      const ProfileIssue issue = ProfileIssue(ProfileIssueKind.notLoaded);
      _saveIssue = issue;
      _notify();
      return const ProfileActionResult.failure(issue);
    }
    final String availability = _availabilityDraft.trim();
    final String preferences = _preferencesDraft.trim();
    final String boundaries = _boundariesDraft.trim();
    final ProfileIssue? validation = _validate(
      availability: availability,
      preferences: preferences,
      boundaries: boundaries,
    );
    if (validation != null) {
      _saveIssue = validation;
      _notify();
      return ProfileActionResult.failure(validation);
    }
    _isSaving = true;
    _saveIssue = null;
    _notify();
    try {
      final OwnerProfile updated = await coreClient.updateOwnerProfile(
        OwnerProfileUpdate(
          availabilityText: availability,
          preferencesText: preferences,
          boundariesText: boundaries,
        ),
      );
      if (_disposed) {
        return const ProfileActionResult.failure(
          ProfileIssue(ProfileIssueKind.generic),
        );
      }
      _profile = updated;
      _syncDraftsFromProfile();
      _saveIssue = null;
      await _saveCache();
      return const ProfileActionResult.success();
    } on CoreApiException catch (error) {
      final ProfileIssue issue = _issueForCore(error);
      if (!_disposed) {
        _saveIssue = issue;
      }
      return ProfileActionResult.failure(issue);
    } on CoreTransportException {
      const ProfileIssue issue = ProfileIssue(ProfileIssueKind.network);
      if (!_disposed) {
        _saveIssue = issue;
      }
      return const ProfileActionResult.failure(issue);
    } on CoreProtocolException {
      const ProfileIssue issue = ProfileIssue(
        ProfileIssueKind.unexpectedResponse,
      );
      if (!_disposed) {
        _saveIssue = issue;
      }
      return const ProfileActionResult.failure(issue);
    } catch (_) {
      const ProfileIssue issue = ProfileIssue(ProfileIssueKind.generic);
      if (!_disposed) {
        _saveIssue = issue;
      }
      return const ProfileActionResult.failure(issue);
    } finally {
      _isSaving = false;
      _notify();
    }
  }

  /// Retries the failed owner profile save with the preserved drafts.
  Future<ProfileActionResult> retrySave() => saveProfile();

  ProfileIssue? _validate({
    required String availability,
    required String preferences,
    required String boundaries,
  }) {
    if (availability.length > fieldMaxLength) {
      return const ProfileIssue(ProfileIssueKind.availabilityTooLong);
    }
    if (preferences.length > fieldMaxLength) {
      return const ProfileIssue(ProfileIssueKind.preferencesTooLong);
    }
    if (boundaries.length > fieldMaxLength) {
      return const ProfileIssue(ProfileIssueKind.boundariesTooLong);
    }
    return null;
  }

  ProfileIssue _issueForCore(CoreApiException error) {
    if (error.isUnauthorized || error.sessionEnded) {
      return const ProfileIssue(ProfileIssueKind.unauthorized);
    }
    if (error.isForbidden) {
      return const ProfileIssue(ProfileIssueKind.permissionDenied);
    }
    if (error.isNotFound) {
      return const ProfileIssue(ProfileIssueKind.notFound);
    }
    if (error.isConflict) {
      return const ProfileIssue(ProfileIssueKind.conflict);
    }
    if (error.isThrottled) {
      return ProfileIssue(
        ProfileIssueKind.throttled,
        retryAfterSeconds: error.retryAfterSeconds,
      );
    }
    if (error.isServerError || error.isRetryable) {
      return const ProfileIssue(ProfileIssueKind.serviceUnavailable);
    }
    return const ProfileIssue(ProfileIssueKind.generic);
  }

  ProfileIssue _issueForDecision(OfflineWriteDecision decision) {
    return switch (decision.blockReason) {
      OfflineBlockReason.offline => const ProfileIssue(
        ProfileIssueKind.offline,
      ),
      OfflineBlockReason.awaitingReconciliation => const ProfileIssue(
        ProfileIssueKind.awaitingRefresh,
      ),
      OfflineBlockReason.reconciliationFailed => const ProfileIssue(
        ProfileIssueKind.reconciliationFailed,
      ),
      null => const ProfileIssue(ProfileIssueKind.generic),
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
