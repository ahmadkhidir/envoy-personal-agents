/// Screen 13: Settings (`/settings`;
/// `docs/Envoy/screens/13-settings.md`; `FEAT-014`, `FEAT-013`;
/// `C-006`, `C-007`, `C-008`, `C-011`–`C-018`, `C-053`;
/// `docs/Envoy/user-flow/06-manage-account-and-safety.md` Flow 6).
///
/// Account details own the first view as the screen's Visual Focus. Sign-in
/// security, active sessions, legal documents, privacy requests, declared
/// destination links, and account lifecycle stay in separated sections. Every
/// declared state composes the shared theme tokens, navigation shell, state
/// views, notices, confirmation overlay, and legal overlay.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_routes.dart';
import '../../app/app_shell_controller.dart';
import '../../core/auth/auth.dart';
import '../../core/contracts/contracts.dart';
import '../../core/offline/offline.dart';
import '../../core/platform/platform.dart';
import '../../core/providers.dart';
import '../../l10n/l10n.dart';
import '../../theme/theme.dart';
import '../../widgets/widgets.dart';
import 'l10n/settings_l10n.dart';
import 'settings_controller.dart';
import 'settings_messages.dart';

/// Route builder for `AppRoutes.settings` (`/settings`).
Widget settingsRoute(BuildContext context, Map<String, String> parameters) {
  return const SettingsScreen();
}

class _ActionFailed implements Exception {
  const _ActionFailed();
}

/// Screen 13 Settings.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({
    super.key,
    this.controller,
    this.onNavigate,
    this.exportFileGateway,
    this.notificationSettingsGateway,
    this.deviceRegistrationId,
  });

  /// Optional injected controller for deterministic widget tests. When null,
  /// the screen builds one from the app providers and owns its lifecycle.
  final SettingsController? controller;

  /// Navigation callback for declared routes. Defaults to `go_router` when
  /// present.
  final ValueChanged<String>? onNavigate;

  /// Optional export-delivery boundary for tests.
  final ExportFileGateway? exportFileGateway;

  /// Optional device notification-settings boundary for tests.
  final NotificationSettingsGateway? notificationSettingsGateway;

  /// Optional device push registration id revoked on sign-out (`C-053`).
  final String? deviceRegistrationId;

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final SettingsController _controller;
  late final bool _ownsController;
  late final TextEditingController _displayNameField;
  late final TextEditingController _newEmailField;
  late final TextEditingController _verificationCodeField;
  late final TextEditingController _newCredentialField;

  @override
  void initState() {
    super.initState();
    _displayNameField = TextEditingController();
    _newEmailField = TextEditingController();
    _verificationCodeField = TextEditingController();
    _newCredentialField = TextEditingController();
    final SettingsController? injected = widget.controller;
    if (injected != null) {
      _controller = injected;
      _ownsController = false;
    } else {
      AuthGateway? authGateway;
      try {
        authGateway = ref.read(authGatewayProvider);
      } catch (_) {
        // An isolated widget test may inject a controller only; sign-out then
        // clears the Core session without a provider binding.
        authGateway = null;
      }
      _controller = SettingsController(
        coreClient: ref.read(coreServiceClientProvider),
        authGateway: authGateway,
        notificationSettingsGateway: widget.notificationSettingsGateway,
        exportFileGateway: widget.exportFileGateway,
        connectivityMonitor: ref.read(connectivityMonitorProvider),
        offlineCache: ref.read(offlineCacheProvider),
        deviceRegistrationId: widget.deviceRegistrationId,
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
    _displayNameField.dispose();
    _newEmailField.dispose();
    _verificationCodeField.dispose();
    _newCredentialField.dispose();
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
    _syncText(_displayNameField, _controller.displayNameDraft);
    _syncText(_newEmailField, _controller.newEmailDraft);
    _syncText(_verificationCodeField, _controller.verificationCodeDraft);
    _syncText(_newCredentialField, _controller.newCredentialDraft);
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

  void _showSuccess(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).clearSnackBars();
    EnvoyFeedback.show(
      context,
      message: message,
      tone: EnvoyStatusTone.success,
    );
  }

  Future<void> _runAction(
    Future<SettingsActionResult> Function() action, {
    String? successMessage,
  }) async {
    final SettingsActionResult result = await action();
    if (!mounted) {
      return;
    }
    if (result.isSuccess && successMessage != null) {
      _showSuccess(successMessage);
    }
  }

  Future<void> _submitPrivacy(PrivacyRequestType type) async {
    final SettingsLocalizations l10n = context.settingsL10n;
    final SettingsActionResult result = await _controller.submitPrivacyRequest(
      type,
    );
    if (!mounted || !result.isSuccess) {
      return;
    }
    _showSuccess(
      _controller.lastSubmissionReturnedExisting
          ? l10n.settingsPrivacyExistingNotice
          : l10n.settingsPrivacySubmittedNotice,
    );
  }

  Future<void> _downloadExport(String requestId) async {
    final SettingsLocalizations l10n = context.settingsL10n;
    final SettingsActionResult result = await _controller.downloadExport(
      requestId,
    );
    if (!mounted || !result.isSuccess) {
      return;
    }
    if (_controller.downloadIssue == null) {
      _showSuccess(l10n.settingsDownloadedExport);
    }
  }

  Future<void> _openLegalDocument(LegalAcceptanceStatus status) async {
    await showEnvoyLegalDocumentOverlay(
      context,
      documentType: status.currentDocument.documentType,
      cachedDocument: status.currentDocument,
    );
  }

  Future<void> _acceptLegal(LegalDocumentType type) async {
    final SettingsLocalizations l10n = context.settingsL10n;
    final SettingsActionResult result = await _controller.acceptLegalDocument(
      type,
    );
    if (!mounted || !result.isSuccess) {
      return;
    }
    _refreshShellAfterLegalAccept();
    _showSuccess(l10n.settingsLegalAccepted);
  }

  void _refreshShellAfterLegalAccept() {
    final AppShellController? shell = ref.read(
      activeAppShellControllerProvider,
    );
    if (shell != null && shell.pendingLegalDocuments.isNotEmpty) {
      unawaited(shell.refreshStatus());
    }
  }

  Future<void> _signOut() async {
    final SettingsActionResult result = await _controller.signOut();
    if (!mounted || !result.isSuccess) {
      return;
    }
    _navigate(AppRoutes.signIn);
  }

  Future<void> _confirmDeactivate() async {
    final SettingsLocalizations l10n = context.settingsL10n;
    final String name = _controller.account?.displayName ?? '';
    final bool blocked = !_controller.canManageLifecycle;
    final bool confirmed = await showEnvoyDestructiveConfirmation(
      context,
      title: l10n.settingsDeactivateTitle,
      message: l10n.settingsDeactivateMessage(name),
      consequence: l10n.settingsDeactivateConsequence,
      confirmLabel: l10n.settingsDeactivateConfirm,
      cancelLabel: context.l10n.commonCancel,
      errorMessage: l10n.settingsDeactivateError,
      isOffline: blocked,
      offlineReason: blocked ? _blockedConfirmReason(l10n) : null,
      onConfirm: () async {
        final SettingsActionResult result = await _controller
            .deactivateAccount();
        if (!result.isSuccess) {
          throw const _ActionFailed();
        }
      },
    );
    if (!mounted || !confirmed) {
      return;
    }
    _navigate(AppRoutes.signIn);
  }

  Future<void> _confirmDelete() async {
    final SettingsLocalizations l10n = context.settingsL10n;
    final String name = _controller.account?.displayName ?? '';
    final bool blocked = !_controller.canManageLifecycle;
    final bool confirmed = await showEnvoyDestructiveConfirmation(
      context,
      title: l10n.settingsDeleteTitle,
      message: l10n.settingsDeleteMessage(name),
      consequence: l10n.settingsDeleteConsequence,
      confirmLabel: l10n.settingsDeleteConfirm,
      cancelLabel: context.l10n.commonCancel,
      errorMessage: l10n.settingsDeleteError,
      isOffline: blocked,
      offlineReason: blocked ? _blockedConfirmReason(l10n) : null,
      onConfirm: () async {
        final SettingsActionResult result = await _controller.deleteAccount();
        if (!result.isSuccess) {
          throw const _ActionFailed();
        }
      },
    );
    if (!mounted || !confirmed) {
      return;
    }
    _navigate(AppRoutes.signIn);
  }

  String _blockedConfirmReason(SettingsLocalizations l10n) {
    if (_controller.isOffline) {
      return l10n.settingsOfflineConfirmReason;
    }
    if (_controller.legalReacceptanceRequired) {
      return l10n.settingsLegalGateBlockedReason;
    }
    final OfflineWriteDecision decision = _controller.writeDecision(
      OfflineActionKind.accountMutation,
    );
    return settingsBlockedReason(l10n, decision.blockReason);
  }

  @override
  Widget build(BuildContext context) {
    final SettingsLocalizations l10n = context.settingsL10n;
    final EnvoySpacing spacing = context.spacing;

    return EnvoyNavigationShell(
      title: l10n.settingsTitle,
      selectedRoute: AppRoutes.settings,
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
    SettingsLocalizations l10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    final List<Widget> notices = <Widget>[];
    if (_controller.isOffline) {
      notices.add(
        EnvoyOfflineNotice(
          key: const ValueKey<String>('settings-offline-notice'),
          title: l10n.settingsOfflineTitle,
          message: _controller.account != null
              ? l10n.settingsOfflineMessage
              : l10n.settingsOfflineNoCacheMessage,
          blockedActionsReason: l10n.settingsOfflineBlockedReason,
        ),
      );
      notices.add(SizedBox(height: spacing.space4));
    } else if (_controller.hasLoaded &&
        _controller.account != null &&
        _controller.legalReacceptanceRequired) {
      notices.add(
        EnvoyBlockedActionReason(
          key: const ValueKey<String>('settings-legal-gate-reason'),
          reason: l10n.settingsLegalGateBlockedReason,
        ),
      );
      notices.add(SizedBox(height: spacing.space3));
    }

    final SettingsIssue? loadIssue = _controller.loadIssue;
    if (loadIssue != null && _controller.account != null) {
      notices.add(
        EnvoyNoticeBanner(
          key: const ValueKey<String>('settings-refresh-error'),
          title: l10n.settingsRefreshErrorTitle,
          message: settingsIssueMessage(l10n, loadIssue),
          tone: EnvoyStatusTone.danger,
          actionLabel: _controller.canRetryLoad
              ? context.l10n.commonRetry
              : null,
          onAction: _controller.canRetryLoad
              ? () => unawaited(_controller.refresh())
              : null,
        ),
      );
      notices.add(SizedBox(height: spacing.space3));
    }
    return notices;
  }

  Widget _buildContent(BuildContext context, SettingsLocalizations l10n) {
    final EnvoySpacing spacing = context.spacing;
    if (_controller.isInitialLoading) {
      return EnvoyCard(
        key: const ValueKey<String>('settings-loading'),
        child: EnvoyLoadingView(message: l10n.settingsLoading),
      );
    }
    if (_controller.account == null) {
      if (_controller.isOffline) {
        return EnvoyCard(
          key: const ValueKey<String>('settings-offline-unavailable'),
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
                l10n.settingsOfflineTitle,
                textAlign: TextAlign.center,
                style: context.typography.heading.copyWith(
                  color: context.colors.textPrimary,
                ),
              ),
              SizedBox(height: spacing.space1),
              Text(
                l10n.settingsOfflineNoCacheMessage,
                textAlign: TextAlign.center,
                style: context.typography.body.copyWith(
                  color: context.colors.textSecondary,
                ),
              ),
            ],
          ),
        );
      }
      final SettingsIssue issue =
          _controller.loadIssue ??
          const SettingsIssue(SettingsIssueKind.generic);
      return EnvoyCard(
        key: const ValueKey<String>('settings-load-error'),
        child: EnvoyErrorView(
          title: l10n.settingsLoadErrorTitle,
          message: settingsIssueMessage(l10n, issue),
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
        _buildAccountDetails(context, l10n),
        SizedBox(height: spacing.space5),
        _buildSecurity(context, l10n),
        SizedBox(height: spacing.space5),
        _buildSessions(context, l10n),
        SizedBox(height: spacing.space5),
        _buildLegalDocuments(context, l10n),
        SizedBox(height: spacing.space5),
        _buildPrivacyRequests(context, l10n),
        SizedBox(height: spacing.space5),
        _buildNavigation(context, l10n),
        SizedBox(height: spacing.space5),
        _buildLifecycle(context, l10n),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Account details
  // ---------------------------------------------------------------------------

  Widget _buildAccountDetails(
    BuildContext context,
    SettingsLocalizations l10n,
  ) {
    final AccountView? account = _controller.account;
    if (account == null) {
      return const SizedBox.shrink();
    }
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    final bool canMutate =
        _controller.canChangeEmail && !_controller.isSubmitting;
    final SettingsIssue? profileIssue = _controller.profileIssue;
    final String? displayNameError =
        profileIssue?.kind == SettingsIssueKind.displayNameRequired ||
            profileIssue?.kind == SettingsIssueKind.displayNameTooLong
        ? settingsIssueMessage(l10n, profileIssue!)
        : null;
    final String? localeError =
        profileIssue?.kind == SettingsIssueKind.localeRequired ||
            profileIssue?.kind == SettingsIssueKind.localeTooLong
        ? settingsIssueMessage(l10n, profileIssue!)
        : null;
    final String rawLocale = _controller.localeDraft.trim().isNotEmpty
        ? _controller.localeDraft.trim()
        : account.locale.trim();
    final String selectedLocale = rawLocale.isEmpty
        ? defaultEnvoyLocaleTag
        : rawLocale;
    final List<EnvoyLocaleOption> localeOptions = envoyLocaleOptionsFor(
      context.l10n,
      selectedLocale,
    );
    final String? pendingEmail = account.pendingEmail;
    final SettingsIssue? emailIssue = _controller.emailIssue;
    final SettingsIssue? resendIssue = _controller.resendIssue;
    final SettingsIssue? cancelIssue = _controller.cancelIssue;
    final SettingsIssue? codeIssue = _controller.codeIssue;

    return EnvoyCard(
      key: const ValueKey<String>('settings-account-details'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _SectionHeading(
            title: l10n.settingsAccountDetailsHeading,
            description: l10n.settingsAccountDetailsDescription,
          ),
          SizedBox(height: spacing.space4),
          EnvoyTextField(
            key: const ValueKey<String>('settings-display-name-field'),
            label: l10n.settingsDisplayNameLabel,
            controller: _displayNameField,
            enabled: canMutate,
            onChanged: _controller.setDisplayNameDraft,
            errorText: displayNameError,
            maxLength: 100,
            textInputAction: TextInputAction.next,
            autofillHints: const <String>[AutofillHints.name],
          ),
          SizedBox(height: spacing.space3),
          EnvoySelectField(
            key: const ValueKey<String>('settings-locale-field'),
            label: l10n.settingsLocaleLabel,
            helper: l10n.settingsLocaleHelper,
            value: selectedLocale,
            enabled: canMutate,
            errorText: localeError,
            options: <EnvoySelectOption>[
              for (final EnvoyLocaleOption option in localeOptions)
                EnvoySelectOption(value: option.value, label: option.label),
            ],
            onChanged: canMutate ? _controller.setLocaleDraft : null,
          ),
          SizedBox(height: spacing.space4),
          EnvoyPrimaryButton(
            key: const ValueKey<String>('settings-save-profile'),
            label: _controller.isSavingProfile
                ? l10n.settingsSavingProfile
                : l10n.settingsSaveProfileAction,
            loading: _controller.isSavingProfile,
            onPressed: _controller.canSaveProfile
                ? () => unawaited(
                    _runAction(
                      _controller.saveProfile,
                      successMessage: l10n.settingsProfileSaved,
                    ),
                  )
                : null,
            expand: true,
          ),
          if (profileIssue != null) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              key: const ValueKey<String>('settings-profile-error'),
              title: l10n.settingsProfileErrorTitle,
              message: settingsIssueMessage(l10n, profileIssue),
              tone: EnvoyStatusTone.danger,
              actionLabel: _controller.canSaveProfile
                  ? context.l10n.commonRetry
                  : null,
              onAction: _controller.canSaveProfile
                  ? () => unawaited(
                      _runAction(
                        _controller.retryProfileSave,
                        successMessage: l10n.settingsProfileSaved,
                      ),
                    )
                  : null,
            ),
          ],
          SizedBox(height: spacing.space5),
          Divider(height: context.sizing.focusRingWidth),
          SizedBox(height: spacing.space4),
          Text(
            l10n.settingsCurrentEmailLabel,
            style: typography.label.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.space1),
          Text(
            account.email,
            key: const ValueKey<String>('settings-current-email'),
            style: typography.body.copyWith(color: colors.textPrimary),
          ),
          SizedBox(height: spacing.space1),
          Text(
            account.emailVerifiedAt == null
                ? l10n.settingsEmailNotVerified
                : l10n.settingsEmailVerifiedAt(
                    context.formats.dateTime(account.emailVerifiedAt!),
                  ),
            style: typography.caption.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.space4),
          Text(
            l10n.settingsEmailChangeHeading,
            style: typography.label.copyWith(color: colors.textPrimary),
          ),
          SizedBox(height: spacing.space3),
          if (pendingEmail != null && pendingEmail.isNotEmpty) ...<Widget>[
            EnvoyNoticeBanner(
              key: const ValueKey<String>('settings-pending-email'),
              title: l10n.settingsPendingEmailTitle,
              message: l10n.settingsPendingEmailMessage(pendingEmail),
              tone: EnvoyStatusTone.info,
              icon: LucideIcons.mailCheck,
              liveRegion: false,
            ),
            SizedBox(height: spacing.space3),
            Wrap(
              spacing: spacing.space2,
              runSpacing: spacing.space2,
              children: <Widget>[
                EnvoySecondaryButton(
                  key: const ValueKey<String>('settings-resend-code'),
                  label: _controller.isResendingEmail
                      ? l10n.settingsResendingCode
                      : l10n.settingsResendCodeAction,
                  loading: _controller.isResendingEmail,
                  onPressed:
                      _controller.canChangeEmail && !_controller.isSubmitting
                      ? () => unawaited(
                          _runAction(
                            _controller.resendPendingEmail,
                            successMessage: l10n.settingsEmailCodeResent,
                          ),
                        )
                      : null,
                ),
                EnvoyTextButton(
                  key: const ValueKey<String>('settings-cancel-email-change'),
                  label: _controller.isCancellingEmail
                      ? l10n.settingsCancellingEmailChange
                      : l10n.settingsCancelEmailChangeAction,
                  loading: _controller.isCancellingEmail,
                  onPressed:
                      _controller.canChangeEmail && !_controller.isSubmitting
                      ? () => unawaited(
                          _runAction(
                            _controller.cancelPendingEmail,
                            successMessage: l10n.settingsEmailChangeCancelled,
                          ),
                        )
                      : null,
                ),
              ],
            ),
            SizedBox(height: spacing.space3),
            EnvoyVerificationCodeField(
              key: const ValueKey<String>('settings-verification-code-field'),
              label: l10n.settingsVerificationCodeLabel,
              controller: _verificationCodeField,
              enabled: canMutate,
              onChanged: _controller.setVerificationCodeDraft,
              errorText: codeIssue?.kind == SettingsIssueKind.codeRequired
                  ? settingsIssueMessage(l10n, codeIssue!)
                  : null,
            ),
            SizedBox(height: spacing.space3),
            EnvoyPrimaryButton(
              key: const ValueKey<String>('settings-verify-email'),
              label: _controller.isVerifyingEmail
                  ? l10n.settingsVerifyingEmail
                  : l10n.settingsVerifyEmailAction,
              loading: _controller.isVerifyingEmail,
              onPressed: _controller.canChangeEmail && !_controller.isSubmitting
                  ? () => unawaited(
                      _runAction(
                        _controller.verifyPendingEmail,
                        successMessage: l10n.settingsEmailVerified,
                      ),
                    )
                  : null,
              expand: true,
            ),
            if (resendIssue != null) ...<Widget>[
              SizedBox(height: spacing.space3),
              EnvoyNoticeBanner(
                key: const ValueKey<String>('settings-resend-error'),
                title: l10n.settingsResendErrorTitle,
                message: settingsIssueMessage(l10n, resendIssue),
                tone: EnvoyStatusTone.danger,
                actionLabel:
                    _controller.canChangeEmail && !_controller.isSubmitting
                    ? context.l10n.commonRetry
                    : null,
                onAction:
                    _controller.canChangeEmail && !_controller.isSubmitting
                    ? () => unawaited(
                        _runAction(
                          _controller.retryResendEmail,
                          successMessage: l10n.settingsEmailCodeResent,
                        ),
                      )
                    : null,
              ),
            ],
            if (cancelIssue != null) ...<Widget>[
              SizedBox(height: spacing.space3),
              EnvoyNoticeBanner(
                key: const ValueKey<String>('settings-cancel-error'),
                title: l10n.settingsCancelErrorTitle,
                message: settingsIssueMessage(l10n, cancelIssue),
                tone: EnvoyStatusTone.danger,
                actionLabel:
                    _controller.canChangeEmail && !_controller.isSubmitting
                    ? context.l10n.commonRetry
                    : null,
                onAction:
                    _controller.canChangeEmail && !_controller.isSubmitting
                    ? () => unawaited(
                        _runAction(
                          _controller.retryCancelEmail,
                          successMessage: l10n.settingsEmailChangeCancelled,
                        ),
                      )
                    : null,
              ),
            ],
            if (codeIssue != null) ...<Widget>[
              SizedBox(height: spacing.space3),
              EnvoyNoticeBanner(
                key: const ValueKey<String>('settings-code-error'),
                title: l10n.settingsCodeErrorTitle,
                message: settingsIssueMessage(l10n, codeIssue),
                tone: EnvoyStatusTone.danger,
                actionLabel:
                    _controller.canChangeEmail && !_controller.isSubmitting
                    ? context.l10n.commonRetry
                    : null,
                onAction:
                    _controller.canChangeEmail && !_controller.isSubmitting
                    ? () => unawaited(
                        _runAction(
                          _controller.retryVerifyEmail,
                          successMessage: l10n.settingsEmailVerified,
                        ),
                      )
                    : null,
              ),
            ],
          ] else ...<Widget>[
            EnvoyTextField(
              key: const ValueKey<String>('settings-new-email-field'),
              label: l10n.settingsNewEmailLabel,
              controller: _newEmailField,
              enabled: canMutate,
              onChanged: _controller.setNewEmailDraft,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              autofillHints: const <String>[AutofillHints.email],
              errorText:
                  emailIssue?.kind == SettingsIssueKind.emailRequired ||
                      emailIssue?.kind == SettingsIssueKind.emailInvalid
                  ? settingsIssueMessage(l10n, emailIssue!)
                  : null,
            ),
            SizedBox(height: spacing.space3),
            EnvoySecondaryButton(
              key: const ValueKey<String>('settings-send-email-code'),
              label: _controller.isStartingEmailChange
                  ? l10n.settingsSendingCode
                  : l10n.settingsSendVerificationCodeAction,
              loading: _controller.isStartingEmailChange,
              onPressed: _controller.canChangeEmail && !_controller.isSubmitting
                  ? () => unawaited(
                      _runAction(
                        _controller.startEmailChange,
                        successMessage: l10n.settingsEmailCodeSent,
                      ),
                    )
                  : null,
              expand: true,
            ),
          ],
          if (emailIssue != null &&
              pendingEmail != null &&
              pendingEmail.isNotEmpty) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              key: const ValueKey<String>('settings-email-error'),
              title: l10n.settingsEmailErrorTitle,
              message: settingsIssueMessage(l10n, emailIssue),
              tone: EnvoyStatusTone.danger,
              actionLabel:
                  _controller.canChangeEmail && !_controller.isSubmitting
                  ? context.l10n.commonRetry
                  : null,
              onAction: _controller.canChangeEmail && !_controller.isSubmitting
                  ? () => unawaited(
                      _runAction(
                        _controller.retryEmailChange,
                        successMessage: l10n.settingsEmailCodeSent,
                      ),
                    )
                  : null,
            ),
          ],
          if (emailIssue != null &&
              (pendingEmail == null || pendingEmail.isEmpty)) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              key: const ValueKey<String>('settings-email-error'),
              title: l10n.settingsEmailErrorTitle,
              message: settingsIssueMessage(l10n, emailIssue),
              tone: EnvoyStatusTone.danger,
              actionLabel:
                  _controller.canChangeEmail && !_controller.isSubmitting
                  ? context.l10n.commonRetry
                  : null,
              onAction: _controller.canChangeEmail && !_controller.isSubmitting
                  ? () => unawaited(
                      _runAction(
                        _controller.retryEmailChange,
                        successMessage: l10n.settingsEmailCodeSent,
                      ),
                    )
                  : null,
            ),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Sign-in security
  // ---------------------------------------------------------------------------

  Widget _buildSecurity(BuildContext context, SettingsLocalizations l10n) {
    final AccountView? account = _controller.account;
    if (account == null) {
      return const SizedBox.shrink();
    }
    final EnvoySpacing spacing = context.spacing;
    final EnvoyColors colors = context.colors;
    final EnvoyTypography typography = context.typography;
    final SettingsIssue? mfaIssue = _controller.mfaIssue;
    final SettingsIssue? credentialIssue = _controller.credentialIssue;
    final bool canMutate =
        _controller.canChangeMfa && !_controller.isSubmitting;

    return EnvoyCard(
      key: const ValueKey<String>('settings-security'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _SectionHeading(title: l10n.settingsSecurityHeading),
          SizedBox(height: spacing.space3),
          Material(
            type: MaterialType.transparency,
            child: EnvoySwitchRow(
              key: const ValueKey<String>('settings-mfa-switch'),
              title: l10n.settingsMfaTitle,
              description: l10n.settingsMfaDescription,
              value: _controller.isMfaEnabled,
              onChanged: canMutate
                  ? (bool enabled) => unawaited(
                      _runAction(
                        () => _controller.setMfaEnabled(enabled),
                        successMessage: l10n.settingsMfaUpdated,
                      ),
                    )
                  : null,
            ),
          ),
          if (mfaIssue != null) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              key: const ValueKey<String>('settings-mfa-error'),
              title: l10n.settingsMfaErrorTitle,
              message: settingsIssueMessage(l10n, mfaIssue),
              tone: EnvoyStatusTone.danger,
              actionLabel: _controller.canChangeMfa && !_controller.isSubmitting
                  ? context.l10n.commonRetry
                  : null,
              onAction: _controller.canChangeMfa && !_controller.isSubmitting
                  ? () => unawaited(
                      _runAction(
                        _controller.retryMfa,
                        successMessage: l10n.settingsMfaUpdated,
                      ),
                    )
                  : null,
            ),
          ],
          SizedBox(height: spacing.space4),
          Divider(height: context.sizing.focusRingWidth),
          SizedBox(height: spacing.space4),
          Text(
            l10n.settingsCredentialHeading,
            style: typography.label.copyWith(color: colors.textPrimary),
          ),
          SizedBox(height: spacing.space3),
          EnvoyPasswordField(
            key: const ValueKey<String>('settings-new-credential-field'),
            label: l10n.settingsNewCredentialLabel,
            helper: l10n.settingsCredentialHelper,
            controller: _newCredentialField,
            enabled: canMutate,
            onChanged: _controller.setNewCredentialDraft,
            isNewPassword: true,
            textInputAction: TextInputAction.done,
            errorText:
                credentialIssue?.kind == SettingsIssueKind.credentialRequired
                ? settingsIssueMessage(l10n, credentialIssue!)
                : null,
          ),
          if (account.credentialUpdatedAt != null) ...<Widget>[
            SizedBox(height: spacing.space2),
            Text(
              l10n.settingsCredentialLastChanged(
                context.formats.dateTime(account.credentialUpdatedAt!),
              ),
              style: typography.caption.copyWith(color: colors.textSecondary),
            ),
          ],
          SizedBox(height: spacing.space3),
          EnvoySecondaryButton(
            key: const ValueKey<String>('settings-update-credential'),
            label: _controller.isChangingCredential
                ? l10n.settingsUpdatingCredential
                : l10n.settingsUpdateCredentialAction,
            loading: _controller.isChangingCredential,
            onPressed:
                _controller.canChangeCredential && !_controller.isSubmitting
                ? () => unawaited(
                    _runAction(
                      _controller.changeCredential,
                      successMessage: l10n.settingsCredentialUpdated,
                    ),
                  )
                : null,
            expand: true,
          ),
          if (credentialIssue != null) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              key: const ValueKey<String>('settings-credential-error'),
              title: l10n.settingsCredentialErrorTitle,
              message: settingsIssueMessage(l10n, credentialIssue),
              tone: EnvoyStatusTone.danger,
              actionLabel:
                  _controller.canChangeCredential && !_controller.isSubmitting
                  ? context.l10n.commonRetry
                  : null,
              onAction:
                  _controller.canChangeCredential && !_controller.isSubmitting
                  ? () => unawaited(
                      _runAction(
                        _controller.retryCredentialChange,
                        successMessage: l10n.settingsCredentialUpdated,
                      ),
                    )
                  : null,
            ),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Active sessions
  // ---------------------------------------------------------------------------

  Widget _buildSessions(BuildContext context, SettingsLocalizations l10n) {
    final EnvoySpacing spacing = context.spacing;
    final SettingsIssue? loadIssue = _controller.sessionsLoadIssue;
    final SettingsIssue? revokeIssue = _controller.revokeIssue;
    final List<AccountSession> sessions = _controller.sessions;
    final bool canRevoke =
        _controller.canRevokeSessions && !_controller.isSubmitting;

    return EnvoyCard(
      key: const ValueKey<String>('settings-sessions'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _SectionHeading(title: l10n.settingsSessionsHeading),
          SizedBox(height: spacing.space3),
          if (_controller.isSessionsLoading && sessions.isEmpty)
            EnvoyLoadingView(message: l10n.settingsSessionsLoading)
          else ...<Widget>[
            if (_controller.isSessionsLoading)
              Padding(
                padding: EdgeInsets.only(bottom: spacing.space3),
                child: Semantics(
                  liveRegion: true,
                  label: l10n.settingsSessionsLoading,
                  child: ExcludeSemantics(
                    child: ClipRRect(
                      borderRadius: context.radii.full,
                      child: LinearProgressIndicator(
                        minHeight: context.sizing.focusRingWidth,
                      ),
                    ),
                  ),
                ),
              ),
            if (loadIssue != null) ...<Widget>[
              EnvoyErrorView(
                key: const ValueKey<String>('settings-sessions-error'),
                title: l10n.settingsSessionsErrorTitle,
                message: settingsIssueMessage(l10n, loadIssue),
                retryLabel: context.l10n.commonRetry,
                onRetry: _controller.canRetrySessions
                    ? () => unawaited(_controller.retrySessionsLoad())
                    : null,
              ),
              SizedBox(height: spacing.space3),
            ],
            if (revokeIssue != null) ...<Widget>[
              EnvoyNoticeBanner(
                key: const ValueKey<String>('settings-revoke-error'),
                title: l10n.settingsRevokeErrorTitle,
                message: settingsIssueMessage(l10n, revokeIssue),
                tone: EnvoyStatusTone.danger,
                actionLabel: canRevoke ? context.l10n.commonRetry : null,
                onAction: canRevoke
                    ? () => unawaited(
                        _runAction(
                          _controller.retryRevokeSession,
                          successMessage: l10n.settingsSessionRevoked,
                        ),
                      )
                    : null,
              ),
              SizedBox(height: spacing.space3),
            ],
            if (sessions.isEmpty && loadIssue == null)
              Text(
                l10n.settingsSessionsEmpty,
                key: const ValueKey<String>('settings-sessions-empty'),
                style: context.typography.body.copyWith(
                  color: context.colors.textSecondary,
                ),
              )
            else
              for (var index = 0; index < sessions.length; index++) ...<Widget>[
                _SessionTile(
                  key: ValueKey<String>(
                    'settings-session-${sessions[index].id}',
                  ),
                  session: sessions[index],
                  controller: _controller,
                  canRevoke: canRevoke,
                  onRevoke: () => unawaited(
                    _runAction(
                      () => _controller.revokeSession(sessions[index].id),
                      successMessage: l10n.settingsSessionRevoked,
                    ),
                  ),
                ),
                if (index < sessions.length - 1)
                  SizedBox(height: spacing.space2),
              ],
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Legal documents
  // ---------------------------------------------------------------------------

  Widget _buildLegalDocuments(
    BuildContext context,
    SettingsLocalizations l10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    final SettingsIssue? loadIssue = _controller.legalLoadIssue;
    final SettingsIssue? acceptIssue = _controller.acceptIssue;
    final List<LegalAcceptanceStatus> statuses = _controller.legalStatuses;
    final List<LegalAcceptanceStatus> pending =
        _controller.pendingLegalDocuments;
    final bool canAccept =
        _controller.canAcceptLegal && !_controller.isSubmitting;

    return EnvoyCard(
      key: const ValueKey<String>('settings-legal'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _SectionHeading(title: l10n.settingsLegalHeading),
          SizedBox(height: spacing.space3),
          if (_controller.isLegalLoading && statuses.isEmpty)
            EnvoyLoadingView(message: l10n.settingsLegalLoading)
          else ...<Widget>[
            if (loadIssue != null) ...<Widget>[
              EnvoyErrorView(
                key: const ValueKey<String>('settings-legal-error'),
                title: l10n.settingsLegalLoadErrorTitle,
                message: settingsIssueMessage(l10n, loadIssue),
                retryLabel: context.l10n.commonRetry,
                onRetry: _controller.canRetryLegal
                    ? () => unawaited(_controller.retryLegalLoad())
                    : null,
              ),
              SizedBox(height: spacing.space3),
            ],
            if (pending.isNotEmpty) ...<Widget>[
              EnvoyNoticeBanner(
                key: const ValueKey<String>('settings-legal-pending'),
                title: l10n.settingsLegalPendingTitle,
                message: pending.length == 1
                    ? l10n.settingsLegalPendingSingle(
                        settingsLegalDocumentTypeLabel(
                          l10n,
                          pending.single.currentDocument.documentType,
                        ),
                      )
                    : l10n.settingsLegalPendingMultiple(pending.length),
                tone: EnvoyStatusTone.warning,
                icon: LucideIcons.scrollText,
                liveRegion: false,
              ),
              SizedBox(height: spacing.space3),
            ],
            if (acceptIssue != null) ...<Widget>[
              EnvoyNoticeBanner(
                key: const ValueKey<String>('settings-legal-accept-error'),
                title: l10n.settingsLegalAcceptErrorTitle,
                message: settingsIssueMessage(l10n, acceptIssue),
                tone: EnvoyStatusTone.danger,
                actionLabel: canAccept ? context.l10n.commonRetry : null,
                onAction: canAccept
                    ? () => unawaited(_acceptLegalRetry())
                    : null,
              ),
              SizedBox(height: spacing.space3),
            ],
            if (statuses.isEmpty && loadIssue == null)
              Text(
                l10n.settingsNoLegalDocuments,
                key: const ValueKey<String>('settings-legal-empty'),
                style: context.typography.body.copyWith(
                  color: context.colors.textSecondary,
                ),
              )
            else
              for (var index = 0; index < statuses.length; index++) ...<Widget>[
                _LegalRow(
                  key: ValueKey<String>(
                    'settings-legal-${statuses[index].currentDocument.documentType.wire}',
                  ),
                  status: statuses[index],
                  controller: _controller,
                  canAccept: canAccept,
                  onView: () => unawaited(_openLegalDocument(statuses[index])),
                  onAccept: () => unawaited(
                    _acceptLegal(statuses[index].currentDocument.documentType),
                  ),
                ),
                if (index < statuses.length - 1)
                  SizedBox(height: spacing.space2),
              ],
          ],
        ],
      ),
    );
  }

  Future<void> _acceptLegalRetry() async {
    final SettingsLocalizations l10n = context.settingsL10n;
    final SettingsActionResult result = await _controller
        .retryAcceptLegalDocument();
    if (!mounted || !result.isSuccess) {
      return;
    }
    _refreshShellAfterLegalAccept();
    _showSuccess(l10n.settingsLegalAccepted);
  }

  // ---------------------------------------------------------------------------
  // Privacy requests
  // ---------------------------------------------------------------------------

  Widget _buildPrivacyRequests(
    BuildContext context,
    SettingsLocalizations l10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    final SettingsIssue? loadIssue = _controller.privacyLoadIssue;
    final SettingsIssue? submitIssue = _controller.privacySubmitIssue;
    final List<PrivacyRequest> requests = _controller.privacyRequests;
    final bool canSubmit =
        _controller.canSubmitPrivacyRequest && !_controller.isSubmitting;

    return EnvoyCard(
      key: const ValueKey<String>('settings-privacy'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _SectionHeading(
            title: l10n.settingsPrivacyHeading,
            description: l10n.settingsPrivacyDescription,
          ),
          SizedBox(height: spacing.space3),
          if (_controller.isPrivacyLoading && requests.isEmpty)
            EnvoyLoadingView(message: l10n.settingsPrivacyLoading)
          else ...<Widget>[
            if (loadIssue != null) ...<Widget>[
              EnvoyErrorView(
                key: const ValueKey<String>('settings-privacy-error'),
                title: l10n.settingsPrivacyLoadErrorTitle,
                message: settingsIssueMessage(l10n, loadIssue),
                retryLabel: context.l10n.commonRetry,
                onRetry: _controller.canRetryPrivacy
                    ? () => unawaited(_controller.retryPrivacyLoad())
                    : null,
              ),
              SizedBox(height: spacing.space3),
            ],
            if (submitIssue != null) ...<Widget>[
              EnvoyNoticeBanner(
                key: const ValueKey<String>('settings-privacy-submit-error'),
                title: l10n.settingsPrivacySubmitErrorTitle,
                message: settingsIssueMessage(l10n, submitIssue),
                tone: EnvoyStatusTone.danger,
                actionLabel: canSubmit ? context.l10n.commonRetry : null,
                onAction: canSubmit
                    ? () => unawaited(
                        _submitPrivacy(
                          _controller.privacySubmitRetryType ??
                              PrivacyRequestType.export,
                        ),
                      )
                    : null,
              ),
              SizedBox(height: spacing.space3),
            ],
            if (requests.isEmpty && loadIssue == null) ...<Widget>[
              EnvoyEmptyView(
                key: const ValueKey<String>('settings-privacy-empty'),
                illustration: EnvoyRouteAsset.noPrivacyRequestsRoute,
                title: l10n.settingsPrivacyEmptyTitle,
                message: l10n.settingsPrivacyEmptyMessage,
                actionLabel: l10n.settingsPrivacyRequestExportAction,
                onAction: canSubmit
                    ? () => unawaited(_submitPrivacy(PrivacyRequestType.export))
                    : null,
              ),
              _PrivacyActionButtons(
                l10n: l10n,
                controller: _controller,
                canSubmit: canSubmit,
                types: const <PrivacyRequestType>[
                  PrivacyRequestType.access,
                  PrivacyRequestType.correction,
                  PrivacyRequestType.erasure,
                ],
                onRequest: (PrivacyRequestType type) =>
                    unawaited(_submitPrivacy(type)),
              ),
            ] else ...<Widget>[
              _PrivacyActionButtons(
                l10n: l10n,
                controller: _controller,
                canSubmit: canSubmit,
                types: PrivacyRequestType.values,
                onRequest: (PrivacyRequestType type) =>
                    unawaited(_submitPrivacy(type)),
              ),
              SizedBox(height: spacing.space3),
              for (var index = 0; index < requests.length; index++) ...<Widget>[
                _PrivacyRequestRow(
                  key: ValueKey<String>(
                    'settings-privacy-request-${requests[index].id}',
                  ),
                  request: requests[index],
                  controller: _controller,
                  l10n: l10n,
                  canDownload:
                      _controller.canDownloadExport &&
                      !_controller.isSubmitting,
                  onDownload: () =>
                      unawaited(_downloadExport(requests[index].id)),
                  onRetryDownload: () => unawaited(_retryDownload()),
                ),
                if (index < requests.length - 1)
                  SizedBox(height: spacing.space2),
              ],
              if (_controller.downloadIssue != null &&
                  _controller.downloadErrorRequestId == null) ...<Widget>[
                SizedBox(height: spacing.space3),
                EnvoyNoticeBanner(
                  key: const ValueKey<String>('settings-download-error'),
                  title: l10n.settingsDownloadErrorTitle,
                  message: settingsIssueMessage(
                    l10n,
                    _controller.downloadIssue!,
                  ),
                  tone: EnvoyStatusTone.danger,
                  actionLabel:
                      _controller.canDownloadExport && !_controller.isSubmitting
                      ? context.l10n.commonRetry
                      : null,
                  onAction:
                      _controller.canDownloadExport && !_controller.isSubmitting
                      ? () => unawaited(_retryDownload())
                      : null,
                ),
              ],
            ],
          ],
        ],
      ),
    );
  }

  Future<void> _retryDownload() async {
    final SettingsLocalizations l10n = context.settingsL10n;
    final SettingsActionResult result = await _controller.retryDownloadExport();
    if (!mounted || !result.isSuccess) {
      return;
    }
    if (_controller.downloadIssue == null) {
      _showSuccess(l10n.settingsDownloadedExport);
    }
  }

  // ---------------------------------------------------------------------------
  // Settings navigation
  // ---------------------------------------------------------------------------

  Widget _buildNavigation(BuildContext context, SettingsLocalizations l10n) {
    final EnvoySpacing spacing = context.spacing;
    final SettingsIssue? deviceIssue =
        _controller.deviceNotificationSettingsIssue;
    final List<
      ({
        SettingsDestination destination,
        IconData icon,
        String title,
        String subtitle,
      })
    >
    destinations =
        <
          ({
            SettingsDestination destination,
            IconData icon,
            String title,
            String subtitle,
          })
        >[
          (
            destination: SettingsDestination.agentControls,
            icon: LucideIcons.slidersHorizontal,
            title: l10n.settingsNavAgentControls,
            subtitle: l10n.settingsNavAgentControlsDescription,
          ),
          (
            destination: SettingsDestination.memory,
            icon: LucideIcons.brain,
            title: l10n.settingsNavMemory,
            subtitle: l10n.settingsNavMemoryDescription,
          ),
          (
            destination: SettingsDestination.onboarding,
            icon: LucideIcons.listChecks,
            title: l10n.settingsNavOnboarding,
            subtitle: l10n.settingsNavOnboardingDescription,
          ),
          (
            destination: SettingsDestination.notifications,
            icon: LucideIcons.bell,
            title: l10n.settingsNavNotifications,
            subtitle: l10n.settingsNavNotificationsDescription,
          ),
          (
            destination: SettingsDestination.ownerProfile,
            icon: LucideIcons.userRound,
            title: l10n.settingsNavOwnerProfile,
            subtitle: l10n.settingsNavOwnerProfileDescription,
          ),
          (
            destination: SettingsDestination.paymentMethods,
            icon: LucideIcons.creditCard,
            title: l10n.settingsNavPaymentMethods,
            subtitle: l10n.settingsNavPaymentMethodsDescription,
          ),
          (
            destination: SettingsDestination.safetyHelp,
            icon: LucideIcons.lifeBuoy,
            title: l10n.settingsNavSafetyHelp,
            subtitle: l10n.settingsNavSafetyHelpDescription,
          ),
        ];

    return EnvoyCard(
      key: const ValueKey<String>('settings-navigation'),
      padding: EdgeInsets.all(spacing.space2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: EdgeInsets.fromLTRB(
              spacing.space3,
              spacing.space3,
              spacing.space3,
              spacing.space2,
            ),
            child: _SectionHeading(title: l10n.settingsNavigationHeading),
          ),
          for (final destination in destinations)
            EnvoyListRow(
              key: ValueKey<String>(
                'settings-nav-${destination.destination.name}',
              ),
              title: destination.title,
              subtitle: destination.subtitle,
              leading: Icon(destination.icon),
              onTap: () => _navigate(
                _controller.destinationRoute(destination.destination),
              ),
              showDivider: true,
            ),
          EnvoyListRow(
            key: const ValueKey<String>('settings-device-notifications'),
            title: l10n.settingsDeviceNotifications,
            subtitle: l10n.settingsDeviceNotificationsDescription,
            leading: const Icon(LucideIcons.smartphone),
            onTap: _controller.canOpenDeviceNotificationSettings
                ? () => unawaited(
                    _runAction(_controller.openDeviceNotificationSettings),
                  )
                : null,
          ),
          if (deviceIssue != null) ...<Widget>[
            SizedBox(height: spacing.space2),
            Padding(
              padding: EdgeInsets.all(spacing.space2),
              child: EnvoyNoticeBanner(
                key: const ValueKey<String>('settings-device-settings-error'),
                title: l10n.settingsDeviceNotificationsErrorTitle,
                message: settingsIssueMessage(l10n, deviceIssue),
                tone: EnvoyStatusTone.danger,
                actionLabel:
                    _controller.canOpenDeviceNotificationSettings &&
                        !_controller.isSubmitting
                    ? context.l10n.commonRetry
                    : null,
                onAction:
                    _controller.canOpenDeviceNotificationSettings &&
                        !_controller.isSubmitting
                    ? () => unawaited(
                        _runAction(
                          _controller.retryOpenDeviceNotificationSettings,
                        ),
                      )
                    : null,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Account lifecycle
  // ---------------------------------------------------------------------------

  Widget _buildLifecycle(BuildContext context, SettingsLocalizations l10n) {
    final EnvoySpacing spacing = context.spacing;
    final SettingsIssue? signOutIssue = _controller.signOutIssue;
    final bool canSignOut = _controller.canSignOut;
    final bool canOpenConfirmation =
        _controller.account != null && !_controller.isSubmitting;

    return EnvoyCard(
      key: const ValueKey<String>('settings-lifecycle'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _SectionHeading(
            title: l10n.settingsLifecycleHeading,
            description: l10n.settingsLifecycleDescription,
          ),
          SizedBox(height: spacing.space4),
          EnvoySecondaryButton(
            key: const ValueKey<String>('settings-sign-out'),
            label: _controller.isSigningOut
                ? l10n.settingsSigningOut
                : l10n.settingsSignOutAction,
            loading: _controller.isSigningOut,
            icon: LucideIcons.logOut,
            onPressed: canSignOut ? () => unawaited(_signOut()) : null,
            expand: true,
          ),
          if (signOutIssue != null) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              key: const ValueKey<String>('settings-sign-out-error'),
              title: l10n.settingsSignOutErrorTitle,
              message: settingsIssueMessage(l10n, signOutIssue),
              tone: EnvoyStatusTone.danger,
              actionLabel: canSignOut ? context.l10n.commonRetry : null,
              onAction: canSignOut ? () => unawaited(_signOut()) : null,
            ),
          ],
          SizedBox(height: spacing.space3),
          EnvoySecondaryButton(
            key: const ValueKey<String>('settings-deactivate'),
            label: l10n.settingsDeactivateAction,
            onPressed: canOpenConfirmation
                ? () => unawaited(_confirmDeactivate())
                : null,
            expand: true,
          ),
          SizedBox(height: spacing.space2),
          EnvoyDestructiveButton(
            key: const ValueKey<String>('settings-delete'),
            label: l10n.settingsDeleteAction,
            onPressed: canOpenConfirmation
                ? () => unawaited(_confirmDelete())
                : null,
            expand: true,
          ),
        ],
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, this.description});

  final String title;
  final String? description;

  @override
  Widget build(BuildContext context) {
    final EnvoySpacing spacing = context.spacing;
    final EnvoyColors colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(
            title,
            style: context.typography.heading.copyWith(
              color: colors.textPrimary,
            ),
          ),
        ),
        if (description != null) ...<Widget>[
          SizedBox(height: spacing.space1),
          Text(
            description!,
            style: context.typography.caption.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ],
      ],
    );
  }
}

class _SessionTile extends StatelessWidget {
  const _SessionTile({
    super.key,
    required this.session,
    required this.controller,
    required this.canRevoke,
    required this.onRevoke,
  });

  final AccountSession session;
  final SettingsController controller;
  final bool canRevoke;
  final VoidCallback onRevoke;

  @override
  Widget build(BuildContext context) {
    final SettingsLocalizations l10n = context.settingsL10n;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyColors colors = context.colors;
    final bool active = session.status == AccountSessionStatus.active;
    final bool busy = controller.isSessionBusy(session.id);
    return EnvoyCard(
      padding: EdgeInsets.all(spacing.space3),
      backgroundColor: colors.surfaceSecondary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Wrap(
            spacing: spacing.space2,
            runSpacing: spacing.space1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text(
                session.deviceLabel,
                style: context.typography.label.copyWith(
                  color: colors.textPrimary,
                ),
              ),
              EnvoyStatusPill(
                label: settingsSessionStatusLabel(l10n, session.status),
                tone: active
                    ? EnvoyStatusTone.success
                    : EnvoyStatusTone.neutral,
                icon: active
                    ? LucideIcons.circleCheck
                    : LucideIcons.circleMinus,
              ),
            ],
          ),
          SizedBox(height: spacing.space2),
          Wrap(
            spacing: spacing.space3,
            runSpacing: spacing.space1,
            children: <Widget>[
              EnvoyRowMeta(
                text: l10n.settingsSessionPlatform(
                  settingsPlatformLabel(l10n, session.platform),
                ),
                icon: LucideIcons.monitorSmartphone,
              ),
              EnvoyRowMeta(
                text: l10n.settingsSessionLastActive(
                  context.formats.dateTime(session.lastActiveAt),
                ),
                icon: LucideIcons.clock,
              ),
            ],
          ),
          if (active) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyTextButton(
              key: ValueKey<String>('settings-revoke-${session.id}'),
              label: busy
                  ? l10n.settingsRevokingSession
                  : l10n.settingsRevokeSessionAction,
              loading: busy,
              onPressed: canRevoke ? onRevoke : null,
            ),
          ],
        ],
      ),
    );
  }
}

class _LegalRow extends StatelessWidget {
  const _LegalRow({
    super.key,
    required this.status,
    required this.controller,
    required this.canAccept,
    required this.onView,
    required this.onAccept,
  });

  final LegalAcceptanceStatus status;
  final SettingsController controller;
  final bool canAccept;
  final VoidCallback onView;
  final VoidCallback onAccept;

  @override
  Widget build(BuildContext context) {
    final SettingsLocalizations l10n = context.settingsL10n;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyColors colors = context.colors;
    final EnvoyTypography typography = context.typography;
    final LegalDocument current = status.currentDocument;
    final bool accepting = controller.isAcceptingLegal(current.documentType);
    final String acceptedLine;
    final LegalAcceptance? accepted = status.accepted;
    if (accepted == null) {
      acceptedLine = l10n.settingsLegalNotAccepted;
    } else {
      acceptedLine = l10n.settingsLegalAcceptedVersion(
        accepted.documentVersion,
        context.formats.dateTime(accepted.acceptedAt),
      );
    }
    return EnvoyCard(
      padding: EdgeInsets.all(spacing.space3),
      backgroundColor: colors.surfaceSecondary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Wrap(
            spacing: spacing.space2,
            runSpacing: spacing.space1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text(
                settingsLegalDocumentTypeLabel(l10n, current.documentType),
                style: typography.label.copyWith(color: colors.textPrimary),
              ),
              if (status.requiresAcceptance)
                EnvoyStatusPill(
                  label: l10n.settingsLegalNeedsAcceptance,
                  tone: EnvoyStatusTone.warning,
                  icon: LucideIcons.triangleAlert,
                ),
            ],
          ),
          SizedBox(height: spacing.space1),
          Text(
            current.title,
            style: typography.body.copyWith(color: colors.textPrimary),
          ),
          SizedBox(height: spacing.space1),
          Text(
            acceptedLine,
            style: typography.caption.copyWith(color: colors.textSecondary),
          ),
          Text(
            l10n.settingsLegalCurrentVersion(current.version),
            style: typography.caption.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.space3),
          Wrap(
            spacing: spacing.space2,
            runSpacing: spacing.space2,
            children: <Widget>[
              EnvoyTextButton(
                key: ValueKey<String>(
                  'settings-legal-view-${current.documentType.wire}',
                ),
                label: l10n.settingsLegalViewAction,
                icon: LucideIcons.eye,
                onPressed: onView,
              ),
              if (status.requiresAcceptance)
                EnvoySecondaryButton(
                  key: ValueKey<String>(
                    'settings-legal-accept-${current.documentType.wire}',
                  ),
                  label: accepting
                      ? l10n.settingsLegalAccepting
                      : l10n.settingsLegalAcceptAction,
                  loading: accepting,
                  onPressed: canAccept ? onAccept : null,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PrivacyActionButtons extends StatelessWidget {
  const _PrivacyActionButtons({
    required this.l10n,
    required this.controller,
    required this.canSubmit,
    required this.types,
    required this.onRequest,
  });

  final SettingsLocalizations l10n;
  final SettingsController controller;
  final bool canSubmit;
  final List<PrivacyRequestType> types;
  final ValueChanged<PrivacyRequestType> onRequest;

  @override
  Widget build(BuildContext context) {
    final EnvoySpacing spacing = context.spacing;
    return Wrap(
      spacing: spacing.space2,
      runSpacing: spacing.space2,
      children: <Widget>[
        for (final PrivacyRequestType type in types)
          EnvoySecondaryButton(
            key: ValueKey<String>('settings-privacy-request-${type.wire}'),
            label: controller.submittingPrivacyType == type
                ? l10n.settingsPrivacySubmittingAction
                : settingsPrivacyRequestActionLabel(l10n, type),
            loading: controller.submittingPrivacyType == type,
            onPressed: canSubmit ? () => onRequest(type) : null,
          ),
      ],
    );
  }
}

class _PrivacyRequestRow extends StatelessWidget {
  const _PrivacyRequestRow({
    super.key,
    required this.request,
    required this.controller,
    required this.l10n,
    required this.canDownload,
    required this.onDownload,
    required this.onRetryDownload,
  });

  final PrivacyRequest request;
  final SettingsController controller;
  final SettingsLocalizations l10n;
  final bool canDownload;
  final VoidCallback onDownload;
  final VoidCallback onRetryDownload;

  @override
  Widget build(BuildContext context) {
    final EnvoySpacing spacing = context.spacing;
    final EnvoyColors colors = context.colors;
    final EnvoyTypography typography = context.typography;
    final bool completedExport =
        request.requestType == PrivacyRequestType.export &&
        request.status == PrivacyRequestStatus.completed;
    final bool downloading = controller.isDownloadingExport(request.id);
    final bool downloadError =
        controller.downloadErrorRequestId == request.id &&
        controller.downloadIssue != null;
    final EnvoyStatusTone statusTone = switch (request.status) {
      PrivacyRequestStatus.open => EnvoyStatusTone.info,
      PrivacyRequestStatus.inProgress => EnvoyStatusTone.warning,
      PrivacyRequestStatus.completed => EnvoyStatusTone.success,
      PrivacyRequestStatus.rejected => EnvoyStatusTone.danger,
    };
    return EnvoyCard(
      padding: EdgeInsets.all(spacing.space3),
      backgroundColor: colors.surfaceSecondary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Wrap(
            spacing: spacing.space2,
            runSpacing: spacing.space1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text(
                settingsPrivacyTypeLabel(l10n, request.requestType),
                style: typography.label.copyWith(color: colors.textPrimary),
              ),
              EnvoyStatusPill(
                label: settingsPrivacyStatusLabel(l10n, request.status),
                tone: statusTone,
              ),
            ],
          ),
          SizedBox(height: spacing.space2),
          EnvoyRowMeta(
            text: l10n.settingsPrivacyRequestedAt(
              context.formats.dateTime(request.requestedAt),
            ),
            icon: LucideIcons.calendarClock,
          ),
          if (request.completedAt != null) ...<Widget>[
            SizedBox(height: spacing.space1),
            EnvoyRowMeta(
              text: l10n.settingsPrivacyCompletedAt(
                context.formats.dateTime(request.completedAt!),
              ),
              icon: LucideIcons.circleCheck,
            ),
          ],
          if (completedExport) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoySecondaryButton(
              key: ValueKey<String>('settings-download-${request.id}'),
              label: downloading
                  ? l10n.settingsDownloadingExport
                  : l10n.settingsDownloadExportAction,
              loading: downloading,
              icon: LucideIcons.download,
              onPressed: canDownload ? onDownload : null,
              expand: true,
            ),
            if (downloadError) ...<Widget>[
              SizedBox(height: spacing.space3),
              EnvoyNoticeBanner(
                key: ValueKey<String>('settings-download-error-${request.id}'),
                title: l10n.settingsDownloadErrorTitle,
                message: settingsIssueMessage(l10n, controller.downloadIssue!),
                tone: EnvoyStatusTone.danger,
                actionLabel:
                    controller.canDownloadExport && !controller.isSubmitting
                    ? context.l10n.commonRetry
                    : null,
                onAction:
                    controller.canDownloadExport && !controller.isSubmitting
                    ? onRetryDownload
                    : null,
              ),
            ],
          ],
        ],
      ),
    );
  }
}
