import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_routes.dart';
import '../../../app/app_navigation.dart';
import '../../../theme/theme.dart';
import '../../../widgets/notice_banner.dart';
import '../../../widgets/route_illustration.dart';
import 'recover_access_controller.dart';

/// Receives the optional feedback Sign In shows after Recover Access closes.
typedef RecoveryReturnCallback = void Function(String? feedback);

/// Formats a cooldown or lockout wait for the recovery feedback banner.
String formatRecoveryWait(int seconds) {
  final int safeSeconds = seconds < 0 ? 0 : seconds;
  if (safeSeconds < 60) {
    return '$safeSeconds sec';
  }
  final int minutes = safeSeconds ~/ 60;
  final int remainder = safeSeconds % 60;
  if (remainder == 0) {
    return '$minutes min';
  }
  return '$minutes min $remainder sec';
}

/// Screen 17: Recover Access (`/recover-access`;
/// `docs/Envoy/screens/17-recover-access.md`).
///
/// The recovery form card owns the first view: the declared Recover access
/// route illustration sits above the email field, the primary Send recovery
/// email action, and the inline feedback states. A short note below points
/// back to Sign In. Recovery requests stay non-enumerating, every recovery
/// state is composed, and completion after an Authentication Service reset
/// revokes existing Core sessions and devices through `C-005` before returning
/// to Sign In with feedback (`FEAT-014`, Flow 7).
class RecoverAccessScreen extends ConsumerStatefulWidget {
  const RecoverAccessScreen({
    super.key,
    this.onReturnToSignIn,
  });

  /// Navigation boundary back to Sign In. When omitted, the screen pops with
  /// feedback or replaces the stack with the declared Sign In route.
  final RecoveryReturnCallback? onReturnToSignIn;

  @override
  ConsumerState<RecoverAccessScreen> createState() =>
      _RecoverAccessScreenState();
}

class _RecoverAccessScreenState extends ConsumerState<RecoverAccessScreen>
    with WidgetsBindingObserver {
  Object? _lastController;

  RecoverAccessController get _controller =>
      ref.read(recoverAccessControllerProvider.notifier);
  late final TextEditingController _emailField;
  bool _returnScheduled = false;

  @override
  void initState() {
    super.initState();
    _emailField = TextEditingController(text: _controller.email);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _handleCompletion());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_controller.checkRecoveryCompletion());
    }
  }

  void _syncEmailField() {
    final String email = _controller.email;
    if (_emailField.text != email) {
      _emailField.value = TextEditingValue(
        text: email,
        selection: TextSelection.collapsed(offset: email.length),
      );
    }
  }

  void _onControllerChanged() {
    _syncEmailField();
    _handleCompletion();
  }

  void _handleCompletion() {
    if (!mounted) {
      return;
    }
    final String? feedback = _controller.takeCompletionFeedback();
    if (feedback == null || _returnScheduled) {
      return;
    }
    _returnScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _returnScheduled = false;
      if (!mounted) {
        return;
      }
      _returnToSignIn(feedback: feedback);
    });
  }

  void _returnToSignIn({String? feedback}) {
    final RecoveryReturnCallback? callback = widget.onReturnToSignIn;
    if (callback != null) {
      callback(feedback);
      return;
    }
    if (Navigator.of(context).canPop()) {
      appPop(context, feedback);
      return;
    }
    appGo(context, AppRoutes.signIn, extra: feedback);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _emailField.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(recoverAccessControllerProvider);
    ref.listen<int>(
      recoverAccessControllerProvider,
      (int? previous, int next) => _onControllerChanged(),
    );
    final recoverAccessController = ref.read(
      recoverAccessControllerProvider.notifier,
    );
    if (!identical(recoverAccessController, _lastController)) {
      _lastController = recoverAccessController;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        _syncEmailField();
        _returnScheduled = false;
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
            final bool compact =
                constraints.maxHeight < sizing.controlPrimary * 14 ||
                constraints.maxWidth < sizing.controlPrimary * 7;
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
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          _RecoveryFormCard(
                            controller: _controller,
                            emailField: _emailField,
                            compact: compact,
                          ),
                          SizedBox(
                            height: compact ? spacing.space4 : spacing.space5,
                          ),
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: spacing.space2,
                            runSpacing: spacing.space1,
                            children: <Widget>[
                              Text(
                                'Remembered your password?',
                                style: typography.body.copyWith(
                                  color: colors.textSecondary,
                                ),
                              ),
                              _LinkActionButton(
                                key: const ValueKey<String>(
                                  'recover-access-back',
                                ),
                                label: 'Back to sign in',
                                onPressed: _returnToSignIn,
                              ),
                            ],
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
}

class _RecoveryFormCard extends StatelessWidget {
  const _RecoveryFormCard({
    required this.controller,
    required this.emailField,
    required this.compact,
  });

  final RecoverAccessController controller;
  final TextEditingController emailField;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final elevation = context.elevation;
    final typography = context.typography;

    return Container(
      padding: EdgeInsets.all(compact ? spacing.space4 : spacing.space5),
      decoration: elevation.shadow1.decoration(
        color: colors.surface,
        borderRadius: radii.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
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
                  illustration: RouteIllustration.recoverAccessRoute,
                ),
              ),
            ),
          ),
          SizedBox(height: spacing.space4),
          Semantics(
            header: true,
            child: Text(
              'Recover access',
              style: typography.display.copyWith(color: colors.textPrimary),
            ),
          ),
          SizedBox(height: spacing.space2),
          Text(
            controller.isSent
                ? 'Follow the steps below to get back into your account.'
                : 'Forgot your password? Enter the email for your Envoy '
                      "account and we'll send a recovery link.",
            style: typography.bodyLarge.copyWith(color: colors.textSecondary),
          ),
          if (controller.isOffline) ...<Widget>[
            SizedBox(height: spacing.space4),
            const EnvoyNoticeBanner(
              title: "You're offline",
              message:
                  'Reconnect to request or resend a recovery email. You can '
                  'still go back to Sign In.',
              tone: EnvoyNoticeTone.warning,
              icon: LucideIcons.cloudOff,
            ),
          ],
          if (controller.isLoading) ...<Widget>[
            SizedBox(height: spacing.space4),
            _InlineProgress(
              label: controller.isCompleting
                  ? 'Restoring your access…'
                  : controller.isResending
                  ? 'Resending recovery email…'
                  : 'Sending recovery email…',
            ),
          ],
          if (controller.isLimited) ...<Widget>[
            SizedBox(height: spacing.space4),
            _LimitNotice(controller: controller),
          ],
          if (controller.errorMessage != null) ...<Widget>[
            SizedBox(height: spacing.space4),
            _ErrorNotice(controller: controller),
          ],
          if (controller.isSent) ...<Widget>[
            SizedBox(height: spacing.space4),
            EnvoyNoticeBanner(
              title: 'Check your email',
              message: controller.sentConfirmationMessage,
              tone: EnvoyNoticeTone.info,
              icon: LucideIcons.send,
            ),
          ],
          if (controller.resendConfirmed) ...<Widget>[
            SizedBox(height: spacing.space4),
            const EnvoyNoticeBanner(
              title: 'New recovery email sent',
              message:
                  'Use the newest message. The earlier reset link no longer '
                  'works.',
              tone: EnvoyNoticeTone.info,
              icon: LucideIcons.mailCheck,
            ),
          ],
          SizedBox(height: spacing.space4),
          TextField(
            key: const ValueKey<String>('recover-access-email'),
            controller: emailField,
            enabled: !controller.isBusy,
            readOnly: controller.isSent,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            textCapitalization: TextCapitalization.none,
            autocorrect: false,
            autofillHints: const <String>[AutofillHints.email],
            style: typography.body.copyWith(color: colors.textPrimary),
            cursorColor: colors.lagoon700,
            onChanged: controller.updateEmail,
            onSubmitted: (_) {
              if (!controller.isSent && controller.canSend) {
                unawaited(controller.sendRecoveryEmail());
              }
            },
            decoration: _recoveryInputDecoration(
              context,
              label: 'Recovery email',
              hint: 'you@example.com',
              errorText: controller.emailError,
            ),
          ),
          if (controller.isSent) ...<Widget>[
            SizedBox(height: spacing.space2),
            Text(
              _resendCaption(controller),
              style: typography.caption.copyWith(color: colors.textSecondary),
            ),
          ],
          SizedBox(height: spacing.space5),
          if (!controller.isSent)
            Align(
              alignment: Alignment.centerLeft,
              child: _PrimaryActionButton(
                key: const ValueKey<String>('recover-access-send'),
                label: 'Send recovery email',
                busyLabel: 'Sending…',
                isBusy: controller.isSending,
                onPressed: controller.canSend
                    ? () => unawaited(controller.sendRecoveryEmail())
                    : null,
              ),
            )
          else
            Align(
              alignment: Alignment.centerLeft,
              child: _SecondaryActionButton(
                key: const ValueKey<String>('recover-access-resend'),
                label: 'Resend recovery email',
                busyLabel: 'Resending…',
                isBusy: controller.isResending,
                onPressed: controller.canResend
                    ? () => unawaited(controller.resendRecoveryEmail())
                    : null,
              ),
            ),
        ],
      ),
    );
  }

  static String _resendCaption(RecoverAccessController controller) {
    if (controller.isOffline) {
      return 'Reconnect to resend the recovery email.';
    }
    if (controller.isEmailLimited) {
      return 'Resend is unavailable until the wait ends.';
    }
    final int remaining = controller.resendCooldownRemainingSeconds;
    if (remaining > 0) {
      return 'You can resend in ${formatRecoveryWait(remaining)}.';
    }
    return 'You can send a new recovery email now.';
  }
}

class _LimitNotice extends StatelessWidget {
  const _LimitNotice({required this.controller});

  final RecoverAccessController controller;

  @override
  Widget build(BuildContext context) {
    final bool locked = controller.isLocked;
    final String wait = formatRecoveryWait(controller.limitRemainingSeconds);
    return EnvoyNoticeBanner(
      title: locked
          ? 'Recovery is temporarily locked'
          : 'Please wait before trying again',
      message: locked
          ? 'Too many attempts. You can try again in $wait.'
          : 'Too many recovery requests. You can try again in $wait.',
      tone: EnvoyNoticeTone.warning,
      icon: locked ? LucideIcons.lockKeyhole : LucideIcons.hourglass,
      liveRegion: false,
    );
  }
}

class _ErrorNotice extends StatelessWidget {
  const _ErrorNotice({required this.controller});

  final RecoverAccessController controller;

  @override
  Widget build(BuildContext context) {
    final RecoveryErrorKind? kind = controller.errorKind;
    final String title;
    switch (kind) {
      case RecoveryErrorKind.resend:
        title = "Recovery email couldn't be resent";
      case RecoveryErrorKind.complete:
        title = "We couldn't finish restoring access";
      case RecoveryErrorKind.send:
      case null:
        title = "Recovery email couldn't be sent";
    }
    final bool retryable = controller.canRetry;
    return EnvoyNoticeBanner(
      title: title,
      message: controller.errorMessage ?? '',
      details: kind == RecoveryErrorKind.resend
          ? const <String>[
              "The earlier reset link won't work. Try again to get a new one.",
            ]
          : const <String>[],
      tone: EnvoyNoticeTone.danger,
      icon: LucideIcons.circleAlert,
      actionLabel: retryable ? 'Try again' : null,
      actionEnabled: retryable,
      onAction: retryable ? () => unawaited(controller.retry()) : null,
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
    super.key,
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
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: colors.lagoon700,
        disabledForegroundColor: colors.neutral500,
        side: BorderSide(color: enabled ? colors.lagoon700 : colors.neutral300),
        minimumSize: Size(sizing.controlTouchMin, sizing.controlPrimary),
        padding: EdgeInsets.symmetric(horizontal: spacing.space5),
        textStyle: typography.label,
        shape: RoundedRectangleBorder(borderRadius: radii.md),
      ),
      child: isBusy
          ? _BusyLabel(
              label: busyLabel,
              color: enabled ? colors.lagoon700 : colors.neutral500,
            )
          : Text(label),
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
  final VoidCallback onPressed;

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
        minimumSize: Size(sizing.controlTouchMin, sizing.controlTouchMin),
        padding: EdgeInsets.symmetric(horizontal: spacing.space3),
        textStyle: typography.label,
        shape: RoundedRectangleBorder(borderRadius: radii.md),
      ),
      child: Text(label),
    );
  }
}

InputDecoration _recoveryInputDecoration(
  BuildContext context, {
  required String label,
  required String hint,
  String? errorText,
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
