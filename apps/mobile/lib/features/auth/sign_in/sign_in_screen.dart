import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_routes.dart';
import '../../../app/app_navigation.dart';
import '../../../core/contracts/contracts.dart';
import '../../../theme/theme.dart';
import '../../../widgets/notice_banner.dart';
import '../../../widgets/route_illustration.dart';
import 'sign_in_controller.dart';

/// Screen 1: Sign In (`/sign-in`; `docs/Envoy/screens/01-sign-in.md`).
///
/// Composes the welcome route illustration above the sign-in surface, then
/// swaps the card through the MFA, legal re-acceptance, reactivation, and
/// provisioning steps while keeping the screen's visual focus on the active
/// form. Navigation is injected through callbacks; when omitted, the screen
/// opens the declared routes from `docs/Envoy/screens.md`.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({
    super.key,
    this.onCreateAccount,
    this.onForgotAccess,
    this.onSignedIn,
  });

  final VoidCallback? onCreateAccount;
  final VoidCallback? onForgotAccess;
  final VoidCallback? onSignedIn;

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  Object? _lastController;

  SignInController get _controller =>
      ref.read(signInControllerProvider.notifier);
  late final TextEditingController _emailField;
  late final TextEditingController _passwordField;
  late final TextEditingController _mfaField;
  bool _obscurePassword = true;
  bool _completionHandled = false;
  bool _legalDialogOpen = false;

  @override
  void initState() {
    super.initState();
    _emailField = TextEditingController(text: _controller.email);
    _passwordField = TextEditingController(text: _controller.password);
    _mfaField = TextEditingController(text: _controller.mfaCode);
    WidgetsBinding.instance.addPostFrameCallback((_) => _handleCompletion());
  }

  void _syncFields() {
    final SignInController controller = _controller;
    if (_emailField.text != controller.email) {
      _emailField.value = TextEditingValue(
        text: controller.email,
        selection: TextSelection.collapsed(offset: controller.email.length),
      );
    }
    if (_passwordField.text != controller.password) {
      _passwordField.value = TextEditingValue(
        text: controller.password,
        selection: TextSelection.collapsed(offset: controller.password.length),
      );
    }
    if (_mfaField.text != controller.mfaCode) {
      _mfaField.value = TextEditingValue(
        text: controller.mfaCode,
        selection: TextSelection.collapsed(offset: controller.mfaCode.length),
      );
    }
  }

  void _onControllerChanged() {
    _syncFields();
    _handleCompletion();
  }

  void _handleCompletion() {
    if (!mounted ||
        _completionHandled ||
        _controller.completion == null) {
      return;
    }
    _completionHandled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final VoidCallback? callback = widget.onSignedIn;
      if (callback != null) {
        callback();
        return;
      }
      appGo(context, _controller.postSignInDestination);
    });
  }

  void _openCreateAccount() {
    final VoidCallback? callback = widget.onCreateAccount;
    if (callback != null) {
      callback();
      return;
    }
    unawaited(appPush<void>(context, AppRoutes.signUp));
  }

  void _openForgotAccess() {
    final VoidCallback? callback = widget.onForgotAccess;
    if (callback != null) {
      callback();
      return;
    }
    unawaited(appPush<void>(context, AppRoutes.recoverAccess));
  }

  Future<void> _openLegalDocument() async {
    if (_legalDialogOpen) {
      return;
    }
    _legalDialogOpen = true;
    unawaited(_controller.loadCurrentLegalDocument());
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return const _LegalDocumentModal();
      },
    );
    _legalDialogOpen = false;
  }

  @override
  void dispose() {
    _emailField.dispose();
    _passwordField.dispose();
    _mfaField.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(signInControllerProvider);
    ref.listen<int>(
      signInControllerProvider,
      (int? previous, int next) => _onControllerChanged(),
    );
    final signInController = ref.read(signInControllerProvider.notifier);
    if (!identical(signInController, _lastController)) {
      _lastController = signInController;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        _syncFields();
        _completionHandled = false;
        _handleCompletion();
      });
    }
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final typography = context.typography;

    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: spacing.space4,
                vertical: spacing.space5,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: sizing.controlPrimary * 8,
                  ),
                  child: Builder(
                    builder: (BuildContext context) {
                      final SignInController controller = _controller;
                      final bool compact =
                          constraints.maxHeight < sizing.controlPrimary * 14 ||
                          constraints.maxWidth < sizing.controlPrimary * 7;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Center(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: compact
                                    ? sizing.controlPrimary * 4
                                    : sizing.controlPrimary * 6,
                              ),
                              child: const AspectRatio(
                                aspectRatio: 3 / 2,
                                child: EnvoyRouteIllustration(
                                  illustration:
                                      RouteIllustration.firstPersonalAgentRoute,
                                ),
                              ),
                            ),
                          ),
                          SizedBox(
                            height: compact ? spacing.space4 : spacing.space5,
                          ),
                          Semantics(
                            header: true,
                            child: Text(
                              'Welcome back',
                              style: typography.display.copyWith(
                                color: colors.textPrimary,
                              ),
                            ),
                          ),
                          SizedBox(height: spacing.space2),
                          Text(
                            'Sign in to reach your personal agent. It acts '
                            'only inside the rules you set.',
                            style: typography.bodyLarge.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                          SizedBox(
                            height: compact ? spacing.space4 : spacing.space5,
                          ),
                          if (controller.reauthDestinationLabel !=
                              null) ...<Widget>[
                            EnvoyNoticeBanner(
                              title: 'Sign in to continue',
                              message:
                                  'Sign in again to continue to '
                                  '${controller.reauthDestinationLabel}. '
                                  "We'll take you there after authentication.",
                              icon: LucideIcons.lock,
                              tone: EnvoyNoticeTone.info,
                            ),
                            SizedBox(height: spacing.space4),
                          ],
                          if (controller.isOffline) ...<Widget>[
                            const EnvoyNoticeBanner(
                              title: "You're offline",
                              message:
                                  'Reconnect to sign in or recover your '
                                  'account.',
                              tone: EnvoyNoticeTone.warning,
                              icon: LucideIcons.cloudOff,
                            ),
                            SizedBox(height: spacing.space4),
                          ],
                          if (controller.recoveryFeedback != null) ...<Widget>[
                            EnvoyNoticeBanner(
                              title: controller.recoveryFeedback!.title,
                              message: controller.recoveryFeedback!.message,
                              tone: EnvoyNoticeTone.danger,
                              icon: LucideIcons.circleAlert,
                              actionLabel: controller.canRetryRecovery
                                  ? 'Try again'
                                  : null,
                              actionEnabled: !controller.isRetryingRecovery,
                              onAction: controller.canRetryRecovery
                                  ? () => unawaited(controller.retryRecovery())
                                  : null,
                            ),
                            SizedBox(height: spacing.space4),
                          ],
                          _buildStageCard(context, controller),
                          if (controller.stage ==
                              SignInStage.credentials) ...<Widget>[
                            SizedBox(height: spacing.space4),
                            _CreateAccountPrompt(
                              enabled: !controller.isBusy,
                              onPressed: _openCreateAccount,
                            ),
                          ],
                          SizedBox(
                            height: compact ? spacing.space4 : spacing.space6,
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildStageCard(BuildContext context, SignInController controller) {
    switch (controller.stage) {
      case SignInStage.credentials:
        return _SignInFormCard(
          controller: controller,
          emailField: _emailField,
          passwordField: _passwordField,
          obscurePassword: _obscurePassword,
          onTogglePasswordVisibility: () {
            setState(() => _obscurePassword = !_obscurePassword);
          },
          onForgotAccess: _openForgotAccess,
        );
      case SignInStage.mfa:
        return _MfaChallengeCard(controller: controller, mfaField: _mfaField);
      case SignInStage.legalReacceptance:
        return _LegalReacceptanceCard(
          controller: controller,
          onViewDocument: _openLegalDocument,
        );
      case SignInStage.reactivation:
        return _ReactivationCard(controller: controller);
      case SignInStage.provisioning:
        return _ProvisioningCard(controller: controller);
      case SignInStage.completed:
        return const _SignedInCard();
    }
  }
}

class _SignInCard extends StatelessWidget {
  const _SignInCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final elevation = context.elevation;
    return Container(
      padding: EdgeInsets.all(spacing.space4),
      decoration: elevation.shadow1.decoration(
        color: colors.surface,
        borderRadius: radii.lg,
      ),
      child: child,
    );
  }
}

class _SignInFormCard extends StatelessWidget {
  const _SignInFormCard({
    required this.controller,
    required this.emailField,
    required this.passwordField,
    required this.obscurePassword,
    required this.onTogglePasswordVisibility,
    required this.onForgotAccess,
  });

  final SignInController controller;
  final TextEditingController emailField;
  final TextEditingController passwordField;
  final bool obscurePassword;
  final VoidCallback onTogglePasswordVisibility;
  final VoidCallback onForgotAccess;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final typography = context.typography;
    final bool blocked = controller.isOffline || controller.isBusy;

    return _SignInCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(
              'Sign in',
              style: typography.heading.copyWith(color: colors.textPrimary),
            ),
          ),
          if (controller.isAuthenticating) ...<Widget>[
            SizedBox(height: spacing.space4),
            const _InlineProgress(label: 'Signing you in…'),
          ],
          SizedBox(height: spacing.space4),
          TextField(
            key: const ValueKey<String>('sign-in-email'),
            controller: emailField,
            enabled: !controller.isAuthenticating,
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
            key: const ValueKey<String>('sign-in-password'),
            controller: passwordField,
            enabled: !controller.isAuthenticating,
            obscureText: obscurePassword,
            textInputAction: TextInputAction.done,
            autocorrect: false,
            enableSuggestions: false,
            autofillHints: const <String>[AutofillHints.password],
            style: typography.body.copyWith(color: colors.textPrimary),
            cursorColor: colors.lagoon700,
            onChanged: controller.updatePassword,
            onSubmitted: (_) {
              if (!blocked) {
                unawaited(controller.continueWithCredentials());
              }
            },
            decoration: _inputDecoration(
              context,
              label: 'Password',
              errorText: controller.passwordError,
              suffixIcon: IconButton(
                tooltip: obscurePassword ? 'Show password' : 'Hide password',
                onPressed: controller.isAuthenticating
                    ? null
                    : onTogglePasswordVisibility,
                icon: Icon(
                  obscurePassword
                      ? LucideIcons.eye
                      : LucideIcons.eyeOff,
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
          if (controller.authError != null) ...<Widget>[
            SizedBox(height: spacing.space4),
            _InlineError(
              message: controller.authError!,
              onRetry: blocked
                  ? null
                  : () => unawaited(controller.continueWithCredentials()),
            ),
          ],
          SizedBox(height: spacing.space5),
          Align(
            alignment: Alignment.centerLeft,
            child: _PrimaryActionButton(
              label: 'Continue',
              busyLabel: 'Signing in…',
              isBusy: controller.isAuthenticating,
              onPressed: blocked
                  ? null
                  : () => unawaited(controller.continueWithCredentials()),
            ),
          ),
          SizedBox(height: spacing.space2),
          Align(
            alignment: Alignment.centerLeft,
            child: _LinkActionButton(
              label: 'Forgot access?',
              onPressed: blocked ? null : onForgotAccess,
            ),
          ),
        ],
      ),
    );
  }
}

class _MfaChallengeCard extends StatelessWidget {
  const _MfaChallengeCard({required this.controller, required this.mfaField});

  final SignInController controller;
  final TextEditingController mfaField;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final typography = context.typography;
    final bool blocked = controller.isOffline || controller.isBusy;

    return _SignInCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(
              'Check your email',
              style: typography.heading.copyWith(color: colors.textPrimary),
            ),
          ),
          SizedBox(height: spacing.space2),
          Text(
            'Enter the verification code we emailed you to finish signing in.',
            style: typography.body.copyWith(color: colors.textSecondary),
          ),
          if (controller.isVerifyingMfa) ...<Widget>[
            SizedBox(height: spacing.space4),
            const _InlineProgress(label: 'Verifying your code…'),
          ],
          SizedBox(height: spacing.space4),
          TextField(
            key: const ValueKey<String>('sign-in-mfa-code'),
            controller: mfaField,
            enabled: !controller.isVerifyingMfa,
            keyboardType: TextInputType.text,
            textInputAction: TextInputAction.done,
            autocorrect: false,
            enableSuggestions: false,
            autofillHints: const <String>[AutofillHints.oneTimeCode],
            style: typography.body.copyWith(color: colors.textPrimary),
            cursorColor: colors.lagoon700,
            onChanged: controller.updateMfaCode,
            onSubmitted: (_) {
              if (!blocked) {
                unawaited(controller.submitMfaCode());
              }
            },
            decoration: _inputDecoration(context, label: 'Verification code'),
          ),
          if (controller.mfaError != null) ...<Widget>[
            SizedBox(height: spacing.space4),
            _InlineError(
              message: controller.mfaError!,
              onRetry: blocked
                  ? null
                  : () => unawaited(controller.submitMfaCode()),
            ),
          ],
          SizedBox(height: spacing.space5),
          Align(
            alignment: Alignment.centerLeft,
            child: _PrimaryActionButton(
              label: 'Verify MFA',
              busyLabel: 'Verifying…',
              isBusy: controller.isVerifyingMfa,
              onPressed: blocked
                  ? null
                  : () => unawaited(controller.submitMfaCode()),
            ),
          ),
        ],
      ),
    );
  }
}

class _LegalReacceptanceCard extends StatelessWidget {
  const _LegalReacceptanceCard({
    required this.controller,
    required this.onViewDocument,
  });

  final SignInController controller;
  final VoidCallback onViewDocument;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final typography = context.typography;
    final LegalDocument? document = controller.currentLegalDocument;
    final bool blocked = controller.isOffline || controller.isBusy;
    final bool canView =
        document != null && !blocked && !controller.isLoadingLegalDocument;
    final bool canAccept =
        controller.canAcceptCurrentLegalDocument && !controller.isOffline;

    return _SignInCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(
              'Updated legal documents',
              style: typography.heading.copyWith(color: colors.textPrimary),
            ),
          ),
          SizedBox(height: spacing.space2),
          if (document == null)
            Text(
              "We couldn't determine which legal document needs review. "
              'Sign in again to reload it.',
              style: typography.body.copyWith(color: colors.textSecondary),
            )
          else ...<Widget>[
            if (controller.hasMultiplePendingLegalDocuments) ...<Widget>[
              Text(
                'Document ${controller.legalDocumentPosition} of '
                '${controller.pendingLegalDocuments.length}',
                style: typography.label.copyWith(color: colors.lagoon700),
              ),
              SizedBox(height: spacing.space1),
            ],
            Text(
              '${document.title} changed to version ${document.version}. '
              'Read the updated document and accept it to finish signing in.',
              style: typography.body.copyWith(color: colors.textSecondary),
            ),
            if (controller.isAcceptingLegal) ...<Widget>[
              SizedBox(height: spacing.space4),
              const _InlineProgress(label: 'Saving your acceptance…'),
            ],
            if (controller.legalAcceptError != null) ...<Widget>[
              SizedBox(height: spacing.space4),
              _InlineError(
                message: controller.legalAcceptError!,
                onRetry: blocked
                    ? null
                    : () => unawaited(controller.acceptCurrentLegalDocument()),
              ),
            ],
            if (!controller.hasViewedCurrentLegalDocument) ...<Widget>[
              SizedBox(height: spacing.space3),
              Text(
                'Open the updated document to enable acceptance.',
                style: typography.caption.copyWith(color: colors.textSecondary),
              ),
            ],
            SizedBox(height: spacing.space4),
            Align(
              alignment: Alignment.centerLeft,
              child: _SecondaryActionButton(
                label: 'View updated legal document',
                onPressed: canView ? onViewDocument : null,
              ),
            ),
            SizedBox(height: spacing.space3),
            Align(
              alignment: Alignment.centerLeft,
              child: _PrimaryActionButton(
                label: 'Accept updated legal document',
                busyLabel: 'Accepting…',
                isBusy: controller.isAcceptingLegal,
                onPressed: canAccept
                    ? () => unawaited(controller.acceptCurrentLegalDocument())
                    : null,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReactivationCard extends StatelessWidget {
  const _ReactivationCard({required this.controller});

  final SignInController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final typography = context.typography;
    final bool blocked = controller.isOffline || controller.isBusy;

    return _SignInCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(
              'Your account is deactivated',
              style: typography.heading.copyWith(color: colors.textPrimary),
            ),
          ),
          SizedBox(height: spacing.space2),
          Text(
            'Your personal agent is paused while your account is deactivated. '
            'Reactivate your account to sign in again.',
            style: typography.body.copyWith(color: colors.textSecondary),
          ),
          if (controller.isReactivating) ...<Widget>[
            SizedBox(height: spacing.space4),
            const _InlineProgress(label: 'Reactivating your account…'),
          ],
          if (controller.reactivationError != null) ...<Widget>[
            SizedBox(height: spacing.space4),
            _InlineError(
              message: controller.reactivationError!,
              onRetry: blocked
                  ? null
                  : () => unawaited(controller.reactivateAccount()),
            ),
          ],
          SizedBox(height: spacing.space5),
          Align(
            alignment: Alignment.centerLeft,
            child: _PrimaryActionButton(
              label: 'Reactivate account',
              busyLabel: 'Reactivating…',
              isBusy: controller.isReactivating,
              onPressed: blocked
                  ? null
                  : () => unawaited(controller.reactivateAccount()),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProvisioningCard extends StatelessWidget {
  const _ProvisioningCard({required this.controller});

  final SignInController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final typography = context.typography;
    final bool blocked = controller.isOffline || controller.isBusy;

    return _SignInCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(
              'Setting up your personal agent',
              style: typography.heading.copyWith(color: colors.textPrimary),
            ),
          ),
          SizedBox(height: spacing.space2),
          Text(
            controller.provisioningError == null
                ? 'Your account is ready. We are finishing your personal '
                      'agent setup.'
                : "Your account is ready, but your personal agent setup didn't "
                      'finish. Retry to finish setup without creating a '
                      'duplicate.',
            style: typography.body.copyWith(color: colors.textSecondary),
          ),
          if (controller.provisioningError != null) ...<Widget>[
            SizedBox(height: spacing.space4),
            _InlineError(
              message: controller.provisioningError!,
              onRetry: blocked
                  ? null
                  : () => unawaited(controller.provisionPersonalAgent()),
            ),
            SizedBox(height: spacing.space5),
            Align(
              alignment: Alignment.centerLeft,
              child: _PrimaryActionButton(
                label: 'Retry setup',
                busyLabel: 'Retrying setup…',
                isBusy: controller.isProvisioning,
                onPressed: blocked
                    ? null
                    : () => unawaited(controller.provisionPersonalAgent()),
              ),
            ),
          ] else ...<Widget>[
            SizedBox(height: spacing.space4),
            _InlineProgress(
              label: controller.isProvisioning
                  ? 'Finishing your personal agent setup…'
                  : 'Provisioning status: in progress',
            ),
          ],
        ],
      ),
    );
  }
}

class _SignedInCard extends StatelessWidget {
  const _SignedInCard();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final typography = context.typography;
    return _SignInCard(
      child: Semantics(
        liveRegion: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            ExcludeSemantics(
              child: Icon(
                LucideIcons.circleCheck,
                size: sizing.iconMd,
                color: colors.success700,
              ),
            ),
            SizedBox(width: spacing.space3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    "You're signed in",
                    style: typography.heading.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                  SizedBox(height: spacing.space1),
                  Text(
                    'Opening Envoy…',
                    style: typography.body.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LegalDocumentModal extends ConsumerStatefulWidget {
  const _LegalDocumentModal();

  @override
  ConsumerState<_LegalDocumentModal> createState() =>
      _LegalDocumentModalState();
}

class _LegalDocumentModalState extends ConsumerState<_LegalDocumentModal> {
  SignInController get controller =>
      ref.read(signInControllerProvider.notifier);

  @override
  Widget build(BuildContext context) {
    ref.watch(signInControllerProvider);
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
          child: Builder(
            builder: (BuildContext context) {
              final String title =
                  controller.loadedLegalDocument?.title ??
                  controller.currentLegalDocument?.title ??
                  'Legal document';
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
                          LucideIcons.x,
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
                    child: _buildModalBody(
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

  Widget _buildModalBody(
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
                'Loading updated legal document…',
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
            _InlineError(
              message: loadError,
              onRetry: controller.isOffline
                  ? null
                  : () => unawaited(controller.loadCurrentLegalDocument()),
            ),
            SizedBox(height: spacing.space4),
            Text(
              'Acceptance stays paused until the document loads.',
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

class _CreateAccountPrompt extends StatelessWidget {
  const _CreateAccountPrompt({required this.enabled, required this.onPressed});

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
          'New to Envoy?',
          style: typography.body.copyWith(color: colors.textSecondary),
        ),
        _LinkActionButton(
          label: 'Create account',
          onPressed: enabled ? onPressed : null,
        ),
      ],
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return EnvoyNoticeBanner(
      message: message,
      tone: EnvoyNoticeTone.danger,
      icon: LucideIcons.circleAlert,
      actionLabel: onRetry == null ? null : 'Try again',
      onAction: onRetry,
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
          LucideIcons.hourglass,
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
  const _SecondaryActionButton({required this.label, required this.onPressed});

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
  const _LinkActionButton({required this.label, required this.onPressed});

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
    errorText: errorText,
    suffixIcon: suffixIcon,
    labelStyle: typography.label.copyWith(color: colors.textSecondary),
    floatingLabelStyle: typography.label.copyWith(color: colors.lagoon700),
    hintStyle: typography.body.copyWith(color: colors.neutral500),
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
