/// Screen 1 `/sign-in` (`docs/Envoy/screens/01-sign-in.md`;
/// `FEAT-001`, `FEAT-012`, `FEAT-014`; `C-003`, `C-004`, `C-007`, `C-008`,
/// `C-010`; `docs/Envoy/user-flow.md` § Global Flows).
///
/// The sign-in form owns the first view under the First personal agent route
/// illustration. It composes the shared theme, controls, state views, notice
/// banner, legal document overlay, and route illustration; the flow state lives
/// in [SignInController].
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_routes.dart';
import '../../../app/app_shell_controller.dart';
import '../../../core/contracts/contracts.dart';
import '../../../core/network/core_exceptions.dart';
import '../../../core/providers.dart';
import '../../../theme/theme.dart';
import '../../../widgets/widgets.dart';
import 'l10n/sign_in_l10n.dart';
import 'sign_in_controller.dart';

/// Route builder for `AppRoutes.signIn` (`/sign-in`).
Widget signInRoute(BuildContext context, Map<String, String> parameters) {
  return const SignInScreen();
}

/// Screen 1 Sign In.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({
    super.key,
    this.controller,
    this.onNavigate,
    this.destinationRoute,
    this.deviceInfo,
    this.legalDocumentLoader,
  });

  /// Optional injected controller for deterministic widget tests. When null,
  /// the screen builds one from the app providers and owns its lifecycle.
  final SignInController? controller;

  /// Navigation callback for declared routes. Defaults to `go_router` when
  /// present.
  final ValueChanged<String>? onNavigate;

  /// Explicit re-authentication destination route, overriding the `from` query
  /// parameter and app shell return-to route.
  final String? destinationRoute;

  /// Device metadata for C-003; defaults to the running mobile platform.
  final SignInDeviceInfo? deviceInfo;

  /// Optional C-007 loader for the Legal document overlay.
  final LegalDocumentLoader? legalDocumentLoader;

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  late final TextEditingController _emailController;
  late final TextEditingController _passwordController;
  late final TextEditingController _mfaCodeController;
  late final FocusNode _emailFocusNode;
  late final FocusNode _passwordFocusNode;
  late final FocusNode _mfaCodeFocusNode;
  late final SignInController _controller;
  late final bool _ownsController;

  String? _emailError;
  String? _credentialError;
  String? _destinationRoute;
  bool _navigatedAfterAuth = false;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController();
    _passwordController = TextEditingController();
    _mfaCodeController = TextEditingController();
    _emailFocusNode = FocusNode();
    _passwordFocusNode = FocusNode();
    _mfaCodeFocusNode = FocusNode();
    final SignInController? injected = widget.controller;
    if (injected != null) {
      _controller = injected;
      _ownsController = false;
    } else {
      _controller = SignInController(
        authGateway: ref.read(authGatewayProvider),
        coreClient: ref.read(coreServiceClientProvider),
        connectivityMonitor: ref.read(connectivityMonitorProvider),
        deviceInfo: widget.deviceInfo,
      );
      _ownsController = true;
    }
    _controller.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    if (_ownsController) {
      _controller.dispose();
    }
    _emailController.dispose();
    _passwordController.dispose();
    _mfaCodeController.dispose();
    _emailFocusNode.dispose();
    _passwordFocusNode.dispose();
    _mfaCodeFocusNode.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) {
      return;
    }
    setState(() {});
    if (_controller.stage == SignInStage.authenticated &&
        !_navigatedAfterAuth) {
      _navigatedAfterAuth = true;
      final String destination = _outcomeDestination(_controller.outcome);
      WidgetsBinding.instance.addPostFrameCallback((Duration _) {
        if (mounted) {
          _navigate(destination);
        }
      });
    }
  }

  String _outcomeDestination(SignInOutcome? outcome) {
    // Screen 1 reactivation opens Owner Sessions; other sign-ins return to the
    // requested destination or land on Owner Sessions (`docs/Envoy/user-flow.md`
    // § Global Flows; screen 1 Reactivation notice).
    if (outcome?.reactivated ?? false) {
      return AppRoutes.ownerSessions;
    }
    final String? destination = _destinationRoute;
    if (destination != null && destination != AppRoutes.signIn) {
      return destination;
    }
    return AppRoutes.ownerSessions;
  }

  void _navigate(String route) {
    final ValueChanged<String>? callback = widget.onNavigate;
    if (callback != null) {
      callback(route);
      return;
    }
    GoRouter.maybeOf(context)?.go(route);
  }

  String? _resolveDestinationRoute() {
    final String? explicit = _normalizeDestinationRoute(
      widget.destinationRoute,
    );
    if (explicit != null) {
      return explicit;
    }
    final GoRouter? router = GoRouter.maybeOf(context);
    final String? from = router?.state.uri.queryParameters['from'];
    final String? fromRoute = _normalizeDestinationRoute(from);
    if (fromRoute != null) {
      return fromRoute;
    }
    final AppShellController? shell = ref.watch(
      activeAppShellControllerProvider,
    );
    return _normalizeDestinationRoute(shell?.returnToRoute);
  }

  /// Accepts only declared product routes and concrete parameter routes so a
  /// deep-link query cannot request an undeclared destination.
  String? _normalizeDestinationRoute(String? raw) {
    if (raw == null) {
      return null;
    }
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    final Uri? uri = Uri.tryParse(trimmed);
    if (uri == null) {
      return null;
    }
    final String path = uri.path;
    if (path == AppRoutes.launch || path == AppRoutes.signIn) {
      return null;
    }
    if (AppRoutes.declaredScreenRoutes.contains(path)) {
      return trimmed;
    }
    if (path.startsWith('/sessions/') && path.length > '/sessions/'.length) {
      return trimmed;
    }
    if (path.startsWith('/threads/') && path.length > '/threads/'.length) {
      return trimmed;
    }
    return null;
  }

  String _destinationLabel(
    SignInLocalizations l10n,
    String destinationRoute,
  ) {
    final String path = Uri.tryParse(destinationRoute)?.path ?? destinationRoute;
    if (path == AppRoutes.signIn) {
      return l10n.signInDestinationSignIn;
    }
    if (path == AppRoutes.ownerSessions) {
      return l10n.signInDestinationOwnerSessions;
    }
    if (path.startsWith('/sessions/')) {
      return l10n.signInDestinationOwnerSession;
    }
    if (path == AppRoutes.friendConnections) {
      return l10n.signInDestinationFriendConnections;
    }
    if (path.startsWith('/threads/')) {
      return l10n.signInDestinationFriendThread;
    }
    if (path == AppRoutes.agentControls) {
      return l10n.signInDestinationAgentControls;
    }
    if (path == AppRoutes.memory) {
      return l10n.signInDestinationMemory;
    }
    if (path == AppRoutes.approvals) {
      return l10n.signInDestinationApprovals;
    }
    if (path == AppRoutes.actionLog) {
      return l10n.signInDestinationActionLog;
    }
    if (path == AppRoutes.signUp) {
      return l10n.signInDestinationSignUp;
    }
    if (path == AppRoutes.onboarding) {
      return l10n.signInDestinationOnboarding;
    }
    if (path == AppRoutes.notifications) {
      return l10n.signInDestinationNotifications;
    }
    if (path == AppRoutes.settings) {
      return l10n.signInDestinationSettings;
    }
    if (path == AppRoutes.ownerProfile) {
      return l10n.signInDestinationOwnerProfile;
    }
    if (path == AppRoutes.paymentMethods) {
      return l10n.signInDestinationPaymentMethods;
    }
    if (path == AppRoutes.safetyHelp) {
      return l10n.signInDestinationSafetyHelp;
    }
    if (path == AppRoutes.recoverAccess) {
      return l10n.signInDestinationRecoverAccess;
    }
    return l10n.signInDestinationOwnerSessions;
  }

  String _issueMessage(
    SignInLocalizations l10n,
    SignInIssue issue, {
    required String fallback,
  }) {
    switch (issue.kind) {
      case SignInIssueKind.invalidCredentials:
        return l10n.signInErrorInvalidCredentials;
      case SignInIssueKind.invalidEmail:
        return l10n.signInEmailInvalid;
      case SignInIssueKind.emailNotFound:
        return l10n.signInErrorEmailNotFound;
      case SignInIssueKind.tooManyRequests:
        final int? seconds = issue.retryAfterSeconds;
        return seconds == null
            ? l10n.signInErrorTooManyRequests
            : l10n.signInErrorTooManyRequestsWait(seconds);
      case SignInIssueKind.network:
        return l10n.signInErrorNetwork;
      case SignInIssueKind.serviceUnavailable:
        return l10n.signInErrorService;
      case SignInIssueKind.unexpectedResponse:
        return l10n.signInErrorUnexpected;
      case SignInIssueKind.identityUnavailable:
        return l10n.signInErrorIdentity;
      case SignInIssueKind.incompleteVerificationCode:
        return l10n.signInMfaCodeIncomplete;
      case SignInIssueKind.invalidVerificationCode:
        return l10n.signInMfaErrorInvalidCode;
      case SignInIssueKind.legalAcceptanceFailed:
        return l10n.signInLegalErrorFailed;
      case SignInIssueKind.legalAcceptanceConflict:
        return l10n.signInLegalErrorConflict;
      case SignInIssueKind.reactivationFailed:
        return l10n.signInReactivationErrorFailed;
      case SignInIssueKind.provisioningFailed:
        return l10n.signInProvisioningErrorMessage;
      case SignInIssueKind.generic:
        return fallback;
    }
  }

  bool _isValidEmail(String value) => contractEmailPattern.hasMatch(value);

  void _submitCredentials() {
    if (!_controller.canSubmitCredentials) {
      return;
    }
    final SignInLocalizations l10n = context.signInL10n;
    final String email = _emailController.text.trim();
    final String password = _passwordController.text;
    final String? emailError = email.isEmpty
        ? l10n.signInEmailRequired
        : !_isValidEmail(email)
        ? l10n.signInEmailInvalid
        : null;
    final String? credentialError = password.isEmpty
        ? l10n.signInCredentialRequired
        : null;
    if (emailError != null || credentialError != null) {
      setState(() {
        _emailError = emailError;
        _credentialError = credentialError;
      });
      if (emailError != null) {
        _emailFocusNode.requestFocus();
      } else {
        _passwordFocusNode.requestFocus();
      }
      return;
    }
    setState(() {
      _emailError = null;
      _credentialError = null;
    });
    _controller.submitCredentials(email: email, password: password);
  }

  void _verifyMfa() {
    if (!_controller.canVerifyMfa) {
      return;
    }
    _controller.verifyMfaCode(_mfaCodeController.text);
  }

  Future<void> _openLegalDocument(LegalDocument document) {
    return showEnvoyLegalDocumentOverlay(
      context,
      documentType: document.documentType,
      cachedDocument: document,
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

  @override
  Widget build(BuildContext context) {
    final SignInLocalizations l10n = context.signInL10n;
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    _destinationRoute = _resolveDestinationRoute();
    final String? destination = _destinationRoute;

    return EnvoyScreenScaffold(
      title: l10n.signInTitle,
      showBackButton: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (destination != null) ...<Widget>[
            EnvoyNoticeBanner(
              title: l10n.signInReauthTitle,
              message: l10n.signInReauthMessage(
                _destinationLabel(l10n, destination),
              ),
              tone: EnvoyStatusTone.info,
              icon: LucideIcons.logIn,
              liveRegion: false,
            ),
            SizedBox(height: spacing.space4),
          ],
          if (_controller.isOffline) ...<Widget>[
            EnvoyNoticeBanner(
              title: l10n.signInOfflineTitle,
              message: l10n.signInOfflineMessage,
              tone: EnvoyStatusTone.warning,
              icon: LucideIcons.wifiOff,
            ),
            SizedBox(height: spacing.space2),
            EnvoyBlockedActionReason(
              reason: l10n.signInOfflineBlockedReason,
            ),
            SizedBox(height: spacing.space4),
          ],
          const Center(
            child: EnvoyRouteIllustration(
              asset: EnvoyRouteAsset.firstPersonalAgentRoute,
            ),
          ),
          SizedBox(height: spacing.space4),
          Text(
            l10n.signInWelcomeTitle,
            textAlign: TextAlign.center,
            style: typography.title.copyWith(color: colors.textPrimary),
          ),
          SizedBox(height: spacing.space1),
          Text(
            l10n.signInWelcomeMessage,
            textAlign: TextAlign.center,
            style: typography.body.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.space5),
          ..._buildStage(context, l10n),
        ],
      ),
    );
  }

  List<Widget> _buildStage(
    BuildContext context,
    SignInLocalizations l10n,
  ) {
    switch (_controller.stage) {
      case SignInStage.credentials:
        return <Widget>[
          _buildCredentialForm(context, l10n),
          SizedBox(height: context.spacing.space5),
          _buildAccountAccessNavigation(context, l10n),
        ];
      case SignInStage.mfaChallenge:
        return <Widget>[_buildMfaChallenge(context, l10n)];
      case SignInStage.legalReacceptance:
        return <Widget>[_buildLegalReacceptance(context, l10n)];
      case SignInStage.reactivationNotice:
        return <Widget>[_buildReactivationNotice(context, l10n)];
      case SignInStage.provisioningStatus:
        return <Widget>[_buildProvisioningStatus(context, l10n)];
      case SignInStage.authenticated:
        return <Widget>[_buildProvisioningStatus(context, l10n)];
    }
  }

  Widget _buildCredentialForm(
    BuildContext context,
    SignInLocalizations l10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    final bool submitting = _controller.submitting;
    final SignInIssue? issue = _controller.credentialsIssue;
    return EnvoyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (submitting) ...<Widget>[
            _SignInProgressRow(label: l10n.signInSubmitting),
            SizedBox(height: spacing.space4),
          ],
          if (issue != null) ...<Widget>[
            EnvoyNoticeBanner(
              title: l10n.signInErrorTitle,
              message: _issueMessage(
                l10n,
                issue,
                fallback: l10n.signInErrorGeneric,
              ),
              tone: EnvoyStatusTone.danger,
              actionLabel: l10n.signInRetry,
              onAction: _controller.canSubmitCredentials
                  ? _submitCredentials
                  : null,
            ),
            SizedBox(height: spacing.space4),
          ],
          EnvoyTextField(
            label: l10n.signInEmailLabel,
            hint: l10n.signInEmailHint,
            controller: _emailController,
            focusNode: _emailFocusNode,
            enabled: !submitting,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const <String>[AutofillHints.email],
            autocorrect: false,
            errorText: _emailError,
            onChanged: (_) {
              if (_emailError != null) {
                setState(() {
                  _emailError = null;
                });
              }
              _controller.clearCredentialIssue();
            },
            onSubmitted: (_) => _passwordFocusNode.requestFocus(),
          ),
          SizedBox(height: spacing.space3),
          EnvoyPasswordField(
            label: l10n.signInCredentialLabel,
            controller: _passwordController,
            focusNode: _passwordFocusNode,
            enabled: !submitting,
            textInputAction: TextInputAction.done,
            errorText: _credentialError,
            onChanged: (_) {
              if (_credentialError != null) {
                setState(() {
                  _credentialError = null;
                });
              }
              _controller.clearCredentialIssue();
            },
            onSubmitted: (_) => _submitCredentials(),
          ),
          SizedBox(height: spacing.space4),
          EnvoyPrimaryButton(
            label: l10n.signInContinue,
            loading: submitting,
            onPressed: _controller.canSubmitCredentials
                ? _submitCredentials
                : null,
            expand: true,
          ),
        ],
      ),
    );
  }

  Widget _buildAccountAccessNavigation(
    BuildContext context,
    SignInLocalizations l10n,
  ) {
    final bool blocked = _controller.submitting;
    final bool offline = _controller.isOffline;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        EnvoySecondaryButton(
          label: l10n.signInCreateAccount,
          icon: LucideIcons.userPlus,
          onPressed: blocked ? null : () => _navigate(AppRoutes.signUp),
          expand: true,
        ),
        SizedBox(height: context.spacing.space2),
        EnvoyTextButton(
          label: l10n.signInRecoverAccess,
          icon: LucideIcons.keyRound,
          onPressed: blocked || offline
              ? null
              : () => _navigate(AppRoutes.recoverAccess),
          expand: true,
        ),
      ],
    );
  }

  Widget _buildMfaChallenge(
    BuildContext context,
    SignInLocalizations l10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    final bool submitting = _controller.submitting;
    final SignInIssue? issue = _controller.mfaIssue;
    final bool incomplete =
        issue?.kind == SignInIssueKind.incompleteVerificationCode;
    final String email = _controller.mfaEmail ?? '';
    return EnvoyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (submitting) ...<Widget>[
            _SignInProgressRow(label: l10n.signInMfaChecking),
            SizedBox(height: spacing.space4),
          ],
          Text(
            l10n.signInMfaTitle,
            style: typography.heading.copyWith(color: colors.textPrimary),
          ),
          if (email.isNotEmpty) ...<Widget>[
            SizedBox(height: spacing.space2),
            Text(
              l10n.signInMfaMessage(email),
              style: typography.body.copyWith(color: colors.textSecondary),
            ),
          ],
          if (issue != null && !incomplete) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              title: l10n.signInMfaErrorTitle,
              message: _issueMessage(
                l10n,
                issue,
                fallback: l10n.signInErrorGeneric,
              ),
              tone: EnvoyStatusTone.danger,
              actionLabel: l10n.signInRetry,
              onAction: _controller.canVerifyMfa ? _verifyMfa : null,
            ),
          ],
          SizedBox(height: spacing.space4),
          EnvoyVerificationCodeField(
            label: l10n.signInMfaCodeLabel,
            helper: l10n.signInMfaCodeHelper,
            controller: _mfaCodeController,
            focusNode: _mfaCodeFocusNode,
            enabled: !submitting,
            errorText: incomplete ? l10n.signInMfaCodeIncomplete : null,
            onChanged: (_) => _controller.clearMfaIssue(),
            onSubmitted: (_) => _verifyMfa(),
          ),
          SizedBox(height: spacing.space4),
          EnvoyPrimaryButton(
            label: l10n.signInMfaVerify,
            loading: submitting,
            onPressed: _controller.canVerifyMfa ? _verifyMfa : null,
            expand: true,
          ),
        ],
      ),
    );
  }

  Widget _buildLegalReacceptance(
    BuildContext context,
    SignInLocalizations l10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    final List<LegalDocument> documents =
        _controller.pendingLegalDocuments;
    final bool submitting = _controller.submitting;
    final SignInIssue? issue = _controller.legalIssue;
    final LegalDocument? accepting = _controller.legalAcceptingDocument;
    return EnvoyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (submitting) ...<Widget>[
            _SignInProgressRow(label: l10n.signInLegalSaving),
            SizedBox(height: spacing.space4),
          ],
          Text(
            l10n.signInLegalTitle(documents.length),
            style: typography.heading.copyWith(color: colors.textPrimary),
          ),
          SizedBox(height: spacing.space2),
          Text(
            l10n.signInLegalMessage(documents.length),
            style: typography.body.copyWith(color: colors.textSecondary),
          ),
          if (issue != null) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              title: l10n.signInLegalErrorTitle,
              message: _issueMessage(
                l10n,
                issue,
                fallback: l10n.signInLegalErrorFailed,
              ),
              tone: EnvoyStatusTone.danger,
              actionLabel: l10n.signInRetry,
              onAction: _controller.canAcceptLegal
                  ? _controller.retryLegalAcceptance
                  : null,
            ),
          ],
          SizedBox(height: spacing.space4),
          for (var index = 0; index < documents.length; index++) ...<Widget>[
            if (index > 0) ...<Widget>[
              SizedBox(height: spacing.space3),
              Divider(height: context.sizing.focusRingWidth),
              SizedBox(height: spacing.space3),
            ],
            _buildLegalDocumentRow(
              context,
              l10n,
              documents[index],
              submitting: submitting,
              accepting: accepting,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLegalDocumentRow(
    BuildContext context,
    SignInLocalizations l10n,
    LegalDocument document, {
    required bool submitting,
    required LegalDocument? accepting,
  }) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    final bool acceptingThis = accepting?.id == document.id;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          document.title,
          style: typography.body.copyWith(
            color: colors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        SizedBox(height: spacing.space1),
        Text(
          l10n.signInLegalDocumentVersion(document.version),
          style: typography.caption.copyWith(color: colors.textSecondary),
        ),
        SizedBox(height: spacing.space2),
        Wrap(
          spacing: spacing.space2,
          runSpacing: spacing.space2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            EnvoyTextButton(
              label: l10n.signInLegalView,
              icon: LucideIcons.fileText,
              onPressed: submitting
                  ? null
                  : () => _openLegalDocument(document),
            ),
            EnvoySecondaryButton(
              label: l10n.signInLegalAccept,
              loading: acceptingThis && submitting,
              onPressed: _controller.canAcceptLegal
                  ? () => _controller.acceptLegalDocument(document)
                  : null,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildReactivationNotice(
    BuildContext context,
    SignInLocalizations l10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    final bool submitting = _controller.submitting;
    final SignInIssue? issue = _controller.reactivationIssue;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (submitting) ...<Widget>[
          _SignInProgressRow(label: l10n.signInReactivationSubmitting),
          SizedBox(height: spacing.space4),
        ],
        EnvoyNoticeBanner(
          title: l10n.signInReactivationTitle,
          message: l10n.signInReactivationMessage,
          tone: EnvoyStatusTone.warning,
          icon: LucideIcons.lockKeyhole,
        ),
        if (issue != null) ...<Widget>[
          SizedBox(height: spacing.space3),
          EnvoyNoticeBanner(
            title: l10n.signInReactivationErrorTitle,
            message: _issueMessage(
              l10n,
              issue,
              fallback: l10n.signInReactivationErrorFailed,
            ),
            tone: EnvoyStatusTone.danger,
            actionLabel: l10n.signInRetry,
            onAction: _controller.canReactivate
                ? _controller.reactivateAccount
                : null,
          ),
        ],
        SizedBox(height: spacing.space4),
        EnvoyPrimaryButton(
          label: l10n.signInReactivationAction,
          loading: submitting,
          onPressed: _controller.canReactivate
              ? _controller.reactivateAccount
              : null,
          expand: true,
        ),
      ],
    );
  }

  Widget _buildProvisioningStatus(
    BuildContext context,
    SignInLocalizations l10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    final bool ready = _controller.stage == SignInStage.authenticated;
    final bool submitting = _controller.submitting;
    final SignInIssue? issue = _controller.provisioningIssue;
    final String message = ready
        ? l10n.signInProvisioningReadyMessage
        : issue != null
        ? l10n.signInProvisioningErrorMessage
        : l10n.signInProvisioningPendingMessage;
    return EnvoyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (submitting && !ready) ...<Widget>[
            _SignInProgressRow(label: l10n.signInProvisioningWorking),
            SizedBox(height: spacing.space4),
          ],
          Text(
            l10n.signInProvisioningTitle,
            style: typography.heading.copyWith(color: colors.textPrimary),
          ),
          SizedBox(height: spacing.space2),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: EnvoyStatusPill(
              label: ready
                  ? l10n.signInProvisioningStatusReady
                  : l10n.signInProvisioningStatusPending,
              tone: ready ? EnvoyStatusTone.success : EnvoyStatusTone.info,
            ),
          ),
          SizedBox(height: spacing.space2),
          Text(
            message,
            style: typography.body.copyWith(color: colors.textSecondary),
          ),
          if (!ready && issue != null) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              title: l10n.signInProvisioningErrorTitle,
              message: _issueMessage(
                l10n,
                issue,
                fallback: l10n.signInProvisioningErrorMessage,
              ),
              tone: EnvoyStatusTone.danger,
            ),
            SizedBox(height: spacing.space4),
            EnvoyPrimaryButton(
              label: l10n.signInRetry,
              icon: LucideIcons.refreshCw,
              loading: submitting,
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
}

class _SignInProgressRow extends StatelessWidget {
  const _SignInProgressRow({required this.label});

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
