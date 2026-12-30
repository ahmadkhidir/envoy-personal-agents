/// Screen 11 `/onboarding` (`docs/Envoy/screens/11-onboarding.md`;
/// `FEAT-012`, `FEAT-001`; `C-009`, `C-010`;
/// `docs/Envoy/user-flow/01-prepare-personal-agent.md` Flow 1).
///
/// The onboarding introduction leads into the setup checklist that owns the
/// screen's visual focus. The screen composes the shared theme, controls,
/// route illustration, notice banners, and state views; the checklist and
/// completion state lives in [OnboardingController].
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_routes.dart';
import '../../../app/app_shell_controller.dart';
import '../../../core/contracts/contracts.dart';
import '../../../core/providers.dart';
import '../../../theme/theme.dart';
import '../../../widgets/widgets.dart';
import 'l10n/onboarding_l10n.dart';
import 'onboarding_controller.dart';

/// Route builder for `AppRoutes.onboarding` (`/onboarding`).
Widget onboardingRoute(BuildContext context, Map<String, String> parameters) {
  return const OnboardingScreen();
}

/// Screen 11 Onboarding.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, this.controller, this.onNavigate});

  /// Optional injected controller for deterministic widget tests. When null,
  /// the screen builds one from the app providers and owns its lifecycle.
  final OnboardingController? controller;

  /// Navigation callback for declared routes. Defaults to `go_router` when
  /// present.
  final ValueChanged<String>? onNavigate;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  late final OnboardingController _controller;
  late final bool _ownsController;
  bool _completionHandled = false;

  @override
  void initState() {
    super.initState();
    final OnboardingController? injected = widget.controller;
    if (injected != null) {
      _controller = injected;
      _ownsController = false;
    } else {
      _controller = OnboardingController(
        coreClient: ref.read(coreServiceClientProvider),
        connectivityMonitor: ref.read(connectivityMonitorProvider),
      );
      _ownsController = true;
    }
    _controller.addListener(_onControllerChanged);
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      if (!mounted) {
        return;
      }
      _maybeHandleCompletion();
      _loadInitialChecklist();
    });
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) {
      return;
    }
    setState(() {});
    _maybeHandleCompletion();
  }

  void _loadInitialChecklist() {
    if (_controller.hasLoadedOnce ||
        _controller.isLoadingChecklist ||
        _controller.isOffline ||
        _controller.loadIssue != null) {
      return;
    }
    unawaited(_controller.loadChecklist());
  }

  /// After C-009 confirms completion, update app shell state and open Owner
  /// Sessions. The shell is updated only after the server-owned completion
  /// response arrived.
  void _maybeHandleCompletion() {
    if (_completionHandled || !_controller.isCompleted) {
      return;
    }
    _completionHandled = true;
    final AppShellController? shell = ref.read(
      activeAppShellControllerProvider,
    );
    shell?.markOnboardingCompleted();
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      if (mounted) {
        _navigate(AppRoutes.ownerSessions);
      }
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

  void _completeOnboarding() {
    if (!_controller.canContinue) {
      return;
    }
    unawaited(_controller.completeOnboarding());
  }

  @override
  Widget build(BuildContext context) {
    final OnboardingLocalizations l10n = context.onboardingL10n;
    final EnvoySpacing spacing = context.spacing;

    return EnvoyScreenScaffold(
      title: l10n.onboardingTitle,
      showBackButton: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (_controller.isOffline) ...<Widget>[
            EnvoyOfflineNoticeView(
              title: l10n.onboardingOfflineTitle,
              message: l10n.onboardingOfflineMessage,
              blockedActionsReason: l10n.onboardingOfflineBlockedReason,
            ),
            SizedBox(height: spacing.space5),
          ],
          _OnboardingIntroduction(l10n: l10n),
          SizedBox(height: spacing.space6),
          _buildChecklistCard(context, l10n),
        ],
      ),
    );
  }

  Widget _buildChecklistCard(
    BuildContext context,
    OnboardingLocalizations l10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    final bool offline = _controller.isOffline;
    final bool hasSteps = _controller.hasAnyStepState;
    final bool allComplete = _controller.isAllComplete;

    final List<Widget> children = <Widget>[
      Text(
        l10n.onboardingChecklistHeading,
        style: typography.heading.copyWith(color: colors.textPrimary),
      ),
    ];

    if (offline) {
      if (hasSteps) {
        children.addAll(<Widget>[
          SizedBox(height: spacing.space3),
          Text(
            l10n.onboardingCachedChecklistNote,
            style: typography.caption.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.space3),
          _buildProgressHeader(context, l10n),
          SizedBox(height: spacing.space3),
          ..._buildStepRows(context, l10n),
        ]);
      } else {
        children.addAll(<Widget>[
          SizedBox(height: spacing.space2),
          Text(
            _controller.hasLoadedOnce
                ? l10n.onboardingEmptyMessage
                : l10n.onboardingChecklistOfflineUnavailable,
            style: typography.body.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.space5),
          EnvoyPrimaryButton(
            label: l10n.onboardingStartSetup,
            onPressed: null,
            expand: true,
          ),
        ]);
      }
    } else if (_controller.isLoadingChecklist && !hasSteps) {
      children.add(EnvoyLoadingView(message: l10n.onboardingLoadingChecklist));
    } else if (_controller.loadIssue != null && !hasSteps) {
      final OnboardingIssue issue = _controller.loadIssue!;
      children.add(
        EnvoyErrorView(
          title: l10n.onboardingLoadErrorTitle,
          message: _loadIssueMessage(l10n, issue),
          retryLabel: l10n.onboardingRetry,
          onRetry: _controller.canRetryLoad
              ? () => unawaited(_controller.loadChecklist())
              : null,
        ),
      );
    } else if (!hasSteps) {
      children.addAll(<Widget>[
        SizedBox(height: spacing.space2),
        Text(
          l10n.onboardingEmptyMessage,
          style: typography.body.copyWith(color: colors.textSecondary),
        ),
        SizedBox(height: spacing.space5),
        EnvoyPrimaryButton(
          label: l10n.onboardingStartSetup,
          icon: LucideIcons.listChecks,
          onPressed: _controller.canStartSetup
              ? () => _navigate(_controller.startSetupDestination)
              : null,
          expand: true,
        ),
      ]);
    } else {
      if (_controller.loadIssue != null) {
        final OnboardingIssue issue = _controller.loadIssue!;
        children.addAll(<Widget>[
          SizedBox(height: spacing.space3),
          EnvoyNoticeBanner(
            title: l10n.onboardingLoadErrorTitle,
            message: _loadIssueMessage(l10n, issue),
            tone: EnvoyStatusTone.danger,
            actionLabel: l10n.onboardingRetry,
            onAction: _controller.canRetryLoad
                ? () => unawaited(_controller.loadChecklist())
                : null,
          ),
        ]);
      }
      children.addAll(<Widget>[
        SizedBox(height: spacing.space3),
        _buildProgressHeader(context, l10n),
        SizedBox(height: spacing.space3),
        ..._buildStepRows(context, l10n),
      ]);
      if (allComplete) {
        children.addAll(<Widget>[
          SizedBox(height: spacing.space2),
          EnvoyNoticeBanner(
            title: l10n.onboardingCompleteTitle,
            message: l10n.onboardingCompleteMessage,
            tone: EnvoyStatusTone.success,
            icon: LucideIcons.circleCheck,
          ),
        ]);
      }
    }

    final OnboardingIssue? completeIssue = _controller.completeIssue;
    if (completeIssue != null) {
      children.addAll(<Widget>[
        SizedBox(height: spacing.space4),
        EnvoyNoticeBanner(
          title: l10n.onboardingCompleteErrorTitle,
          message: _completeIssueMessage(l10n, completeIssue),
          tone: EnvoyStatusTone.danger,
          actionLabel: l10n.onboardingRetry,
          onAction: _controller.canContinue ? _completeOnboarding : null,
        ),
      ]);
    }

    if (_controller.isCompleting) {
      children.addAll(<Widget>[
        SizedBox(height: spacing.space4),
        _OnboardingProgressRow(label: l10n.onboardingCompleting),
      ]);
    }

    children.addAll(<Widget>[
      SizedBox(height: spacing.space5),
      if (allComplete)
        EnvoyPrimaryButton(
          label: l10n.onboardingContinueAction,
          icon: LucideIcons.chevronRight,
          loading: _controller.isCompleting,
          onPressed: _controller.canContinue ? _completeOnboarding : null,
          expand: true,
        )
      else
        EnvoySecondaryButton(
          label: l10n.onboardingContinueAction,
          loading: _controller.isCompleting,
          onPressed: _controller.canContinue ? _completeOnboarding : null,
          expand: true,
        ),
    ]);

    if (!allComplete && !offline) {
      children.addAll(<Widget>[
        SizedBox(height: spacing.space2),
        Text(
          l10n.onboardingFinishLaterNote,
          textAlign: TextAlign.center,
          style: typography.caption.copyWith(color: colors.textSecondary),
        ),
      ]);
    }

    return EnvoyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }

  Widget _buildProgressHeader(
    BuildContext context,
    OnboardingLocalizations l10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final int completed = _controller.completedCount;
    final int total = _controller.totalSteps;
    final double value = total == 0 ? 0 : completed / total;
    return Semantics(
      container: true,
      liveRegion: true,
      label: l10n.onboardingChecklistProgressSemantics(completed, total),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              l10n.onboardingChecklistProgress(completed, total),
              style: context.typography.caption.copyWith(
                color: colors.textSecondary,
              ),
            ),
            SizedBox(height: spacing.space2),
            ClipRRect(
              borderRadius: context.radii.full,
              child: SizedBox(
                height: spacing.space2,
                child: LinearProgressIndicator(value: value),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildStepRows(
    BuildContext context,
    OnboardingLocalizations l10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final bool navigationEnabled = _controller.canNavigateSteps;
    final List<Widget> rows = <Widget>[];
    for (final OnboardingStepKey step in _controller.steps) {
      final String title = _stepTitle(l10n, step);
      if (_controller.isStepError(step)) {
        rows.add(
          Padding(
            padding: EdgeInsets.only(bottom: spacing.space3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                EnvoyListRow(
                  title: title,
                  subtitle: l10n.onboardingStepUnavailable,
                  leading: Icon(_stepIcon(step)),
                  iconColor: navigationEnabled
                      ? colors.neutral700
                      : colors.neutral500,
                  titleColor: navigationEnabled ? null : colors.neutral500,
                  onTap: navigationEnabled
                      ? () => _navigate(_controller.destinationForStep(step))
                      : null,
                ),
                SizedBox(height: spacing.space2),
                EnvoyNoticeBanner(
                  title: l10n.onboardingStepErrorNamed(title),
                  message: l10n.onboardingStepErrorBody,
                  tone: EnvoyStatusTone.danger,
                  actionLabel: l10n.onboardingStepRetry,
                  onAction: _controller.canRetryStep(step)
                      ? () => unawaited(_controller.retryStep(step))
                      : null,
                ),
              ],
            ),
          ),
        );
        continue;
      }
      final bool complete = _controller.isStepComplete(step);
      rows.add(
        Padding(
          padding: EdgeInsets.only(bottom: spacing.space2),
          child: EnvoyListRow(
            title: title,
            subtitle: complete
                ? l10n.onboardingStepComplete
                : l10n.onboardingStepNeedsSetup,
            leading: Icon(complete ? LucideIcons.circleCheck : _stepIcon(step)),
            iconColor: navigationEnabled
                ? (complete ? colors.success700 : colors.neutral700)
                : colors.neutral500,
            titleColor: navigationEnabled ? null : colors.neutral500,
            onTap: navigationEnabled
                ? () => _navigate(_controller.destinationForStep(step))
                : null,
          ),
        ),
      );
    }
    return rows;
  }

  String _stepTitle(OnboardingLocalizations l10n, OnboardingStepKey step) {
    return switch (step) {
      OnboardingStepKey.ownerProfile => l10n.onboardingStepOwnerProfile,
      OnboardingStepKey.agentControls => l10n.onboardingStepAgentControls,
      OnboardingStepKey.memory => l10n.onboardingStepMemory,
      OnboardingStepKey.friendConnections =>
        l10n.onboardingStepFriendConnections,
      OnboardingStepKey.paymentMethods => l10n.onboardingStepPaymentMethods,
    };
  }

  IconData _stepIcon(OnboardingStepKey step) {
    return switch (step) {
      OnboardingStepKey.ownerProfile => LucideIcons.userRound,
      OnboardingStepKey.agentControls => LucideIcons.slidersHorizontal,
      OnboardingStepKey.memory => LucideIcons.brain,
      OnboardingStepKey.friendConnections => LucideIcons.usersRound,
      OnboardingStepKey.paymentMethods => LucideIcons.creditCard,
    };
  }

  String _loadIssueMessage(
    OnboardingLocalizations l10n,
    OnboardingIssue issue,
  ) {
    return switch (issue.kind) {
      OnboardingIssueKind.network => l10n.onboardingLoadErrorNetwork,
      OnboardingIssueKind.serviceUnavailable => l10n.onboardingLoadErrorService,
      OnboardingIssueKind.unexpectedResponse =>
        l10n.onboardingLoadErrorUnexpected,
      OnboardingIssueKind.unauthorized => l10n.onboardingLoadErrorUnauthorized,
      OnboardingIssueKind.permissionDenied =>
        l10n.onboardingLoadErrorPermission,
      OnboardingIssueKind.throttled => l10n.onboardingLoadErrorThrottled,
      OnboardingIssueKind.generic => l10n.onboardingLoadErrorGeneric,
    };
  }

  String _completeIssueMessage(
    OnboardingLocalizations l10n,
    OnboardingIssue issue,
  ) {
    return switch (issue.kind) {
      OnboardingIssueKind.network => l10n.onboardingCompleteErrorNetwork,
      OnboardingIssueKind.serviceUnavailable =>
        l10n.onboardingCompleteErrorService,
      OnboardingIssueKind.unexpectedResponse =>
        l10n.onboardingCompleteErrorUnexpected,
      OnboardingIssueKind.unauthorized =>
        l10n.onboardingCompleteErrorUnauthorized,
      OnboardingIssueKind.permissionDenied =>
        l10n.onboardingCompleteErrorPermission,
      OnboardingIssueKind.throttled => l10n.onboardingCompleteErrorThrottled,
      OnboardingIssueKind.generic => l10n.onboardingCompleteErrorGeneric,
    };
  }
}

class _OnboardingIntroduction extends StatelessWidget {
  const _OnboardingIntroduction({required this.l10n});

  final OnboardingLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final EnvoySpacing spacing = context.spacing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const Center(
          child: EnvoyRouteIllustration(
            asset: EnvoyRouteAsset.personalAgentOnboardingRoute,
          ),
        ),
        SizedBox(height: spacing.space4),
        Text(
          l10n.onboardingIntroHeading,
          textAlign: TextAlign.center,
          style: context.typography.title.copyWith(
            color: context.colors.textPrimary,
          ),
        ),
        SizedBox(height: spacing.space4),
        _IntroPoint(
          icon: LucideIcons.bot,
          title: l10n.onboardingAgentDisclosureTitle,
          body: l10n.onboardingAgentDisclosureBody,
        ),
        SizedBox(height: spacing.space3),
        _IntroPoint(
          icon: LucideIcons.handshake,
          title: l10n.onboardingConsentTitle,
          body: l10n.onboardingConsentBody,
        ),
      ],
    );
  }
}

class _IntroPoint extends StatelessWidget {
  const _IntroPoint({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(icon, size: context.sizing.iconMd, color: colors.lagoon700),
        SizedBox(width: spacing.space3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                title,
                style: typography.label.copyWith(color: colors.textPrimary),
              ),
              SizedBox(height: spacing.space1),
              Text(
                body,
                style: typography.body.copyWith(color: colors.textSecondary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _OnboardingProgressRow extends StatelessWidget {
  const _OnboardingProgressRow({required this.label});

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
