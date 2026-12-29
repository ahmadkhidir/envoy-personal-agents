import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/app_routes.dart';
import '../../../core/contracts/contracts.dart';
import '../../../theme/theme.dart';
import '../../../widgets/notice_banner.dart';
import '../../../widgets/route_illustration.dart';
import 'onboarding_controller.dart';

/// Screen 11: Onboarding (`/onboarding`; `docs/Envoy/screens/11-onboarding.md`).
///
/// The setup checklist owns the first view and is the visual focus. The
/// personal agent welcome card and disclosure notice lead into it, and settings
/// detail screens remain separate destinations. Navigation is injected through
/// callbacks; when omitted, controls open the declared route targets from
/// `docs/Envoy/screens.md` so future-phase screens wire in without placeholders.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.controller,
    this.onStartSetup,
    this.onOpenStep,
    this.onCompleted,
  });

  final OnboardingController controller;

  /// Called when the owner chooses Start setup or an empty-state start action.
  final VoidCallback? onStartSetup;

  /// Called when the owner opens one checklist step.
  final ValueChanged<OnboardingStepKey>? onOpenStep;

  /// Called after onboarding completion is recorded; defaults to replacing the
  /// stack with Owner Sessions.
  final ValueChanged<OnboardingCompletion>? onCompleted;

  static const String route = AppRoutes.onboarding;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  bool _completionHandled = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
    unawaited(widget.controller.initialize());
    WidgetsBinding.instance.addPostFrameCallback((_) => _handleCompletion());
  }

  @override
  void didUpdateWidget(OnboardingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _completionHandled = false;
      unawaited(widget.controller.initialize());
      WidgetsBinding.instance.addPostFrameCallback((_) => _handleCompletion());
    }
  }

  void _onControllerChanged() {
    _handleCompletion();
  }

  void _handleCompletion() {
    if (!mounted || _completionHandled) {
      return;
    }
    final OnboardingCompletion? completion = widget.controller.completion;
    if (completion == null) {
      return;
    }
    _completionHandled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _showFeedback('Onboarding complete. Opening Owner Sessions…');
      final ValueChanged<OnboardingCompletion>? callback = widget.onCompleted;
      if (callback != null) {
        callback(completion);
        return;
      }
      unawaited(
        Navigator.of(context)
            .pushNamedAndRemoveUntil(completion.nextRoute, (Route<dynamic> _) {
              return false;
            }),
      );
    });
  }

  void _handleStartSetup() {
    final OnboardingController controller = widget.controller;
    if (!mounted || !controller.canStartSetup) {
      return;
    }
    _showFeedback('Opening Agent Controls…');
    final VoidCallback? callback = widget.onStartSetup;
    if (callback != null) {
      callback();
      return;
    }
    unawaited(Navigator.of(context).pushNamed(controller.startSetupRoute));
  }

  void _handleOpenStep(OnboardingStepKey step) {
    final OnboardingController controller = widget.controller;
    if (!mounted || !controller.canOpenSetupStep) {
      return;
    }
    _showFeedback('Opening ${onboardingStepTitles[step]}…');
    final ValueChanged<OnboardingStepKey>? callback = widget.onOpenStep;
    if (callback != null) {
      callback(step);
      return;
    }
    unawaited(
      Navigator.of(context).pushNamed(controller.destinationForStep(step)),
    );
  }

  void _handleComplete() {
    if (!mounted) {
      return;
    }
    unawaited(widget.controller.completeOnboarding());
  }

  void _showFeedback(String message) {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(_onboardingSnackBar(context, message));
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;

    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        bottom: false,
        child: AnimatedBuilder(
          animation: widget.controller,
          builder: (BuildContext context, Widget? _) {
            final OnboardingController controller = widget.controller;
            final bool showWelcomeStart = !controller.isEmptyChecklist;
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                spacing.space5,
                spacing.space4,
                spacing.space5,
                spacing.space6,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: sizing.controlPrimary * 10,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (controller.isOffline) ...<Widget>[
                        const _OfflineNotice(),
                        SizedBox(height: spacing.space4),
                      ],
                      _WelcomeCard(
                        controller: controller,
                        showStartSetup: showWelcomeStart,
                        onStartSetup: _handleStartSetup,
                      ),
                      SizedBox(height: spacing.space2),
                      const _DisclosureNotice(),
                      SizedBox(height: spacing.space3),
                      _SetupChecklistCard(
                        controller: controller,
                        onRetryChecklist: () =>
                            unawaited(controller.loadChecklist()),
                        onRetryStep: (OnboardingStepKey step) =>
                            unawaited(controller.retryStep(step)),
                        onStartSetup: _handleStartSetup,
                        onOpenStep: _handleOpenStep,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: AnimatedBuilder(
          animation: widget.controller,
          builder: (BuildContext context, Widget? _) {
            return _SetupBottomBar(
              controller: widget.controller,
              onComplete: _handleComplete,
            );
          },
        ),
      ),
    );
  }
}

SnackBar _onboardingSnackBar(BuildContext context, String message) {
  final colors = context.colors;
  final radii = context.radii;
  final typography = context.typography;
  return SnackBar(
    backgroundColor: colors.neutral900,
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(borderRadius: radii.md),
    content: Text(
      message,
      style: typography.label.copyWith(color: colors.neutral100),
    ),
  );
}

class _OfflineNotice extends StatelessWidget {
  const _OfflineNotice();

  @override
  Widget build(BuildContext context) {
    return const EnvoyNoticeBanner(
      key: ValueKey<String>('onboarding-offline-notice'),
      title: "You're offline",
      message:
          'Your explanation and setup checklist stay readable. Opening setup '
          'steps and Continue to Owner Sessions are paused until you reconnect.',
      tone: EnvoyNoticeTone.warning,
      icon: Icons.cloud_off_outlined,
    );
  }
}

class _WelcomeCard extends StatelessWidget {
  const _WelcomeCard({
    required this.controller,
    required this.showStartSetup,
    required this.onStartSetup,
  });

  final OnboardingController controller;
  final bool showStartSetup;
  final VoidCallback onStartSetup;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final elevation = context.elevation;
    final typography = context.typography;

    return Container(
      padding: EdgeInsets.all(spacing.space4),
      decoration: elevation.shadow1.decoration(
        color: colors.surface,
        borderRadius: radii.lg,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(
                  width: sizing.controlPrimary * 1.5,
                  child: const AspectRatio(
                    aspectRatio: 4 / 3,
                    child: EnvoyRouteIllustration(
                      illustration:
                          RouteIllustration.personalAgentOnboardingRoute,
                    ),
                  ),
                ),
                SizedBox(width: spacing.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Semantics(
                        header: true,
                        child: Text(
                          'Meet your personal agent',
                          style: typography.heading.copyWith(
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                      SizedBox(height: spacing.space1),
                      Text(
                        'Works inside your rules and names itself every time.',
                        style: typography.body.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            _AgentStatus(controller: controller),
            if (showStartSetup) ...<Widget>[
              SizedBox(height: spacing.space2),
              Align(
                alignment: Alignment.centerLeft,
                child: _SecondaryButton(
                  key: const ValueKey<String>('onboarding-start-setup'),
                  label: 'Start setup',
                  onPressed: controller.canStartSetup ? onStartSetup : null,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AgentStatus extends StatelessWidget {
  const _AgentStatus({required this.controller});

  final OnboardingController controller;

  @override
  Widget build(BuildContext context) {
    final Widget? content = _buildContent(context);
    if (content == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: EdgeInsets.only(top: context.spacing.space3),
      child: content,
    );
  }

  Widget? _buildContent(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final typography = context.typography;
    final PersonalAgent? agent = controller.personalAgent;

    if (controller.isProvisioningAgent) {
      return _StatusLine(
        key: const ValueKey<String>('onboarding-agent-provisioning'),
        icon: _BusyIndicator(color: colors.lagoon700),
        message: 'Setting up your personal agent…',
        liveRegion: true,
      );
    }
    if (controller.isLoadingPersonalAgent && agent == null) {
      return _StatusLine(
        key: const ValueKey<String>('onboarding-agent-loading'),
        icon: _BusyIndicator(color: colors.lagoon700),
        message: 'Checking your personal agent…',
        liveRegion: true,
      );
    }
    final String? error = controller.personalAgentError;
    if (error != null) {
      final bool missing = controller.isPersonalAgentMissing;
      return Semantics(
        key: const ValueKey<String>('onboarding-agent-error'),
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    error,
                    style: typography.caption.copyWith(color: colors.danger900),
                  ),
                  if (controller.canRetryPersonalAgent)
                    _SmallTextButton(
                      key: const ValueKey<String>(
                        'onboarding-agent-error-retry',
                      ),
                      label: missing ? 'Retry setup' : 'Try again',
                      onPressed: missing
                          ? () => unawaited(controller.provisionPersonalAgent())
                          : () => unawaited(controller.loadPersonalAgent()),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    if (controller.isPersonalAgentMissing) {
      return Column(
        key: const ValueKey<String>('onboarding-agent-pending'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _StatusLine(
            icon: Icon(
              Icons.pending_outlined,
              size: sizing.iconSm,
              color: colors.warning700,
            ),
            message: 'Your personal agent setup is pending.',
            liveRegion: true,
          ),
          SizedBox(height: spacing.space1),
          Text(
            'Retry setup to finish creating the one personal agent for this '
            'account.',
            style: typography.caption.copyWith(color: colors.textSecondary),
          ),
          if (controller.canRetryPersonalAgent)
            _SmallTextButton(
              key: const ValueKey<String>('onboarding-agent-retry-setup'),
              label: 'Retry setup',
              onPressed: () => unawaited(controller.provisionPersonalAgent()),
            ),
        ],
      );
    }
    if (agent == null) {
      return null;
    }
    switch (agent.status) {
      case PersonalAgentStatus.active:
        return null;
      case PersonalAgentStatus.paused:
        return _StatusLine(
          key: const ValueKey<String>('onboarding-agent-paused'),
          icon: Icon(
            Icons.pause_circle_outline_rounded,
            size: sizing.iconSm,
            color: colors.warning700,
          ),
          message:
              'Your personal agent is paused. New agent work stays off until '
              'it is active again.',
        );
      case PersonalAgentStatus.suspended:
        return _StatusLine(
          key: const ValueKey<String>('onboarding-agent-suspended'),
          icon: Icon(
            Icons.block_rounded,
            size: sizing.iconSm,
            color: colors.danger700,
          ),
          message:
              'Your personal agent is suspended. New agent work stays off '
              'until it is active again.',
        );
    }
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({
    super.key,
    required this.icon,
    required this.message,
    this.liveRegion = false,
  });

  final Widget icon;
  final String message;
  final bool liveRegion;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final typography = context.typography;
    return Semantics(
      liveRegion: liveRegion,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ExcludeSemantics(child: icon),
          SizedBox(width: spacing.space2),
          Expanded(
            child: Text(
              message,
              style: typography.caption.copyWith(color: colors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

class _DisclosureNotice extends StatelessWidget {
  const _DisclosureNotice();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final typography = context.typography;

    return Semantics(
      container: true,
      child: Container(
        key: const ValueKey<String>('onboarding-disclosure-notice'),
        padding: EdgeInsets.symmetric(
          horizontal: spacing.space3,
          vertical: spacing.space2,
        ),
        decoration: BoxDecoration(
          color: colors.surfaceSecondary,
          borderRadius: radii.lg,
          border: Border.all(color: colors.lagoon300),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            ExcludeSemantics(
              child: Icon(
                Icons.verified_user_outlined,
                size: sizing.iconSm,
                color: colors.lagoon700,
              ),
            ),
            SizedBox(width: spacing.space2),
            Expanded(
              child: Text(
                'Every personal agent message names the acting agent with an '
                'AI marker. Contact needs mutual owner consent.',
                style: typography.body.copyWith(color: colors.lagoon900),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SetupChecklistCard extends StatelessWidget {
  const _SetupChecklistCard({
    required this.controller,
    required this.onRetryChecklist,
    required this.onRetryStep,
    required this.onStartSetup,
    required this.onOpenStep,
  });

  final OnboardingController controller;
  final VoidCallback onRetryChecklist;
  final ValueChanged<OnboardingStepKey> onRetryStep;
  final VoidCallback onStartSetup;
  final ValueChanged<OnboardingStepKey> onOpenStep;

  String _subtitle() {
    if (controller.hasChecklistData) {
      if (controller.isLoadingChecklist) {
        return 'Refreshing ${controller.completedStepCount} of '
            '${controller.totalStepCount} completed…';
      }
      if (controller.allStepsComplete) {
        return 'All ${controller.totalStepCount} steps complete';
      }
      return '${controller.completedStepCount} of '
          '${controller.totalStepCount} steps complete';
    }
    if (controller.isOffline) {
      return 'Connect to load your setup checklist.';
    }
    if (controller.isLoadingChecklist) {
      return 'Checking which setup steps are complete.';
    }
    if (controller.checklistError != null) {
      return 'Setup checklist unavailable right now.';
    }
    if (controller.isEmptyChecklist) {
      return 'No setup checklist state is available yet.';
    }
    return 'Preparing your setup checklist.';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final elevation = context.elevation;
    final typography = context.typography;

    return Container(
      key: const ValueKey<String>('onboarding-checklist-card'),
      padding: EdgeInsets.all(spacing.space4),
      decoration: elevation.shadow2.decoration(
        color: colors.surface,
        borderRadius: radii.lg,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                ExcludeSemantics(
                  child: Icon(
                    Icons.fact_check_outlined,
                    size: sizing.iconMd,
                    color: colors.lagoon700,
                  ),
                ),
                SizedBox(width: spacing.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Semantics(
                        header: true,
                        child: Text(
                          'Setup checklist',
                          style: typography.title.copyWith(
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                      SizedBox(height: spacing.space1),
                      Text(
                        _subtitle(),
                        style: typography.caption.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (controller.hasChecklistData) ...<Widget>[
              SizedBox(height: spacing.space3),
              _ChecklistProgress(controller: controller),
            ],
            SizedBox(height: spacing.space3),
            _buildRegion(context),
          ],
        ),
      ),
    );
  }

  Widget _buildRegion(BuildContext context) {
    final spacing = context.spacing;

    if (!controller.hasChecklistData) {
      if (controller.isOffline) {
        return const _ChecklistOffline();
      }
      if (controller.isLoadingChecklist) {
        return const _ChecklistLoading();
      }
      if (controller.checklistError != null) {
        return _ChecklistError(
          message: controller.checklistError!,
          canRetry: controller.canRetryChecklist,
          onRetry: onRetryChecklist,
        );
      }
      if (controller.isEmptyChecklist) {
        return _ChecklistEmpty(
          canStart: controller.canStartSetup,
          onStart: onStartSetup,
        );
      }
      return const _ChecklistLoading();
    }

    final List<Widget> children = <Widget>[];
    if (controller.checklistError != null) {
      children.addAll(<Widget>[
        _ChecklistInlineError(
          message: controller.checklistError!,
          canRetry: controller.canRetryChecklist,
          onRetry: onRetryChecklist,
        ),
        SizedBox(height: spacing.space3),
      ]);
    }
    if (controller.isLoadingChecklist) {
      children.addAll(<Widget>[
        const _ChecklistRefreshing(),
        SizedBox(height: spacing.space3),
      ]);
    }
    if (controller.allStepsComplete) {
      children.addAll(<Widget>[
        const _AllStepsCompleteNotice(),
        SizedBox(height: spacing.space3),
      ]);
    }
    for (var index = 0; index < onboardingStepOrder.length; index++) {
      final OnboardingStepKey step = onboardingStepOrder[index];
      if (controller.isStepUnreadable(step)) {
        children.add(
          _StepErrorRow(
            step: step,
            message: controller.stepError(step)!,
            retrying: controller.isRetryingStep(step),
            canRetry: controller.canRetryStep(step),
            onRetry: () => onRetryStep(step),
          ),
        );
      } else {
        children.add(
          _SetupStepRow(
            step: step,
            complete: controller.isStepComplete(step),
            enabled: controller.canOpenSetupStep,
            onOpen: () => onOpenStep(step),
          ),
        );
      }
      if (index < onboardingStepOrder.length - 1) {
        children.add(SizedBox(height: spacing.space3));
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}

class _ChecklistProgress extends StatelessWidget {
  const _ChecklistProgress({required this.controller});

  final OnboardingController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final sizing = context.sizing;
    final radii = context.radii;
    final int total = controller.totalStepCount;
    final int complete = controller.completedStepCount;
    final double value = total == 0 ? 0 : complete / total;
    return Semantics(
      label: '$complete of $total setup steps complete',
      child: ExcludeSemantics(
        child: ClipRRect(
          borderRadius: radii.full,
          child: LinearProgressIndicator(
            value: value,
            minHeight: sizing.focusRingWidth * 2,
            color: colors.lagoon700,
            backgroundColor: colors.lagoon100,
          ),
        ),
      ),
    );
  }
}

class _ChecklistLoading extends StatelessWidget {
  const _ChecklistLoading();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final typography = context.typography;
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: spacing.space4),
        child: Column(
          children: <Widget>[
            _BusyIndicator(color: colors.lagoon700),
            SizedBox(height: spacing.space3),
            Text(
              'Loading your setup checklist…',
              textAlign: TextAlign.center,
              style: typography.body.copyWith(color: colors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChecklistRefreshing extends StatelessWidget {
  const _ChecklistRefreshing();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final typography = context.typography;
    return Semantics(
      liveRegion: true,
      child: Row(
        children: <Widget>[
          _BusyIndicator(color: colors.lagoon700),
          SizedBox(width: spacing.space2),
          Expanded(
            child: Text(
              'Refreshing your setup checklist…',
              style: typography.caption.copyWith(color: colors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChecklistOffline extends StatelessWidget {
  const _ChecklistOffline();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final typography = context.typography;
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: spacing.space4),
        child: Column(
          children: <Widget>[
            ExcludeSemantics(
              child: Icon(
                Icons.cloud_off_outlined,
                size: sizing.iconLg,
                color: colors.neutral700,
              ),
            ),
            SizedBox(height: spacing.space3),
            Text(
              'Setup checklist unavailable offline',
              textAlign: TextAlign.center,
              style: typography.heading.copyWith(color: colors.textPrimary),
            ),
            SizedBox(height: spacing.space2),
            Text(
              'Reconnect to load your setup steps. Opening setup steps and '
              'finishing onboarding are paused until you are back online.',
              textAlign: TextAlign.center,
              style: typography.body.copyWith(color: colors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChecklistError extends StatelessWidget {
  const _ChecklistError({
    required this.message,
    required this.canRetry,
    required this.onRetry,
  });

  final String message;
  final bool canRetry;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final typography = context.typography;
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: spacing.space4),
        child: Column(
          children: <Widget>[
            ExcludeSemantics(
              child: Icon(
                Icons.error_outline_rounded,
                size: sizing.iconLg,
                color: colors.danger700,
              ),
            ),
            SizedBox(height: spacing.space3),
            Text(
              "We couldn't load your setup checklist",
              textAlign: TextAlign.center,
              style: typography.heading.copyWith(color: colors.textPrimary),
            ),
            SizedBox(height: spacing.space2),
            Text(
              message,
              textAlign: TextAlign.center,
              style: typography.body.copyWith(color: colors.textSecondary),
            ),
            SizedBox(height: spacing.space4),
            _SecondaryButton(
              key: const ValueKey<String>('onboarding-retry-checklist'),
              label: 'Try again',
              onPressed: canRetry ? onRetry : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _ChecklistInlineError extends StatelessWidget {
  const _ChecklistInlineError({
    required this.message,
    required this.canRetry,
    required this.onRetry,
  });

  final String message;
  final bool canRetry;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return EnvoyNoticeBanner(
      key: const ValueKey<String>('onboarding-checklist-inline-error'),
      message: message,
      tone: EnvoyNoticeTone.danger,
      icon: Icons.error_outline_rounded,
      actionLabel: 'Try again',
      actionEnabled: canRetry,
      onAction: onRetry,
    );
  }
}

class _ChecklistEmpty extends StatelessWidget {
  const _ChecklistEmpty({required this.canStart, required this.onStart});

  final bool canStart;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final typography = context.typography;
    return Column(
      key: const ValueKey<String>('onboarding-checklist-empty'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: sizing.controlPrimary * 4),
            child: const AspectRatio(
              aspectRatio: 4 / 3,
              child: EnvoyRouteIllustration(
                illustration: RouteIllustration.personalAgentOnboardingRoute,
              ),
            ),
          ),
        ),
        SizedBox(height: spacing.space4),
        Semantics(
          header: true,
          child: Text(
            'No setup steps are available yet',
            textAlign: TextAlign.center,
            style: typography.heading.copyWith(color: colors.textPrimary),
          ),
        ),
        SizedBox(height: spacing.space2),
        Text(
          'Start with Agent Controls to set the rules your personal agent '
          'follows, then come back here to check off the rest.',
          textAlign: TextAlign.center,
          style: typography.body.copyWith(color: colors.textSecondary),
        ),
        SizedBox(height: spacing.space4),
        Center(
          child: _SecondaryButton(
            key: const ValueKey<String>('onboarding-empty-start-setup'),
            label: 'Start setup',
            onPressed: canStart ? onStart : null,
          ),
        ),
      ],
    );
  }
}

class _AllStepsCompleteNotice extends StatelessWidget {
  const _AllStepsCompleteNotice();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final typography = context.typography;
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const ValueKey<String>('onboarding-all-complete'),
        padding: EdgeInsets.all(spacing.space3),
        decoration: BoxDecoration(
          color: colors.success100,
          borderRadius: radii.md,
          border: Border.all(color: colors.success300),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            ExcludeSemantics(
              child: Icon(
                Icons.check_circle_outline_rounded,
                size: sizing.iconSm,
                color: colors.success700,
              ),
            ),
            SizedBox(width: spacing.space2),
            Expanded(
              child: Text(
                'Every setup step is complete. Your personal agent is ready '
                'when you are.',
                style: typography.body.copyWith(color: colors.success900),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SetupStepRow extends StatelessWidget {
  const _SetupStepRow({
    required this.step,
    required this.complete,
    required this.enabled,
    required this.onOpen,
  });

  final OnboardingStepKey step;
  final bool complete;
  final bool enabled;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final typography = context.typography;
    final String title = onboardingStepTitles[step]!;
    final Color titleColor = enabled ? colors.textPrimary : colors.neutral500;
    final Color detailColor = enabled
        ? colors.textSecondary
        : colors.neutral500;

    return MergeSemantics(
      child: Semantics(
        button: true,
        enabled: enabled,
        hint: enabled ? 'Opens $title' : 'Reconnect to open $title',
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: ValueKey<String>('onboarding-step-${step.wire}'),
            onTap: enabled ? onOpen : null,
            borderRadius: radii.md,
            child: Container(
              constraints: BoxConstraints(minHeight: sizing.controlTouchMin),
              padding: EdgeInsets.symmetric(
                horizontal: spacing.space3,
                vertical: spacing.space3,
              ),
              decoration: complete
                  ? BoxDecoration(
                      color: colors.success100,
                      borderRadius: radii.md,
                    )
                  : null,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  ExcludeSemantics(
                    child: Icon(
                      complete
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: sizing.iconMd,
                      color: complete ? colors.success700 : colors.neutral500,
                    ),
                  ),
                  SizedBox(width: spacing.space3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          title,
                          style: typography.label.copyWith(color: titleColor),
                        ),
                        SizedBox(height: spacing.space1),
                        Text(
                          complete ? 'Complete' : 'Not started',
                          style: typography.caption.copyWith(
                            color: complete ? colors.success900 : detailColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: spacing.space2),
                  ExcludeSemantics(
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: sizing.iconSm,
                      color: enabled ? colors.lagoon700 : colors.neutral300,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StepErrorRow extends StatelessWidget {
  const _StepErrorRow({
    required this.step,
    required this.message,
    required this.retrying,
    required this.canRetry,
    required this.onRetry,
  });

  final OnboardingStepKey step;
  final String message;
  final bool retrying;
  final bool canRetry;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final typography = context.typography;
    return Container(
      key: ValueKey<String>('onboarding-step-error-${step.wire}'),
      padding: EdgeInsets.all(spacing.space3),
      decoration: BoxDecoration(
        color: colors.danger100,
        borderRadius: radii.md,
        border: Border.all(color: colors.danger300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ExcludeSemantics(
                child: Icon(
                  Icons.error_outline_rounded,
                  size: sizing.iconMd,
                  color: colors.danger700,
                ),
              ),
              SizedBox(width: spacing.space3),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    message,
                    style: typography.body.copyWith(color: colors.danger900),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: spacing.space2),
          _SmallTextButton(
            key: ValueKey<String>('onboarding-retry-step-${step.wire}'),
            label: retrying ? 'Trying again…' : 'Try again',
            onPressed: canRetry && !retrying ? onRetry : null,
          ),
        ],
      ),
    );
  }
}

class _SetupBottomBar extends StatelessWidget {
  const _SetupBottomBar({required this.controller, required this.onComplete});

  final OnboardingController controller;
  final VoidCallback onComplete;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final String? completionError = controller.completionError;
    final bool showRetry =
        completionError != null &&
        controller.completionErrorRetryable &&
        controller.canComplete;

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          top: BorderSide(
            color: colors.border,
            width: sizing.focusRingWidth / 2,
          ),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        spacing.space5,
        spacing.space2,
        spacing.space5,
        spacing.space3,
      ),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: sizing.controlPrimary * 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (completionError != null) ...<Widget>[
                EnvoyNoticeBanner(
                  key: const ValueKey<String>('onboarding-completion-error'),
                  message: completionError,
                  tone: EnvoyNoticeTone.danger,
                  icon: Icons.error_outline_rounded,
                  actionLabel: showRetry ? 'Try again' : null,
                  actionEnabled: showRetry,
                  onAction: showRetry ? onComplete : null,
                ),
                SizedBox(height: spacing.space3),
              ],
              _PrimaryButton(
                key: const ValueKey<String>('onboarding-continue'),
                label: controller.isCompleting
                    ? 'Saving your completion…'
                    : 'Continue to Owner Sessions',
                busy: controller.isCompleting,
                onPressed: controller.canComplete ? onComplete : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BusyIndicator extends StatelessWidget {
  const _BusyIndicator({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    final sizing = context.sizing;
    if (context.motion.isReduced) {
      return Icon(
        Icons.hourglass_empty_rounded,
        size: sizing.iconSm,
        color: color,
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

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    super.key,
    required this.label,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final bool busy;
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
      child: busy
          ? Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: spacing.space2,
              runSpacing: spacing.space1,
              children: <Widget>[
                _BusyIndicator(
                  color: enabled ? colors.lagoon100 : colors.neutral500,
                ),
                Text(label),
              ],
            )
          : Text(label),
    );
  }
}

class _SecondaryButton extends StatelessWidget {
  const _SecondaryButton({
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
          width: sizing.focusRingWidth / 2,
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

class _SmallTextButton extends StatelessWidget {
  const _SmallTextButton({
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
