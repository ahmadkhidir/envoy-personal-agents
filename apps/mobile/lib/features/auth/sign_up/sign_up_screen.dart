/// Screen 10 `/sign-up` (`docs/Envoy/screens/10-sign-up.md`;
/// `FEAT-001`, `FEAT-012`; `C-002`, `C-007`, `C-008`, `C-010`;
/// `docs/Envoy/user-flow/01-prepare-personal-agent.md` Flow 1).
///
/// The sign-up form owns the first view under the First owner sign-up route
/// illustration. It composes the shared theme, controls, state views, notice
/// banners, route illustration, and legal document overlay; the flow state
/// lives in [SignUpController].
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_routes.dart';
import '../../../core/contracts/contracts.dart';
import '../../../core/network/core_exceptions.dart';
import '../../../core/providers.dart';
import '../../../l10n/l10n.dart';
import '../../../theme/theme.dart';
import '../../../widgets/widgets.dart';
import 'l10n/sign_up_l10n.dart';
import 'sign_up_controller.dart';

/// Route builder for `AppRoutes.signUp` (`/sign-up`).
Widget signUpRoute(BuildContext context, Map<String, String> parameters) {
  return const SignUpScreen();
}

/// Screen 10 Sign Up.
class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({
    super.key,
    this.controller,
    this.onNavigate,
    this.deviceInfo,
    this.legalDocumentLoader,
    this.initialLocale,
  });

  /// Optional injected controller for deterministic widget tests. When null,
  /// the screen builds one from the app providers and owns its lifecycle.
  final SignUpController? controller;

  /// Navigation callback for declared routes. Defaults to `go_router` when
  /// present.
  final ValueChanged<String>? onNavigate;

  /// Device metadata for C-002; defaults to the running mobile platform.
  final SignUpDeviceInfo? deviceInfo;

  /// Optional C-007 loader for the Legal document overlay.
  final LegalDocumentLoader? legalDocumentLoader;

  /// Optional initial locale tag for deterministic tests; defaults to the
  /// platform locale.
  final String? initialLocale;

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  late final TextEditingController _emailController;
  late final TextEditingController _credentialController;
  late final TextEditingController _displayNameController;
  late String _localeValue;
  late final FocusNode _emailFocusNode;
  late final FocusNode _credentialFocusNode;
  late final FocusNode _displayNameFocusNode;
  late final FocusNode _localeFocusNode;
  late final SignUpController _controller;
  late final bool _ownsController;
  bool _navigatedToOnboarding = false;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController();
    _credentialController = TextEditingController();
    _displayNameController = TextEditingController();
    final String initialLocale = (widget.initialLocale ?? _platformLocaleTag())
        .trim();
    _localeValue = initialLocale.isEmpty
        ? defaultEnvoyLocaleTag
        : initialLocale;
    _emailFocusNode = FocusNode();
    _credentialFocusNode = FocusNode();
    _displayNameFocusNode = FocusNode();
    _localeFocusNode = FocusNode();
    final SignUpController? injected = widget.controller;
    if (injected != null) {
      _controller = injected;
      _ownsController = false;
    } else {
      _controller = SignUpController(
        authGateway: ref.read(authGatewayProvider),
        coreClient: ref.read(coreServiceClientProvider),
        connectivityMonitor: ref.read(connectivityMonitorProvider),
        deviceInfo: widget.deviceInfo,
      );
      _ownsController = true;
    }
    _controller.addListener(_onControllerChanged);
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      if (!mounted) {
        return;
      }
      if (!_controller.legalDocumentsReady &&
          !_controller.legalDocumentsLoading &&
          !_controller.legalDocumentsError &&
          !_controller.legalDocumentsOffline) {
        unawaited(_controller.loadLegalDocuments());
      }
    });
  }

  String _platformLocaleTag() {
    final String tag = WidgetsBinding.instance.platformDispatcher.locale
        .toLanguageTag();
    return tag.isEmpty ? 'en' : tag;
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    if (_ownsController) {
      _controller.dispose();
    }
    _emailController.dispose();
    _credentialController.dispose();
    _displayNameController.dispose();
    _emailFocusNode.dispose();
    _credentialFocusNode.dispose();
    _displayNameFocusNode.dispose();
    _localeFocusNode.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) {
      return;
    }
    setState(() {});
    if (_controller.stage == SignUpStage.completed && !_navigatedToOnboarding) {
      _navigatedToOnboarding = true;
      WidgetsBinding.instance.addPostFrameCallback((Duration _) {
        if (mounted) {
          _navigate(AppRoutes.onboarding);
        }
      });
    }
  }

  void _navigate(String route) {
    final ValueChanged<String>? callback = widget.onNavigate;
    if (callback != null) {
      callback(route);
      return;
    }
    GoRouter.maybeOf(context)?.go(route);
  }

  void _submit() {
    if (!_controller.canSubmit) {
      return;
    }
    final Future<void> pending = _controller.submit(
      SignUpFormValues(
        email: _emailController.text,
        credential: _credentialController.text,
        displayName: _displayNameController.text,
        locale: _localeValue,
      ),
    );
    unawaited(pending);
    final SignUpValidation? validation = _controller.validation;
    if (validation == null || !validation.hasErrors) {
      return;
    }
    if (validation.emailIssue != null) {
      _emailFocusNode.requestFocus();
    } else if (validation.credentialIssue != null) {
      _credentialFocusNode.requestFocus();
    } else if (validation.displayNameIssue != null) {
      _displayNameFocusNode.requestFocus();
    } else if (validation.localeIssue != null) {
      _localeFocusNode.requestFocus();
    }
  }

  void _onFieldChanged() {
    _controller.clearTextFeedback();
  }

  Future<void> _openLegalDocument(LegalDocumentType type) {
    return showEnvoyLegalDocumentOverlay(
      context,
      documentType: type,
      cachedDocument: _controller.legalDocumentFor(type),
      loader: _legalDocumentLoader,
    );
  }

  Future<List<LegalDocument>> _legalDocumentLoader({
    LegalDocumentType? documentType,
  }) async {
    if (_controller.isOffline) {
      throw const CoreTransportException(message: 'Offline');
    }
    final LegalDocumentLoader? loader = widget.legalDocumentLoader;
    if (loader != null) {
      return loader(documentType: documentType);
    }
    return ref
        .read(coreServiceClientProvider)
        .listLegalDocuments(documentType: documentType);
  }

  String? _textError(
    SignUpTextIssue? issue, {
    required String requiredMessage,
    required String invalidMessage,
    required String tooLongMessage,
  }) {
    return switch (issue) {
      SignUpTextIssue.required => requiredMessage,
      SignUpTextIssue.invalid => invalidMessage,
      SignUpTextIssue.tooLong => tooLongMessage,
      null => null,
    };
  }

  String _legalTypeLabel(EnvoyLocalizations shared, LegalDocumentType type) {
    return switch (type) {
      LegalDocumentType.terms => shared.legalDocumentTypeTerms,
      LegalDocumentType.privacy => shared.legalDocumentTypePrivacy,
      LegalDocumentType.aiDisclosure => shared.legalDocumentTypeAiDisclosure,
    };
  }

  String _issueMessage(
    SignUpLocalizations l10n,
    SignUpIssue issue, {
    required String fallback,
  }) {
    switch (issue.kind) {
      case SignUpIssueKind.invalidEmail:
        return l10n.signUpEmailInvalid;
      case SignUpIssueKind.weakPassword:
        return l10n.signUpCredentialWeak;
      case SignUpIssueKind.credentialRejected:
        return l10n.signUpCredentialRejected;
      case SignUpIssueKind.duplicateAccount:
        return l10n.signUpErrorDuplicateMessage;
      case SignUpIssueKind.tooManyRequests:
        final int? seconds = issue.retryAfterSeconds;
        return seconds == null
            ? l10n.signUpErrorTooManyRequests
            : l10n.signUpErrorTooManyRequestsWait(seconds);
      case SignUpIssueKind.network:
        return l10n.signUpErrorNetwork;
      case SignUpIssueKind.serviceUnavailable:
        return l10n.signUpErrorService;
      case SignUpIssueKind.unexpectedResponse:
        return l10n.signUpErrorUnexpected;
      case SignUpIssueKind.identityUnavailable:
        return l10n.signUpErrorIdentity;
      case SignUpIssueKind.permissionDenied:
        return l10n.signUpErrorPermission;
      case SignUpIssueKind.verificationFailed:
        return fallback;
      case SignUpIssueKind.accountCreationFailed:
        return l10n.signUpErrorAccountCreation;
      case SignUpIssueKind.provisioningFailed:
        return l10n.signUpProvisioningFailed;
      case SignUpIssueKind.generic:
        return fallback;
    }
  }

  @override
  Widget build(BuildContext context) {
    final SignUpLocalizations l10n = context.signUpL10n;
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;

    return EnvoyScreenScaffold(
      title: l10n.signUpTitle,
      showBackButton: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (_controller.isOffline) ...<Widget>[
            EnvoyNoticeBanner(
              title: l10n.signUpOfflineTitle,
              message: l10n.signUpOfflineMessage,
              tone: EnvoyStatusTone.warning,
              icon: LucideIcons.wifiOff,
            ),
            SizedBox(height: spacing.space2),
            EnvoyBlockedActionReason(reason: l10n.signUpOfflineBlockedReason),
            SizedBox(height: spacing.space4),
          ],
          const Center(
            child: EnvoyRouteIllustration(
              asset: EnvoyRouteAsset.firstOwnerSignUpRoute,
            ),
          ),
          SizedBox(height: spacing.space4),
          Text(
            l10n.signUpWelcomeTitle,
            textAlign: TextAlign.center,
            style: typography.title.copyWith(color: colors.textPrimary),
          ),
          SizedBox(height: spacing.space1),
          Text(
            l10n.signUpWelcomeMessage,
            textAlign: TextAlign.center,
            style: typography.body.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.space5),
          if (_controller.provisioningStatusVisible) ...<Widget>[
            _buildProvisioningStatus(context, l10n),
            SizedBox(height: spacing.space4),
          ],
          _buildFormCard(context, l10n),
          SizedBox(height: spacing.space5),
          _buildSignInNavigation(context, l10n),
        ],
      ),
    );
  }

  Widget _buildProvisioningStatus(
    BuildContext context,
    SignUpLocalizations l10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    final bool ready = _controller.stage == SignUpStage.completed;
    final bool creating = _controller.stage == SignUpStage.creatingAccount;
    final bool working =
        _controller.creatingAccount || _controller.provisioningAgent;
    final SignUpIssue? issue = _controller.provisioningIssue;
    final String message = ready
        ? l10n.signUpProvisioningReadyMessage
        : creating
        ? l10n.signUpProvisioningCreatingMessage
        : l10n.signUpProvisioningPendingMessage;
    return EnvoyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (working) ...<Widget>[
            _SignUpProgressRow(
              label: creating
                  ? l10n.signUpCreatingAccount
                  : l10n.signUpProvisioningWorking,
            ),
            SizedBox(height: spacing.space3),
          ],
          Text(
            l10n.signUpProvisioningTitle,
            style: typography.heading.copyWith(color: colors.textPrimary),
          ),
          SizedBox(height: spacing.space2),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: EnvoyStatusPill(
              label: ready
                  ? l10n.signUpProvisioningStatusReady
                  : l10n.signUpProvisioningStatusInProgress,
              tone: ready ? EnvoyStatusTone.success : EnvoyStatusTone.info,
            ),
          ),
          SizedBox(height: spacing.space2),
          Text(
            message,
            style: typography.body.copyWith(color: colors.textSecondary),
          ),
          if (!ready && !creating && issue != null) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              title: l10n.signUpProvisioningErrorTitle,
              message: _issueMessage(
                l10n,
                issue,
                fallback: l10n.signUpProvisioningFailed,
              ),
              tone: EnvoyStatusTone.danger,
            ),
            SizedBox(height: spacing.space3),
            EnvoyPrimaryButton(
              label: l10n.signUpRetry,
              icon: LucideIcons.refreshCw,
              loading: _controller.provisioningAgent,
              onPressed: _controller.canRetryProvisioning
                  ? _controller.retryProvisioning
                  : null,
              expand: true,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFormCard(BuildContext context, SignUpLocalizations l10n) {
    final EnvoySpacing spacing = context.spacing;
    final bool fieldsEnabled = _controller.fieldsEnabled;
    final bool identityLocked =
        _controller.identityCreated || _controller.stage != SignUpStage.form;
    final SignUpValidation? validation = _controller.validation;
    final String? emailError = _textError(
      validation?.emailIssue,
      requiredMessage: l10n.signUpEmailRequired,
      invalidMessage: l10n.signUpEmailInvalid,
      tooLongMessage: l10n.signUpEmailInvalid,
    );
    final String? credentialError = _textError(
      validation?.credentialIssue,
      requiredMessage: l10n.signUpCredentialRequired,
      invalidMessage: l10n.signUpCredentialRejected,
      tooLongMessage: l10n.signUpCredentialRejected,
    );
    final String? displayNameError = _textError(
      validation?.displayNameIssue,
      requiredMessage: l10n.signUpDisplayNameRequired,
      invalidMessage: l10n.signUpDisplayNameRequired,
      tooLongMessage: l10n.signUpDisplayNameTooLong,
    );
    final String? localeError = _textError(
      validation?.localeIssue,
      requiredMessage: l10n.signUpLocaleRequired,
      invalidMessage: l10n.signUpLocaleInvalid,
      tooLongMessage: l10n.signUpLocaleInvalid,
    );
    final SignUpIssue? credentialIssue = _controller.credentialIssue;
    final SignUpIssue? accountIssue = _controller.accountIssue;
    final List<EnvoyLocaleOption> localeOptions = envoyLocaleOptionsFor(
      context.l10n,
      _localeValue,
    );

    return EnvoyCard(
      // ListTile-based controls (radio and checkbox rows) need a Material
      // ancestor inside the card's DecoratedBox for their ink and focus paint.
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (credentialIssue != null) ...<Widget>[
              _buildIssueBanner(
                context,
                l10n,
                credentialIssue,
                fallback: l10n.signUpErrorCredential,
              ),
              SizedBox(height: spacing.space4),
            ],
            if (accountIssue != null) ...<Widget>[
              _buildIssueBanner(
                context,
                l10n,
                accountIssue,
                fallback: l10n.signUpErrorAccountCreation,
              ),
              SizedBox(height: spacing.space4),
            ],
            EnvoyTextField(
              label: l10n.signUpEmailLabel,
              hint: l10n.signUpEmailHint,
              controller: _emailController,
              focusNode: _emailFocusNode,
              enabled: fieldsEnabled && !identityLocked,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const <String>[AutofillHints.email],
              autocorrect: false,
              errorText: emailError,
              onChanged: (_) => _onFieldChanged(),
              onSubmitted: (_) => _credentialFocusNode.requestFocus(),
            ),
            SizedBox(height: spacing.space3),
            EnvoyPasswordField(
              label: l10n.signUpCredentialLabel,
              helper: l10n.signUpCredentialHelper,
              controller: _credentialController,
              focusNode: _credentialFocusNode,
              enabled: fieldsEnabled && !identityLocked,
              textInputAction: TextInputAction.next,
              isNewPassword: true,
              errorText: credentialError,
              onChanged: (_) => _onFieldChanged(),
              onSubmitted: (_) => _displayNameFocusNode.requestFocus(),
            ),
            SizedBox(height: spacing.space3),
            EnvoyTextField(
              label: l10n.signUpDisplayNameLabel,
              helper: l10n.signUpDisplayNameHelper,
              controller: _displayNameController,
              focusNode: _displayNameFocusNode,
              enabled: fieldsEnabled,
              maxLength: 100,
              textInputAction: TextInputAction.next,
              autofillHints: const <String>[AutofillHints.name],
              errorText: displayNameError,
              onChanged: (_) => _onFieldChanged(),
              onSubmitted: (_) => _localeFocusNode.requestFocus(),
            ),
            SizedBox(height: spacing.space3),
            EnvoySelectField(
              key: const ValueKey<String>('sign-up-locale-field'),
              label: l10n.signUpLocaleLabel,
              helper: l10n.signUpLocaleHelper,
              value: _localeValue,
              focusNode: _localeFocusNode,
              enabled: fieldsEnabled,
              errorText: localeError,
              options: <EnvoySelectOption>[
                for (final EnvoyLocaleOption option in localeOptions)
                  EnvoySelectOption(value: option.value, label: option.label),
              ],
              onChanged: (String value) {
                setState(() {
                  _localeValue = value;
                });
                _onFieldChanged();
              },
            ),
            SizedBox(height: spacing.space5),
            _buildAgeSection(context, l10n),
            SizedBox(height: spacing.space5),
            _buildLegalSection(context, l10n),
            if (_controller.identityCreated) ...<Widget>[
              SizedBox(height: spacing.space5),
              _buildVerificationSection(context, l10n),
            ],
            SizedBox(height: spacing.space5),
            EnvoyPrimaryButton(
              label: l10n.signUpCreateAccount,
              loading:
                  _controller.creatingAccount ||
                  _controller.sendingVerification,
              onPressed: _controller.canSubmit ? _submit : null,
              expand: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIssueBanner(
    BuildContext context,
    SignUpLocalizations l10n,
    SignUpIssue issue, {
    required String fallback,
  }) {
    final bool duplicate = issue.kind == SignUpIssueKind.duplicateAccount;
    return EnvoyNoticeBanner(
      title: duplicate ? l10n.signUpErrorDuplicateTitle : l10n.signUpErrorTitle,
      message: _issueMessage(l10n, issue, fallback: fallback),
      tone: duplicate ? EnvoyStatusTone.warning : EnvoyStatusTone.danger,
      actionLabel: duplicate
          ? l10n.signUpErrorDuplicateAction
          : l10n.signUpRetry,
      onAction: duplicate
          ? () => _navigate(AppRoutes.signIn)
          : (_controller.canSubmit ? _submit : null),
    );
  }

  Widget _buildAgeSection(BuildContext context, SignUpLocalizations l10n) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    final bool enabled = _controller.canSelectAge;
    final bool? ageChoice = _controller.ageChoice;
    final bool ageMissing = _controller.validation?.ageMissing ?? false;
    final TextStyle optionStyle = typography.body.copyWith(
      color: enabled ? colors.textPrimary : colors.neutral500,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          l10n.signUpAgeHeading,
          style: typography.heading.copyWith(color: colors.textPrimary),
        ),
        SizedBox(height: spacing.space1),
        RadioGroup<bool>(
          groupValue: ageChoice,
          onChanged: (bool? value) {
            if (_controller.canSelectAge) {
              _controller.setAgeChoice(value);
            }
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              RadioListTile<bool>(
                value: true,
                enabled: enabled,
                activeColor: colors.lagoon700,
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: spacing.space2,
                ),
                shape: RoundedRectangleBorder(borderRadius: context.radii.sm),
                title: Text(l10n.signUpAgeAdult, style: optionStyle),
              ),
              RadioListTile<bool>(
                value: false,
                enabled: enabled,
                activeColor: colors.lagoon700,
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: spacing.space2,
                ),
                shape: RoundedRectangleBorder(borderRadius: context.radii.sm),
                title: Text(l10n.signUpAgeMinor, style: optionStyle),
              ),
            ],
          ),
        ),
        if (ageMissing) ...<Widget>[
          SizedBox(height: spacing.space1),
          _InlineErrorMessage(message: l10n.signUpAgeRequired),
        ],
        if (_controller.isUnderage) ...<Widget>[
          SizedBox(height: spacing.space3),
          EnvoyNoticeBanner(
            title: l10n.signUpUnderageTitle,
            message: l10n.signUpUnderageMessage,
            tone: EnvoyStatusTone.warning,
            icon: LucideIcons.userX,
          ),
        ],
      ],
    );
  }

  Widget _buildLegalSection(BuildContext context, SignUpLocalizations l10n) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    final EnvoyLocalizations sharedL10n = context.l10n;
    final bool ready = _controller.legalDocumentsReady;
    final bool loading = _controller.legalDocumentsLoading;
    final bool error = _controller.legalDocumentsError;
    final bool offline =
        _controller.isOffline || _controller.legalDocumentsOffline;
    final Set<LegalDocumentType> missingLegal =
        _controller.validation?.missingLegal ?? const <LegalDocumentType>{};
    final bool toggleEnabled = _controller.canToggleLegal;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          l10n.signUpLegalHeading,
          style: typography.heading.copyWith(color: colors.textPrimary),
        ),
        SizedBox(height: spacing.space1),
        Text(
          l10n.signUpLegalIntro,
          style: typography.caption.copyWith(color: colors.textSecondary),
        ),
        if (loading && !ready) ...<Widget>[
          SizedBox(height: spacing.space2),
          _SignUpProgressRow(label: l10n.signUpLegalLoading),
        ],
        if (!ready && !loading) ...<Widget>[
          SizedBox(height: spacing.space2),
          if (offline)
            EnvoyNoticeBanner(
              title: l10n.signUpOfflineTitle,
              message: l10n.signUpLegalOfflineBlockedReason,
              tone: EnvoyStatusTone.warning,
              icon: LucideIcons.wifiOff,
            )
          else if (error)
            EnvoyNoticeBanner(
              title: l10n.signUpLegalLoadErrorTitle,
              message: l10n.signUpLegalLoadErrorMessage,
              tone: EnvoyStatusTone.danger,
              actionLabel: l10n.signUpRetry,
              onAction: _controller.loadLegalDocuments,
            ),
        ],
        if (ready && offline) ...<Widget>[
          SizedBox(height: spacing.space2),
          EnvoyBlockedActionReason(reason: l10n.signUpLegalAcceptOfflineReason),
        ],
        if (_controller.validation?.legalDocumentsUnavailable == true &&
            !loading &&
            !error &&
            !offline) ...<Widget>[
          SizedBox(height: spacing.space2),
          _InlineErrorMessage(message: l10n.signUpLegalUnavailable),
        ],
        SizedBox(height: spacing.space2),
        for (final LegalDocumentType type
            in LegalDocumentType.values) ...<Widget>[
          _buildLegalRow(
            context,
            l10n,
            sharedL10n,
            type,
            missingLegal,
            toggleEnabled,
          ),
        ],
      ],
    );
  }

  Widget _buildLegalRow(
    BuildContext context,
    SignUpLocalizations l10n,
    EnvoyLocalizations sharedL10n,
    LegalDocumentType type,
    Set<LegalDocumentType> missingLegal,
    bool toggleEnabled,
  ) {
    final LegalDocument? document = _controller.legalDocumentFor(type);
    final String title = document?.title ?? _legalTypeLabel(sharedL10n, type);
    return Padding(
      padding: EdgeInsets.only(bottom: context.spacing.space3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          EnvoyCheckboxRow(
            title: title,
            description: document == null
                ? null
                : l10n.signUpLegalVersion(document.version),
            value: _controller.acceptedLegal.contains(type),
            onChanged: toggleEnabled
                ? (bool accepted) =>
                      _controller.setLegalAccepted(type, accepted)
                : null,
            errorText: missingLegal.contains(type)
                ? l10n.signUpLegalAcceptRequired(title)
                : null,
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: EnvoyTextButton(
              label: l10n.signUpLegalViewDocument(title),
              icon: LucideIcons.fileText,
              onPressed: _controller.canOpenLegalDocument
                  ? () => _openLegalDocument(type)
                  : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVerificationSection(
    BuildContext context,
    SignUpLocalizations l10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;

    if (_controller.emailVerified) {
      return EnvoyNoticeBanner(
        title: l10n.signUpVerificationVerifiedTitle,
        message: l10n.signUpVerificationVerifiedMessage,
        tone: EnvoyStatusTone.success,
        icon: LucideIcons.circleCheck,
      );
    }

    final bool initialSent = _controller.initialVerificationSent;
    final SignUpIssue? verificationIssue = _controller.verificationIssue;
    final SignUpIssue? resendIssue = _controller.resendIssue;
    final int remaining = _controller.resendRemainingSeconds;

    if (_controller.isOffline) {
      final String actionLabel = initialSent
          ? l10n.signUpVerificationResendAction
          : l10n.signUpVerificationSendAction;
      return EnvoyOfflineNoticeView(
        title: l10n.signUpVerificationOfflineTitle,
        message: l10n.signUpVerificationOfflineMessage,
        blockedActionsReason: l10n.signUpVerificationOfflineBlockedReason,
        retryLabel: actionLabel,
        onRetry: () {},
      );
    }

    final List<Widget> children = <Widget>[];
    if (verificationIssue != null) {
      children.addAll(<Widget>[
        EnvoyNoticeBanner(
          title: initialSent
              ? l10n.signUpVerificationCheckErrorTitle
              : l10n.signUpVerificationErrorTitle,
          message: _issueMessage(
            l10n,
            verificationIssue,
            fallback: initialSent
                ? l10n.signUpVerificationCheckFailed
                : l10n.signUpVerificationFailed,
          ),
          tone: EnvoyStatusTone.danger,
          actionLabel: l10n.signUpRetry,
          onAction: _controller.canRetryVerification
              ? _controller.retryVerification
              : null,
        ),
        SizedBox(height: spacing.space3),
      ]);
    }
    if (initialSent) {
      children.addAll(<Widget>[
        EnvoyNoticeBanner(
          title: l10n.signUpVerificationTitle,
          message: l10n.signUpVerificationMessage(
            _controller.identityEmail ?? '',
          ),
          tone: EnvoyStatusTone.info,
          icon: LucideIcons.mail,
        ),
        if (_controller.verificationCheckedUnverified) ...<Widget>[
          SizedBox(height: spacing.space2),
          Text(
            l10n.signUpVerificationNotYetConfirmed,
            style: typography.caption.copyWith(color: colors.textSecondary),
          ),
        ],
        if (remaining > 0) ...<Widget>[
          SizedBox(height: spacing.space2),
          Text(
            l10n.signUpResendCooldown(remaining),
            style: typography.caption.copyWith(color: colors.textSecondary),
          ),
        ],
        if (resendIssue != null) ...<Widget>[
          SizedBox(height: spacing.space3),
          EnvoyNoticeBanner(
            title: l10n.signUpResendErrorTitle,
            message: _issueMessage(
              l10n,
              resendIssue,
              fallback: l10n.signUpResendFailed,
            ),
            tone: EnvoyStatusTone.danger,
            actionLabel: l10n.signUpRetry,
            onAction: _controller.canResendVerification
                ? _controller.resendVerification
                : null,
          ),
        ],
        SizedBox(height: spacing.space3),
        EnvoySecondaryButton(
          label: l10n.signUpVerificationCheckAction,
          icon: LucideIcons.mailCheck,
          loading: _controller.checkingVerification,
          onPressed: _controller.canCheckVerification
              ? _controller.refreshVerification
              : null,
          expand: true,
        ),
        SizedBox(height: spacing.space2),
        EnvoyTextButton(
          label: l10n.signUpVerificationResendAction,
          icon: LucideIcons.send,
          loading: _controller.resendingVerification,
          onPressed: _controller.canResendVerification
              ? _controller.resendVerification
              : null,
          expand: true,
        ),
      ]);
    } else {
      children.addAll(<Widget>[
        if (_controller.sendingVerification) ...<Widget>[
          _SignUpProgressRow(label: l10n.signUpVerificationSendAction),
          SizedBox(height: spacing.space3),
        ],
        EnvoySecondaryButton(
          label: l10n.signUpVerificationSendAction,
          icon: LucideIcons.mail,
          loading: _controller.sendingVerification,
          onPressed: _controller.canRetrySendVerification
              ? _controller.retrySendVerification
              : null,
          expand: true,
        ),
      ]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }

  Widget _buildSignInNavigation(
    BuildContext context,
    SignUpLocalizations l10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    final bool blocked = _controller.submitting;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          l10n.signUpAlreadyHaveAccount,
          textAlign: TextAlign.center,
          style: typography.caption.copyWith(color: colors.textSecondary),
        ),
        SizedBox(height: spacing.space1),
        EnvoyTextButton(
          label: l10n.signUpSignInAction,
          icon: LucideIcons.logIn,
          onPressed: blocked ? null : () => _navigate(AppRoutes.signIn),
          expand: true,
        ),
      ],
    );
  }
}

class _SignUpProgressRow extends StatelessWidget {
  const _SignUpProgressRow({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final EnvoySizing sizing = context.sizing;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyColors colors = context.colors;
    return Semantics(
      container: true,
      liveRegion: true,
      label: label,
      child: ExcludeSemantics(
        child: Row(
          children: <Widget>[
            SizedBox(
              width: sizing.iconSm,
              height: sizing.iconSm,
              child: CircularProgressIndicator(
                strokeWidth: sizing.focusRingWidth,
                color: colors.lagoon700,
              ),
            ),
            SizedBox(width: spacing.space2),
            Expanded(
              child: Text(
                label,
                style: context.typography.caption.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InlineErrorMessage extends StatelessWidget {
  const _InlineErrorMessage({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Text(
        message,
        style: context.typography.caption.copyWith(
          color: context.colors.danger700,
        ),
      ),
    );
  }
}
