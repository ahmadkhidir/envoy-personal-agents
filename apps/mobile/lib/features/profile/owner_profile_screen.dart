/// Screen 14 Owner Profile (`/profile`;
/// `docs/Envoy/screens/14-owner-profile.md`; `FEAT-006`; `C-018`;
/// `docs/Envoy/user-flow/01-prepare-personal-agent.md` Flow 1).
///
/// The owner profile form owns the first view as the screen's Visual Focus:
/// editing availability, preferences, and boundaries, saving them through
/// C-018, and linking to Agent Controls for the policy limits that apply. The
/// empty state shows the no owner profile route illustration with the
/// availability field action. Every declared state composes the shared theme,
/// navigation shell, form fields, state views, notices, and feedback.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_routes.dart';
import '../../core/offline/offline.dart';
import '../../core/providers.dart';
import '../../l10n/l10n.dart';
import '../../theme/theme.dart';
import '../../widgets/widgets.dart';
import 'l10n/profile_l10n.dart';
import 'profile_controller.dart';
import 'profile_messages.dart';

/// Route builder for `AppRoutes.ownerProfile` (`/profile`).
Widget ownerProfileRoute(BuildContext context, Map<String, String> parameters) {
  return const OwnerProfileScreen();
}

/// Screen 14 Owner Profile.
class OwnerProfileScreen extends ConsumerStatefulWidget {
  const OwnerProfileScreen({super.key, this.controller, this.onNavigate});

  /// Optional injected controller for deterministic widget tests. When null,
  /// the screen builds one from the app providers and owns its lifecycle.
  final ProfileController? controller;

  /// Navigation callback for declared routes. Defaults to `go_router` when
  /// present.
  final ValueChanged<String>? onNavigate;

  @override
  ConsumerState<OwnerProfileScreen> createState() => _OwnerProfileScreenState();
}

class _OwnerProfileScreenState extends ConsumerState<OwnerProfileScreen> {
  late final ProfileController _controller;
  late final bool _ownsController;
  late final TextEditingController _availabilityField;
  late final TextEditingController _preferencesField;
  late final TextEditingController _boundariesField;
  late final FocusNode _availabilityFocus;
  late final FocusNode _preferencesFocus;
  late final FocusNode _boundariesFocus;

  @override
  void initState() {
    super.initState();
    _availabilityField = TextEditingController();
    _preferencesField = TextEditingController();
    _boundariesField = TextEditingController();
    _availabilityFocus = FocusNode();
    _preferencesFocus = FocusNode();
    _boundariesFocus = FocusNode();
    final ProfileController? injected = widget.controller;
    if (injected != null) {
      _controller = injected;
      _ownsController = false;
    } else {
      _controller = ProfileController(
        coreClient: ref.read(coreServiceClientProvider),
        connectivityMonitor: ref.read(connectivityMonitorProvider),
        offlineCache: ref.read(offlineCacheProvider),
      );
      _ownsController = true;
    }
    _controller.addListener(_onControllerChanged);
    _syncFields();
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      if (!mounted) {
        return;
      }
      unawaited(_controller.initialize());
    });
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    if (_ownsController) {
      _controller.dispose();
    }
    _availabilityField.dispose();
    _preferencesField.dispose();
    _boundariesField.dispose();
    _availabilityFocus.dispose();
    _preferencesFocus.dispose();
    _boundariesFocus.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) {
      return;
    }
    _syncFields();
    setState(() {});
  }

  void _syncFields() {
    _syncText(_availabilityField, _controller.availabilityDraft);
    _syncText(_preferencesField, _controller.preferencesDraft);
    _syncText(_boundariesField, _controller.boundariesDraft);
  }

  void _syncText(TextEditingController field, String value) {
    if (field.text == value) {
      return;
    }
    field.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  void _navigate(String route) {
    final ValueChanged<String>? callback = widget.onNavigate;
    if (callback != null) {
      callback(route);
      return;
    }
    GoRouter.maybeOf(context)?.go(route);
  }

  Future<void> _save() async {
    final ProfileActionResult result = await _controller.saveProfile();
    if (!mounted || !result.isSuccess) {
      return;
    }
    final ProfileLocalizations l10n = context.profileL10n;
    ScaffoldMessenger.of(context).clearSnackBars();
    EnvoyFeedback.show(
      context,
      message: l10n.profileSaved,
      tone: EnvoyStatusTone.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ProfileLocalizations l10n = context.profileL10n;
    final EnvoySpacing spacing = context.spacing;

    return EnvoyNavigationShell(
      title: l10n.profileTitle,
      selectedRoute: AppRoutes.ownerProfile,
      onNavigate: _navigate,
      scrollable: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ..._buildStatusNotices(context, l10n),
          _buildContent(context, l10n),
          SizedBox(height: spacing.space4),
        ],
      ),
    );
  }

  List<Widget> _buildStatusNotices(
    BuildContext context,
    ProfileLocalizations l10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    final List<Widget> notices = <Widget>[];
    if (_controller.isOffline) {
      notices.add(
        EnvoyOfflineNotice(
          key: const ValueKey<String>('profile-offline-notice'),
          title: l10n.profileOfflineTitle,
          message: _controller.profile != null
              ? l10n.profileOfflineMessage
              : l10n.profileOfflineNoCacheMessage,
          blockedActionsReason: _controller.profile != null
              ? l10n.profileOfflineBlockedReason
              : null,
        ),
      );
      notices.add(SizedBox(height: spacing.space4));
    }
    final ProfileIssue? loadIssue = _controller.loadIssue;
    if (loadIssue != null &&
        _controller.profile != null &&
        !_controller.isOffline) {
      notices.add(
        EnvoyNoticeBanner(
          key: const ValueKey<String>('profile-refresh-error'),
          title: l10n.profileRefreshErrorTitle,
          message: profileIssueMessage(l10n, loadIssue),
          tone: EnvoyStatusTone.danger,
          actionLabel: _controller.canRetryLoad
              ? context.l10n.commonRetry
              : null,
          onAction: _controller.canRetryLoad
              ? () => unawaited(_controller.refresh())
              : null,
        ),
      );
      notices.add(SizedBox(height: spacing.space4));
    }
    return notices;
  }

  Widget _buildContent(BuildContext context, ProfileLocalizations l10n) {
    final EnvoySpacing spacing = context.spacing;
    final bool awaitingInitialLoad =
        _controller.isInitialLoading ||
        (!_controller.hasLoaded &&
            _controller.profile == null &&
            _controller.loadIssue == null);
    if (awaitingInitialLoad) {
      return EnvoyCard(
        key: const ValueKey<String>('profile-loading'),
        child: EnvoyLoadingView(message: l10n.profileLoading),
      );
    }
    if (_controller.profile == null) {
      if (_controller.isOffline) {
        return _buildOfflineUnavailable(context, l10n);
      }
      final ProfileIssue issue =
          _controller.loadIssue ?? const ProfileIssue(ProfileIssueKind.generic);
      return EnvoyCard(
        key: const ValueKey<String>('profile-load-error'),
        child: EnvoyErrorView(
          title: l10n.profileLoadErrorTitle,
          message: profileIssueMessage(l10n, issue),
          retryLabel: context.l10n.commonRetry,
          onRetry: _controller.canRetryLoad
              ? () => unawaited(_controller.refresh())
              : null,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _buildForm(context, l10n),
        SizedBox(height: spacing.space4),
        _buildPolicyNote(context, l10n),
      ],
    );
  }

  Widget _buildOfflineUnavailable(
    BuildContext context,
    ProfileLocalizations l10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    return EnvoyCard(
      key: const ValueKey<String>('profile-offline-unavailable'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ExcludeSemantics(
            child: Icon(
              LucideIcons.wifiOff,
              size: context.sizing.iconLg,
              color: context.colors.neutral700,
            ),
          ),
          SizedBox(height: spacing.space3),
          Text(
            l10n.profileOfflineTitle,
            textAlign: TextAlign.center,
            style: context.typography.heading.copyWith(
              color: context.colors.textPrimary,
            ),
          ),
          SizedBox(height: spacing.space1),
          Text(
            l10n.profileOfflineNoCacheMessage,
            textAlign: TextAlign.center,
            style: context.typography.body.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildForm(BuildContext context, ProfileLocalizations l10n) {
    final EnvoySpacing spacing = context.spacing;
    final EnvoyColors colors = context.colors;
    final EnvoyTypography typography = context.typography;
    final bool offline = _controller.isOffline;
    final bool saving = _controller.isSaving;
    final bool editable = !saving;
    final ProfileIssue? saveIssue = _controller.saveIssue;
    final String? availabilityError =
        saveIssue?.kind == ProfileIssueKind.availabilityTooLong
        ? profileIssueMessage(l10n, saveIssue!)
        : null;
    final String? preferencesError =
        saveIssue?.kind == ProfileIssueKind.preferencesTooLong
        ? profileIssueMessage(l10n, saveIssue!)
        : null;
    final String? boundariesError =
        saveIssue?.kind == ProfileIssueKind.boundariesTooLong
        ? profileIssueMessage(l10n, saveIssue!)
        : null;
    final bool isValidationIssue =
        availabilityError != null ||
        preferencesError != null ||
        boundariesError != null;
    final OfflineWriteDecision decision = _controller.writeDecision(
      OfflineActionKind.ownerProfileMutation,
    );
    final bool showBlockedReason =
        !decision.isAllowed && !offline && _controller.hasUnsavedChanges;

    return EnvoyCard(
      key: const ValueKey<String>('profile-form'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            l10n.profileLead,
            style: typography.bodyLarge.copyWith(color: colors.textSecondary),
          ),
          if (_controller.isProfileEmpty &&
              !_controller.hasUnsavedChanges) ...<Widget>[
            SizedBox(height: spacing.space4),
            EnvoyEmptyView(
              key: const ValueKey<String>('profile-empty'),
              illustration: EnvoyRouteAsset.noOwnerProfileRoute,
              title: l10n.profileEmptyTitle,
              message: l10n.profileEmptyMessage,
              actionLabel: l10n.profileEmptyAction,
              onAction: () => _availabilityFocus.requestFocus(),
            ),
            Divider(height: context.sizing.focusRingWidth),
          ] else
            SizedBox(height: spacing.space4),
          EnvoyTextField(
            key: const ValueKey<String>('profile-availability-field'),
            label: l10n.profileAvailabilityLabel,
            helper: l10n.profileAvailabilityHelper,
            controller: _availabilityField,
            focusNode: _availabilityFocus,
            enabled: editable,
            readOnly: offline,
            onChanged: _controller.setAvailabilityDraft,
            errorText: availabilityError,
            maxLength: ProfileController.fieldMaxLength,
            maxLines: 4,
            minLines: 3,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.next,
          ),
          SizedBox(height: spacing.space3),
          EnvoyTextField(
            key: const ValueKey<String>('profile-preferences-field'),
            label: l10n.profilePreferencesLabel,
            helper: l10n.profilePreferencesHelper,
            controller: _preferencesField,
            focusNode: _preferencesFocus,
            enabled: editable,
            readOnly: offline,
            onChanged: _controller.setPreferencesDraft,
            errorText: preferencesError,
            maxLength: ProfileController.fieldMaxLength,
            maxLines: 4,
            minLines: 3,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.next,
          ),
          SizedBox(height: spacing.space3),
          EnvoyTextField(
            key: const ValueKey<String>('profile-boundaries-field'),
            label: l10n.profileBoundariesLabel,
            helper: l10n.profileBoundariesHelper,
            controller: _boundariesField,
            focusNode: _boundariesFocus,
            enabled: editable,
            readOnly: offline,
            onChanged: _controller.setBoundariesDraft,
            errorText: boundariesError,
            maxLength: ProfileController.fieldMaxLength,
            maxLines: 4,
            minLines: 3,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _boundariesFocus.unfocus(),
          ),
          SizedBox(height: spacing.space4),
          EnvoyPrimaryButton(
            key: const ValueKey<String>('profile-save'),
            label: saving ? l10n.profileSaving : l10n.profileSaveAction,
            loading: saving,
            onPressed: _controller.canSave ? () => unawaited(_save()) : null,
            expand: true,
          ),
          if (showBlockedReason) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyBlockedActionReason(
              key: const ValueKey<String>('profile-save-blocked-reason'),
              reason: profileBlockedReason(l10n, decision.blockReason),
            ),
          ],
          if (saveIssue != null && !isValidationIssue) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              key: const ValueKey<String>('profile-save-error'),
              title: l10n.profileSaveErrorTitle,
              message: profileIssueMessage(l10n, saveIssue),
              tone: EnvoyStatusTone.danger,
              actionLabel: _controller.canRetrySave
                  ? context.l10n.commonRetry
                  : null,
              onAction: _controller.canRetrySave
                  ? () => unawaited(_save())
                  : null,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPolicyNote(BuildContext context, ProfileLocalizations l10n) {
    final EnvoySpacing spacing = context.spacing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          l10n.profilePolicyNote,
          key: const ValueKey<String>('profile-policy-note'),
          style: context.typography.caption.copyWith(
            color: context.colors.textSecondary,
          ),
        ),
        SizedBox(height: spacing.space1),
        EnvoyTextButton(
          key: const ValueKey<String>('profile-policy-link'),
          label: l10n.profilePolicyLink,
          icon: LucideIcons.slidersHorizontal,
          onPressed: () => _navigate(AppRoutes.agentControls),
        ),
      ],
    );
  }
}
