/// Screen 6: Agent Controls (`/agent-controls`;
/// `docs/Envoy/screens/06-agent-controls.md`; `FEAT-006`;
/// `C-035`–`C-038`, consuming `C-011`, `C-018`, `C-019`, `C-023`).
///
/// Implements the Phase 2 slice: the owner controls form (paired spend limit
/// and response design) owns the first view, the policy rule collection by
/// action category, scope, and effect supports create, edit, delete, and
/// conflict warnings, and related destinations open Owner Profile and Payment
/// Methods. Missing permission denies an action wherever no rule applies.
///
/// Connected accounts and Disconnect account confirmation belong to
/// `FEAT-008` and Phase 4 and are intentionally not rendered here.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_routes.dart';
import '../../core/contracts/contracts.dart';
import '../../core/offline/offline.dart';
import '../../core/providers.dart';
import '../../l10n/l10n.dart';
import '../../theme/theme.dart';
import '../../widgets/widgets.dart';
import 'agent_controls_controller.dart';
import 'agent_controls_messages.dart';
import 'l10n/agent_controls_l10n.dart';

/// Route builder for `AppRoutes.agentControls` (`/agent-controls`).
Widget agentControlsRoute(
  BuildContext context,
  Map<String, String> parameters,
) {
  return const AgentControlsScreen();
}

class _ActionFailed implements Exception {
  const _ActionFailed();
}

/// Screen 6 Agent Controls.
class AgentControlsScreen extends ConsumerStatefulWidget {
  const AgentControlsScreen({super.key, this.controller, this.onNavigate});

  /// Optional injected controller for deterministic widget tests. When null,
  /// the screen builds one from the app providers and owns its lifecycle.
  final AgentControlsController? controller;

  /// Navigation callback for declared routes. Defaults to `go_router` when
  /// present.
  final ValueChanged<String>? onNavigate;

  @override
  ConsumerState<AgentControlsScreen> createState() =>
      _AgentControlsScreenState();
}

class _AgentControlsScreenState extends ConsumerState<AgentControlsScreen> {
  late final AgentControlsController _controller;
  late final bool _ownsController;
  late final TextEditingController _spendLimitField;
  late final TextEditingController _spendCurrencyField;
  late final TextEditingController _responseDesignField;
  bool _drainScheduled = false;

  @override
  void initState() {
    super.initState();
    _spendLimitField = TextEditingController();
    _spendCurrencyField = TextEditingController();
    _responseDesignField = TextEditingController();
    final AgentControlsController? injected = widget.controller;
    if (injected != null) {
      _controller = injected;
      _ownsController = false;
    } else {
      _controller = AgentControlsController(
        coreClient: ref.read(coreServiceClientProvider),
        connectivityMonitor: ref.read(connectivityMonitorProvider),
        offlineCache: ref.read(offlineCacheProvider),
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
    _spendLimitField.dispose();
    _spendCurrencyField.dispose();
    _responseDesignField.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) {
      return;
    }
    _syncFields();
    setState(() {});
    _scheduleDrainFeedback();
  }

  void _syncFields() {
    _syncText(_spendLimitField, _controller.spendLimitDraft);
    _syncText(_spendCurrencyField, _controller.spendCurrencyDraft);
    _syncText(_responseDesignField, _controller.responseDesignDraft);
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

  void _scheduleDrainFeedback() {
    if (_drainScheduled) {
      return;
    }
    _drainScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      _drainScheduled = false;
      _drainFeedback();
    });
  }

  void _drainFeedback() {
    if (!mounted) {
      return;
    }
    AgentControlsFeedback? latest;
    while (true) {
      final AgentControlsFeedback? next = _controller.takeFeedback();
      if (next == null) {
        break;
      }
      latest = next;
    }
    if (latest == null) {
      return;
    }
    final AgentControlsLocalizations l10n = context.agentControlsL10n;
    ScaffoldMessenger.of(context).clearSnackBars();
    EnvoyFeedback.show(
      context,
      message: agentControlsFeedbackMessage(l10n, latest),
      tone: EnvoyStatusTone.success,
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

  Future<void> _saveControls() async {
    await _controller.saveControls();
  }

  Future<void> _openCreateRule() async {
    _controller.openCreateRule();
    await _showRuleEditor();
  }

  Future<void> _openEditRule(PolicyRule rule) async {
    _controller.openEditRule(rule);
    await _showRuleEditor();
  }

  Future<void> _showRuleEditor() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (BuildContext sheetContext) {
        return _RuleEditorSheet(controller: _controller);
      },
    );
    if (!mounted) {
      return;
    }
    _controller.closeRuleEditor();
  }

  Future<void> _confirmDeleteRule(PolicyRule rule) async {
    final AgentControlsLocalizations l10n = context.agentControlsL10n;
    final String summary = agentControlsRuleSummary(l10n, _controller, rule);
    final OfflineWriteDecision decision = _controller.writeDecision(
      OfflineActionKind.policyRuleMutation,
    );
    final bool offline = _controller.isOffline;
    await showEnvoyDestructiveConfirmation(
      context,
      title: l10n.agentControlsDeleteRuleTitle,
      message: l10n.agentControlsDeleteRuleMessage(summary),
      confirmLabel: l10n.agentControlsDeleteRuleConfirm,
      cancelLabel: context.l10n.commonCancel,
      errorMessage: l10n.agentControlsDeleteRuleError,
      isOffline: !decision.isAllowed,
      offlineReason: offline
          ? l10n.agentControlsDeleteRuleOfflineReason
          : agentControlsBlockedReason(l10n, decision.blockReason),
      onConfirm: () async {
        final AgentControlsActionResult result = await _controller
            .deletePolicyRule(rule.id);
        if (!result.isSuccess) {
          throw const _ActionFailed();
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final AgentControlsLocalizations l10n = context.agentControlsL10n;
    final EnvoySpacing spacing = context.spacing;

    return EnvoyNavigationShell(
      title: l10n.agentControlsTitle,
      selectedRoute: AppRoutes.agentControls,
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
    AgentControlsLocalizations l10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    final EnvoyLocalizations sharedL10n = context.l10n;
    final List<Widget> notices = <Widget>[];
    if (_controller.isOffline) {
      notices.add(
        EnvoyOfflineNotice(
          key: const ValueKey<String>('agent-controls-offline-notice'),
          title: l10n.agentControlsOfflineTitle,
          message: _controller.hasLoaded
              ? l10n.agentControlsOfflineMessage
              : l10n.agentControlsOfflineNoCacheMessage,
          blockedActionsReason: l10n.agentControlsOfflineBlockedReason,
        ),
      );
      notices.add(SizedBox(height: spacing.space4));
    } else if (_controller.hasLoaded &&
        !_controller.isLoading &&
        !_controller.canSaveControls) {
      final OfflineWriteDecision decision = _controller.writeDecision(
        OfflineActionKind.accountMutation,
      );
      notices.add(
        EnvoyBlockedActionReason(
          key: const ValueKey<String>('agent-controls-blocked-reason'),
          reason: agentControlsBlockedReason(l10n, decision.blockReason),
        ),
      );
      notices.add(SizedBox(height: spacing.space3));
    }

    final AgentControlsIssue? loadIssue = _controller.loadIssue;
    if (loadIssue != null && _controller.hasLoaded) {
      notices.add(
        EnvoyNoticeBanner(
          key: const ValueKey<String>('agent-controls-refresh-error'),
          title: l10n.agentControlsRefreshErrorTitle,
          message: agentControlsIssueMessage(l10n, loadIssue),
          tone: EnvoyStatusTone.danger,
          actionLabel: _controller.canRetryLoad ? sharedL10n.commonRetry : null,
          onAction: _controller.canRetryLoad
              ? () => unawaited(_controller.refresh())
              : null,
        ),
      );
      notices.add(SizedBox(height: spacing.space3));
    }
    return notices;
  }

  Widget _buildContent(BuildContext context, AgentControlsLocalizations l10n) {
    final EnvoySpacing spacing = context.spacing;
    if (!_controller.hasLoaded && _controller.isLoading) {
      return EnvoyCard(
        key: const ValueKey<String>('agent-controls-loading'),
        child: EnvoyLoadingView(message: l10n.agentControlsLoading),
      );
    }
    if (!_controller.hasLoaded) {
      final Widget stateCard;
      if (_controller.isOffline) {
        stateCard = _buildOfflineUnavailable(context, l10n);
      } else {
        stateCard = _buildLoadError(context, l10n);
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          stateCard,
          SizedBox(height: spacing.space5),
          _buildRelatedDestinations(context, l10n),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _buildControlsForm(context, l10n),
        SizedBox(height: spacing.space5),
        _buildPolicyRules(context, l10n),
        SizedBox(height: spacing.space5),
        _buildRelatedDestinations(context, l10n),
      ],
    );
  }

  Widget _buildOfflineUnavailable(
    BuildContext context,
    AgentControlsLocalizations l10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    return EnvoyCard(
      key: const ValueKey<String>('agent-controls-offline-unavailable'),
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
            l10n.agentControlsOfflineTitle,
            textAlign: TextAlign.center,
            style: context.typography.heading.copyWith(
              color: context.colors.textPrimary,
            ),
          ),
          SizedBox(height: spacing.space1),
          Text(
            l10n.agentControlsOfflineNoCacheMessage,
            textAlign: TextAlign.center,
            style: context.typography.body.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadError(
    BuildContext context,
    AgentControlsLocalizations l10n,
  ) {
    final AgentControlsIssue issue =
        _controller.loadIssue ??
        const AgentControlsIssue(AgentControlsIssueKind.generic);
    return EnvoyCard(
      key: const ValueKey<String>('agent-controls-load-error'),
      child: EnvoyErrorView(
        title: l10n.agentControlsLoadErrorTitle,
        message: agentControlsIssueMessage(l10n, issue),
        retryLabel: context.l10n.commonRetry,
        onRetry: _controller.canRetryLoad
            ? () => unawaited(_controller.refresh())
            : null,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Owner controls form (Visual Focus)
  // ---------------------------------------------------------------------------

  Widget _buildControlsForm(
    BuildContext context,
    AgentControlsLocalizations l10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    final bool canEdit = _controller.canSaveControls && !_controller.isOffline;
    final AgentControlsIssue? limitIssue = _controller.spendLimitFieldIssue;
    final AgentControlsIssue? currencyIssue =
        _controller.spendCurrencyFieldIssue;
    final AgentControlsIssue? designIssue =
        _controller.responseDesignFieldIssue;
    final AgentControlsIssue? controlsIssue = _controller.controlsIssue;

    return EnvoyCard(
      key: const ValueKey<String>('agent-controls-form'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _SectionHeading(
            title: l10n.agentControlsFormTitle,
            description: l10n.agentControlsFormDescription,
          ),
          SizedBox(height: spacing.space4),
          Text(
            l10n.agentControlsSpendLimitHeading,
            style: typography.label.copyWith(color: colors.textPrimary),
          ),
          SizedBox(height: spacing.space3),
          EnvoyTextField(
            key: const ValueKey<String>('agent-controls-spend-limit-field'),
            label: l10n.agentControlsSpendLimitLabel,
            helper: l10n.agentControlsSpendLimitHelper,
            controller: _spendLimitField,
            enabled: canEdit,
            onChanged: _controller.setSpendLimitDraft,
            errorText: limitIssue == null
                ? null
                : agentControlsIssueMessage(l10n, limitIssue),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.next,
            maxLength: 16,
          ),
          SizedBox(height: spacing.space3),
          EnvoyTextField(
            key: const ValueKey<String>('agent-controls-spend-currency-field'),
            label: l10n.agentControlsSpendCurrencyLabel,
            helper: l10n.agentControlsSpendCurrencyHelper,
            controller: _spendCurrencyField,
            enabled: canEdit,
            onChanged: _controller.setSpendCurrencyDraft,
            errorText: currencyIssue == null
                ? null
                : agentControlsIssueMessage(l10n, currencyIssue),
            textInputAction: TextInputAction.next,
            maxLength: 3,
          ),
          SizedBox(height: spacing.space4),
          Divider(height: context.sizing.focusRingWidth),
          SizedBox(height: spacing.space4),
          Text(
            l10n.agentControlsResponseDesignHeading,
            style: typography.label.copyWith(color: colors.textPrimary),
          ),
          SizedBox(height: spacing.space3),
          EnvoyTextField(
            key: const ValueKey<String>('agent-controls-response-design-field'),
            label: l10n.agentControlsResponseDesignLabel,
            helper: l10n.agentControlsResponseDesignHelper,
            controller: _responseDesignField,
            enabled: canEdit,
            onChanged: _controller.setResponseDesignDraft,
            errorText: designIssue == null
                ? null
                : agentControlsIssueMessage(l10n, designIssue),
            maxLength: 2000,
            maxLines: 5,
            minLines: 3,
            textInputAction: TextInputAction.newline,
            showCounter: true,
          ),
          SizedBox(height: spacing.space3),
          Semantics(
            container: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(
                  LucideIcons.info,
                  size: context.sizing.iconSm,
                  color: colors.neutral700,
                ),
                SizedBox(width: spacing.space2),
                Expanded(
                  child: Text(
                    l10n.agentControlsDisclosureNote,
                    key: const ValueKey<String>(
                      'agent-controls-disclosure-note',
                    ),
                    style: typography.caption.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: spacing.space4),
          EnvoyPrimaryButton(
            key: const ValueKey<String>('agent-controls-save-controls'),
            label: _controller.isSavingControls
                ? l10n.agentControlsSavingControls
                : l10n.agentControlsSaveControlsAction,
            loading: _controller.isSavingControls,
            onPressed: _controller.canSaveControls
                ? () => unawaited(_saveControls())
                : null,
            expand: true,
          ),
          if (controlsIssue != null) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              key: const ValueKey<String>('agent-controls-save-error'),
              title: l10n.agentControlsControlsErrorTitle,
              message: agentControlsIssueMessage(l10n, controlsIssue),
              tone: EnvoyStatusTone.danger,
              actionLabel:
                  _controller.canRetryControls &&
                      agentControlsIssueIsRetryable(controlsIssue)
                  ? context.l10n.commonRetry
                  : null,
              onAction: _controller.canRetryControls
                  ? () => unawaited(_controller.retrySaveControls())
                  : null,
            ),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Policy rules collection
  // ---------------------------------------------------------------------------

  Widget _buildPolicyRules(
    BuildContext context,
    AgentControlsLocalizations l10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    final bool canMutate = _controller.canMutateRules;
    final List<PolicyRule> rules = _controller.policyRules;
    final List<PolicyRuleConflict> conflicts = _controller.policyConflicts;
    final AgentControlsIssue? deleteIssue = _controller.deleteIssue;

    return EnvoyCard(
      key: const ValueKey<String>('agent-controls-policy-rules'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            spacing: spacing.space2,
            runSpacing: spacing.space2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text(
                l10n.agentControlsPolicyHeading,
                style: typography.heading.copyWith(color: colors.textPrimary),
              ),
              EnvoySecondaryButton(
                key: const ValueKey<String>('agent-controls-add-rule'),
                label: l10n.agentControlsAddRuleAction,
                icon: LucideIcons.plus,
                onPressed: canMutate
                    ? () => unawaited(_openCreateRule())
                    : null,
              ),
            ],
          ),
          SizedBox(height: spacing.space2),
          Text(
            l10n.agentControlsPolicyDescription,
            style: typography.body.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.space4),
          if (rules.isEmpty) ...<Widget>[
            EnvoyNoticeBanner(
              key: const ValueKey<String>('agent-controls-rules-empty'),
              title: l10n.agentControlsRulesEmptyTitle,
              message: l10n.agentControlsRulesEmptyMessage,
              tone: EnvoyStatusTone.info,
              icon: LucideIcons.shield,
              liveRegion: false,
            ),
            SizedBox(height: spacing.space4),
          ],
          for (var index = 0; index < conflicts.length; index++) ...<Widget>[
            EnvoyNoticeBanner(
              key: ValueKey<String>('agent-controls-policy-conflict-$index'),
              title: l10n.agentControlsConflictTitle,
              message: l10n.agentControlsConflictMessage(
                agentControlsRuleSummary(
                  l10n,
                  _controller,
                  conflicts[index].broaderRule,
                ),
                agentControlsRuleSummary(
                  l10n,
                  _controller,
                  conflicts[index].narrowerRule,
                ),
              ),
              tone: EnvoyStatusTone.warning,
              icon: LucideIcons.triangleAlert,
            ),
            SizedBox(height: spacing.space3),
          ],
          if (deleteIssue != null) ...<Widget>[
            EnvoyNoticeBanner(
              key: const ValueKey<String>('agent-controls-delete-error'),
              title: l10n.agentControlsDeleteErrorTitle,
              message: agentControlsIssueMessage(l10n, deleteIssue),
              tone: EnvoyStatusTone.danger,
              actionLabel: _controller.deleteErrorRuleId != null && canMutate
                  ? context.l10n.commonRetry
                  : null,
              onAction: _controller.deleteErrorRuleId != null && canMutate
                  ? () => unawaited(_controller.retryDeleteRule())
                  : null,
            ),
            SizedBox(height: spacing.space3),
          ],
          for (final PolicyActionCategory category
              in PolicyActionCategory.values) ...<Widget>[
            _buildCategoryBlock(context, l10n, category, canMutate),
            if (category != PolicyActionCategory.values.last)
              SizedBox(height: spacing.space3),
          ],
        ],
      ),
    );
  }

  Widget _buildCategoryBlock(
    BuildContext context,
    AgentControlsLocalizations l10n,
    PolicyActionCategory category,
    bool canMutate,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    final String categoryLabel = agentControlsActionLabel(l10n, category);
    final List<PolicyRule> rules = _controller.rulesForCategory(category);
    return Column(
      key: ValueKey<String>('agent-controls-category-${category.wire}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(
            categoryLabel,
            style: typography.label.copyWith(color: colors.textPrimary),
          ),
        ),
        SizedBox(height: spacing.space1),
        if (rules.isEmpty)
          Text(
            l10n.agentControlsCategoryNoRule(categoryLabel),
            key: ValueKey<String>(
              'agent-controls-category-${category.wire}-deny',
            ),
            style: typography.caption.copyWith(color: colors.textSecondary),
          )
        else
          for (var index = 0; index < rules.length; index++) ...<Widget>[
            _RuleRow(
              key: ValueKey<String>('agent-controls-rule-${rules[index].id}'),
              rule: rules[index],
              scopeDescription: agentControlsRuleScopeDescription(
                l10n,
                _controller,
                rules[index],
              ),
              effectLabel: agentControlsEffectLabel(l10n, rules[index].effect),
              effectTone: _effectTone(rules[index].effect),
              editSemantics: l10n.agentControlsEditRuleSemantics(
                agentControlsRuleSummary(l10n, _controller, rules[index]),
              ),
              deleteSemantics: l10n.agentControlsDeleteRuleSemantics(
                agentControlsRuleSummary(l10n, _controller, rules[index]),
              ),
              onEdit: canMutate
                  ? () => unawaited(_openEditRule(rules[index]))
                  : null,
              onDelete: canMutate
                  ? () => unawaited(_confirmDeleteRule(rules[index]))
                  : null,
            ),
            if (index < rules.length - 1)
              Divider(height: context.sizing.focusRingWidth),
          ],
      ],
    );
  }

  EnvoyStatusTone _effectTone(PolicyEffect effect) {
    return switch (effect) {
      PolicyEffect.allow => EnvoyStatusTone.success,
      PolicyEffect.deny => EnvoyStatusTone.danger,
      PolicyEffect.approvalRequired => EnvoyStatusTone.warning,
    };
  }

  // ---------------------------------------------------------------------------
  // Related destinations
  // ---------------------------------------------------------------------------

  Widget _buildRelatedDestinations(
    BuildContext context,
    AgentControlsLocalizations l10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    return EnvoyCard(
      key: const ValueKey<String>('agent-controls-related'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(
              l10n.agentControlsRelatedHeading,
              style: context.typography.heading.copyWith(
                color: context.colors.textPrimary,
              ),
            ),
          ),
          SizedBox(height: spacing.space2),
          EnvoyListRow(
            key: const ValueKey<String>('agent-controls-related-profile'),
            title: l10n.agentControlsOwnerProfileTitle,
            subtitle: l10n.agentControlsOwnerProfileSubtitle,
            leading: const Icon(LucideIcons.userRound),
            onTap: () => _navigate(AppRoutes.ownerProfile),
          ),
          Divider(height: context.sizing.focusRingWidth),
          EnvoyListRow(
            key: const ValueKey<String>('agent-controls-related-payments'),
            title: l10n.agentControlsPaymentMethodsTitle,
            subtitle: l10n.agentControlsPaymentMethodsSubtitle,
            leading: const Icon(LucideIcons.creditCard),
            onTap: () => _navigate(AppRoutes.paymentMethods),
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
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyTypography typography = context.typography;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(
            title,
            style: typography.title.copyWith(color: colors.textPrimary),
          ),
        ),
        if (description != null) ...<Widget>[
          SizedBox(height: spacing.space1),
          Text(
            description!,
            style: typography.body.copyWith(color: colors.textSecondary),
          ),
        ],
      ],
    );
  }
}

class _RuleRow extends StatelessWidget {
  const _RuleRow({
    super.key,
    required this.rule,
    required this.scopeDescription,
    required this.effectLabel,
    required this.effectTone,
    required this.editSemantics,
    required this.deleteSemantics,
    required this.onEdit,
    required this.onDelete,
  });

  final PolicyRule rule;
  final String scopeDescription;
  final String effectLabel;
  final EnvoyStatusTone effectTone;
  final String editSemantics;
  final String deleteSemantics;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final EnvoySpacing spacing = context.spacing;
    final EnvoyColors colors = context.colors;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: spacing.space2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  scopeDescription,
                  style: context.typography.body.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
                SizedBox(height: spacing.space1),
                EnvoyStatusPill(label: effectLabel, tone: effectTone),
              ],
            ),
          ),
          SizedBox(width: spacing.space1),
          EnvoyIconButton(
            key: ValueKey<String>('agent-controls-edit-${rule.id}'),
            icon: LucideIcons.pencil,
            label: editSemantics,
            onPressed: onEdit,
          ),
          EnvoyIconButton(
            key: ValueKey<String>('agent-controls-delete-${rule.id}'),
            icon: LucideIcons.trash2,
            label: deleteSemantics,
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}

class _RuleEditorSheet extends StatelessWidget {
  const _RuleEditorSheet({required this.controller});

  final AgentControlsController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (BuildContext context, Widget? _) => _buildSheet(context),
    );
  }

  Widget _buildSheet(BuildContext context) {
    final AgentControlsLocalizations l10n = context.agentControlsL10n;
    final EnvoySpacing spacing = context.spacing;
    final EnvoyColors colors = context.colors;
    final EnvoyTypography typography = context.typography;
    final bool editing = controller.editingRuleId != null;
    final OfflineWriteDecision decision = controller.writeDecision(
      OfflineActionKind.policyRuleMutation,
    );
    final bool canSubmit = !controller.isSavingRule && decision.isAllowed;
    final AgentControlsIssue? ruleIssue = controller.ruleIssue;
    final bool scopeFieldIssue =
        ruleIssue?.kind == AgentControlsIssueKind.ruleFriendRequired ||
        ruleIssue?.kind == AgentControlsIssueKind.ruleFriendGroupRequired;
    final List<PolicyRuleConflict> conflicts = controller.ruleConflicts;
    final String actionLabel = controller.awaitingConflictConfirmation
        ? l10n.agentControlsSaveRuleAnywayAction
        : l10n.agentControlsSaveRuleAction;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        spacing.space4,
        spacing.space4,
        spacing.space4,
        spacing.space4 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: FocusTraversalGroup(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Semantics(
                header: true,
                child: Text(
                  editing
                      ? l10n.agentControlsEditRuleTitle
                      : l10n.agentControlsCreateRuleTitle,
                  style: typography.title.copyWith(color: colors.textPrimary),
                ),
              ),
              SizedBox(height: spacing.space4),
              EnvoySelectField(
                key: const ValueKey<String>('agent-controls-rule-action-field'),
                label: l10n.agentControlsRuleActionLabel,
                value: controller.ruleActionCategoryDraft.wire,
                enabled: !controller.isSavingRule,
                options: <EnvoySelectOption>[
                  for (final PolicyActionCategory category
                      in PolicyActionCategory.values)
                    EnvoySelectOption(
                      value: category.wire,
                      label: agentControlsActionLabel(l10n, category),
                    ),
                ],
                onChanged: (String value) {
                  final PolicyActionCategory? category =
                      PolicyActionCategory.byWire[value];
                  if (category != null) {
                    controller.setRuleActionCategory(category);
                  }
                },
              ),
              SizedBox(height: spacing.space3),
              EnvoySelectField(
                key: const ValueKey<String>('agent-controls-rule-scope-field'),
                label: l10n.agentControlsRuleScopeLabel,
                value: controller.ruleScopeTypeDraft.wire,
                enabled: !controller.isSavingRule,
                options: <EnvoySelectOption>[
                  for (final PolicyScopeType scope in PolicyScopeType.values)
                    EnvoySelectOption(
                      value: scope.wire,
                      label: agentControlsScopeLabel(l10n, scope),
                    ),
                ],
                onChanged: (String value) {
                  final PolicyScopeType? scope = PolicyScopeType.byWire[value];
                  if (scope != null) {
                    controller.setRuleScopeType(scope);
                  }
                },
              ),
              if (controller.ruleScopeTypeDraft == PolicyScopeType.friend) ...[
                SizedBox(height: spacing.space3),
                _buildFriendPicker(l10n, scopeFieldIssue),
              ],
              if (controller.ruleScopeTypeDraft ==
                  PolicyScopeType.friendGroup) ...[
                SizedBox(height: spacing.space3),
                _buildGroupPicker(l10n, scopeFieldIssue),
              ],
              if (controller.ruleScopeTypeDraft ==
                  PolicyScopeType.allFriends) ...[
                SizedBox(height: spacing.space2),
                Text(
                  l10n.agentControlsRuleAllFriendsNote,
                  style: typography.caption.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
              SizedBox(height: spacing.space3),
              EnvoySelectField(
                key: const ValueKey<String>('agent-controls-rule-effect-field'),
                label: l10n.agentControlsRuleEffectLabel,
                value: controller.ruleEffectDraft.wire,
                enabled: !controller.isSavingRule,
                options: <EnvoySelectOption>[
                  for (final PolicyEffect effect in PolicyEffect.values)
                    EnvoySelectOption(
                      value: effect.wire,
                      label: agentControlsEffectLabel(l10n, effect),
                    ),
                ],
                onChanged: (String value) {
                  final PolicyEffect? effect = PolicyEffect.byWire[value];
                  if (effect != null) {
                    controller.setRuleEffect(effect);
                  }
                },
              ),
              if (conflicts.isNotEmpty) ...<Widget>[
                SizedBox(height: spacing.space4),
                for (var index = 0; index < conflicts.length; index++) ...[
                  EnvoyNoticeBanner(
                    key: ValueKey<String>(
                      'agent-controls-rule-conflict-$index',
                    ),
                    title: l10n.agentControlsConflictTitle,
                    message: l10n.agentControlsConflictMessage(
                      agentControlsRuleSummary(
                        l10n,
                        controller,
                        conflicts[index].broaderRule,
                      ),
                      agentControlsRuleSummary(
                        l10n,
                        controller,
                        conflicts[index].narrowerRule,
                      ),
                    ),
                    tone: EnvoyStatusTone.warning,
                    icon: LucideIcons.triangleAlert,
                  ),
                  if (index < conflicts.length - 1)
                    SizedBox(height: spacing.space2),
                ],
              ],
              if (ruleIssue != null && !scopeFieldIssue) ...<Widget>[
                SizedBox(height: spacing.space4),
                EnvoyNoticeBanner(
                  key: const ValueKey<String>('agent-controls-rule-error'),
                  title: l10n.agentControlsRuleErrorTitle,
                  message: agentControlsIssueMessage(l10n, ruleIssue),
                  tone: EnvoyStatusTone.danger,
                  actionLabel:
                      controller.canRetryRule &&
                          agentControlsIssueIsRetryable(ruleIssue)
                      ? context.l10n.commonRetry
                      : null,
                  onAction: controller.canRetryRule
                      ? () => unawaited(_retryRule(context))
                      : null,
                ),
              ],
              if (!decision.isAllowed) ...<Widget>[
                SizedBox(height: spacing.space4),
                EnvoyBlockedActionReason(
                  key: const ValueKey<String>(
                    'agent-controls-rule-blocked-reason',
                  ),
                  reason: agentControlsBlockedReason(
                    l10n,
                    decision.blockReason,
                  ),
                ),
              ],
              SizedBox(height: spacing.space4),
              EnvoyPrimaryButton(
                key: const ValueKey<String>('agent-controls-rule-save'),
                label: controller.isSavingRule
                    ? l10n.agentControlsSavingRule
                    : actionLabel,
                loading: controller.isSavingRule,
                onPressed: canSubmit
                    ? () => unawaited(_saveRule(context))
                    : null,
                expand: true,
              ),
              SizedBox(height: spacing.space2),
              EnvoyTextButton(
                key: const ValueKey<String>('agent-controls-rule-cancel'),
                label: context.l10n.commonCancel,
                onPressed: controller.isSavingRule
                    ? null
                    : () => Navigator.of(context).maybePop(),
                expand: true,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFriendPicker(
    AgentControlsLocalizations l10n,
    bool hasFieldIssue,
  ) {
    final List<AccountSummary> friends = controller.consentingFriends;
    final String selected = controller.ruleScopeAccountIdDraft ?? '';
    final bool known = friends.any(
      (AccountSummary friend) => friend.id == selected,
    );
    return EnvoySelectField(
      key: const ValueKey<String>('agent-controls-rule-friend-field'),
      label: l10n.agentControlsRuleFriendLabel,
      helper: l10n.agentControlsRuleFriendHelper,
      value: selected,
      enabled: !controller.isSavingRule,
      errorText:
          hasFieldIssue &&
              controller.ruleIssue?.kind ==
                  AgentControlsIssueKind.ruleFriendRequired
          ? agentControlsIssueMessage(l10n, controller.ruleIssue!)
          : null,
      options: <EnvoySelectOption>[
        EnvoySelectOption(
          value: '',
          label: l10n.agentControlsRuleFriendPlaceholder,
        ),
        for (final AccountSummary friend in friends)
          EnvoySelectOption(value: friend.id, label: friend.displayName),
        if (selected.isNotEmpty && !known)
          EnvoySelectOption(
            value: selected,
            label:
                controller.friendNameFor(selected) ??
                l10n.agentControlsUnknownFriend,
          ),
      ],
      onChanged: controller.isSavingRule
          ? null
          : (String value) => controller.setRuleScopeAccountId(value),
    );
  }

  Widget _buildGroupPicker(
    AgentControlsLocalizations l10n,
    bool hasFieldIssue,
  ) {
    final List<FriendGroupView> groups = controller.friendGroups;
    final String selected = controller.ruleScopeFriendGroupIdDraft ?? '';
    final bool known = groups.any(
      (FriendGroupView group) => group.friendGroup.id == selected,
    );
    return EnvoySelectField(
      key: const ValueKey<String>('agent-controls-rule-group-field'),
      label: l10n.agentControlsRuleFriendGroupLabel,
      helper: l10n.agentControlsRuleFriendGroupHelper,
      value: selected,
      enabled: !controller.isSavingRule,
      errorText:
          hasFieldIssue &&
              controller.ruleIssue?.kind ==
                  AgentControlsIssueKind.ruleFriendGroupRequired
          ? agentControlsIssueMessage(l10n, controller.ruleIssue!)
          : null,
      options: <EnvoySelectOption>[
        EnvoySelectOption(
          value: '',
          label: l10n.agentControlsRuleFriendGroupPlaceholder,
        ),
        for (final FriendGroupView group in groups)
          EnvoySelectOption(
            value: group.friendGroup.id,
            label: group.friendGroup.name,
          ),
        if (selected.isNotEmpty && !known)
          EnvoySelectOption(
            value: selected,
            label:
                controller.friendGroupNameFor(selected) ??
                l10n.agentControlsUnknownGroup,
          ),
      ],
      onChanged: controller.isSavingRule
          ? null
          : (String value) => controller.setRuleScopeFriendGroupId(value),
    );
  }

  Future<void> _saveRule(BuildContext context) async {
    final AgentControlsActionResult result =
        controller.awaitingConflictConfirmation
        ? await controller.confirmConflictedRule()
        : await controller.submitRule();
    if (!context.mounted) {
      return;
    }
    if (result.isSuccess) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _retryRule(BuildContext context) async {
    final AgentControlsActionResult result = await controller.retryRuleSave();
    if (!context.mounted) {
      return;
    }
    if (result.isSuccess) {
      Navigator.of(context).pop();
    }
  }
}
