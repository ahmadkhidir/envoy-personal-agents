import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/app_routes.dart';
import '../../../app/app_shell.dart';
import '../../../app/app_shell_controller.dart';
import '../../../core/contracts/contracts.dart';
import '../../../theme/theme.dart';
import '../../../widgets/destructive_confirmation.dart';
import '../../../widgets/envoy_app_navigation_shell.dart';
import '../../../widgets/notice_banner.dart';
import '../../../widgets/route_illustration.dart';
import '../../../widgets/state_views.dart';
import 'settings_controller.dart';

/// Screen 13: Settings (`/settings`; `docs/Envoy/screens/13-settings.md`).
///
/// Account details own the top of the screen: the profile form and email
/// change sit first, followed by clearly separated security, legal, privacy,
/// shortcut, and lifecycle sections. Every declared state is composed, all
/// mutations flow through [SettingsController], and later-phase destinations
/// open their declared routes from `docs/Envoy/screens.md` rather than stubs.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.controller,
    this.shellController,
    this.onOpenRoute,
    this.onSignedOut,
  });

  final SettingsController controller;

  /// Optional app-level shell controller. When supplied, the shared app
  /// navigation shell wraps Settings with its badges and notices.
  final AppShellController? shellController;

  /// Opens a declared route. Defaults to named navigation for [route].
  final ValueChanged<String>? onOpenRoute;

  /// Called after sign-out, deactivation, or deletion. Defaults to replacing
  /// the stack with the declared Sign In route.
  final VoidCallback? onSignedOut;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _displayNameField;
  late final TextEditingController _localeField;
  late final TextEditingController _newEmailField;
  late final TextEditingController _verificationCodeField;
  late final TextEditingController _newCredentialField;
  bool _legalDialogOpen = false;

  @override
  void initState() {
    super.initState();
    final SettingsController controller = widget.controller;
    _displayNameField = TextEditingController(text: controller.displayName);
    _localeField = TextEditingController(text: controller.locale);
    _newEmailField = TextEditingController(text: controller.newEmail);
    _verificationCodeField = TextEditingController(
      text: controller.verificationCode,
    );
    _newCredentialField = TextEditingController(text: controller.newCredential);
    controller.addListener(_onControllerChanged);
    unawaited(controller.initialize());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _drainFeedback();
      _handleExit();
    });
  }

  @override
  void didUpdateWidget(SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _syncFields();
      unawaited(widget.controller.initialize());
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _drainFeedback();
        _handleExit();
      });
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _displayNameField.dispose();
    _localeField.dispose();
    _newEmailField.dispose();
    _verificationCodeField.dispose();
    _newCredentialField.dispose();
    super.dispose();
  }

  void _syncFields() {
    final SettingsController controller = widget.controller;
    _setText(_displayNameField, controller.displayName);
    _setText(_localeField, controller.locale);
    _setText(_newEmailField, controller.newEmail);
    _setText(_verificationCodeField, controller.verificationCode);
    _setText(_newCredentialField, controller.newCredential);
  }

  void _setText(TextEditingController field, String text) {
    if (field.text == text) {
      return;
    }
    field.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  void _onControllerChanged() {
    _syncFields();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _drainFeedback();
      _handleExit();
    });
  }

  void _drainFeedback() {
    if (!mounted) {
      return;
    }
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    if (messenger == null) {
      return;
    }
    bool cleared = false;
    while (true) {
      final String? message = widget.controller.takeFeedback();
      if (message == null) {
        break;
      }
      if (!cleared) {
        messenger.clearSnackBars();
        cleared = true;
      }
      final EnvoyColors colors = context.colors;
      final EnvoyTypography typography = context.typography;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: typography.body.copyWith(color: colors.surface),
          ),
          backgroundColor: colors.textPrimary,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _handleExit() {
    if (!mounted) {
      return;
    }
    final String? route = widget.controller.exitRoute;
    if (route == null) {
      return;
    }
    final ModalRoute<dynamic>? currentRoute = ModalRoute.of(context);
    if (currentRoute != null && !currentRoute.isCurrent) {
      return;
    }
    widget.controller.consumeExitRoute();
    final VoidCallback? callback = widget.onSignedOut;
    if (callback != null) {
      callback();
      return;
    }
    unawaited(
      Navigator.of(
        context,
      ).pushNamedAndRemoveUntil<void>(route, (Route<dynamic> route) => false),
    );
  }

  void _openRoute(String route) {
    final ValueChanged<String>? callback = widget.onOpenRoute;
    if (callback != null) {
      callback(route);
      return;
    }
    unawaited(Navigator.of(context).pushNamed<void>(route));
  }

  Future<void> _openLegalDocument(LegalDocumentType type) async {
    if (_legalDialogOpen) {
      return;
    }
    _legalDialogOpen = true;
    unawaited(widget.controller.loadLegalDocument(type));
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        return _LegalDocumentModal(controller: widget.controller);
      },
    );
    _legalDialogOpen = false;
  }

  Future<bool> _showDestructiveConfirmation({
    required String title,
    required String message,
    required String confirmLabel,
    required Future<void> Function() onConfirm,
    required String Function(Object error) describeError,
    required String offlineReason,
  }) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        return AnimatedBuilder(
          animation: widget.controller,
          builder: (BuildContext context, Widget? _) {
            return EnvoyDestructiveConfirmation(
              title: title,
              message: message,
              confirmLabel: confirmLabel,
              isOffline: widget.controller.isOffline,
              offlineReason: offlineReason,
              onConfirm: onConfirm,
              describeError: describeError,
            );
          },
        );
      },
    );
    return confirmed ?? false;
  }

  Future<void> _confirmDeactivate() async {
    final AccountView? account = widget.controller.account;
    if (account == null) {
      return;
    }
    final String name = account.displayName.trim();
    final String title = name.isEmpty
        ? 'Deactivate your account?'
        : "Deactivate $name's account?";
    final bool confirmed = await _showDestructiveConfirmation(
      title: title,
      message:
          'Deactivating stops your personal agent from acting and signs you '
          'out. You can reactivate the account the next time you sign in.',
      confirmLabel: 'Deactivate account',
      offlineReason: "You're offline. Reconnect to deactivate your account.",
      onConfirm: widget.controller.deactivateAccount,
      describeError: (Object error) => error is SettingsActionException
          ? error.message
          : "We couldn't deactivate your account. Try again.",
    );
    if (confirmed) {
      _handleExit();
    }
  }

  Future<void> _confirmDelete() async {
    final AccountView? account = widget.controller.account;
    if (account == null) {
      return;
    }
    final String name = account.displayName.trim();
    final String title = name.isEmpty
        ? 'Delete your account?'
        : "Delete $name's account?";
    final bool confirmed = await _showDestructiveConfirmation(
      title: title,
      message:
          'Deleting removes your account, stops your personal agent, and '
          "applies Envoy's data retention rules. This can't be undone, and "
          "you'll be signed out.",
      confirmLabel: 'Delete account',
      offlineReason: "You're offline. Reconnect to delete your account.",
      onConfirm: widget.controller.deleteAccount,
      describeError: (Object error) => error is SettingsActionException
          ? error.message
          : "We couldn't delete your account. Try again.",
    );
    if (confirmed) {
      _handleExit();
    }
  }

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoyTypography typography = context.typography;

    return AnimatedBuilder(
      animation: widget.controller,
      builder: (BuildContext context, Widget? _) {
        final Widget body = _buildBody(context);
        final AppShellController? shell = widget.shellController;
        if (shell != null) {
          return AppShell(
            controller: shell,
            selectedDestination: EnvoyShellDestination.settings,
            title: 'Settings',
            onOpenSettings: () {},
            child: body,
          );
        }
        return Scaffold(
          backgroundColor: colors.surface,
          appBar: AppBar(
            backgroundColor: colors.surface,
            surfaceTintColor: colors.surface,
            foregroundColor: colors.textPrimary,
            title: Text(
              'Settings',
              overflow: TextOverflow.ellipsis,
              style: typography.heading.copyWith(color: colors.textPrimary),
            ),
          ),
          body: SafeArea(top: false, child: body),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context) {
    final SettingsController controller = widget.controller;
    if (controller.account == null) {
      if (controller.isOffline) {
        return const EnvoyStateView.offline(
          title: "You're offline",
          message:
              'Reconnect to load your settings. Saved settings stay readable '
              'while offline.',
        );
      }
      if (controller.isInitialLoading || controller.isLoadingAccount) {
        return const EnvoyStateView.loading(
          title: 'Loading settings',
          message:
              'Fetching your account details, legal documents, active '
              'sessions, and privacy requests.',
        );
      }
      return EnvoyStateView.error(
        title: "Settings couldn't load",
        message:
            controller.accountLoadError ??
            "We couldn't load your settings. Try again.",
        onRetry: () => unawaited(controller.loadAccount()),
        isRetrying: controller.isLoadingAccount,
      );
    }

    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;
    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(
        horizontal: spacing.space4,
        vertical: spacing.space5,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: sizing.controlPrimary * 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (controller.isOffline) ...<Widget>[
                const EnvoyNoticeBanner(
                  key: ValueKey<String>('settings-offline-notice'),
                  tone: EnvoyNoticeTone.warning,
                  icon: Icons.cloud_off_outlined,
                  title: "You're offline",
                  message:
                      'Showing saved settings. Reconnect to save changes, '
                      'manage security, or submit privacy requests.',
                ),
                SizedBox(height: spacing.space4),
              ],
              for (final LegalAcceptanceStatus status
                  in controller.pendingLegalStatuses) ...<Widget>[
                _PendingLegalCard(
                  controller: controller,
                  status: status,
                  onView: () => unawaited(
                    _openLegalDocument(status.currentDocument.documentType),
                  ),
                ),
                SizedBox(height: spacing.space4),
              ],
              _buildAccountCard(context),
              SizedBox(height: spacing.space5),
              _buildSecurityCard(context),
              SizedBox(height: spacing.space5),
              _buildLegalCard(context),
              SizedBox(height: spacing.space5),
              _buildPrivacyCard(context),
              SizedBox(height: spacing.space5),
              _buildShortcutsCard(context),
              SizedBox(height: spacing.space5),
              _buildLifecycleCard(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAccountCard(BuildContext context) {
    final SettingsController controller = widget.controller;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    final EnvoyColors colors = context.colors;
    final String? pendingEmail = controller.pendingEmail;

    return _SettingsSectionCard(
      key: const ValueKey<String>('settings-account-section'),
      title: 'Account details',
      icon: Icons.person_outline_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Profile',
            style: typography.label.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.space2),
          TextField(
            key: const ValueKey<String>('settings-display-name'),
            controller: _displayNameField,
            enabled: !controller.isSavingProfile,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.words,
            autofillHints: const <String>[AutofillHints.name],
            style: typography.body.copyWith(color: colors.textPrimary),
            cursorColor: colors.lagoon700,
            onChanged: controller.updateDisplayName,
            decoration: _settingsInputDecoration(
              context,
              label: 'Display name',
              hint: 'Your name',
              errorText: controller.displayNameError,
            ),
          ),
          SizedBox(height: spacing.space3),
          TextField(
            key: const ValueKey<String>('settings-locale'),
            controller: _localeField,
            enabled: !controller.isSavingProfile,
            textInputAction: TextInputAction.done,
            autocorrect: false,
            textCapitalization: TextCapitalization.none,
            style: typography.body.copyWith(color: colors.textPrimary),
            cursorColor: colors.lagoon700,
            onChanged: controller.updateLocale,
            decoration: _settingsInputDecoration(
              context,
              label: 'Locale',
              hint: 'en-US',
              helperText: 'Used for dates, numbers, and formatting.',
              errorText: controller.localeError,
            ),
          ),
          if (controller.profileSaveError != null) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              key: const ValueKey<String>('settings-profile-error'),
              tone: EnvoyNoticeTone.danger,
              icon: Icons.error_outline_rounded,
              title: "Profile couldn't be saved",
              message: controller.profileSaveError!,
              actionLabel: controller.canSaveProfile ? 'Try again' : null,
              onAction: controller.canSaveProfile
                  ? () => unawaited(controller.saveProfile())
                  : null,
            ),
          ],
          SizedBox(height: spacing.space4),
          Align(
            alignment: Alignment.centerLeft,
            child: _SettingsActionButton(
              key: const ValueKey<String>('settings-save-profile'),
              label: 'Save profile',
              busyLabel: 'Saving…',
              isBusy: controller.isSavingProfile,
              onPressed: controller.canSaveProfile
                  ? () => unawaited(controller.saveProfile())
                  : null,
              kind: _SettingsActionKind.primary,
            ),
          ),
          SizedBox(height: spacing.space5),
          Text(
            'Email',
            style: typography.label.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.space2),
          Text(
            'Current email',
            style: typography.caption.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.space1),
          Text(
            controller.currentEmail,
            style: typography.body.copyWith(color: colors.textPrimary),
          ),
          SizedBox(height: spacing.space3),
          if (pendingEmail == null) ...<Widget>[
            TextField(
              key: const ValueKey<String>('settings-new-email'),
              controller: _newEmailField,
              enabled: !controller.isEmailBusy,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              textCapitalization: TextCapitalization.none,
              autocorrect: false,
              autofillHints: const <String>[AutofillHints.email],
              style: typography.body.copyWith(color: colors.textPrimary),
              cursorColor: colors.lagoon700,
              onChanged: controller.updateNewEmail,
              decoration: _settingsInputDecoration(
                context,
                label: 'New email address',
                hint: 'new@example.com',
                errorText: controller.emailInputError,
              ),
            ),
            if (controller.emailChangeError != null) ...<Widget>[
              SizedBox(height: spacing.space3),
              EnvoyNoticeBanner(
                key: const ValueKey<String>('settings-email-change-error'),
                tone: EnvoyNoticeTone.danger,
                icon: Icons.error_outline_rounded,
                title: "Email change couldn't be saved",
                message: controller.emailChangeError!,
                actionLabel: controller.canChangeEmail ? 'Try again' : null,
                onAction: controller.canChangeEmail
                    ? () => unawaited(controller.retryEmailChange())
                    : null,
              ),
            ],
            SizedBox(height: spacing.space4),
            Align(
              alignment: Alignment.centerLeft,
              child: _SettingsActionButton(
                key: const ValueKey<String>('settings-change-email'),
                label: 'Change email',
                busyLabel: 'Sending code…',
                isBusy: controller.isChangingEmail,
                onPressed: controller.canChangeEmail
                    ? () => unawaited(controller.changeEmail())
                    : null,
                kind: _SettingsActionKind.secondary,
              ),
            ),
          ] else ...<Widget>[
            _PendingEmailNotice(controller: controller),
            SizedBox(height: spacing.space3),
            TextField(
              key: const ValueKey<String>('settings-verification-code'),
              controller: _verificationCodeField,
              enabled: !controller.isEmailBusy,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              textCapitalization: TextCapitalization.none,
              autocorrect: false,
              autofillHints: const <String>[AutofillHints.oneTimeCode],
              style: typography.body.copyWith(color: colors.textPrimary),
              cursorColor: colors.lagoon700,
              onChanged: controller.updateVerificationCode,
              decoration: _settingsInputDecoration(
                context,
                label: 'Verification code',
                hint: '6-digit code',
                errorText: controller.verificationCodeError,
              ),
            ),
            if (controller.emailVerifyError != null) ...<Widget>[
              SizedBox(height: spacing.space3),
              EnvoyNoticeBanner(
                key: const ValueKey<String>('settings-email-verify-error'),
                tone: EnvoyNoticeTone.danger,
                icon: Icons.error_outline_rounded,
                title: "Email couldn't be verified",
                message: controller.emailVerifyError!,
                actionLabel: controller.canVerifyNewEmail ? 'Try again' : null,
                onAction: controller.canVerifyNewEmail
                    ? () => unawaited(controller.retryVerifyNewEmail())
                    : null,
              ),
            ],
            SizedBox(height: spacing.space4),
            Align(
              alignment: Alignment.centerLeft,
              child: _SettingsActionButton(
                key: const ValueKey<String>('settings-verify-email'),
                label: 'Verify new email',
                busyLabel: 'Verifying…',
                isBusy: controller.isVerifyingEmail,
                onPressed: controller.canVerifyNewEmail
                    ? () => unawaited(controller.verifyNewEmail())
                    : null,
                kind: _SettingsActionKind.secondary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSecurityCard(BuildContext context) {
    final SettingsController controller = widget.controller;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    final EnvoyColors colors = context.colors;
    final bool canToggleMfa =
        !controller.isOffline &&
        !controller.requiresLegalReacceptance &&
        !controller.isSavingMfa;

    return _SettingsSectionCard(
      key: const ValueKey<String>('settings-security-section'),
      title: 'Sign-in security',
      icon: Icons.security_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Multi-factor authentication',
            style: typography.body.copyWith(color: colors.textPrimary),
          ),
          SizedBox(height: spacing.space1),
          Text(
            'When on, Envoy emails you a code after you sign in.',
            style: typography.caption.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.space2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Expanded(
                child: Text(
                  'Require an email code',
                  style: typography.body.copyWith(color: colors.textPrimary),
                ),
              ),
              Semantics(
                label: 'Multi-factor authentication',
                child: Switch(
                  key: const ValueKey<String>('settings-mfa-switch'),
                  value: controller.mfaDraft,
                  onChanged: canToggleMfa ? controller.updateMfaDraft : null,
                ),
              ),
            ],
          ),
          if (controller.mfaSaveError != null) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              key: const ValueKey<String>('settings-mfa-error'),
              tone: EnvoyNoticeTone.danger,
              icon: Icons.error_outline_rounded,
              title: "MFA setting couldn't be saved",
              message: controller.mfaSaveError!,
              actionLabel: controller.canSaveMfa ? 'Try again' : null,
              onAction: controller.canSaveMfa
                  ? () => unawaited(controller.saveMfaSetting())
                  : null,
            ),
          ],
          SizedBox(height: spacing.space3),
          Align(
            alignment: Alignment.centerLeft,
            child: _SettingsActionButton(
              key: const ValueKey<String>('settings-save-mfa'),
              label: 'Save MFA setting',
              busyLabel: 'Saving…',
              isBusy: controller.isSavingMfa,
              onPressed: controller.canSaveMfa
                  ? () => unawaited(controller.saveMfaSetting())
                  : null,
              kind: _SettingsActionKind.secondary,
            ),
          ),
          SizedBox(height: spacing.space5),
          Text(
            'Sign-in credential',
            style: typography.label.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.space2),
          TextField(
            key: const ValueKey<String>('settings-new-credential'),
            controller: _newCredentialField,
            enabled: !controller.isChangingCredential,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            textInputAction: TextInputAction.done,
            autofillHints: const <String>[AutofillHints.newPassword],
            style: typography.body.copyWith(color: colors.textPrimary),
            cursorColor: colors.lagoon700,
            onChanged: controller.updateNewCredential,
            decoration: _settingsInputDecoration(
              context,
              label: 'New sign-in credential',
              hint: 'Enter a new credential',
              helperText: 'Changing it signs out your other active sessions.',
              errorText: controller.credentialFieldError,
            ),
          ),
          if (controller.credentialSaveError != null) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              key: const ValueKey<String>('settings-credential-error'),
              tone: EnvoyNoticeTone.danger,
              icon: Icons.error_outline_rounded,
              title: "Sign-in credential couldn't be changed",
              message: controller.credentialSaveError!,
              actionLabel: controller.canChangeCredential ? 'Try again' : null,
              onAction: controller.canChangeCredential
                  ? () => unawaited(controller.changeSignInCredential())
                  : null,
            ),
          ],
          SizedBox(height: spacing.space4),
          Align(
            alignment: Alignment.centerLeft,
            child: _SettingsActionButton(
              key: const ValueKey<String>('settings-change-credential'),
              label: 'Change sign-in credential',
              busyLabel: 'Updating…',
              isBusy: controller.isChangingCredential,
              onPressed: controller.canChangeCredential
                  ? () => unawaited(controller.changeSignInCredential())
                  : null,
              kind: _SettingsActionKind.secondary,
            ),
          ),
          SizedBox(height: spacing.space5),
          Text(
            'Active sessions',
            style: typography.label.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.space2),
          if (controller.isLoadingSessions && controller.sessions.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(bottom: spacing.space2),
              child: const _InlineProgress(
                label: 'Refreshing active sessions…',
              ),
            ),
          if (controller.sessionsLoadError != null) ...<Widget>[
            EnvoyNoticeBanner(
              key: const ValueKey<String>('settings-sessions-load-error'),
              tone: EnvoyNoticeTone.danger,
              icon: Icons.error_outline_rounded,
              title: "Active sessions couldn't load",
              message: controller.sessionsLoadError!,
              actionLabel: !controller.isOffline ? 'Try again' : null,
              onAction: !controller.isOffline
                  ? () => unawaited(controller.loadSessions())
                  : null,
            ),
            SizedBox(height: spacing.space3),
          ],
          if (controller.revokeSessionError != null) ...<Widget>[
            EnvoyNoticeBanner(
              key: const ValueKey<String>('settings-revoke-error'),
              tone: EnvoyNoticeTone.danger,
              icon: Icons.error_outline_rounded,
              title: "Session couldn't be revoked",
              message: controller.revokeSessionError!,
              actionLabel:
                  controller.failedRevokeSessionId != null &&
                      !controller.isOffline
                  ? 'Try again'
                  : null,
              onAction:
                  controller.failedRevokeSessionId != null &&
                      !controller.isOffline
                  ? () => unawaited(controller.retryRevokeSession())
                  : null,
            ),
            SizedBox(height: spacing.space3),
          ],
          if (controller.sessions.isEmpty)
            Text(
              'No active signed-in sessions. Sessions appear here when you '
              'sign in on a device.',
              style: typography.body.copyWith(color: colors.textSecondary),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (final AccountSession session in controller.sessions) ...[
                  _SessionRow(controller: controller, session: session),
                  if (session != controller.sessions.last)
                    SizedBox(height: spacing.space3),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildLegalCard(BuildContext context) {
    final SettingsController controller = widget.controller;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    final EnvoyColors colors = context.colors;

    return _SettingsSectionCard(
      key: const ValueKey<String>('settings-legal-section'),
      title: 'Legal documents',
      icon: Icons.description_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (controller.isLoadingLegal && controller.legalStatuses.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(bottom: spacing.space2),
              child: const _InlineProgress(
                label: 'Refreshing legal documents…',
              ),
            ),
          if (controller.legalLoadError != null) ...<Widget>[
            EnvoyNoticeBanner(
              key: const ValueKey<String>('settings-legal-load-error'),
              tone: EnvoyNoticeTone.danger,
              icon: Icons.error_outline_rounded,
              title: "Legal documents couldn't load",
              message: controller.legalLoadError!,
              actionLabel: !controller.isOffline ? 'Try again' : null,
              onAction: !controller.isOffline
                  ? () => unawaited(controller.loadLegalAcceptances())
                  : null,
            ),
            SizedBox(height: spacing.space3),
          ],
          if (controller.legalStatuses.isEmpty)
            Text(
              'No legal documents are published yet.',
              style: typography.body.copyWith(color: colors.textSecondary),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (final LegalAcceptanceStatus status
                    in controller.legalStatuses) ...<Widget>[
                  _LegalDocumentRow(
                    status: status,
                    canView: controller.canViewLegalDocument(),
                    onView: () => unawaited(
                      _openLegalDocument(status.currentDocument.documentType),
                    ),
                  ),
                  if (status != controller.legalStatuses.last)
                    SizedBox(height: spacing.space4),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildPrivacyCard(BuildContext context) {
    final SettingsController controller = widget.controller;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    final EnvoyColors colors = context.colors;

    return _SettingsSectionCard(
      key: const ValueKey<String>('settings-privacy-section'),
      title: 'Privacy requests',
      icon: Icons.privacy_tip_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Ask for a copy of your data, a correction, or erasure. Each '
            "request's status appears here.",
            style: typography.body.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.space3),
          Wrap(
            spacing: spacing.space2,
            runSpacing: spacing.space2,
            children: <Widget>[
              _SettingsActionButton(
                key: const ValueKey<String>('settings-request-export'),
                label: 'Request data export',
                busyLabel: 'Requesting…',
                isBusy: controller.isSubmittingPrivacy(
                  PrivacyRequestType.export,
                ),
                onPressed:
                    controller.canRequestPrivacy(PrivacyRequestType.export)
                    ? () => unawaited(controller.requestDataExport())
                    : null,
                kind: _SettingsActionKind.secondary,
              ),
              _SettingsActionButton(
                key: const ValueKey<String>('settings-request-correction'),
                label: 'Request data correction',
                busyLabel: 'Requesting…',
                isBusy: controller.isSubmittingPrivacy(
                  PrivacyRequestType.correction,
                ),
                onPressed:
                    controller.canRequestPrivacy(PrivacyRequestType.correction)
                    ? () => unawaited(controller.requestDataCorrection())
                    : null,
                kind: _SettingsActionKind.secondary,
              ),
              _SettingsActionButton(
                key: const ValueKey<String>('settings-request-erasure'),
                label: 'Request data erasure',
                busyLabel: 'Requesting…',
                isBusy: controller.isSubmittingPrivacy(
                  PrivacyRequestType.erasure,
                ),
                onPressed:
                    controller.canRequestPrivacy(PrivacyRequestType.erasure)
                    ? () => unawaited(controller.requestDataErasure())
                    : null,
                kind: _SettingsActionKind.secondary,
              ),
            ],
          ),
          if (controller.isLoadingPrivacy &&
              controller.privacyRequests.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(top: spacing.space3),
              child: const _InlineProgress(
                label: 'Refreshing privacy requests…',
              ),
            ),
          if (controller.privacyLoadError != null) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              key: const ValueKey<String>('settings-privacy-load-error'),
              tone: EnvoyNoticeTone.danger,
              icon: Icons.error_outline_rounded,
              title: "Privacy requests couldn't load",
              message: controller.privacyLoadError!,
              actionLabel: !controller.isOffline ? 'Try again' : null,
              onAction: !controller.isOffline
                  ? () => unawaited(controller.loadPrivacyRequests())
                  : null,
            ),
          ],
          if (controller.privacyCreateError != null) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              key: const ValueKey<String>('settings-privacy-create-error'),
              tone: EnvoyNoticeTone.danger,
              icon: Icons.error_outline_rounded,
              title: "Privacy request couldn't be submitted",
              message: controller.privacyCreateError!,
              actionLabel:
                  controller.failedPrivacyRequestType != null &&
                      controller.canRequestPrivacy(
                        controller.failedPrivacyRequestType!,
                      )
                  ? 'Try again'
                  : null,
              onAction:
                  controller.failedPrivacyRequestType != null &&
                      controller.canRequestPrivacy(
                        controller.failedPrivacyRequestType!,
                      )
                  ? () => unawaited(controller.retryPrivacyRequest())
                  : null,
            ),
          ],
          if (controller.downloadError != null) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              key: const ValueKey<String>('settings-download-error'),
              tone: EnvoyNoticeTone.danger,
              icon: Icons.error_outline_rounded,
              title: "Export couldn't be downloaded",
              message: controller.downloadError!,
              actionLabel:
                  controller.failedDownloadRequestId != null &&
                      controller.canDownloadPrivacy(
                        controller.failedDownloadRequestId!,
                      )
                  ? 'Try again'
                  : null,
              onAction:
                  controller.failedDownloadRequestId != null &&
                      controller.canDownloadPrivacy(
                        controller.failedDownloadRequestId!,
                      )
                  ? () => unawaited(controller.retryDownloadExport())
                  : null,
            ),
          ],
          SizedBox(height: spacing.space4),
          if (controller.privacyRequests.isEmpty)
            _PrivacyEmptyState(
              onRequestExport:
                  controller.canRequestPrivacy(PrivacyRequestType.export)
                  ? () => unawaited(controller.requestDataExport())
                  : null,
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (final PrivacyRequest request
                    in controller.privacyRequests) ...<Widget>[
                  _PrivacyRequestRow(controller: controller, request: request),
                  if (request != controller.privacyRequests.last)
                    SizedBox(height: spacing.space3),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildShortcutsCard(BuildContext context) {
    final SettingsController controller = widget.controller;
    final EnvoySpacing spacing = context.spacing;
    return _SettingsSectionCard(
      key: const ValueKey<String>('settings-shortcuts-section'),
      title: 'Shortcuts',
      icon: Icons.tune_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Align(
            alignment: Alignment.centerLeft,
            child: _SettingsActionButton(
              key: const ValueKey<String>(
                'settings-open-notification-settings',
              ),
              label: 'Notification settings',
              busyLabel: 'Opening…',
              isBusy: controller.isOpeningNotificationSettings,
              onPressed: !controller.isOpeningNotificationSettings
                  ? () => unawaited(controller.openNotificationSettings())
                  : null,
              kind: _SettingsActionKind.tertiary,
            ),
          ),
          if (controller.notificationSettingsError != null) ...<Widget>[
            SizedBox(height: spacing.space2),
            EnvoyNoticeBanner(
              key: const ValueKey<String>('settings-notification-error'),
              tone: EnvoyNoticeTone.danger,
              icon: Icons.error_outline_rounded,
              title: "Notification settings couldn't open",
              message: controller.notificationSettingsError!,
              actionLabel: !controller.isOpeningNotificationSettings
                  ? 'Try again'
                  : null,
              onAction: !controller.isOpeningNotificationSettings
                  ? () => unawaited(controller.openNotificationSettings())
                  : null,
            ),
          ],
          SizedBox(height: spacing.space1),
          _ShortcutLink(
            key: const ValueKey<String>('settings-open-agent-controls'),
            label: 'Open agent controls',
            onPressed: () => _openRoute(AppRoutes.agentControls),
          ),
          _ShortcutLink(
            key: const ValueKey<String>('settings-open-memory'),
            label: 'Open memory',
            onPressed: () => _openRoute(AppRoutes.memory),
          ),
          _ShortcutLink(
            key: const ValueKey<String>('settings-open-onboarding'),
            label: 'Open onboarding checklist',
            onPressed: () => _openRoute(AppRoutes.onboarding),
          ),
          _ShortcutLink(
            key: const ValueKey<String>('settings-open-owner-profile'),
            label: 'Open owner profile',
            onPressed: () => _openRoute(AppRoutes.ownerProfile),
          ),
          _ShortcutLink(
            key: const ValueKey<String>('settings-open-payment-methods'),
            label: 'Open payment methods',
            onPressed: () => _openRoute(AppRoutes.paymentMethods),
          ),
          _ShortcutLink(
            key: const ValueKey<String>('settings-open-safety-help'),
            label: 'Open safety and help',
            onPressed: () => _openRoute(AppRoutes.safetyHelp),
          ),
        ],
      ),
    );
  }

  Widget _buildLifecycleCard(BuildContext context) {
    final SettingsController controller = widget.controller;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    final EnvoyColors colors = context.colors;
    return _SettingsSectionCard(
      key: const ValueKey<String>('settings-lifecycle-section'),
      title: 'Account lifecycle',
      icon: Icons.logout_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (controller.signOutError != null) ...<Widget>[
            EnvoyNoticeBanner(
              key: const ValueKey<String>('settings-sign-out-error'),
              tone: EnvoyNoticeTone.danger,
              icon: Icons.error_outline_rounded,
              title: "Couldn't sign out",
              message: controller.signOutError!,
              actionLabel: controller.canSignOut ? 'Try again' : null,
              onAction: controller.canSignOut
                  ? () => unawaited(controller.retrySignOut())
                  : null,
            ),
            SizedBox(height: spacing.space3),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: _SettingsActionButton(
              key: const ValueKey<String>('settings-sign-out'),
              label: 'Sign out',
              busyLabel: 'Signing out…',
              isBusy: controller.isSigningOut,
              onPressed: controller.canSignOut
                  ? () => unawaited(controller.signOut())
                  : null,
              kind: _SettingsActionKind.secondary,
            ),
          ),
          SizedBox(height: spacing.space4),
          Text(
            'Deactivating pauses your personal agent and signs you out. You '
            'can reactivate when you sign in again.',
            style: typography.caption.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.space2),
          Align(
            alignment: Alignment.centerLeft,
            child: _SettingsActionButton(
              key: const ValueKey<String>('settings-deactivate'),
              label: 'Deactivate account',
              busyLabel: 'Deactivating…',
              isBusy: controller.isDeactivating,
              onPressed: controller.canDeactivate
                  ? () => unawaited(_confirmDeactivate())
                  : null,
              kind: _SettingsActionKind.danger,
            ),
          ),
          SizedBox(height: spacing.space3),
          Text(
            "Deleting removes your account and applies Envoy's data retention "
            'rules. This action cannot be undone.',
            style: typography.caption.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.space2),
          Align(
            alignment: Alignment.centerLeft,
            child: _SettingsActionButton(
              key: const ValueKey<String>('settings-delete'),
              label: 'Delete account',
              busyLabel: 'Deleting…',
              isBusy: controller.isDeleting,
              onPressed: controller.canDelete
                  ? () => unawaited(_confirmDelete())
                  : null,
              kind: _SettingsActionKind.danger,
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsSectionCard extends StatelessWidget {
  const _SettingsSectionCard({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;
    final EnvoyRadii radii = context.radii;
    final EnvoyElevation elevation = context.elevation;
    final EnvoyTypography typography = context.typography;
    return Container(
      padding: EdgeInsets.all(spacing.space4),
      decoration: elevation.shadow1.decoration(
        color: colors.surface,
        borderRadius: radii.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ExcludeSemantics(
                child: Icon(icon, size: sizing.iconMd, color: colors.lagoon700),
              ),
              SizedBox(width: spacing.space2),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: typography.heading.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: spacing.space4),
          child,
        ],
      ),
    );
  }
}

class _PendingEmailNotice extends StatelessWidget {
  const _PendingEmailNotice({required this.controller});

  final SettingsController controller;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;
    final EnvoyRadii radii = context.radii;
    final EnvoyTypography typography = context.typography;
    return Container(
      key: const ValueKey<String>('settings-pending-email'),
      padding: EdgeInsets.all(spacing.space4),
      decoration: BoxDecoration(
        color: colors.surfaceSecondary,
        borderRadius: radii.md,
        border: Border.all(color: colors.lagoon700),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ExcludeSemantics(
                child: Icon(
                  Icons.outgoing_mail,
                  size: sizing.iconMd,
                  color: colors.lagoon700,
                ),
              ),
              SizedBox(width: spacing.space2),
              Expanded(
                child: Text(
                  'Pending email change',
                  style: typography.label.copyWith(color: colors.lagoon900),
                ),
              ),
            ],
          ),
          SizedBox(height: spacing.space2),
          Text(
            'We sent a verification code to ${controller.pendingEmail}. Enter '
            'it below to finish changing your email. Until then, '
            '${controller.currentEmail} stays your sign-in email.',
            style: typography.body.copyWith(color: colors.lagoon900),
          ),
          if (controller.emailResendError != null) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              key: const ValueKey<String>('settings-email-resend-error'),
              tone: EnvoyNoticeTone.danger,
              icon: Icons.error_outline_rounded,
              title: "Verification code couldn't be resent",
              message: controller.emailResendError!,
              actionLabel: controller.canResendVerificationCode
                  ? 'Try again'
                  : null,
              onAction: controller.canResendVerificationCode
                  ? () => unawaited(controller.retryResendVerificationCode())
                  : null,
            ),
          ],
          if (controller.emailCancelError != null) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              key: const ValueKey<String>('settings-email-cancel-error'),
              tone: EnvoyNoticeTone.danger,
              icon: Icons.error_outline_rounded,
              title: "Pending email change couldn't be cancelled",
              message: controller.emailCancelError!,
              actionLabel: controller.canCancelPendingEmailChange
                  ? 'Try again'
                  : null,
              onAction: controller.canCancelPendingEmailChange
                  ? () => unawaited(controller.retryCancelPendingEmailChange())
                  : null,
            ),
          ],
          SizedBox(height: spacing.space3),
          Wrap(
            spacing: spacing.space2,
            runSpacing: spacing.space2,
            children: <Widget>[
              _SettingsActionButton(
                key: const ValueKey<String>('settings-resend-email-code'),
                label: 'Resend verification code',
                busyLabel: 'Resending…',
                isBusy: controller.isResendingEmail,
                onPressed: controller.canResendVerificationCode
                    ? () => unawaited(controller.resendVerificationCode())
                    : null,
                kind: _SettingsActionKind.secondary,
              ),
              _SettingsActionButton(
                key: const ValueKey<String>('settings-cancel-email-change'),
                label: 'Cancel pending email change',
                busyLabel: 'Cancelling…',
                isBusy: controller.isCancellingEmail,
                onPressed: controller.canCancelPendingEmailChange
                    ? () => unawaited(controller.cancelPendingEmailChange())
                    : null,
                kind: _SettingsActionKind.tertiary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PendingLegalCard extends StatelessWidget {
  const _PendingLegalCard({
    required this.controller,
    required this.status,
    required this.onView,
  });

  final SettingsController controller;
  final LegalAcceptanceStatus status;
  final VoidCallback onView;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;
    final EnvoyRadii radii = context.radii;
    final EnvoyTypography typography = context.typography;
    final LegalDocumentType type = status.currentDocument.documentType;
    final String label = _legalDocumentLabel(type);
    final bool viewed = controller.hasViewedLegalDocument(type);
    final bool showError =
        controller.legalAcceptError != null &&
        (controller.legalAcceptErrorType == null ||
            controller.legalAcceptErrorType == type);
    final String message;
    if (status.accepted != null) {
      message =
          'You accepted version ${status.accepted!.documentVersion} on '
          '${_formatTimestamp(context, status.accepted!.acceptedAt)}. '
          'Version ${status.currentDocument.version} is now current. View it '
          'and accept to restore account and agent actions.';
    } else {
      message =
          "You haven't accepted $label yet. Version "
          '${status.currentDocument.version} is current. View it and accept '
          'to continue.';
    }
    return Container(
      key: ValueKey<String>('settings-pending-legal-${type.wire}'),
      padding: EdgeInsets.all(spacing.space4),
      decoration: BoxDecoration(
        color: colors.warning100,
        borderRadius: radii.md,
        border: Border.all(color: colors.warning300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ExcludeSemantics(
                child: Icon(
                  Icons.description_outlined,
                  size: sizing.iconMd,
                  color: colors.warning700,
                ),
              ),
              SizedBox(width: spacing.space2),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Review updated $label',
                    style: typography.label.copyWith(color: colors.warning900),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: spacing.space2),
          Text(
            message,
            style: typography.body.copyWith(color: colors.warning900),
          ),
          if (!viewed) ...<Widget>[
            SizedBox(height: spacing.space2),
            Text(
              'Open the updated document to review it before accepting.',
              style: typography.caption.copyWith(color: colors.warning900),
            ),
          ],
          if (showError) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              key: ValueKey<String>('settings-legal-accept-error-${type.wire}'),
              tone: EnvoyNoticeTone.danger,
              icon: Icons.error_outline_rounded,
              title: "Legal acceptance couldn't be saved",
              message: controller.legalAcceptError!,
              actionLabel:
                  controller.legalAcceptErrorType == type &&
                      controller.canAcceptLegalDocument(type)
                  ? 'Try again'
                  : null,
              onAction:
                  controller.legalAcceptErrorType == type &&
                      controller.canAcceptLegalDocument(type)
                  ? () => unawaited(controller.retryAcceptLegalDocument())
                  : null,
            ),
          ],
          SizedBox(height: spacing.space3),
          Wrap(
            spacing: spacing.space2,
            runSpacing: spacing.space2,
            children: <Widget>[
              _SettingsActionButton(
                key: ValueKey<String>(
                  'settings-pending-view-legal-${type.wire}',
                ),
                label: 'View legal document',
                busyLabel: 'Opening…',
                isBusy: false,
                onPressed: controller.canViewLegalDocument() ? onView : null,
                kind: _SettingsActionKind.secondary,
              ),
              _SettingsActionButton(
                key: ValueKey<String>('settings-accept-legal-${type.wire}'),
                label: 'Accept updated legal document',
                busyLabel: 'Accepting…',
                isBusy: controller.isAcceptingLegal(type),
                onPressed: controller.canAcceptLegalDocument(type)
                    ? () => unawaited(controller.acceptLegalDocument(type))
                    : null,
                kind: _SettingsActionKind.primary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SessionRow extends StatelessWidget {
  const _SessionRow({required this.controller, required this.session});

  final SettingsController controller;
  final AccountSession session;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;
    final EnvoyTypography typography = context.typography;
    final bool active = session.status == AccountSessionStatus.active;
    return Container(
      key: ValueKey<String>('settings-session-${session.id}'),
      padding: EdgeInsets.all(spacing.space3),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: context.radii.md,
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ExcludeSemantics(
                child: Icon(
                  Icons.devices_rounded,
                  size: sizing.iconSm,
                  color: colors.neutral700,
                ),
              ),
              SizedBox(width: spacing.space2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      session.deviceLabel,
                      style: typography.label.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                    SizedBox(height: spacing.space1),
                    Text(
                      '${_platformLabel(session.platform)} · Last active '
                      '${_formatTimestamp(context, session.lastActiveAt)}',
                      style: typography.caption.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                    SizedBox(height: spacing.space1),
                    Text(
                      'Status: ${active ? 'Active' : 'Revoked'}',
                      style: typography.caption.copyWith(
                        color: active
                            ? colors.success700
                            : colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (active) ...<Widget>[
            SizedBox(height: spacing.space2),
            Align(
              alignment: Alignment.centerLeft,
              child: _SettingsActionButton(
                key: ValueKey<String>('settings-revoke-session-${session.id}'),
                label: 'Revoke session',
                busyLabel: 'Revoking…',
                isBusy: controller.isRevokingSession(session.id),
                onPressed: controller.canRevokeSession(session.id)
                    ? () => unawaited(controller.revokeSession(session.id))
                    : null,
                kind: _SettingsActionKind.tertiary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LegalDocumentRow extends StatelessWidget {
  const _LegalDocumentRow({
    required this.status,
    required this.canView,
    required this.onView,
  });

  final LegalAcceptanceStatus status;
  final bool canView;
  final VoidCallback onView;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    final LegalDocument document = status.currentDocument;
    final LegalAcceptance? accepted = status.accepted;
    final String label = _legalDocumentLabel(document.documentType);
    final String acceptedText = accepted == null
        ? 'Not accepted yet'
        : 'Accepted version ${accepted.documentVersion} on '
              '${_formatTimestamp(context, accepted.acceptedAt)}';
    return Container(
      key: ValueKey<String>('settings-legal-row-${document.documentType.wire}'),
      padding: EdgeInsets.all(spacing.space3),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: context.radii.md,
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            document.title.isEmpty ? label : document.title,
            style: typography.label.copyWith(color: colors.textPrimary),
          ),
          SizedBox(height: spacing.space1),
          Text(
            acceptedText,
            style: typography.caption.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.space1),
          Text(
            'Current version ${document.version}',
            style: typography.caption.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.space2),
          Align(
            alignment: Alignment.centerLeft,
            child: _SettingsActionButton(
              key: ValueKey<String>(
                'settings-view-legal-${document.documentType.wire}',
              ),
              label: 'View legal document',
              busyLabel: 'Opening…',
              isBusy: false,
              onPressed: canView ? onView : null,
              kind: _SettingsActionKind.tertiary,
            ),
          ),
        ],
      ),
    );
  }
}

class _PrivacyEmptyState extends StatelessWidget {
  const _PrivacyEmptyState({required this.onRequestExport});

  final VoidCallback? onRequestExport;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;
    final EnvoyTypography typography = context.typography;
    return Semantics(
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          EnvoyRouteIllustration(
            illustration: RouteIllustration.noPrivacyRequestsRoute,
            width: sizing.controlPrimary * 4,
          ),
          SizedBox(height: spacing.space3),
          Text(
            'No privacy requests yet',
            textAlign: TextAlign.center,
            style: typography.heading.copyWith(color: colors.textPrimary),
          ),
          SizedBox(height: spacing.space2),
          Text(
            'Ask for a copy of your data, a correction, or erasure and each '
            'request will appear here.',
            textAlign: TextAlign.center,
            style: typography.body.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.space4),
          _SettingsActionButton(
            key: const ValueKey<String>('settings-empty-request-export'),
            label: 'Request data export',
            busyLabel: 'Requesting…',
            isBusy: false,
            onPressed: onRequestExport,
            kind: _SettingsActionKind.secondary,
          ),
        ],
      ),
    );
  }
}

class _PrivacyRequestRow extends StatelessWidget {
  const _PrivacyRequestRow({required this.controller, required this.request});

  final SettingsController controller;
  final PrivacyRequest request;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    final String typeLabel = _privacyRequestTypeLabel(request.requestType);
    final String statusLabel = _privacyRequestStatusLabel(request.status);
    final String requested =
        'Requested ${_formatTimestamp(context, request.requestedAt)}';
    final DateTime? completedAt = request.completedAt;
    final bool canDownload =
        request.requestType == PrivacyRequestType.export &&
        request.status == PrivacyRequestStatus.completed;
    return Container(
      key: ValueKey<String>('settings-privacy-request-${request.id}'),
      padding: EdgeInsets.all(spacing.space3),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: context.radii.md,
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            typeLabel,
            style: typography.label.copyWith(color: colors.textPrimary),
          ),
          SizedBox(height: spacing.space1),
          Text(
            'Status: $statusLabel',
            style: typography.caption.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.space1),
          Text(
            requested,
            style: typography.caption.copyWith(color: colors.textSecondary),
          ),
          if (completedAt != null) ...<Widget>[
            SizedBox(height: spacing.space1),
            Text(
              'Completed ${_formatTimestamp(context, completedAt)}',
              style: typography.caption.copyWith(color: colors.textSecondary),
            ),
          ],
          if (canDownload) ...<Widget>[
            SizedBox(height: spacing.space2),
            Align(
              alignment: Alignment.centerLeft,
              child: _SettingsActionButton(
                key: ValueKey<String>('settings-download-export-${request.id}'),
                label: 'Download data export',
                busyLabel: 'Downloading…',
                isBusy: controller.isDownloadingPrivacy(request.id),
                onPressed: controller.canDownloadPrivacy(request.id)
                    ? () => unawaited(
                        controller.downloadPrivacyExport(request.id),
                      )
                    : null,
                kind: _SettingsActionKind.secondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ShortcutLink extends StatelessWidget {
  const _ShortcutLink({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;
    final EnvoyRadii radii = context.radii;
    final EnvoyTypography typography = context.typography;
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: colors.lagoon700,
          minimumSize: Size(sizing.controlTouchMin, sizing.controlTouchMin),
          padding: EdgeInsets.symmetric(
            horizontal: spacing.space3,
            vertical: spacing.space1,
          ),
          textStyle: typography.label,
          shape: RoundedRectangleBorder(borderRadius: radii.md),
        ),
        child: Text(label, textAlign: TextAlign.center),
      ),
    );
  }
}

class _InlineProgress extends StatelessWidget {
  const _InlineProgress({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    return Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          _BusySpinner(color: colors.lagoon700),
          SizedBox(width: spacing.space2),
          Expanded(
            child: Text(
              label,
              style: typography.body.copyWith(color: colors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

class _BusySpinner extends StatelessWidget {
  const _BusySpinner({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    final EnvoySizing sizing = context.sizing;
    if (context.motion.isReduced) {
      return ExcludeSemantics(
        child: Icon(
          Icons.hourglass_empty_rounded,
          size: sizing.iconSm,
          color: color,
        ),
      );
    }
    return SizedBox.square(
      dimension: sizing.iconSm,
      child: CircularProgressIndicator(
        color: color,
        strokeWidth: sizing.focusRingWidth,
      ),
    );
  }
}

class _BusyLabel extends StatelessWidget {
  const _BusyLabel({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final EnvoySpacing spacing = context.spacing;
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: spacing.space2,
      runSpacing: spacing.space1,
      children: <Widget>[
        _BusySpinner(color: color),
        Text(label, textAlign: TextAlign.center),
      ],
    );
  }
}

enum _SettingsActionKind { primary, secondary, tertiary, danger }

class _SettingsActionButton extends StatelessWidget {
  const _SettingsActionButton({
    super.key,
    required this.label,
    required this.busyLabel,
    required this.isBusy,
    required this.onPressed,
    required this.kind,
  });

  final String label;
  final String busyLabel;
  final bool isBusy;
  final VoidCallback? onPressed;
  final _SettingsActionKind kind;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;
    final EnvoyRadii radii = context.radii;
    final EnvoyTypography typography = context.typography;
    final bool enabled = onPressed != null;

    final Widget child = isBusy
        ? _BusyLabel(
            label: busyLabel,
            color: switch (kind) {
              _SettingsActionKind.primary =>
                enabled ? colors.lagoon100 : colors.neutral500,
              _SettingsActionKind.secondary =>
                enabled ? colors.lagoon700 : colors.neutral500,
              _SettingsActionKind.tertiary =>
                enabled ? colors.lagoon700 : colors.neutral500,
              _SettingsActionKind.danger =>
                enabled ? colors.danger700 : colors.neutral500,
            },
          )
        : Text(label, textAlign: TextAlign.center);

    switch (kind) {
      case _SettingsActionKind.primary:
        return FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: colors.lagoon700,
            foregroundColor: colors.lagoon100,
            disabledBackgroundColor: colors.neutral300,
            disabledForegroundColor: colors.neutral500,
            minimumSize: Size(sizing.controlTouchMin, sizing.controlPrimary),
            padding: EdgeInsets.symmetric(horizontal: spacing.space5),
            textStyle: typography.label,
            shape: RoundedRectangleBorder(borderRadius: radii.md),
          ),
          child: child,
        );
      case _SettingsActionKind.secondary:
        return OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            foregroundColor: colors.lagoon700,
            disabledForegroundColor: colors.neutral500,
            side: BorderSide(
              color: enabled ? colors.lagoon700 : colors.neutral300,
            ),
            minimumSize: Size(sizing.controlTouchMin, sizing.controlPrimary),
            padding: EdgeInsets.symmetric(horizontal: spacing.space5),
            textStyle: typography.label,
            shape: RoundedRectangleBorder(borderRadius: radii.md),
          ),
          child: child,
        );
      case _SettingsActionKind.tertiary:
      case _SettingsActionKind.danger:
        return TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            foregroundColor: kind == _SettingsActionKind.danger
                ? colors.danger700
                : colors.lagoon700,
            disabledForegroundColor: colors.neutral500,
            minimumSize: Size(sizing.controlTouchMin, sizing.controlTouchMin),
            padding: EdgeInsets.symmetric(
              horizontal: spacing.space3,
              vertical: spacing.space2,
            ),
            textStyle: typography.label,
            shape: RoundedRectangleBorder(borderRadius: radii.md),
          ),
          child: child,
        );
    }
  }
}

class _LegalDocumentModal extends StatelessWidget {
  const _LegalDocumentModal({required this.controller});

  final SettingsController controller;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;
    final EnvoyRadii radii = context.radii;
    final EnvoyTypography typography = context.typography;
    return Dialog(
      key: const ValueKey<String>('settings-legal-modal'),
      backgroundColor: colors.surface,
      surfaceTintColor: colors.surface,
      insetPadding: EdgeInsets.all(spacing.space4),
      shape: RoundedRectangleBorder(borderRadius: radii.lg),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: sizing.controlPrimary * 8,
          maxHeight: sizing.controlPrimary * 10,
        ),
        child: Padding(
          padding: EdgeInsets.all(spacing.space5),
          child: AnimatedBuilder(
            animation: controller,
            builder: (BuildContext context, Widget? _) {
              final LegalDocumentType? type = controller.legalDocumentType;
              final LegalDocument? document = controller.legalDocument;
              final String title =
                  document?.title ??
                  (type == null ? 'Legal document' : _legalDocumentLabel(type));
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            title,
                            style: typography.heading.copyWith(
                              color: colors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close legal document',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: Icon(
                          Icons.close_rounded,
                          size: sizing.iconMd,
                          color: colors.textSecondary,
                        ),
                        constraints: BoxConstraints(
                          minWidth: sizing.controlTouchMin,
                          minHeight: sizing.controlTouchMin,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: spacing.space4),
                  Flexible(child: _buildModalBody(context, document)),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildModalBody(BuildContext context, LegalDocument? document) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    if (controller.isLoadingLegalDocument) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: spacing.space6),
        child: Semantics(
          liveRegion: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _BusySpinner(color: colors.lagoon700),
              SizedBox(height: spacing.space3),
              Text(
                'Loading legal document…',
                textAlign: TextAlign.center,
                style: typography.body.copyWith(color: colors.textSecondary),
              ),
            ],
          ),
        ),
      );
    }
    if (controller.legalDocumentError != null) {
      return SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            EnvoyNoticeBanner(
              key: const ValueKey<String>('settings-legal-document-error'),
              tone: EnvoyNoticeTone.danger,
              icon: Icons.error_outline_rounded,
              title: "Legal document couldn't load",
              message: controller.legalDocumentError!,
              actionLabel: !controller.isOffline ? 'Try again' : null,
              onAction: !controller.isOffline
                  ? () => unawaited(controller.retryLegalDocument())
                  : null,
            ),
          ],
        ),
      );
    }
    if (document == null) {
      return Text(
        'No legal document is selected.',
        style: typography.body.copyWith(color: colors.textSecondary),
      );
    }
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (controller.isOffline) ...<Widget>[
            const EnvoyNoticeBanner(
              tone: EnvoyNoticeTone.warning,
              icon: Icons.cloud_off_outlined,
              message:
                  "You're offline. Showing the saved legal document read-only.",
              liveRegion: false,
            ),
            SizedBox(height: spacing.space3),
          ],
          Text(
            'Version ${document.version}',
            style: typography.caption.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.space3),
          Text(
            document.bodyText,
            style: typography.body.copyWith(color: colors.textPrimary),
          ),
        ],
      ),
    );
  }
}

InputDecoration _settingsInputDecoration(
  BuildContext context, {
  required String label,
  required String hint,
  String? helperText,
  String? errorText,
}) {
  final EnvoyColors colors = context.colors;
  final EnvoySpacing spacing = context.spacing;
  final EnvoySizing sizing = context.sizing;
  final EnvoyRadii radii = context.radii;
  final EnvoyTypography typography = context.typography;
  final OutlineInputBorder border = OutlineInputBorder(
    borderRadius: radii.sm,
    borderSide: BorderSide(color: colors.border),
  );
  return InputDecoration(
    labelText: label,
    hintText: hint,
    helperText: helperText,
    errorText: errorText,
    labelStyle: typography.label.copyWith(color: colors.textSecondary),
    floatingLabelStyle: typography.label.copyWith(color: colors.lagoon700),
    hintStyle: typography.body.copyWith(color: colors.neutral500),
    helperStyle: typography.caption.copyWith(color: colors.textSecondary),
    errorStyle: typography.caption.copyWith(color: colors.danger700),
    filled: true,
    fillColor: colors.surface,
    contentPadding: EdgeInsets.symmetric(
      horizontal: spacing.space4,
      vertical: spacing.space3,
    ),
    border: border,
    enabledBorder: border,
    disabledBorder: OutlineInputBorder(
      borderRadius: radii.sm,
      borderSide: BorderSide(color: colors.neutral300),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: radii.sm,
      borderSide: BorderSide(
        color: colors.lagoon500,
        width: sizing.focusRingWidth,
      ),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: radii.sm,
      borderSide: BorderSide(color: colors.danger700),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: radii.sm,
      borderSide: BorderSide(
        color: colors.danger700,
        width: sizing.focusRingWidth,
      ),
    ),
  );
}

String _formatTimestamp(BuildContext context, DateTime timestamp) {
  final DateTime local = timestamp.toLocal();
  final MaterialLocalizations localizations = MaterialLocalizations.of(context);
  final String date = localizations.formatMediumDate(local);
  final String time = localizations.formatTimeOfDay(
    TimeOfDay.fromDateTime(local),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  return '$date at $time';
}

String _platformLabel(Platform platform) {
  switch (platform) {
    case Platform.ios:
      return 'iOS';
    case Platform.android:
      return 'Android';
  }
}

String _legalDocumentLabel(LegalDocumentType type) {
  switch (type) {
    case LegalDocumentType.terms:
      return 'Terms';
    case LegalDocumentType.privacy:
      return 'Privacy Policy';
    case LegalDocumentType.aiDisclosure:
      return 'AI disclosure';
  }
}

String _privacyRequestTypeLabel(PrivacyRequestType type) {
  switch (type) {
    case PrivacyRequestType.access:
      return 'Data access';
    case PrivacyRequestType.export:
      return 'Data export';
    case PrivacyRequestType.correction:
      return 'Data correction';
    case PrivacyRequestType.erasure:
      return 'Data erasure';
  }
}

String _privacyRequestStatusLabel(PrivacyRequestStatus status) {
  switch (status) {
    case PrivacyRequestStatus.open:
      return 'Open';
    case PrivacyRequestStatus.inProgress:
      return 'In progress';
    case PrivacyRequestStatus.completed:
      return 'Completed';
    case PrivacyRequestStatus.rejected:
      return 'Rejected';
  }
}
