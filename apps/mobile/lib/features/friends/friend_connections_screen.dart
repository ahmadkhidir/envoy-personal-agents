/// Screen 4: Friend Connections (`/friends`;
/// `docs/Envoy/screens/04-friend-connections.md`; `FEAT-002`, `FEAT-006`,
/// `FEAT-011`; `C-019`–`C-024`, `C-035`, `C-054`).
///
/// Implements the Phase 1 slice: the No friend connections route illustration,
/// friendship tabs and consent-owned list rows, exact-email invitations,
/// pending notice with cancel and resend, consent response, remove and unblock
/// actions, Safety & Help link, friend groups, and the row overflow safety
/// sheets. Friend threads list and join confirmation are Phase 3 surfaces and
/// stay out of this screen slice.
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
import 'friend_connections_controller.dart';
import 'friend_connections_sheets.dart';
import 'friends_messages.dart';
import 'l10n/friends_l10n.dart';

/// Route builder for `AppRoutes.friendConnections` (`/friends`).
Widget friendsRoute(BuildContext context, Map<String, String> parameters) {
  return const FriendConnectionsScreen();
}

class _ActionFailed implements Exception {
  const _ActionFailed();
}

/// Screen 4 Friend Connections.
class FriendConnectionsScreen extends ConsumerStatefulWidget {
  const FriendConnectionsScreen({super.key, this.controller, this.onNavigate});

  /// Optional injected controller for deterministic widget tests. When null,
  /// the screen builds one from the app providers and owns its lifecycle.
  final FriendConnectionsController? controller;

  /// Navigation callback for declared routes. Defaults to `go_router` when
  /// present.
  final ValueChanged<String>? onNavigate;

  @override
  ConsumerState<FriendConnectionsScreen> createState() =>
      _FriendConnectionsScreenState();
}

class _FriendConnectionsScreenState
    extends ConsumerState<FriendConnectionsScreen> {
  late final TextEditingController _inviteField;
  late final TextEditingController _groupNameField;
  final FocusNode _inviteFocus = FocusNode();
  late final FriendConnectionsController _controller;
  late final bool _ownsController;
  bool _drainScheduled = false;
  String? _rulesLoadingGroupId;
  String? _failedRuleGroupId;
  FriendsIssue? _failedRuleIssue;

  @override
  void initState() {
    super.initState();
    _inviteField = TextEditingController();
    _groupNameField = TextEditingController();
    final FriendConnectionsController? injected = widget.controller;
    if (injected != null) {
      _controller = injected;
      _ownsController = false;
    } else {
      _controller = FriendConnectionsController(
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
    _inviteField.dispose();
    _groupNameField.dispose();
    _inviteFocus.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) {
      return;
    }
    if (_controller.inlineIssue == null) {
      _failedRuleGroupId = null;
      _failedRuleIssue = null;
    }
    _syncFields();
    setState(() {});
    _scheduleDrainFeedback();
  }

  void _syncFields() {
    _syncText(_inviteField, _controller.inviteEmail);
    _syncText(_groupNameField, _controller.groupNameDraft);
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
    FriendsFeedback? latest;
    while (true) {
      final FriendsFeedback? next = _controller.takeFeedback();
      if (next == null) {
        break;
      }
      latest = next;
    }
    if (latest == null) {
      return;
    }
    final FriendsLocalizations l10n = context.friendsL10n;
    ScaffoldMessenger.of(context).clearSnackBars();
    EnvoyFeedback.show(
      context,
      message: friendConnectionsFeedbackMessage(l10n, latest),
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

  void _openSafetyHelp() {
    _navigate(AppRoutes.safetyHelp);
  }

  void _openInviteComposer() {
    _controller.setInviteComposerOpen(true);
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      if (mounted) {
        _inviteFocus.requestFocus();
      }
    });
  }

  void _toggleInviteComposer() {
    final bool open = _controller.isInviteComposerOpen;
    if (open) {
      _controller.setInviteComposerOpen(false);
      return;
    }
    _openInviteComposer();
  }

  Future<void> _submitInvite() async {
    if (_controller.isInviting ||
        !_controller.canWrite(OfflineActionKind.ordinaryServerMutation)) {
      return;
    }
    final FriendActionResult result = await _controller.submitInvite();
    if (!mounted) {
      return;
    }
    if (result.isSuccess) {
      _inviteFocus.unfocus();
    }
  }

  Future<void> _openOverflow(FriendshipView view) async {
    final FriendshipView current =
        _controller.friendshipById(view.friendship.id) ?? view;
    final FriendsLocalizations l10n = context.friendsL10n;
    final OfflineWriteDecision decision = _controller.writeDecision(
      OfflineActionKind.safetyMutation,
    );
    final FriendOverflowAction? action = await showFriendsSheet(
      context,
      FriendOverflowSheet(
        displayName: current.otherAccount.displayName,
        canRemoveFriend: current.friendship.status == FriendshipStatus.active,
        blockedReason: decision.isAllowed
            ? null
            : friendConnectionsBlockedReason(l10n, decision.blockReason),
      ),
    );
    if (!mounted || action == null) {
      return;
    }
    switch (action) {
      case FriendOverflowAction.removeFriend:
        await _confirmRemoveFriend(_currentView(current));
      case FriendOverflowAction.blockOrWithdraw:
        await showFriendsSheet<bool>(
          context,
          BlockOrWithdrawSheet(
            controller: _controller,
            view: _currentView(current),
          ),
        );
      case FriendOverflowAction.reportAndBlock:
        await showFriendsSheet<bool>(
          context,
          ReportAndBlockSheet(
            controller: _controller,
            view: _currentView(current),
          ),
        );
    }
  }

  FriendshipView _currentView(FriendshipView fallback) {
    return _controller.friendshipById(fallback.friendship.id) ?? fallback;
  }

  Future<void> _confirmRemoveFriend(FriendshipView view) async {
    final FriendsLocalizations l10n = context.friendsL10n;
    final String name = view.otherAccount.displayName;
    final OfflineWriteDecision decision = _controller.writeDecision(
      OfflineActionKind.safetyMutation,
    );
    final bool offline = _controller.isOffline;
    await showEnvoyDestructiveConfirmation(
      context,
      title: l10n.friendsRemoveConfirmTitle(name),
      message: l10n.friendsRemoveConfirmMessage(name),
      consequence: l10n.friendsRemoveConfirmConsequence,
      confirmLabel: l10n.friendsRemoveConfirmAction,
      errorMessage: l10n.friendsRemoveConfirmError(name),
      isOffline: !decision.isAllowed,
      offlineReason: offline
          ? l10n.friendsRemoveOfflineReason
          : friendConnectionsBlockedReason(l10n, decision.blockReason),
      onConfirm: () async {
        final FriendActionResult result = await _controller.removeFriend(
          view.friendship.id,
        );
        if (!result.isSuccess) {
          throw const _ActionFailed();
        }
      },
    );
  }

  Future<void> _openResendSheet(FriendshipView view) async {
    await showFriendsSheet<bool>(
      context,
      ResendInviteSheet(controller: _controller, view: _currentView(view)),
    );
  }

  Future<void> _confirmDeleteGroup(FriendGroupView group) async {
    if (_rulesLoadingGroupId != null) {
      return;
    }
    final String groupId = group.friendGroup.id;
    if (_controller.isOffline) {
      await _showDeleteGroupConfirmation(group, rules: null);
      return;
    }
    setState(() {
      _rulesLoadingGroupId = groupId;
      _failedRuleGroupId = null;
      _failedRuleIssue = null;
    });
    final List<PolicyRule>? rules;
    try {
      rules = await _controller.loadScopedPolicyRules(groupId);
    } finally {
      if (mounted) {
        setState(() => _rulesLoadingGroupId = null);
      }
    }
    if (!mounted) {
      return;
    }
    if (rules == null) {
      setState(() {
        _failedRuleGroupId = groupId;
        _failedRuleIssue = _controller.inlineIssue;
      });
      return;
    }
    await _showDeleteGroupConfirmation(group, rules: rules);
  }

  Future<void> _showDeleteGroupConfirmation(
    FriendGroupView group, {
    required List<PolicyRule>? rules,
  }) async {
    final FriendsLocalizations l10n = context.friendsL10n;
    final String name = group.friendGroup.name;
    final OfflineWriteDecision decision = _controller.writeDecision(
      OfflineActionKind.confirmation,
    );
    final bool offline = _controller.isOffline;
    await showEnvoyDestructiveConfirmation(
      context,
      title: l10n.friendsGroupDeleteConfirmTitle(name),
      message: l10n.friendsGroupDeleteConfirmMessage(name),
      consequence: rules == null ? null : _groupDeleteConsequence(l10n, rules),
      confirmLabel: l10n.friendsGroupDeleteConfirmAction,
      errorMessage: l10n.friendsGroupDeleteError(name),
      isOffline: !decision.isAllowed,
      offlineReason: offline
          ? l10n.friendsGroupDeleteOfflineReason
          : friendConnectionsBlockedReason(l10n, decision.blockReason),
      onConfirm: () async {
        final FriendActionResult result = await _controller.deleteFriendGroup(
          group.friendGroup.id,
        );
        if (!result.isSuccess) {
          throw const _ActionFailed();
        }
      },
    );
  }

  Future<void> _retryInlineAction() async {
    final bool retryingRules =
        _failedRuleGroupId != null &&
        _failedRuleIssue != null &&
        identical(_failedRuleIssue, _controller.inlineIssue);
    final String? failedGroupId = retryingRules ? _failedRuleGroupId : null;
    if (failedGroupId == null) {
      await _controller.retryInlineAction();
      return;
    }
    FriendGroupView? group;
    for (final FriendGroupView candidate in _controller.friendGroups) {
      if (candidate.friendGroup.id == failedGroupId) {
        group = candidate;
        break;
      }
    }
    _failedRuleGroupId = null;
    _failedRuleIssue = null;
    _controller.clearInlineIssue();
    if (!mounted) {
      return;
    }
    if (group == null) {
      return;
    }
    await _confirmDeleteGroup(group);
  }

  String _groupDeleteConsequence(
    FriendsLocalizations l10n,
    List<PolicyRule> rules,
  ) {
    final List<String> lines = <String>[];
    if (rules.isEmpty) {
      lines.add(l10n.friendsGroupDeleteNoRules);
    } else {
      lines.add(l10n.friendsGroupDeleteRulesIntro);
      for (final PolicyRule rule in rules) {
        lines.add(
          l10n.friendsGroupDeleteRuleLine(
            friendConnectionsRuleActionLabel(l10n, rule.actionCategory),
            friendConnectionsRuleEffectLabel(l10n, rule.effect),
          ),
        );
      }
    }
    lines.add('');
    lines.add(l10n.friendsGroupDeleteConsequence);
    return lines.join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final FriendsLocalizations l10n = context.friendsL10n;
    final EnvoyLocalizations sharedL10n = context.l10n;
    final EnvoySpacing spacing = context.spacing;

    return EnvoyNavigationShell(
      title: l10n.friendsTitle,
      selectedRoute: AppRoutes.friendConnections,
      onNavigate: _navigate,
      scrollable: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ..._buildStatusNotices(context, l10n, sharedL10n),
          _buildTopActions(context, l10n, sharedL10n),
          if (_controller.isInviteComposerOpen) ...<Widget>[
            SizedBox(height: spacing.space3),
            _buildInviteComposer(context, l10n, sharedL10n),
          ],
          SizedBox(height: spacing.space4),
          _buildContent(context, l10n, sharedL10n),
        ],
      ),
    );
  }

  List<Widget> _buildStatusNotices(
    BuildContext context,
    FriendsLocalizations l10n,
    EnvoyLocalizations sharedL10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    final List<Widget> notices = <Widget>[];
    if (_controller.isOffline) {
      notices.add(
        EnvoyNoticeBanner(
          title: l10n.friendsOfflineTitle,
          message: _controller.hasLoaded
              ? l10n.friendsOfflineMessage
              : l10n.friendsOfflineNoCacheMessage,
          tone: EnvoyStatusTone.warning,
          icon: LucideIcons.wifiOff,
          liveRegion: false,
        ),
      );
      notices.add(SizedBox(height: spacing.space2));
      notices.add(
        EnvoyBlockedActionReason(reason: l10n.friendsOfflineBlockedReason),
      );
      notices.add(SizedBox(height: spacing.space4));
    } else if (_controller.hasLoaded &&
        !_controller.isLoading &&
        !_controller.canWrite(OfflineActionKind.consent)) {
      final OfflineWriteDecision decision = _controller.writeDecision(
        OfflineActionKind.consent,
      );
      notices.add(
        EnvoyBlockedActionReason(
          reason: friendConnectionsBlockedReason(l10n, decision.blockReason),
        ),
      );
      notices.add(SizedBox(height: spacing.space3));
    }

    final FriendsIssue? loadIssue = _controller.loadIssue;
    if (loadIssue != null && _controller.hasLoaded) {
      notices.add(
        EnvoyNoticeBanner(
          title: l10n.friendsRefreshErrorTitle,
          message: friendConnectionsIssueMessage(l10n, loadIssue),
          tone: EnvoyStatusTone.danger,
          actionLabel: !_controller.isLoading && !_controller.isOffline
              ? sharedL10n.commonRetry
              : null,
          onAction: !_controller.isLoading && !_controller.isOffline
              ? () => unawaited(_controller.refresh())
              : null,
        ),
      );
      notices.add(SizedBox(height: spacing.space3));
    }

    final FriendsIssue? inlineIssue = _controller.inlineIssue;
    if (inlineIssue != null && _controller.hasLoaded) {
      final bool canRetry =
          _controller.canRetryInlineIssue &&
          friendConnectionsIssueIsRetryable(inlineIssue) &&
          !_controller.isLoading &&
          !_controller.isOffline;
      notices.add(
        EnvoyNoticeBanner(
          title: l10n.friendsActionErrorTitle,
          message: friendConnectionsIssueMessage(l10n, inlineIssue),
          tone: EnvoyStatusTone.danger,
          actionLabel: canRetry ? sharedL10n.commonRetry : null,
          onAction: canRetry ? () => unawaited(_retryInlineAction()) : null,
        ),
      );
      notices.add(SizedBox(height: spacing.space3));
    }
    return notices;
  }

  Widget _buildTopActions(
    BuildContext context,
    FriendsLocalizations l10n,
    EnvoyLocalizations sharedL10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    final bool offline = _controller.isOffline;
    final bool composerOpen = _controller.isInviteComposerOpen;
    return Wrap(
      spacing: spacing.space2,
      runSpacing: spacing.space2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        EnvoySecondaryButton(
          label: composerOpen
              ? l10n.friendsCloseInviteAction
              : l10n.friendsInviteAction,
          icon: composerOpen ? LucideIcons.x : LucideIcons.userPlus,
          onPressed: offline || _controller.isInviting
              ? null
              : _toggleInviteComposer,
        ),
        EnvoyTextButton(
          label: l10n.friendsSafetyHelpAction,
          icon: LucideIcons.lifeBuoy,
          onPressed: _openSafetyHelp,
        ),
      ],
    );
  }

  Widget _buildInviteComposer(
    BuildContext context,
    FriendsLocalizations l10n,
    EnvoyLocalizations sharedL10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final bool offline = _controller.isOffline;
    final bool inviting = _controller.isInviting;
    final OfflineWriteDecision decision = _controller.writeDecision(
      OfflineActionKind.ordinaryServerMutation,
    );
    final bool canInvite = !inviting && decision.isAllowed;
    final FriendsIssue? inviteIssue = _controller.inviteIssue;
    final bool showInviteRetry =
        inviteIssue != null &&
        _controller.inviteRetryAvailable &&
        friendConnectionsIssueIsRetryable(inviteIssue) &&
        canInvite;
    final String blockedReason = offline
        ? l10n.friendsInviteOfflineBlocked
        : friendConnectionsBlockedReason(l10n, decision.blockReason);

    return EnvoyCard(
      key: const ValueKey<String>('friends-invite-composer'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            l10n.friendsInviteHeading,
            style: context.typography.heading.copyWith(
              color: colors.textPrimary,
            ),
          ),
          SizedBox(height: spacing.space2),
          Text(
            l10n.friendsInviteIntro,
            style: context.typography.body.copyWith(
              color: colors.textSecondary,
            ),
          ),
          if (offline) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              title: l10n.friendsOfflineTitle,
              message: l10n.friendsInviteOfflineDraft,
              tone: EnvoyStatusTone.warning,
              icon: LucideIcons.wifiOff,
              liveRegion: false,
            ),
          ],
          if (inviteIssue != null) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              title: l10n.friendsInviteErrorTitle,
              message: friendConnectionsIssueMessage(l10n, inviteIssue),
              tone: EnvoyStatusTone.danger,
              actionLabel: showInviteRetry ? sharedL10n.commonRetry : null,
              onAction: showInviteRetry ? _submitInvite : null,
            ),
          ],
          SizedBox(height: spacing.space3),
          EnvoyTextField(
            key: const ValueKey<String>('friends-invite-email'),
            label: l10n.friendsInviteEmailLabel,
            helper: l10n.friendsInviteEmailHelper,
            controller: _inviteField,
            focusNode: _inviteFocus,
            enabled: !inviting,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            autofillHints: const <String>[AutofillHints.email],
            autocorrect: false,
            onChanged: _controller.updateInviteEmail,
            onSubmitted: (_) => _submitInvite(),
          ),
          SizedBox(height: spacing.space4),
          EnvoyPrimaryButton(
            label: l10n.friendsInviteSubmit,
            loading: inviting,
            onPressed: canInvite ? _submitInvite : null,
            expand: true,
          ),
          if (!decision.isAllowed) ...<Widget>[
            SizedBox(height: spacing.space2),
            EnvoyBlockedActionReason(reason: blockedReason),
          ],
        ],
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    FriendsLocalizations l10n,
    EnvoyLocalizations sharedL10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    if (!_controller.hasLoaded) {
      if (_controller.isOffline) {
        return _buildOfflineUnavailable(context, l10n);
      }
      if (_controller.loadIssue != null) {
        return EnvoyCard(
          child: EnvoyErrorView(
            title: l10n.friendsLoadErrorTitle,
            message: friendConnectionsIssueMessage(
              l10n,
              _controller.loadIssue!,
            ),
            retryLabel: sharedL10n.commonRetry,
            onRetry: _controller.isLoading
                ? null
                : () => unawaited(_controller.refresh()),
          ),
        );
      }
      return EnvoyCard(child: EnvoyLoadingView(message: l10n.friendsLoading));
    }

    final bool empty = _controller.allFriendships.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (_controller.isRefreshing) ...<Widget>[
          Semantics(
            liveRegion: true,
            label: l10n.friendsLoading,
            child: ExcludeSemantics(
              child: ClipRRect(
                borderRadius: context.radii.full,
                child: const LinearProgressIndicator(),
              ),
            ),
          ),
          SizedBox(height: spacing.space3),
        ],
        if (empty)
          _buildFriendshipEmpty(context, l10n)
        else ...<Widget>[
          _buildTabs(context, l10n),
          if (_controller.sentPendingCount > 0) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              title: l10n.friendsPendingTitle,
              message: l10n.friendsPendingMessage(_controller.sentPendingCount),
              tone: EnvoyStatusTone.info,
              icon: LucideIcons.hourglass,
              liveRegion: false,
            ),
          ],
          SizedBox(height: spacing.space3),
          _buildFriendshipList(context, l10n),
        ],
        SizedBox(height: spacing.space6),
        _buildGroupsSection(context, l10n, sharedL10n),
      ],
    );
  }

  Widget _buildOfflineUnavailable(
    BuildContext context,
    FriendsLocalizations l10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    return EnvoyCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            LucideIcons.wifiOff,
            size: context.sizing.iconLg,
            color: colors.neutral700,
          ),
          SizedBox(height: spacing.space3),
          Text(
            l10n.friendsOfflineTitle,
            textAlign: TextAlign.center,
            style: context.typography.heading.copyWith(
              color: colors.textPrimary,
            ),
          ),
          SizedBox(height: spacing.space1),
          Text(
            l10n.friendsOfflineNoCacheMessage,
            textAlign: TextAlign.center,
            style: context.typography.body.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFriendshipEmpty(
    BuildContext context,
    FriendsLocalizations l10n,
  ) {
    final bool offline = _controller.isOffline;
    return EnvoyEmptyView(
      illustration: EnvoyRouteAsset.noFriendConnectionsRoute,
      title: l10n.friendsEmptyTitle,
      message: l10n.friendsEmptyMessage,
      actionLabel: l10n.friendsInviteAction,
      onAction: offline ? null : _openInviteComposer,
    );
  }

  Widget _buildTabs(BuildContext context, FriendsLocalizations l10n) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SegmentedButton<FriendConnectionsTab>(
        showSelectedIcon: false,
        segments: <ButtonSegment<FriendConnectionsTab>>[
          ButtonSegment<FriendConnectionsTab>(
            value: FriendConnectionsTab.all,
            label: Text(l10n.friendsTabAll),
          ),
          ButtonSegment<FriendConnectionsTab>(
            value: FriendConnectionsTab.received,
            label: Text(l10n.friendsTabReceived),
          ),
          ButtonSegment<FriendConnectionsTab>(
            value: FriendConnectionsTab.sent,
            label: Text(l10n.friendsTabSent),
          ),
        ],
        selected: <FriendConnectionsTab>{_controller.selectedTab},
        onSelectionChanged: (Set<FriendConnectionsTab> selected) {
          if (selected.isEmpty) {
            return;
          }
          _controller.selectTab(selected.first);
        },
      ),
    );
  }

  Widget _buildFriendshipList(BuildContext context, FriendsLocalizations l10n) {
    final EnvoySpacing spacing = context.spacing;
    final List<FriendshipView> visible = _controller.visibleFriendships;
    if (visible.isEmpty) {
      return _buildFilteredEmpty(context, l10n);
    }
    return Column(
      key: ValueKey<String>('friends-list-${_controller.selectedTab.name}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (var index = 0; index < visible.length; index++) ...<Widget>[
          _FriendshipCard(
            key: ValueKey<String>('friendship-${visible[index].friendship.id}'),
            view: visible[index],
            controller: _controller,
            onOpenOverflow: () => _openOverflow(visible[index]),
            onOpenResend: () => _openResendSheet(visible[index]),
          ),
          if (index < visible.length - 1) SizedBox(height: spacing.space3),
        ],
      ],
    );
  }

  Widget _buildFilteredEmpty(BuildContext context, FriendsLocalizations l10n) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final String title;
    final String message;
    switch (_controller.selectedTab) {
      case FriendConnectionsTab.all:
        title = l10n.friendsEmptyTitle;
        message = l10n.friendsEmptyMessage;
      case FriendConnectionsTab.received:
        title = l10n.friendsFilteredEmptyReceivedTitle;
        message = l10n.friendsFilteredEmptyReceivedMessage;
      case FriendConnectionsTab.sent:
        title = l10n.friendsFilteredEmptySentTitle;
        message = l10n.friendsFilteredEmptySentMessage;
    }
    return EnvoyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ExcludeSemantics(
            child: Icon(
              LucideIcons.inbox,
              size: context.sizing.iconLg,
              color: colors.lagoon700,
            ),
          ),
          SizedBox(height: spacing.space3),
          Text(
            title,
            textAlign: TextAlign.center,
            style: context.typography.heading.copyWith(
              color: colors.textPrimary,
            ),
          ),
          SizedBox(height: spacing.space2),
          Text(
            message,
            textAlign: TextAlign.center,
            style: context.typography.body.copyWith(
              color: colors.textSecondary,
            ),
          ),
          if (_controller.selectedTab != FriendConnectionsTab.all) ...<Widget>[
            SizedBox(height: spacing.space4),
            EnvoySecondaryButton(
              label: l10n.friendsViewAllAction,
              onPressed: () => _controller.selectTab(FriendConnectionsTab.all),
              expand: true,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildGroupsSection(
    BuildContext context,
    FriendsLocalizations l10n,
    EnvoyLocalizations sharedL10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final bool saving = _controller.isSavingGroup;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          spacing: spacing.space2,
          runSpacing: spacing.space2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Semantics(
              header: true,
              child: Text(
                l10n.friendsGroupsHeading,
                style: context.typography.title.copyWith(
                  color: colors.textPrimary,
                ),
              ),
            ),
            EnvoyTextButton(
              label: l10n.friendsNewGroupAction,
              icon: LucideIcons.folderPlus,
              onPressed: saving || _controller.isGroupComposerOpen
                  ? null
                  : _controller.startCreateGroup,
            ),
          ],
        ),
        SizedBox(height: spacing.space2),
        if (_controller.isGroupComposerOpen) ...<Widget>[
          _buildGroupComposer(context, l10n, sharedL10n),
          SizedBox(height: spacing.space3),
        ],
        if (_controller.friendGroups.isEmpty)
          _buildGroupsEmpty(context, l10n)
        else
          for (
            var index = 0;
            index < _controller.friendGroups.length;
            index++
          ) ...<Widget>[
            _FriendGroupCard(
              key: ValueKey<String>(
                'friend-group-${_controller.friendGroups[index].friendGroup.id}',
              ),
              group: _controller.friendGroups[index],
              controller: _controller,
              rulesLoading:
                  _rulesLoadingGroupId ==
                  _controller.friendGroups[index].friendGroup.id,
              onDelete: () =>
                  _confirmDeleteGroup(_controller.friendGroups[index]),
            ),
            if (index < _controller.friendGroups.length - 1)
              SizedBox(height: spacing.space3),
          ],
      ],
    );
  }

  Widget _buildGroupsEmpty(BuildContext context, FriendsLocalizations l10n) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final bool canWrite = _controller.canWrite(
      OfflineActionKind.ordinaryServerMutation,
    );
    return EnvoyCard(
      key: const ValueKey<String>('friends-groups-empty'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ExcludeSemantics(
            child: Icon(
              LucideIcons.users,
              size: context.sizing.iconLg,
              color: colors.lagoon700,
            ),
          ),
          SizedBox(height: spacing.space3),
          Text(
            l10n.friendsGroupsEmptyTitle,
            textAlign: TextAlign.center,
            style: context.typography.heading.copyWith(
              color: colors.textPrimary,
            ),
          ),
          SizedBox(height: spacing.space2),
          Text(
            l10n.friendsGroupsEmptyMessage,
            textAlign: TextAlign.center,
            style: context.typography.body.copyWith(
              color: colors.textSecondary,
            ),
          ),
          SizedBox(height: spacing.space4),
          EnvoySecondaryButton(
            label: l10n.friendsCreateGroupAction,
            onPressed: canWrite ? _controller.startCreateGroup : null,
            expand: true,
          ),
        ],
      ),
    );
  }

  Widget _buildGroupComposer(
    BuildContext context,
    FriendsLocalizations l10n,
    EnvoyLocalizations sharedL10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final bool editing = _controller.editingGroupId != null;
    final bool offline = _controller.isOffline;
    final bool saving = _controller.isSavingGroup;
    final List<AccountSummary> candidates = _controller.consentingFriends;
    final OfflineWriteDecision decision = _controller.writeDecision(
      OfflineActionKind.ordinaryServerMutation,
    );
    final bool canSave = decision.isAllowed && !saving;
    final FriendsIssue? groupIssue = _controller.groupIssue;
    final bool showGroupRetry =
        groupIssue != null &&
        _controller.groupRetryAvailable &&
        friendConnectionsIssueIsRetryable(groupIssue) &&
        canSave;
    final FriendsIssue? nameIssue = _controller.groupNameIssue;
    final String blockedReason = offline
        ? l10n.friendsGroupOfflineReason
        : friendConnectionsBlockedReason(l10n, decision.blockReason);

    return EnvoyCard(
      key: const ValueKey<String>('friends-group-composer'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            editing
                ? l10n.friendsGroupEditHeading
                : l10n.friendsGroupCreateHeading,
            style: context.typography.heading.copyWith(
              color: colors.textPrimary,
            ),
          ),
          if (!decision.isAllowed) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyBlockedActionReason(reason: blockedReason),
          ],
          if (groupIssue != null) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              title: l10n.friendsActionErrorTitle,
              message: friendConnectionsIssueMessage(l10n, groupIssue),
              tone: EnvoyStatusTone.danger,
              actionLabel: showGroupRetry ? sharedL10n.commonRetry : null,
              onAction: showGroupRetry
                  ? () => unawaited(_controller.saveGroup())
                  : null,
            ),
          ],
          SizedBox(height: spacing.space3),
          EnvoyTextField(
            key: const ValueKey<String>('friends-group-name'),
            label: l10n.friendsGroupNameLabel,
            controller: _groupNameField,
            enabled: !saving,
            maxLength: 50,
            errorText: nameIssue == null
                ? null
                : friendConnectionsIssueMessage(l10n, nameIssue),
            onChanged: _controller.updateGroupName,
          ),
          SizedBox(height: spacing.space3),
          Text(
            l10n.friendsGroupMembersHeading,
            style: context.typography.label.copyWith(color: colors.textPrimary),
          ),
          SizedBox(height: spacing.space1),
          if (candidates.isEmpty)
            Text(
              l10n.friendsGroupNoEligibleMembers,
              style: context.typography.caption.copyWith(
                color: colors.textSecondary,
              ),
            )
          else
            Material(
              type: MaterialType.transparency,
              child: Column(
                children: <Widget>[
                  for (final AccountSummary friend in candidates)
                    EnvoyCheckboxRow(
                      key: ValueKey<String>(
                        'friends-group-member-${friend.id}',
                      ),
                      title: friend.displayName,
                      value: _controller.selectedMemberIds.contains(friend.id),
                      onChanged: saving || !decision.isAllowed
                          ? null
                          : (bool selected) => _controller.toggleGroupMember(
                              friend.id,
                              selected,
                            ),
                    ),
                ],
              ),
            ),
          SizedBox(height: spacing.space4),
          EnvoyPrimaryButton(
            label: l10n.friendsGroupSaveAction,
            loading: saving,
            onPressed: canSave
                ? () => unawaited(_controller.saveGroup())
                : null,
            expand: true,
          ),
          SizedBox(height: spacing.space2),
          EnvoySecondaryButton(
            label: sharedL10n.commonCancel,
            onPressed: saving ? null : _controller.closeGroupComposer,
            expand: true,
          ),
        ],
      ),
    );
  }
}

class _FriendGroupCard extends StatelessWidget {
  const _FriendGroupCard({
    super.key,
    required this.group,
    required this.controller,
    required this.rulesLoading,
    required this.onDelete,
  });

  final FriendGroupView group;
  final FriendConnectionsController controller;
  final bool rulesLoading;
  final Future<void> Function() onDelete;

  @override
  Widget build(BuildContext context) {
    final FriendsLocalizations l10n = context.friendsL10n;
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final bool busy = controller.isGroupBusy(group.friendGroup.id);
    final List<String> names = group.members
        .map((FriendGroupMemberView member) => member.member.displayName)
        .toList(growable: false);
    final String membersText = names.isEmpty
        ? l10n.friendsGroupNoMembers
        : l10n.friendsGroupMembers(names.join(', '));
    return EnvoyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            group.friendGroup.name,
            style: context.typography.heading.copyWith(
              color: colors.textPrimary,
            ),
          ),
          SizedBox(height: spacing.space1),
          Text(
            membersText,
            style: context.typography.body.copyWith(
              color: colors.textSecondary,
            ),
          ),
          SizedBox(height: spacing.space3),
          Wrap(
            spacing: spacing.space2,
            runSpacing: spacing.space2,
            children: <Widget>[
              EnvoySecondaryButton(
                label: l10n.friendsGroupEditAction,
                onPressed: busy ? null : () => controller.startEditGroup(group),
              ),
              EnvoyTextButton(
                label: l10n.friendsGroupDeleteAction,
                loading: rulesLoading,
                onPressed: busy || rulesLoading
                    ? null
                    : () => unawaited(onDelete()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FriendshipCard extends StatelessWidget {
  const _FriendshipCard({
    super.key,
    required this.view,
    required this.controller,
    required this.onOpenOverflow,
    required this.onOpenResend,
  });

  final FriendshipView view;
  final FriendConnectionsController controller;
  final VoidCallback onOpenOverflow;
  final VoidCallback onOpenResend;

  @override
  Widget build(BuildContext context) {
    final FriendsLocalizations l10n = context.friendsL10n;
    final EnvoyLocalizations sharedL10n = context.l10n;
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;
    final Friendship friendship = view.friendship;
    final String name = view.otherAccount.displayName;
    final bool busy = controller.isFriendBusy(friendship.id);
    final bool receivedPending = controller.isReceivedPending(view);
    final bool sentPending = controller.isSentPending(view);
    final bool active = friendship.status == FriendshipStatus.active;
    final bool blocked = friendship.status == FriendshipStatus.blocked;
    final bool blockedByMe = controller.blockedByActingOwner(view);
    final bool canConsent = controller.canWrite(OfflineActionKind.consent);
    final bool canInviteAction = controller.canWrite(
      OfflineActionKind.ordinaryServerMutation,
    );
    final bool canSafety = controller.canWrite(
      OfflineActionKind.safetyMutation,
    );
    final ({String label, EnvoyStatusTone tone, IconData icon}) status =
        _statusAppearance(context, l10n, blockedByMe);
    final String ownConsent = friendConnectionsConsentLabel(
      l10n,
      controller.ownConsent(view),
    );
    final String otherConsent = friendConnectionsConsentLabel(
      l10n,
      controller.otherConsent(view),
    );

    return EnvoyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ExcludeSemantics(
                child: SizedBox(
                  width: sizing.controlTouchMin,
                  height: sizing.controlTouchMin,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.surfaceSecondary,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        _initials(name),
                        style: context.typography.label.copyWith(
                          color: colors.lagoon900,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(width: spacing.space3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      name,
                      style: context.typography.heading.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                    SizedBox(height: spacing.space1),
                    Text(
                      _relationshipLabel(l10n, name),
                      style: context.typography.caption.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              EnvoyIconButton(
                icon: LucideIcons.moreHorizontal,
                label: l10n.friendsActionsFor(name),
                onPressed: busy ? null : onOpenOverflow,
              ),
            ],
          ),
          SizedBox(height: spacing.space3),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: EnvoyStatusPill(
              label: status.label,
              tone: status.tone,
              icon: status.icon,
            ),
          ),
          SizedBox(height: spacing.space3),
          _ConsentLine(label: l10n.friendsYourConsent, value: ownConsent),
          SizedBox(height: spacing.space1),
          _ConsentLine(
            label: l10n.friendsOtherConsent(name),
            value: otherConsent,
          ),
          if (busy) ...<Widget>[
            SizedBox(height: spacing.space3),
            _FriendsProgressRow(label: sharedL10n.commonWorking),
          ],
          if (receivedPending) ...<Widget>[
            SizedBox(height: spacing.space3),
            Divider(color: colors.border),
            SizedBox(height: spacing.space2),
            Semantics(
              header: true,
              child: Text(
                l10n.friendsConsentResponseHeading,
                style: context.typography.label.copyWith(
                  color: colors.textPrimary,
                ),
              ),
            ),
            SizedBox(height: spacing.space1),
            Material(
              type: MaterialType.transparency,
              child: RadioGroup<ConsentChoice>(
                groupValue: controller.consentChoiceFor(friendship.id),
                onChanged: (ConsentChoice? value) {
                  if (value == null || busy || !canConsent) {
                    return;
                  }
                  controller.selectConsentChoice(friendship.id, value);
                },
                child: Column(
                  children: <Widget>[
                    for (final ConsentChoice choice in ConsentChoice.values)
                      RadioListTile<ConsentChoice>(
                        key: ValueKey<String>(
                          'friends-consent-${friendship.id}-${choice.name}',
                        ),
                        value: choice,
                        enabled: !busy && canConsent,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        dense: true,
                        activeColor: colors.lagoon700,
                        title: Text(
                          _consentChoiceLabel(l10n, choice),
                          style: context.typography.body.copyWith(
                            color: busy || !canConsent
                                ? colors.neutral500
                                : colors.textPrimary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            SizedBox(height: spacing.space2),
            EnvoyPrimaryButton(
              label: l10n.friendsConsentRespondAction,
              loading: busy,
              onPressed: busy || !canConsent
                  ? null
                  : () => unawaited(controller.respondToConsent(friendship.id)),
            ),
          ],
          if (sentPending) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              title: l10n.friendsWaitingNoticeTitle(name),
              message: l10n.friendsWaitingNoticeMessage,
              tone: EnvoyStatusTone.warning,
              icon: LucideIcons.hourglass,
              liveRegion: false,
            ),
            SizedBox(height: spacing.space3),
            Wrap(
              spacing: spacing.space2,
              runSpacing: spacing.space2,
              children: <Widget>[
                EnvoySecondaryButton(
                  label: l10n.friendsResendAction,
                  onPressed: busy || !canInviteAction ? null : onOpenResend,
                ),
                EnvoySecondaryButton(
                  label: l10n.friendsCancelInvitationAction,
                  onPressed: busy || !canConsent
                      ? null
                      : () => unawaited(
                          controller.cancelInvitation(friendship.id),
                        ),
                ),
              ],
            ),
          ],
          if (active) ...<Widget>[
            SizedBox(height: spacing.space3),
            Text(
              l10n.friendsActiveNote,
              style: context.typography.caption.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ],
          if (blocked && blockedByMe) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoySecondaryButton(
              label: l10n.friendsUnblockAction(name),
              loading: busy,
              onPressed: busy || !canSafety
                  ? null
                  : () =>
                        unawaited(controller.unblockFriendship(friendship.id)),
            ),
          ],
          if (blocked && !blockedByMe) ...<Widget>[
            SizedBox(height: spacing.space3),
            Text(
              l10n.friendsOnlyBlockerNote,
              style: context.typography.caption.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ],
          if (friendship.status == FriendshipStatus.withdrawn) ...<Widget>[
            SizedBox(height: spacing.space3),
            Text(
              l10n.friendsWithdrawnNote(name),
              style: context.typography.caption.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  ({String label, EnvoyStatusTone tone, IconData icon}) _statusAppearance(
    BuildContext context,
    FriendsLocalizations l10n,
    bool blockedByMe,
  ) {
    final FriendshipStatus status = view.friendship.status;
    switch (status) {
      case FriendshipStatus.active:
        return (
          label: l10n.friendsStatusActive,
          tone: EnvoyStatusTone.success,
          icon: LucideIcons.circleCheck,
        );
      case FriendshipStatus.pending:
        if (controller.isReceivedPending(view)) {
          return (
            label: l10n.friendsStatusAwaitingYourResponse,
            tone: EnvoyStatusTone.info,
            icon: LucideIcons.userPlus,
          );
        }
        return (
          label: l10n.friendsStatusWaitingFor(view.otherAccount.displayName),
          tone: EnvoyStatusTone.warning,
          icon: LucideIcons.hourglass,
        );
      case FriendshipStatus.blocked:
        return (
          label: blockedByMe
              ? l10n.friendsStatusBlockedByYou
              : l10n.friendsStatusBlocked,
          tone: EnvoyStatusTone.danger,
          icon: LucideIcons.ban,
        );
      case FriendshipStatus.withdrawn:
        return (
          label: l10n.friendsStatusWithdrawn,
          tone: EnvoyStatusTone.neutral,
          icon: LucideIcons.link2Off,
        );
    }
  }

  String _relationshipLabel(FriendsLocalizations l10n, String name) {
    switch (view.friendship.status) {
      case FriendshipStatus.active:
        return l10n.friendsRelationshipActive;
      case FriendshipStatus.pending:
        return view.direction == FriendshipDirection.received
            ? l10n.friendsRelationshipInvitationFrom(name)
            : l10n.friendsRelationshipInvitationTo(name);
      case FriendshipStatus.blocked:
        return l10n.friendsRelationshipBlocked;
      case FriendshipStatus.withdrawn:
        return l10n.friendsRelationshipEnded;
    }
  }

  String _consentChoiceLabel(FriendsLocalizations l10n, ConsentChoice choice) {
    return switch (choice) {
      ConsentChoice.consent => l10n.friendsConsentAccept,
      ConsentChoice.decline => l10n.friendsConsentDecline,
      ConsentChoice.withdraw => l10n.friendsConsentWithdraw,
    };
  }

  String _initials(String name) {
    final List<String> parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((String part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      return '?';
    }
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }
}

class _ConsentLine extends StatelessWidget {
  const _ConsentLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: Text(
            label,
            style: context.typography.caption.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ),
        SizedBox(width: context.spacing.space2),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: context.typography.label.copyWith(color: colors.textPrimary),
          ),
        ),
      ],
    );
  }
}

class _FriendsProgressRow extends StatelessWidget {
  const _FriendsProgressRow({required this.label});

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
