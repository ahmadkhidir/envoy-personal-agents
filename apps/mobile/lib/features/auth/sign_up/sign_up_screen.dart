import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/app_routes.dart';
import '../../../core/contracts/contracts.dart';
import '../../../theme/theme.dart';
import '../../../widgets/notice_banner.dart';
import '../../../widgets/route_illustration.dart';
import 'sign_up_controller.dart';

/// Screen 10: Sign Up (`/sign-up`; `docs/Envoy/screens/10-sign-up.md`).
///
/// The First owner sign-up route illustration owns the welcome moment above
/// the sign-up form; the form owns the first view. Navigation is injected
/// through callbacks; when omitted, the screen opens the declared routes from
/// `docs/Envoy/screens.md`.
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({
    super.key,
    required this.controller,
    this.onBackToSignIn,
    this.onAccountCreated,
  });

  final SignUpController controller;
  final VoidCallback? onBackToSignIn;

  /// Called when account creation and personal agent provisioning complete;
  /// defaults to replacing the stack with Onboarding.
  final VoidCallback? onAccountCreated;

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen>
    with WidgetsBindingObserver {
  late final TextEditingController _emailField;
  late final TextEditingController _passwordField;
  late final TextEditingController _displayNameField;
  late final TextEditingController _localeField;
  bool _obscurePassword = true;
  bool _completionHandled = false;
  bool _legalDialogOpen = false;
  Timer? _cooldownTimer;
  int _lastCooldownSeconds = 0;

  @override
  void initState() {
    super.initState();
    _emailField = TextEditingController(text: widget.controller.email);
    _passwordField = TextEditingController(text: widget.controller.password);
    _displayNameField = TextEditingController(
      text: widget.controller.displayName,
    );
    _localeField = TextEditingController(text: widget.controller.locale);
    WidgetsBinding.instance.addObserver(this);
    widget.controller.addListener(_onControllerChanged);
    unawaited(widget.controller.initialize());
    WidgetsBinding.instance.addPostFrameCallback((_) => _handleCompletion());
  }

  @override
  void didUpdateWidget(SignUpScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _syncFields();
      _stopCooldownTimer();
      _completionHandled = false;
      unawaited(widget.controller.initialize());
      WidgetsBinding.instance.addPostFrameCallback((_) => _handleCompletion());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(widget.controller.refreshVerificationStatus());
    }
  }

  void _syncFields() {
    final SignUpController controller = widget.controller;
    _setFieldText(_emailField, controller.email);
    _setFieldText(_passwordField, controller.password);
    _setFieldText(_displayNameField, controller.displayName);
    _setFieldText(_localeField, controller.locale);
  }

  void _setFieldText(TextEditingController field, String text) {
    if (field.text != text) {
      field.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
  }

  void _onControllerChanged() {
    _syncFields();
    _updateCooldownTimer();
    _handleCompletion();
  }

  void _updateCooldownTimer() {
    if (!mounted) {
      return;
    }
    final bool throttled = widget.controller.isResendThrottled;
    if (!throttled) {
      _stopCooldownTimer();
      return;
    }
    if (_cooldownTimer != null) {
      return;
    }
    final EnvoyMotion motion = Theme.of(context).extension<EnvoyMotion>()!;
    final Duration tick = motion.standard * 5;
    _lastCooldownSeconds = widget.controller.resendCooldownSeconds;
    _cooldownTimer = Timer.periodic(tick, (Timer timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final int seconds = widget.controller.resendCooldownSeconds;
      if (seconds == 0) {
        timer.cancel();
        _cooldownTimer = null;
        _lastCooldownSeconds = 0;
        setState(() {});
        return;
      }
      if (seconds != _lastCooldownSeconds) {
        _lastCooldownSeconds = seconds;
        setState(() {});
      }
    });
  }

  void _stopCooldownTimer() {
    _cooldownTimer?.cancel();
    _cooldownTimer = null;
  }

  void _handleCompletion() {
    if (!mounted ||
        _completionHandled ||
        widget.controller.completion == null) {
      return;
    }
    _completionHandled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final VoidCallback? callback = widget.onAccountCreated;
      if (callback != null) {
        callback();
        return;
      }
      Navigator.of(context).pushNamedAndRemoveUntil(
        AppRoutes.onboarding,
        (Route<dynamic> route) => false,
      );
    });
  }

  void _backToSignIn() {
    final VoidCallback? callback = widget.onBackToSignIn;
    if (callback != null) {
      callback();
      return;
    }
    final NavigatorState navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
      return;
    }
    unawaited(navigator.pushReplacementNamed(AppRoutes.signIn));
  }

  Future<void> _openLegalDocument(LegalDocumentType type) async {
    if (_legalDialogOpen) {
      return;
    }
    _legalDialogOpen = true;
    unawaited(widget.controller.loadLegalDocumentForModal(type));
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return _LegalDocumentModal(controller: widget.controller);
      },
    );
    _legalDialogOpen = false;
    widget.controller.clearLegalDocumentModal();
  }

  @override
  void dispose() {
    _stopCooldownTimer();
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_onControllerChanged);
    _emailField.dispose();
    _passwordField.dispose();
    _displayNameField.dispose();
    _localeField.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final typography = context.typography;

    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: spacing.space5,
            vertical: spacing.space5,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: sizing.controlPrimary * 8),
              child: AnimatedBuilder(
                animation: widget.controller,
                builder: (BuildContext context, Widget? _) {
                  final SignUpController controller = widget.controller;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: sizing.controlPrimary * 6,
                          ),
                          child: const AspectRatio(
                            aspectRatio: 3 / 2,
                            child: EnvoyRouteIllustration(
                              illustration:
                                  RouteIllustration.firstOwnerSignUpRoute,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: spacing.space5),
                      Semantics(
                        header: true,
                        child: Text(
                          'Create your account',
                          style: typography.display.copyWith(
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                      SizedBox(height: spacing.space2),
                      Text(
                        'Verify your email, confirm you are an adult, and '
                        'accept the terms. Your personal agent starts only '
                        'inside the rules you set.',
                        style: typography.bodyLarge.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                      SizedBox(height: spacing.space5),
                      if (controller.stage == SignUpStage.form) ...<Widget>[
                        _buildFormCard(context, controller),
                        SizedBox(height: spacing.space4),
                        _BackToSignInPrompt(
                          enabled: controller.canBackToSignIn,
                          onPressed: _backToSignIn,
                        ),
                      ] else ...<Widget>[
                        _ProvisioningStatusCard(controller: controller),
                        if (controller.stage ==
                            SignUpStage.provisioningPending) ...<Widget>[
                          SizedBox(height: spacing.space4),
                          _BackToSignInPrompt(
                            enabled: controller.canBackToSignIn,
                            onPressed: _backToSignIn,
                          ),
                        ],
                      ],
                      SizedBox(height: spacing.space6),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFormCard(BuildContext context, SignUpController controller) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final typography = context.typography;
    final bool busy = controller.isLoading;
    final bool fieldsEnabled = !busy;

    return _SignUpCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (controller.isOffline) ...<Widget>[
            const EnvoyNoticeBanner(
              title: "You're offline",
              message:
                  'You can read and edit the form. Verifying your email, '
                  'accepting legal documents, and creating your account need '
                  'a connection.',
              tone: EnvoyNoticeTone.warning,
              icon: Icons.cloud_off_outlined,
            ),
            SizedBox(height: spacing.space4),
          ],
          if (controller.isLoading) ...<Widget>[
            _InlineProgress(
              label: controller.isCreatingAccount
                  ? 'Creating your account…'
                  : controller.isProvisioning
                  ? 'Setting up your personal agent…'
                  : controller.isSendingVerification
                  ? 'Sending verification email…'
                  : 'Resending verification email…',
            ),
            SizedBox(height: spacing.space4),
          ],
          if (controller.duplicateAccount) ...<Widget>[
            EnvoyNoticeBanner(
              title: 'An account already uses this email',
              message:
                  'Sign in instead. No second account or personal agent was '
                  'created.',
              tone: EnvoyNoticeTone.warning,
              icon: Icons.info_outline_rounded,
              actionLabel: 'Go to sign in',
              onAction: _backToSignIn,
            ),
            SizedBox(height: spacing.space4),
          ],
          TextField(
            key: const ValueKey<String>('sign-up-email'),
            controller: _emailField,
            enabled: fieldsEnabled,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.none,
            autocorrect: false,
            autofillHints: const <String>[AutofillHints.email],
            style: typography.body.copyWith(color: colors.textPrimary),
            cursorColor: colors.lagoon700,
            onChanged: controller.updateEmail,
            decoration: _inputDecoration(
              context,
              label: 'Email',
              hint: 'you@example.com',
              errorText: controller.emailError,
            ),
          ),
          SizedBox(height: spacing.space4),
          TextField(
            key: const ValueKey<String>('sign-up-password'),
            controller: _passwordField,
            enabled: fieldsEnabled,
            obscureText: _obscurePassword,
            textInputAction: TextInputAction.next,
            autocorrect: false,
            enableSuggestions: false,
            autofillHints: const <String>[AutofillHints.newPassword],
            style: typography.body.copyWith(color: colors.textPrimary),
            cursorColor: colors.lagoon700,
            onChanged: controller.updatePassword,
            decoration: _inputDecoration(
              context,
              label: 'Password',
              errorText: controller.passwordError,
              suffixIcon: IconButton(
                tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                onPressed: fieldsEnabled
                    ? () {
                        setState(() => _obscurePassword = !_obscurePassword);
                      }
                    : null,
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: sizing.iconSm,
                  color: colors.textSecondary,
                ),
                constraints: BoxConstraints(
                  minWidth: sizing.controlTouchMin,
                  minHeight: sizing.controlTouchMin,
                ),
              ),
            ),
          ),
          SizedBox(height: spacing.space4),
          TextField(
            key: const ValueKey<String>('sign-up-display-name'),
            controller: _displayNameField,
            enabled: fieldsEnabled,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.words,
            autofillHints: const <String>[AutofillHints.name],
            style: typography.body.copyWith(color: colors.textPrimary),
            cursorColor: colors.lagoon700,
            onChanged: controller.updateDisplayName,
            decoration: _inputDecoration(
              context,
              label: 'Display name',
              hint: 'How your friends see you',
              errorText: controller.displayNameError,
            ),
          ),
          SizedBox(height: spacing.space4),
          TextField(
            key: const ValueKey<String>('sign-up-locale'),
            controller: _localeField,
            enabled: fieldsEnabled,
            textInputAction: TextInputAction.done,
            textCapitalization: TextCapitalization.none,
            autocorrect: false,
            style: typography.body.copyWith(color: colors.textPrimary),
            cursorColor: colors.lagoon700,
            onChanged: controller.updateLocale,
            decoration: _inputDecoration(
              context,
              label: 'Locale',
              hint: 'en-US',
              helperText: 'Used for dates, numbers, and regional formats.',
              errorText: controller.localeError,
            ),
          ),
          SizedBox(height: spacing.space5),
          _buildVerificationSection(
            context,
            controller,
            fieldsEnabled: fieldsEnabled,
          ),
          SizedBox(height: spacing.space5),
          _buildAgeSection(context, controller, fieldsEnabled: fieldsEnabled),
          SizedBox(height: spacing.space5),
          _buildLegalSection(context, controller, fieldsEnabled: fieldsEnabled),
          if (controller.formError != null) ...<Widget>[
            SizedBox(height: spacing.space4),
            EnvoyNoticeBanner(
              message: controller.formError!,
              tone: EnvoyNoticeTone.danger,
              icon: Icons.error_outline_rounded,
              actionLabel: 'Try again',
              actionEnabled: controller.canCreateAccount,
              onAction: () => unawaited(controller.createAccount()),
            ),
          ],
          SizedBox(height: spacing.space5),
          _PrimaryActionButton(
            label: 'Create account',
            busyLabel: 'Creating your account…',
            isBusy: controller.isCreatingAccount,
            onPressed: controller.canCreateAccount
                ? () => unawaited(controller.createAccount())
                : null,
          ),
          if (!controller.emailVerified) ...<Widget>[
            SizedBox(height: spacing.space2),
            Text(
              controller.verificationSent
                  ? 'Open the verification link in your email to create your '
                        'account.'
                  : 'Verify your email address to create your account.',
              style: typography.caption.copyWith(color: colors.textSecondary),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildVerificationSection(
    BuildContext context,
    SignUpController controller, {
    required bool fieldsEnabled,
  }) {
    final spacing = context.spacing;

    if (controller.emailVerified) {
      return const EnvoyNoticeBanner(
        title: 'Email verified',
        message: 'You can create your account now.',
        tone: EnvoyNoticeTone.info,
        icon: Icons.verified_outlined,
      );
    }

    if (controller.verificationSent) {
      final int cooldown = controller.resendCooldownSeconds;
      final String resendLabel = controller.isResending
          ? 'Resending…'
          : cooldown > 0
          ? 'Resend in ${cooldown}s'
          : 'Resend verification email';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          EnvoyNoticeBanner(
            title: 'Check your email',
            message:
                'We sent a verification link to ${controller.email.trim()}. '
                'Open the link to verify your address before creating your '
                'account.',
            tone: EnvoyNoticeTone.info,
            icon: Icons.mark_email_unread_outlined,
            actionLabel: resendLabel,
            actionEnabled: controller.canResendVerification,
            onAction: () => unawaited(controller.resendVerificationEmail()),
          ),
          if (controller.resendError != null) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              message: controller.resendError!,
              tone: EnvoyNoticeTone.danger,
              icon: Icons.error_outline_rounded,
              actionLabel: 'Try again',
              actionEnabled: controller.canResendVerification,
              onAction: () => unawaited(controller.resendVerificationEmail()),
            ),
          ],
          SizedBox(height: spacing.space2),
          Text(
            'Each new message replaces the previous verification link. '
            "Your account isn't created until the link is opened.",
            style: context.typography.caption.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (controller.verificationError != null) ...<Widget>[
          EnvoyNoticeBanner(
            message: controller.verificationError!,
            tone: EnvoyNoticeTone.danger,
            icon: Icons.error_outline_rounded,
            actionLabel: 'Try again',
            actionEnabled: controller.canSendVerification,
            onAction: () => unawaited(controller.sendVerificationEmail()),
          ),
          SizedBox(height: spacing.space3),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: _SecondaryActionButton(
            key: const ValueKey<String>('sign-up-send-verification'),
            label: 'Send verification email',
            onPressed: controller.canSendVerification
                ? () => unawaited(controller.sendVerificationEmail())
                : null,
          ),
        ),
        SizedBox(height: spacing.space2),
        Text(
          "We'll email you a link to verify this address. You can't create an "
          'account until it is verified.',
          style: context.typography.caption.copyWith(
            color: context.colors.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _buildAgeSection(
    BuildContext context,
    SignUpController controller, {
    required bool fieldsEnabled,
  }) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final typography = context.typography;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        CheckboxListTile(
          key: const ValueKey<String>('sign-up-age-confirmed'),
          value: controller.ageConfirmed,
          onChanged: fieldsEnabled
              ? (bool? value) => controller.setAgeConfirmed(value ?? false)
              : null,
          title: Text(
            'I am 18 or older',
            style: typography.body.copyWith(
              color: fieldsEnabled ? colors.textPrimary : colors.neutral500,
            ),
          ),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          activeColor: colors.lagoon700,
          checkColor: colors.lagoon100,
          side: BorderSide(
            color: fieldsEnabled ? colors.border : colors.neutral300,
            width: sizing.focusRingWidth,
          ),
          shape: RoundedRectangleBorder(borderRadius: radii.md),
        ),
        if (!controller.underage) ...<Widget>[
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const ValueKey<String>('sign-up-underage'),
              onPressed: fieldsEnabled ? controller.confirmUnderage : null,
              style: TextButton.styleFrom(
                foregroundColor: colors.lagoon700,
                disabledForegroundColor: colors.neutral500,
                minimumSize: Size(
                  sizing.controlTouchMin,
                  sizing.controlTouchMin,
                ),
                padding: EdgeInsets.symmetric(horizontal: spacing.space3),
                textStyle: typography.label,
                shape: RoundedRectangleBorder(borderRadius: radii.md),
              ),
              child: const Text('I am under 18'),
            ),
          ),
        ],
        if (controller.underage) ...<Widget>[
          SizedBox(height: spacing.space2),
          const EnvoyNoticeBanner(
            title: 'Envoy is only for adults',
            message:
                'You must be 18 or older to create an account. No account was '
                'created.',
            tone: EnvoyNoticeTone.warning,
            icon: Icons.no_adult_content_outlined,
          ),
        ] else if (controller.ageError != null) ...<Widget>[
          SizedBox(height: spacing.space1),
          _FieldError(message: controller.ageError!),
        ],
      ],
    );
  }

  Widget _buildLegalSection(
    BuildContext context,
    SignUpController controller, {
    required bool fieldsEnabled,
  }) {
    final colors = context.colors;
    final spacing = context.spacing;
    final typography = context.typography;
    final bool legalEnabled = fieldsEnabled && !controller.isOffline;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(
            'Legal agreements',
            style: typography.heading.copyWith(color: colors.textPrimary),
          ),
        ),
        SizedBox(height: spacing.space2),
        Text(
          'Read and accept the current Terms, Privacy Policy, and AI '
          'disclosure before your account is created.',
          style: typography.body.copyWith(color: colors.textSecondary),
        ),
        SizedBox(height: spacing.space3),
        if (controller.isLoadingLegalDocuments) ...<Widget>[
          const _InlineProgress(label: 'Loading legal documents…'),
          SizedBox(height: spacing.space3),
        ] else if (controller.legalDocumentsError != null) ...<Widget>[
          EnvoyNoticeBanner(
            message: controller.legalDocumentsError!,
            tone: EnvoyNoticeTone.danger,
            icon: Icons.error_outline_rounded,
            actionLabel: 'Try again',
            actionEnabled: !controller.isOffline && !controller.isBusy,
            onAction: () => unawaited(controller.loadCurrentLegalDocuments()),
          ),
          SizedBox(height: spacing.space3),
        ],
        for (final LegalDocumentType type
            in SignUpController.requiredLegalTypes) ...<Widget>[
          _LegalAcceptanceRow(
            type: type,
            document: controller.legalDocumentFor(type),
            value: _isLegalAccepted(controller, type),
            enabled: legalEnabled && controller.legalDocumentFor(type) != null,
            onChanged: (bool value) =>
                _setLegalAccepted(controller, type, value),
            onView: legalEnabled && controller.legalDocumentFor(type) != null
                ? () => unawaited(_openLegalDocument(type))
                : null,
          ),
          SizedBox(height: spacing.space2),
        ],
        if (controller.legalError != null) ...<Widget>[
          SizedBox(height: spacing.space1),
          _FieldError(message: controller.legalError!),
        ],
      ],
    );
  }

  bool _isLegalAccepted(SignUpController controller, LegalDocumentType type) {
    switch (type) {
      case LegalDocumentType.terms:
        return controller.termsAccepted;
      case LegalDocumentType.privacy:
        return controller.privacyAccepted;
      case LegalDocumentType.aiDisclosure:
        return controller.aiDisclosureAccepted;
    }
  }

  void _setLegalAccepted(
    SignUpController controller,
    LegalDocumentType type,
    bool value,
  ) {
    switch (type) {
      case LegalDocumentType.terms:
        controller.setTermsAccepted(value);
      case LegalDocumentType.privacy:
        controller.setPrivacyAccepted(value);
      case LegalDocumentType.aiDisclosure:
        controller.setAiDisclosureAccepted(value);
    }
  }
}

class _SignUpCard extends StatelessWidget {
  const _SignUpCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final elevation = context.elevation;
    return Container(
      padding: EdgeInsets.all(spacing.space5),
      decoration: elevation.shadow1.decoration(
        color: colors.surface,
        borderRadius: radii.lg,
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}

class _LegalAcceptanceRow extends StatelessWidget {
  const _LegalAcceptanceRow({
    required this.type,
    required this.document,
    required this.value,
    required this.enabled,
    required this.onChanged,
    required this.onView,
  });

  final LegalDocumentType type;
  final LegalDocument? document;
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;
  final VoidCallback? onView;

  String _fallbackTitle(LegalDocumentType type) {
    switch (type) {
      case LegalDocumentType.terms:
        return 'Terms';
      case LegalDocumentType.privacy:
        return 'Privacy Policy';
      case LegalDocumentType.aiDisclosure:
        return 'AI disclosure';
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final typography = context.typography;
    final String title = document?.title ?? _fallbackTitle(type);
    final String? version = document == null
        ? null
        : 'Version ${document!.version}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        CheckboxListTile(
          key: ValueKey<String>('sign-up-legal-${type.wire}'),
          value: value,
          onChanged: enabled ? (bool? next) => onChanged(next ?? false) : null,
          title: Text(
            'I accept the $title',
            style: typography.body.copyWith(
              color: enabled ? colors.textPrimary : colors.neutral500,
            ),
          ),
          subtitle: version == null
              ? null
              : Text(
                  version,
                  style: typography.caption.copyWith(
                    color: enabled ? colors.textSecondary : colors.neutral500,
                  ),
                ),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          activeColor: colors.lagoon700,
          checkColor: colors.lagoon100,
          side: BorderSide(
            color: enabled ? colors.border : colors.neutral300,
            width: sizing.focusRingWidth,
          ),
          shape: RoundedRectangleBorder(borderRadius: radii.md),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            key: ValueKey<String>('sign-up-view-legal-${type.wire}'),
            onPressed: onView,
            style: TextButton.styleFrom(
              foregroundColor: colors.lagoon700,
              disabledForegroundColor: colors.neutral500,
              minimumSize: Size(sizing.controlTouchMin, sizing.controlTouchMin),
              padding: EdgeInsets.symmetric(horizontal: spacing.space3),
              textStyle: typography.label,
              shape: RoundedRectangleBorder(borderRadius: radii.md),
            ),
            child: Text('View $title'),
          ),
        ),
      ],
    );
  }
}

class _ProvisioningStatusCard extends StatelessWidget {
  const _ProvisioningStatusCard({required this.controller});

  final SignUpController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final typography = context.typography;
    final bool completed = controller.stage == SignUpStage.completed;
    final bool provisioning = controller.isProvisioning;
    final String? error = controller.provisioningError;

    return _SignUpCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(
              completed ? 'Your account is ready' : 'Setting up your agent',
              style: typography.heading.copyWith(color: colors.textPrimary),
            ),
          ),
          SizedBox(height: spacing.space2),
          Text(
            completed
                ? 'Your account and personal agent are ready. Opening '
                      'Onboarding…'
                : error == null
                ? 'Your account was created. Personal agent setup is pending '
                      'and can be retried safely without creating a duplicate.'
                : "Your account was created, but personal agent setup didn't "
                      'finish. Retry to finish setup without creating a '
                      'duplicate.',
            style: typography.body.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.space4),
          _StatusRow(
            label: 'Account created',
            detail: controller.account?.email,
            status: _StatusRowState.done,
          ),
          SizedBox(height: spacing.space3),
          _StatusRow(
            label: completed
                ? 'Personal agent ready'
                : error == null
                ? 'Personal agent provisioning pending'
                : 'Personal agent setup needs a retry',
            detail: completed ? controller.personalAgent?.status.wire : null,
            status: completed
                ? _StatusRowState.done
                : error != null
                ? _StatusRowState.error
                : provisioning
                ? _StatusRowState.working
                : _StatusRowState.pending,
          ),
          if (error != null) ...<Widget>[
            SizedBox(height: spacing.space4),
            EnvoyNoticeBanner(
              message: error,
              tone: EnvoyNoticeTone.danger,
              icon: Icons.error_outline_rounded,
              actionLabel: 'Try again',
              actionEnabled:
                  !controller.isOffline &&
                  !controller.isBusy &&
                  !controller.isProvisioning,
              onAction: () => unawaited(controller.provisionPersonalAgent()),
            ),
          ],
          if (!completed) ...<Widget>[
            if (controller.isOffline) ...<Widget>[
              SizedBox(height: spacing.space4),
              const EnvoyNoticeBanner(
                title: "You're offline",
                message:
                    'Reconnect to finish personal agent setup. Your account '
                    'is already created.',
                tone: EnvoyNoticeTone.warning,
                icon: Icons.cloud_off_outlined,
              ),
            ],
            SizedBox(height: spacing.space5),
            _PrimaryActionButton(
              label: 'Retry provisioning',
              busyLabel: 'Provisioning your personal agent…',
              isBusy: provisioning,
              onPressed:
                  !controller.isOffline &&
                      !controller.isBusy &&
                      !controller.isProvisioning
                  ? () => unawaited(controller.provisionPersonalAgent())
                  : null,
            ),
          ] else ...<Widget>[
            SizedBox(height: spacing.space4),
            Row(
              children: <Widget>[
                ExcludeSemantics(
                  child: Icon(
                    Icons.check_circle_outline_rounded,
                    size: context.sizing.iconMd,
                    color: colors.success700,
                  ),
                ),
                SizedBox(width: spacing.space3),
                Expanded(
                  child: Text(
                    'Opening Onboarding…',
                    style: typography.body.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

enum _StatusRowState { done, pending, working, error }

class _StatusRow extends StatelessWidget {
  const _StatusRow({required this.label, required this.status, this.detail});

  final String label;
  final String? detail;
  final _StatusRowState status;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final typography = context.typography;
    final Widget icon;
    switch (status) {
      case _StatusRowState.done:
        icon = Icon(
          Icons.check_circle_outline_rounded,
          size: sizing.iconMd,
          color: colors.success700,
        );
      case _StatusRowState.pending:
        icon = Icon(
          Icons.pending_outlined,
          size: sizing.iconMd,
          color: colors.warning700,
        );
      case _StatusRowState.working:
        icon = _BusySpinner(color: colors.lagoon700);
      case _StatusRowState.error:
        icon = Icon(
          Icons.error_outline_rounded,
          size: sizing.iconMd,
          color: colors.danger700,
        );
    }
    return Semantics(
      liveRegion: status == _StatusRowState.working,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ExcludeSemantics(child: icon),
          SizedBox(width: spacing.space3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: typography.label.copyWith(color: colors.textPrimary),
                ),
                if (detail != null) ...<Widget>[
                  SizedBox(height: spacing.space1),
                  Text(
                    detail!,
                    style: typography.caption.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LegalDocumentModal extends StatelessWidget {
  const _LegalDocumentModal({required this.controller});

  final SignUpController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final typography = context.typography;

    return Dialog(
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
              final LegalDocument? document = controller.loadedLegalDocument;
              final String? loadError = controller.legalDocumentError;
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
                            controller.legalDocumentTitle,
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
                  Flexible(
                    child: _buildBody(
                      context,
                      document: document,
                      loadError: loadError,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context, {
    required LegalDocument? document,
    required String? loadError,
  }) {
    final colors = context.colors;
    final spacing = context.spacing;
    final typography = context.typography;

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
    if (loadError != null) {
      return SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            EnvoyNoticeBanner(
              message: loadError,
              tone: EnvoyNoticeTone.danger,
              icon: Icons.error_outline_rounded,
              actionLabel: controller.isOffline ? null : 'Try again',
              actionEnabled:
                  !controller.isOffline && !controller.isLoadingLegalDocument,
              onAction: () => unawaited(controller.retryLegalDocumentModal()),
            ),
            SizedBox(height: spacing.space4),
            Text(
              'The document loads here before you accept it. Close this '
              'window and try again when you are connected.',
              style: typography.caption.copyWith(color: colors.textSecondary),
            ),
          ],
        ),
      );
    }
    if (document == null) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: spacing.space6),
        child: Text(
          'This legal document is not available yet.',
          style: typography.body.copyWith(color: colors.textSecondary),
        ),
      );
    }
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Version ${document.version}',
            style: typography.caption.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.space3),
          Text(
            document.bodyText,
            style: typography.body.copyWith(color: colors.textPrimary),
          ),
          SizedBox(height: spacing.space5),
          Align(
            alignment: Alignment.centerRight,
            child: _SecondaryActionButton(
              label: 'Close',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
        ],
      ),
    );
  }
}

class _BackToSignInPrompt extends StatelessWidget {
  const _BackToSignInPrompt({required this.enabled, required this.onPressed});

  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final typography = context.typography;
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: spacing.space2,
      runSpacing: spacing.space1,
      children: <Widget>[
        Text(
          'Already have an account?',
          style: typography.body.copyWith(color: colors.textSecondary),
        ),
        _LinkActionButton(
          key: const ValueKey<String>('sign-up-back-to-sign-in'),
          label: 'Back to sign in',
          onPressed: enabled ? onPressed : null,
        ),
      ],
    );
  }
}

class _FieldError extends StatelessWidget {
  const _FieldError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final typography = context.typography;
    return Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ExcludeSemantics(
            child: Icon(
              Icons.error_outline_rounded,
              size: sizing.iconSm,
              color: colors.danger700,
            ),
          ),
          SizedBox(width: spacing.space2),
          Expanded(
            child: Text(
              message,
              style: typography.body.copyWith(color: colors.danger900),
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineProgress extends StatelessWidget {
  const _InlineProgress({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final typography = context.typography;
    return Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          _BusySpinner(color: colors.lagoon700),
          SizedBox(width: spacing.space3),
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
    final sizing = context.sizing;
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
    final spacing = context.spacing;
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: spacing.space2,
      runSpacing: spacing.space1,
      children: <Widget>[
        _BusySpinner(color: color),
        Text(label),
      ],
    );
  }
}

class _PrimaryActionButton extends StatelessWidget {
  const _PrimaryActionButton({
    required this.label,
    required this.busyLabel,
    required this.isBusy,
    required this.onPressed,
  });

  final String label;
  final String busyLabel;
  final bool isBusy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final typography = context.typography;
    final bool enabled = onPressed != null;
    return FilledButton(
      onPressed: enabled ? onPressed : null,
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
      child: isBusy
          ? _BusyLabel(
              label: busyLabel,
              color: enabled ? colors.lagoon100 : colors.neutral500,
            )
          : Text(label),
    );
  }
}

class _SecondaryActionButton extends StatelessWidget {
  const _SecondaryActionButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final typography = context.typography;
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: colors.lagoon700,
        disabledForegroundColor: colors.neutral500,
        side: BorderSide(
          color: onPressed == null ? colors.neutral300 : colors.lagoon700,
        ),
        minimumSize: Size(sizing.controlTouchMin, sizing.controlPrimary),
        padding: EdgeInsets.symmetric(horizontal: spacing.space5),
        textStyle: typography.label,
        shape: RoundedRectangleBorder(borderRadius: radii.md),
      ),
      child: Text(label),
    );
  }
}

class _LinkActionButton extends StatelessWidget {
  const _LinkActionButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final typography = context.typography;
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: colors.lagoon700,
        disabledForegroundColor: colors.neutral500,
        minimumSize: Size(sizing.controlTouchMin, sizing.controlTouchMin),
        padding: EdgeInsets.symmetric(horizontal: spacing.space3),
        textStyle: typography.label,
        shape: RoundedRectangleBorder(borderRadius: radii.md),
      ),
      child: Text(label),
    );
  }
}

InputDecoration _inputDecoration(
  BuildContext context, {
  required String label,
  String? hint,
  String? helperText,
  String? errorText,
  Widget? suffixIcon,
}) {
  final colors = context.colors;
  final spacing = context.spacing;
  final sizing = context.sizing;
  final radii = context.radii;
  final typography = context.typography;
  final OutlineInputBorder border = OutlineInputBorder(
    borderRadius: radii.sm,
    borderSide: BorderSide(color: colors.border),
  );
  return InputDecoration(
    labelText: label,
    hintText: hint,
    helperText: helperText,
    helperMaxLines: 2,
    errorText: errorText,
    errorMaxLines: 3,
    suffixIcon: suffixIcon,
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
