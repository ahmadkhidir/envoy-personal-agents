/// Screen 17 `/recover-access` (`docs/Envoy/screens/17-recover-access.md`;
/// `FEAT-014`; `C-005`; `docs/Envoy/user-flow/07-recover-account-access.md`
/// Flow 7).
///
/// The recovery form owns the screen under the Recover access route
/// illustration. It composes the shared theme, controls, notice banners,
/// route illustration, and feedback presentation; the flow state lives in
/// [RecoverAccessController].
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_routes.dart';
import '../../../core/providers.dart';
import '../../../theme/theme.dart';
import '../../../widgets/widgets.dart';
import 'l10n/recover_access_l10n.dart';
import 'recover_access_controller.dart';

/// Route builder for `AppRoutes.recoverAccess` (`/recover-access`).
Widget recoverAccessRoute(
  BuildContext context,
  Map<String, String> parameters,
) {
  return const RecoverAccessScreen();
}

/// Screen 17 Recover Access.
class RecoverAccessScreen extends ConsumerStatefulWidget {
  const RecoverAccessScreen({super.key, this.controller, this.onNavigate});

  /// Optional injected controller for deterministic widget tests. When null,
  /// the screen builds one from the app providers and owns its lifecycle.
  final RecoverAccessController? controller;

  /// Navigation callback for declared routes. Defaults to `go_router` when
  /// present.
  final ValueChanged<String>? onNavigate;

  @override
  ConsumerState<RecoverAccessScreen> createState() =>
      _RecoverAccessScreenState();
}

class _RecoverAccessScreenState extends ConsumerState<RecoverAccessScreen> {
  late final TextEditingController _emailController;
  late final FocusNode _emailFocusNode;
  late final RecoverAccessController _controller;
  late final bool _ownsController;
  bool _completionHandled = false;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController();
    _emailFocusNode = FocusNode();
    final RecoverAccessController? injected = widget.controller;
    if (injected != null) {
      _controller = injected;
      _ownsController = false;
    } else {
      _controller = RecoverAccessController(
        authGateway: ref.read(authGatewayProvider),
        coreClient: ref.read(coreServiceClientProvider),
        connectivityMonitor: ref.read(connectivityMonitorProvider),
      );
      _ownsController = true;
    }
    _controller.addListener(_onControllerChanged);
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      if (mounted) {
        _maybeHandleCompletion();
      }
    });
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    if (_ownsController) {
      _controller.dispose();
    }
    _emailController.dispose();
    _emailFocusNode.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) {
      return;
    }
    setState(() {});
    _maybeHandleCompletion();
  }

  /// Shows completion feedback and returns to Sign In once C-005 succeeds.
  void _maybeHandleCompletion() {
    if (_completionHandled ||
        _controller.stage != RecoverAccessStage.completed) {
      return;
    }
    _completionHandled = true;
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      if (!mounted) {
        return;
      }
      EnvoyFeedback.show(
        context,
        message: context.recoverAccessL10n.recoverAccessCompletedFeedback,
        tone: EnvoyStatusTone.success,
      );
      _navigate(AppRoutes.signIn);
    });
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
    if (!_controller.canSend) {
      return;
    }
    unawaited(_controller.sendRecoveryEmail(_emailController.text));
    if (_controller.emailIssue != null) {
      _emailFocusNode.requestFocus();
    }
  }

  void _resend() {
    if (!_controller.canResend) {
      return;
    }
    unawaited(_controller.resendRecoveryEmail());
  }

  void _completeRecovery() {
    if (!_controller.canCompleteRecovery) {
      return;
    }
    unawaited(_controller.completeRecovery());
  }

  String _emailErrorText(
    RecoverAccessLocalizations l10n,
    RecoverAccessTextIssue? issue,
  ) {
    return switch (issue) {
      RecoverAccessTextIssue.required => l10n.recoverAccessEmailRequired,
      RecoverAccessTextIssue.invalid => l10n.recoverAccessEmailInvalid,
      null => '',
    };
  }

  String _progressLabel(RecoverAccessLocalizations l10n) {
    if (_controller.completing) {
      return l10n.recoverAccessCompleting;
    }
    if (_controller.resending) {
      return l10n.recoverAccessResending;
    }
    return l10n.recoverAccessSending;
  }

  int _positiveSeconds(int? seconds) {
    if (seconds == null || seconds < 1) {
      return 1;
    }
    return seconds;
  }

  String _sendIssueMessage(
    RecoverAccessLocalizations l10n,
    RecoverAccessIssue issue,
  ) {
    return switch (issue.kind) {
      RecoverAccessIssueKind.network => l10n.recoverAccessErrorNetwork,
      RecoverAccessIssueKind.serviceUnavailable =>
        l10n.recoverAccessErrorService,
      RecoverAccessIssueKind.unexpectedResponse =>
        l10n.recoverAccessErrorUnexpected,
      RecoverAccessIssueKind.throttled => l10n.recoverAccessThrottledMessage(
        _positiveSeconds(issue.retryAfterSeconds),
      ),
      RecoverAccessIssueKind.identityUnavailable =>
        l10n.recoverAccessErrorGeneric,
      RecoverAccessIssueKind.completionFailed => l10n.recoverAccessErrorGeneric,
      RecoverAccessIssueKind.generic => l10n.recoverAccessErrorGeneric,
    };
  }

  String _resendIssueMessage(
    RecoverAccessLocalizations l10n,
    RecoverAccessIssue issue,
  ) {
    return switch (issue.kind) {
      RecoverAccessIssueKind.network => l10n.recoverAccessResendErrorNetwork,
      RecoverAccessIssueKind.serviceUnavailable =>
        l10n.recoverAccessResendErrorService,
      RecoverAccessIssueKind.unexpectedResponse =>
        l10n.recoverAccessResendErrorUnexpected,
      RecoverAccessIssueKind.throttled => l10n.recoverAccessThrottledMessage(
        _positiveSeconds(issue.retryAfterSeconds),
      ),
      RecoverAccessIssueKind.identityUnavailable =>
        l10n.recoverAccessResendErrorGeneric,
      RecoverAccessIssueKind.completionFailed =>
        l10n.recoverAccessResendErrorGeneric,
      RecoverAccessIssueKind.generic => l10n.recoverAccessResendErrorGeneric,
    };
  }

  String _completionIssueMessage(
    RecoverAccessLocalizations l10n,
    RecoverAccessIssue issue,
  ) {
    final int remaining = _controller.completionCooldownRemainingSeconds;
    return switch (issue.kind) {
      RecoverAccessIssueKind.network => l10n.recoverAccessErrorNetwork,
      RecoverAccessIssueKind.serviceUnavailable =>
        l10n.recoverAccessCompletionErrorService,
      RecoverAccessIssueKind.unexpectedResponse =>
        l10n.recoverAccessCompletionErrorUnexpected,
      RecoverAccessIssueKind.identityUnavailable =>
        l10n.recoverAccessCompletionErrorIdentity,
      RecoverAccessIssueKind.throttled => l10n.recoverAccessThrottledMessage(
        _positiveSeconds(remaining > 0 ? remaining : issue.retryAfterSeconds),
      ),
      RecoverAccessIssueKind.completionFailed =>
        l10n.recoverAccessCompletionErrorGeneric,
      RecoverAccessIssueKind.generic =>
        l10n.recoverAccessCompletionErrorGeneric,
    };
  }

  @override
  Widget build(BuildContext context) {
    final RecoverAccessLocalizations l10n = context.recoverAccessL10n;
    final EnvoySpacing spacing = context.spacing;

    return EnvoyScreenScaffold(
      title: l10n.recoverAccessTitle,
      showBackButton: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (_controller.isOffline) ...<Widget>[
            EnvoyNoticeBanner(
              title: l10n.recoverAccessOfflineTitle,
              message: l10n.recoverAccessOfflineMessage,
              tone: EnvoyStatusTone.warning,
              icon: LucideIcons.wifiOff,
            ),
            SizedBox(height: spacing.space2),
            EnvoyBlockedActionReason(
              reason: l10n.recoverAccessOfflineBlockedReason,
            ),
            SizedBox(height: spacing.space4),
          ],
          Center(
            child: EnvoyRouteIllustration(
              asset: EnvoyRouteAsset.recoverAccessRoute,
              maxWidth: spacing.space8 * 4,
            ),
          ),
          SizedBox(height: spacing.space4),
          _buildRecoveryCard(context, l10n),
          SizedBox(height: spacing.space5),
          _buildSignInNavigation(context, l10n),
        ],
      ),
    );
  }

  Widget _buildRecoveryCard(
    BuildContext context,
    RecoverAccessLocalizations l10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    return EnvoyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (_controller.submitting) ...<Widget>[
            _RecoverAccessProgressRow(label: _progressLabel(l10n)),
            SizedBox(height: spacing.space4),
          ],
          if (_controller.stage == RecoverAccessStage.form)
            ..._buildFormBody(context, l10n)
          else
            ..._buildSentBody(context, l10n),
        ],
      ),
    );
  }

  List<Widget> _buildFormBody(
    BuildContext context,
    RecoverAccessLocalizations l10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    final RecoverAccessIssue? sendIssue = _controller.sendIssue;
    final String emailError = _emailErrorText(l10n, _controller.emailIssue);

    return <Widget>[
      Text(
        l10n.recoverAccessHeading,
        style: typography.heading.copyWith(color: colors.textPrimary),
      ),
      SizedBox(height: spacing.space1),
      Text(
        l10n.recoverAccessIntro,
        style: typography.body.copyWith(color: colors.textSecondary),
      ),
      if (_controller.isSendThrottled) ...<Widget>[
        SizedBox(height: spacing.space4),
        EnvoyNoticeBanner(
          title: l10n.recoverAccessThrottledTitle,
          message: l10n.recoverAccessThrottledMessage(
            _controller.cooldownRemainingSeconds,
          ),
          tone: EnvoyStatusTone.warning,
          icon: LucideIcons.clock,
        ),
      ],
      if (sendIssue != null) ...<Widget>[
        SizedBox(height: spacing.space4),
        EnvoyNoticeBanner(
          title: l10n.recoverAccessSendErrorTitle,
          message: _sendIssueMessage(l10n, sendIssue),
          tone: EnvoyStatusTone.danger,
          actionLabel: l10n.recoverAccessRetry,
          onAction: _controller.canSend ? _submit : null,
        ),
      ],
      SizedBox(height: spacing.space4),
      EnvoyTextField(
        label: l10n.recoverAccessEmailLabel,
        hint: l10n.recoverAccessEmailHint,
        controller: _emailController,
        focusNode: _emailFocusNode,
        enabled: !_controller.submitting,
        keyboardType: TextInputType.emailAddress,
        textInputAction: TextInputAction.done,
        autofillHints: const <String>[AutofillHints.email],
        autocorrect: false,
        errorText: emailError.isEmpty ? null : emailError,
        onChanged: (_) => _controller.clearFeedback(),
        onSubmitted: (_) => _submit(),
      ),
      SizedBox(height: spacing.space4),
      EnvoyPrimaryButton(
        label: l10n.recoverAccessSendAction,
        icon: LucideIcons.send,
        loading: _controller.sending,
        onPressed: _controller.canSend ? _submit : null,
        expand: true,
      ),
    ];
  }

  List<Widget> _buildSentBody(
    BuildContext context,
    RecoverAccessLocalizations l10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    final RecoverAccessIssue? resendIssue = _controller.resendIssue;
    final RecoverAccessIssue? completionIssue = _controller.completionIssue;
    final bool completionThrottled =
        completionIssue?.kind == RecoverAccessIssueKind.throttled;
    final String submittedEmail = _controller.submittedEmail ?? '';
    final int cooldown = _controller.cooldownRemainingSeconds;

    return <Widget>[
      EnvoyNoticeBanner(
        title: l10n.recoverAccessSentTitle,
        message: l10n.recoverAccessSentMessage(submittedEmail),
        tone: EnvoyStatusTone.info,
        icon: LucideIcons.mailCheck,
      ),
      SizedBox(height: spacing.space3),
      Text(
        l10n.recoverAccessSentGuidance,
        style: typography.body.copyWith(color: colors.textSecondary),
      ),
      if (completionIssue != null) ...<Widget>[
        SizedBox(height: spacing.space4),
        EnvoyNoticeBanner(
          title: completionThrottled
              ? l10n.recoverAccessThrottledTitle
              : l10n.recoverAccessCompletionErrorTitle,
          message: _completionIssueMessage(l10n, completionIssue),
          tone: completionThrottled
              ? EnvoyStatusTone.warning
              : EnvoyStatusTone.danger,
          icon: completionThrottled ? LucideIcons.clock : null,
          actionLabel: l10n.recoverAccessRetry,
          onAction: _controller.canCompleteRecovery ? _completeRecovery : null,
        ),
      ],
      SizedBox(height: spacing.space4),
      EnvoyPrimaryButton(
        label: l10n.recoverAccessCompleteAction,
        icon: LucideIcons.circleCheck,
        loading: _controller.completing,
        onPressed: _controller.canCompleteRecovery ? _completeRecovery : null,
        expand: true,
      ),
      if (resendIssue != null) ...<Widget>[
        SizedBox(height: spacing.space3),
        EnvoyNoticeBanner(
          title: l10n.recoverAccessResendErrorTitle,
          message: _resendIssueMessage(l10n, resendIssue),
          tone: EnvoyStatusTone.danger,
          actionLabel: l10n.recoverAccessRetry,
          onAction: _controller.canResend ? _resend : null,
        ),
      ],
      SizedBox(height: spacing.space3),
      EnvoySecondaryButton(
        label: l10n.recoverAccessResendAction,
        icon: LucideIcons.send,
        loading: _controller.resending,
        onPressed: _controller.canResend ? _resend : null,
        expand: true,
      ),
      if (cooldown > 0) ...<Widget>[
        SizedBox(height: spacing.space2),
        _RecoverAccessCooldownRow(
          label: l10n.recoverAccessResendCooldown(cooldown),
        ),
      ],
    ];
  }

  Widget _buildSignInNavigation(
    BuildContext context,
    RecoverAccessLocalizations l10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          l10n.recoverAccessSignInNote,
          textAlign: TextAlign.center,
          style: typography.caption.copyWith(color: colors.textSecondary),
        ),
        SizedBox(height: spacing.space1),
        EnvoyTextButton(
          label: l10n.recoverAccessBackToSignIn,
          icon: LucideIcons.logIn,
          onPressed: _controller.submitting
              ? null
              : () => _navigate(AppRoutes.signIn),
          expand: true,
        ),
      ],
    );
  }
}

class _RecoverAccessProgressRow extends StatelessWidget {
  const _RecoverAccessProgressRow({required this.label});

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

class _RecoverAccessCooldownRow extends StatelessWidget {
  const _RecoverAccessCooldownRow({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    return Semantics(
      container: true,
      liveRegion: true,
      label: label,
      child: ExcludeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(
              LucideIcons.clock,
              size: context.sizing.iconSm,
              color: colors.textSecondary,
            ),
            SizedBox(width: context.spacing.space2),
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
