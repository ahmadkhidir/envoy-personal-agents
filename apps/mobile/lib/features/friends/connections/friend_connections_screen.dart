/// Screen 4: Friend Connections (`/friends`;
/// `docs/Envoy/screens/04-friend-connections.md`; `FEAT-002`, `FEAT-011`).
///
/// Implements the Phase 1 slice: the No friend connections route illustration,
/// friendship tabs and consent-owned list rows, exact-email invitations,
/// pending notice with cancel/resend, consent response, remove and unblock
/// actions, safety links, friend groups, and the row overflow safety sheets.
/// Friend threads list and joining confirmation are Phase 3 surfaces and stay
/// out of this screen slice.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/app_routes.dart';
import '../../../app/app_shell.dart';
import '../../../app/app_shell_controller.dart';
import '../../../app/app_shell_gate.dart';
import '../../../core/contracts/contracts.dart';
import '../../../core/offline/offline.dart';
import '../../../theme/theme.dart';
import '../../../widgets/destructive_confirmation.dart';
import '../../../widgets/envoy_app_navigation_shell.dart';
import '../../../widgets/notice_banner.dart';
import '../../../widgets/route_illustration.dart';
import '../../../widgets/state_views.dart';
import 'friend_connections_controller.dart';
import 'friend_connections_sheets.dart';

/// Formats the destructive confirmation message for deleting a friend group,
/// naming every policy rule scoped to it (`FEAT-006`; `C-024`).
String friendGroupDeleteMessage(
  String groupName,
  List<ScopedPolicyRule> scopedRules,
) {
  const String consequence =
      'Actions those rules covered fall back to the next matching rule or '
      'deny.';
  if (scopedRules.isEmpty) {
    return 'This deletes the friend group "$groupName" and its memberships. '
        'No policy rules are scoped to this group. $consequence';
  }
  final String rules = scopedRules
      .map((ScopedPolicyRule rule) => '• ${rule.description}')
      .join('\n');
  return 'This deletes the friend group "$groupName", its memberships, and '
      'every policy rule scoped to it:\n$rules\n\n$consequence';
}

/// Screen 4: Friend Connections (`/friends`).
class FriendConnectionsScreen extends StatefulWidget {
  const FriendConnectionsScreen({
    super.key,
    required this.controller,
    this.onOpenSafetyHelp,
  });

  final FriendConnectionsController controller;

  /// Navigation boundary to Safety & Help. When omitted the screen opens the
  /// declared `/safety` route.
  final VoidCallback? onOpenSafetyHelp;

  @override
  State<FriendConnectionsScreen> createState() =>
      _FriendConnectionsScreenState();
}

class _FriendConnectionsScreenState extends State<FriendConnectionsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final TextEditingController _inviteField;
  late final TextEditingController _groupNameField;
  final FocusNode _inviteFocus = FocusNode();
  bool _drainScheduled = false;

  FriendConnectionsController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: FriendConnectionsTab.values.length,
      vsync: this,
      initialIndex: _controller.selectedTab.index,
    );
    _inviteField = TextEditingController(text: _controller.inviteEmail);
    _groupNameField = TextEditingController(text: _controller.groupNameDraft);
    _controller.addListener(_onControllerChanged);
    unawaited(_controller.initialize());
  }

  @override
  void didUpdateWidget(FriendConnectionsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _syncFields();
      _syncTab();
      unawaited(widget.controller.initialize());
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _tabController.dispose();
    _inviteField.dispose();
    _groupNameField.dispose();
    _inviteFocus.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) {
      return;
    }
    _syncFields();
    _syncTab();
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

  void _syncTab() {
    final int index = _controller.selectedTab.index;
    if (_tabController.index != index) {
      _tabController.index = index;
    }
  }

  void _scheduleDrainFeedback() {
    if (_drainScheduled) {
      return;
    }
    _drainScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _drainScheduled = false;
      _drainFeedback();
    });
  }

  void _drainFeedback() {
    if (!mounted) {
      return;
    }
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final colors = context.colors;
    final typography = context.typography;
    String? latest;
    while (true) {
      final String? message = _controller.takeFeedback();
      if (message == null) {
        break;
      }
      latest = message;
    }
    if (latest == null) {
      return;
    }
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colors.neutral900,
        content: Text(
          latest,
          style: typography.body.copyWith(color: colors.neutral100),
        ),
      ),
    );
  }

  void _openSafetyHelp() {
    final VoidCallback? callback = widget.onOpenSafetyHelp;
    if (callback != null) {
      callback();
      return;
    }
    unawaited(Navigator.of(context).pushNamed(AppRoutes.safetyHelp));
  }

  FriendshipView _currentView(FriendshipView fallback) {
    return _controller.friendshipById(fallback.friendship.id) ?? fallback;
  }

  Future<void> _openOverflow(FriendshipView view) async {
    final FriendshipView current = _currentView(view);
    const OfflineActionKind kind = OfflineActionKind.safetyMutation;
    final FriendOverflowAction? action =
        await showFriendSheet<FriendOverflowAction>(
          context,
          FriendOverflowSheet(
            displayName: current.otherAccount.displayName,
            canRemoveFriend:
                current.friendship.status == FriendshipStatus.active,
            offlineNotice: _controller.canWrite(kind)
                ? null
                : (_controller.writeBlockReason(kind) ??
                      "You're offline. Reconnect to change this connection."),
          ),
        );
    if (!mounted || action == null) {
      return;
    }
    switch (action) {
      case FriendOverflowAction.removeFriend:
        await _confirmRemoveFriend(_currentView(current));
      case FriendOverflowAction.blockOrWithdraw:
        await showFriendSheet<bool>(
          context,
          BlockOrWithdrawSheet(
            controller: _controller,
            view: _currentView(current),
          ),
        );
      case FriendOverflowAction.reportOrBlock:
        await showFriendSheet<bool>(
          context,
          ReportAndBlockSheet(
            controller: _controller,
            view: _currentView(current),
          ),
        );
    }
  }

  Future<void> _confirmRemoveFriend(FriendshipView view) async {
    final String name = view.otherAccount.displayName;
    const OfflineActionKind kind = OfflineActionKind.safetyMutation;
    final bool canWrite = _controller.canWrite(kind);
    await showEnvoyDestructiveConfirmation(
      context,
      title: 'Remove $name?',
      message:
          'This stops future personal agent contact between you and $name. '
          'To connect again later, you will both need to consent again.',
      confirmLabel: 'Remove friend',
      semanticLabel: 'Remove $name?',
      isOffline: !canWrite,
      offlineReason:
          _controller.writeBlockReason(kind) ??
          "You're offline. Reconnect to remove a friend.",
      onConfirm: () async {
        final FriendActionResult result = await _controller.removeFriend(
          view.friendship.id,
        );
        if (!result.isSuccess) {
          throw FriendActionFailure(result.message);
        }
      },
      describeError: (Object error) => error is FriendActionFailure
          ? error.message
          : "We couldn't remove that friend. Try again.",
    );
  }

  Future<void> _openResendSheet(FriendshipView view) async {
    await showFriendSheet<bool>(
      context,
      ResendInviteSheet(controller: _controller, view: _currentView(view)),
    );
  }

  Future<void> _confirmDeleteGroup(FriendGroupView group) async {
    final List<ScopedPolicyRule>? rules = await _controller
        .loadScopedPolicyRules(group.friendGroup.id);
    if (!mounted || rules == null) {
      return;
    }
    final String name = group.friendGroup.name;
    const OfflineActionKind kind = OfflineActionKind.confirmation;
    final bool canWrite = _controller.canWrite(kind);
    await showEnvoyDestructiveConfirmation(
      context,
      title: 'Delete "$name"?',
      message: friendGroupDeleteMessage(name, rules),
      confirmLabel: 'Delete friend group',
      semanticLabel: 'Delete friend group $name?',
      isOffline: !canWrite,
      offlineReason:
          _controller.writeBlockReason(kind) ??
          "You're offline. Reconnect to delete a friend group.",
      onConfirm: () async {
        final FriendActionResult result = await _controller.deleteFriendGroup(
          group.friendGroup.id,
        );
        if (!result.isSuccess) {
          throw FriendActionFailure(result.message);
        }
      },
      describeError: (Object error) => error is FriendActionFailure
          ? error.message
          : "We couldn't delete that friend group. Try again.",
    );
  }

  Future<void> _submitInvite() async {
    final FriendActionResult result = await _controller.submitInvite();
    if (!mounted) {
      return;
    }
    if (result.isSuccess) {
      _inviteFocus.unfocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final Widget content = _buildBody(context);
    final AppShellController? shell = AppShellScope.maybeOf(context);
    if (shell != null) {
      return AppShell(
        controller: shell,
        selectedDestination: EnvoyShellDestination.friends,
        title: 'Friend Connections',
        child: content,
      );
    }
    final colors = context.colors;
    final typography = context.typography;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        backgroundColor: colors.surface,
        surfaceTintColor: colors.surface,
        foregroundColor: colors.textPrimary,
        title: Text(
          'Friend Connections',
          style: typography.heading.copyWith(color: colors.textPrimary),
        ),
      ),
      body: SafeArea(top: false, child: content),
    );
  }

  Widget _buildBody(BuildContext context) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: sizing.controlPrimary * 14),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            spacing.space4,
            spacing.space4,
            spacing.space4,
            spacing.space8,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ..._buildStatusNotices(context),
              _buildTopActions(context),
              if (_controller.isInviteComposerOpen) ...<Widget>[
                SizedBox(height: spacing.space3),
                _buildInviteComposer(context),
              ],
              SizedBox(height: spacing.space3),
              _buildTabs(context),
              if (_controller.hasLoaded) ...<Widget>[
                if (_controller.sentPendingCount > 0) ...<Widget>[
                  SizedBox(height: spacing.space3),
                  _buildPendingNotice(context),
                ],
                SizedBox(height: spacing.space3),
                _buildFriendshipRegion(context),
                SizedBox(height: spacing.space6),
                _buildGroupSection(context),
              ] else ...<Widget>[
                SizedBox(height: spacing.space4),
                _buildUnloadedRegion(context),
              ],
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildStatusNotices(BuildContext context) {
    final spacing = context.spacing;
    final List<Widget> notices = <Widget>[];
    if (_controller.isOffline) {
      notices.add(
        EnvoyNoticeBanner(
          tone: EnvoyNoticeTone.neutral,
          icon: Icons.cloud_off_outlined,
          title: "You're offline",
          message: _controller.hasLoaded
              ? 'Showing saved friendships. Reconnect to invite, change '
                    'consent, or manage groups.'
              : 'Reconnect to load your friend connections.',
          liveRegion: false,
        ),
      );
    } else if (_controller.isReconciling && _controller.hasLoaded) {
      notices.add(
        const EnvoyNoticeBanner(
          tone: EnvoyNoticeTone.info,
          icon: Icons.sync_rounded,
          message: 'Refreshing your connections before changes can be saved.',
          liveRegion: false,
        ),
      );
    }
    if (_controller.loadError != null && _controller.hasLoaded) {
      notices.add(
        EnvoyNoticeBanner(
          tone: EnvoyNoticeTone.danger,
          icon: Icons.error_outline_rounded,
          title: "Couldn't refresh your connections",
          message: _controller.loadError!,
          actionLabel: _controller.isReconciling ? null : 'Try again',
          onAction: _controller.isReconciling ? null : _controller.refresh,
        ),
      );
    }
    if (_controller.inlineError != null &&
        _controller.loadError == null &&
        _controller.hasLoaded) {
      notices.add(
        EnvoyNoticeBanner(
          tone: EnvoyNoticeTone.danger,
          icon: Icons.error_outline_rounded,
          message: _controller.inlineError!,
          actionLabel: _controller.canRetryInlineError ? 'Try again' : null,
          onAction: _controller.canRetryInlineError
              ? () => unawaited(_controller.retryInlineAction())
              : null,
        ),
      );
    }
    if (notices.isEmpty) {
      return notices;
    }
    return <Widget>[
      for (var index = 0; index < notices.length; index++) ...<Widget>[
        notices[index],
        SizedBox(height: spacing.space3),
      ],
    ];
  }

  Widget _buildTopActions(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final typography = context.typography;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        return Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: spacing.space2,
          runSpacing: spacing.space2,
          children: <Widget>[
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: constraints.maxWidth),
              child: OutlinedButton(
                key: const ValueKey<String>('invite-friend-toggle'),
                onPressed: () => _controller.setInviteComposerOpen(
                  !_controller.isInviteComposerOpen,
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.lagoon700,
                  disabledForegroundColor: colors.neutral500,
                  side: BorderSide(color: colors.border),
                  minimumSize: Size(
                    sizing.controlTouchMin,
                    sizing.controlTouchMin,
                  ),
                  padding: EdgeInsets.symmetric(horizontal: spacing.space4),
                  textStyle: typography.label,
                  shape: RoundedRectangleBorder(borderRadius: radii.md),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      _controller.isInviteComposerOpen
                          ? Icons.expand_less_rounded
                          : Icons.person_add_alt_1_outlined,
                      size: sizing.iconSm,
                    ),
                    SizedBox(width: spacing.space2),
                    Flexible(
                      child: Text(
                        _controller.isInviteComposerOpen
                            ? 'Close invite'
                            : 'Invite a friend',
                        softWrap: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: constraints.maxWidth),
              child: TextButton(
                key: const ValueKey<String>('open-safety-help'),
                onPressed: _openSafetyHelp,
                style: TextButton.styleFrom(
                  foregroundColor: colors.lagoon700,
                  minimumSize: Size(
                    sizing.controlTouchMin,
                    sizing.controlTouchMin,
                  ),
                  padding: EdgeInsets.symmetric(horizontal: spacing.space3),
                  textStyle: typography.label,
                  shape: RoundedRectangleBorder(borderRadius: radii.md),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      Icons.health_and_safety_outlined,
                      size: sizing.iconSm,
                      color: colors.lagoon700,
                    ),
                    SizedBox(width: spacing.space2),
                    Flexible(
                      child: Text(
                        'Safety & help',
                        softWrap: true,
                        style: typography.label.copyWith(
                          color: colors.lagoon700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildInviteComposer(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final typography = context.typography;
    final bool offline = _controller.isOffline;
    final bool inviting = _controller.isInviting;
    final String? inviteError = _controller.inviteError;
    return Container(
      key: const ValueKey<String>('invite-composer'),
      decoration: _cardDecoration(context),
      padding: EdgeInsets.all(spacing.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(
              'Invite a friend',
              style: typography.heading.copyWith(color: colors.textPrimary),
            ),
          ),
          SizedBox(height: spacing.space2),
          Text(
            'Enter the exact email address your friend uses for Envoy. Envoy '
            'does not search for or list accounts.',
            style: typography.body.copyWith(color: colors.textSecondary),
          ),
          if (offline) ...<Widget>[
            SizedBox(height: spacing.space3),
            const EnvoyNoticeBanner(
              tone: EnvoyNoticeTone.neutral,
              icon: Icons.cloud_off_outlined,
              message:
                  "You're offline. You can type the email now, then send the "
                  'invitation after you reconnect.',
              liveRegion: false,
            ),
          ],
          SizedBox(height: spacing.space3),
          TextField(
            key: const ValueKey<String>('invite-email'),
            controller: _inviteField,
            focusNode: _inviteFocus,
            enabled: !inviting,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            autofillHints: const <String>[AutofillHints.email],
            textInputAction: TextInputAction.done,
            onChanged: _controller.updateInviteEmail,
            onSubmitted: (_) => _submitInvite(),
            style: typography.body.copyWith(color: colors.textPrimary),
            decoration: InputDecoration(
              labelText: "Friend's email",
              labelStyle: typography.body.copyWith(color: colors.textSecondary),
              helperText: 'Use the exact address they signed up with.',
              helperStyle: typography.caption.copyWith(
                color: colors.textSecondary,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: radii.md,
                borderSide: BorderSide(
                  color: colors.border,
                  width: sizing.focusRingWidth,
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: radii.md,
                borderSide: BorderSide(
                  color: colors.lagoon500,
                  width: sizing.focusRingWidth,
                ),
              ),
              disabledBorder: OutlineInputBorder(
                borderRadius: radii.md,
                borderSide: BorderSide(
                  color: colors.neutral300,
                  width: sizing.focusRingWidth,
                ),
              ),
            ),
          ),
          if (inviteError != null) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              tone: EnvoyNoticeTone.danger,
              icon: Icons.error_outline_rounded,
              message: inviteError,
              actionLabel: _controller.inviteRetryAvailable && !offline
                  ? 'Try again'
                  : null,
              onAction: _controller.inviteRetryAvailable && !offline
                  ? _submitInvite
                  : null,
            ),
          ],
          SizedBox(height: spacing.space4),
          Align(
            alignment: Alignment.centerLeft,
            child: _ActionButton(
              key: const ValueKey<String>('invite-submit'),
              label: 'Invite friend',
              busyLabel: 'Sending invite…',
              busy: inviting,
              onPressed: !offline && !inviting ? _submitInvite : null,
            ),
          ),
          if (offline) ...<Widget>[
            SizedBox(height: spacing.space2),
            Text(
              "You're offline. Reconnect to send this invitation.",
              style: typography.caption.copyWith(color: colors.danger700),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTabs(BuildContext context) {
    final colors = context.colors;
    final typography = context.typography;
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: context.radii.md,
        border: Border.all(color: colors.border),
      ),
      child: TabBar(
        key: const ValueKey<String>('friendship-tabs'),
        controller: _tabController,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        labelColor: colors.lagoon700,
        unselectedLabelColor: colors.textSecondary,
        indicatorColor: colors.lagoon700,
        dividerColor: colors.border,
        labelStyle: typography.label,
        unselectedLabelStyle: typography.label,
        overlayColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.focused)) {
            return colors.lagoon300;
          }
          if (states.contains(WidgetState.pressed)) {
            return colors.lagoon100;
          }
          return null;
        }),
        onTap: (int index) {
          _controller.selectTab(FriendConnectionsTab.values[index]);
        },
        tabs: const <Widget>[
          Tab(key: ValueKey<String>('friends-tab-all'), text: 'All'),
          Tab(key: ValueKey<String>('friends-tab-received'), text: 'Received'),
          Tab(key: ValueKey<String>('friends-tab-sent'), text: 'Sent'),
        ],
      ),
    );
  }

  Widget _buildPendingNotice(BuildContext context) {
    final int count = _controller.sentPendingCount;
    return EnvoyNoticeBanner(
      tone: EnvoyNoticeTone.info,
      icon: Icons.hourglass_empty_rounded,
      title: 'Consent pending',
      message: count == 1
          ? '1 invitation is waiting for the other owner to consent before '
                'personal agents can connect.'
          : '$count invitations are waiting for the other owner to consent '
                'before personal agents can connect.',
      liveRegion: false,
    );
  }

  Widget _buildUnloadedRegion(BuildContext context) {
    if (_controller.isOffline) {
      return const EnvoyStateView.offline(
        title: "You're offline",
        message: 'Reconnect to load your friend connections.',
      );
    }
    if (_controller.loadError != null) {
      return EnvoyStateView.error(
        title: "Couldn't load friend connections",
        message: _controller.loadError!,
        onRetry: _controller.refresh,
        isRetrying: _controller.isReconciling,
      );
    }
    return const EnvoyStateView.loading(
      title: 'Loading friend connections',
      message: 'Checking your invitations and friendships.',
    );
  }

  Widget _buildFriendshipRegion(BuildContext context) {
    final spacing = context.spacing;
    final bool hasAny = _controller.allFriendships.isNotEmpty;
    if (!hasAny) {
      return EnvoyStateView.empty(
        illustration: RouteIllustration.noFriendConnectionsRoute,
        title: 'No friend connections yet',
        message:
            'Personal agents connect only after both owners consent. Invite a '
            'friend by the exact email they use for Envoy.',
        actionLabel: 'Invite a friend',
        onAction: () {
          _controller.setInviteComposerOpen(true);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _inviteFocus.requestFocus();
            }
          });
        },
        semanticLabel:
            'No friend connections yet. Personal agents connect only after '
            'both owners consent.',
      );
    }
    final List<FriendshipView> visible = _controller.visibleFriendships;
    if (visible.isEmpty) {
      return _buildFilteredEmpty(context);
    }
    return Column(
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

  Widget _buildFilteredEmpty(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final typography = context.typography;
    final String title;
    final String message;
    switch (_controller.selectedTab) {
      case FriendConnectionsTab.all:
        title = 'No friend connections yet';
        message = 'Invite a friend by exact email to get started.';
      case FriendConnectionsTab.received:
        title = 'No received invitations';
        message = 'Invitations another owner sends you appear here.';
      case FriendConnectionsTab.sent:
        title = 'No sent invitations waiting';
        message = 'Pending invitations you sent appear here until answered.';
    }
    return Container(
      decoration: _cardDecoration(context),
      padding: EdgeInsets.all(spacing.space5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          ExcludeSemantics(
            child: Icon(
              Icons.inbox_outlined,
              size: sizing.iconLg,
              color: colors.lagoon700,
            ),
          ),
          SizedBox(height: spacing.space3),
          Text(
            title,
            textAlign: TextAlign.center,
            style: typography.heading.copyWith(color: colors.textPrimary),
          ),
          SizedBox(height: spacing.space2),
          Text(
            message,
            textAlign: TextAlign.center,
            style: typography.body.copyWith(color: colors.textSecondary),
          ),
          if (_controller.selectedTab != FriendConnectionsTab.all) ...<Widget>[
            SizedBox(height: spacing.space4),
            OutlinedButton(
              key: const ValueKey<String>('friends-view-all'),
              onPressed: () {
                _controller.selectTab(FriendConnectionsTab.all);
              },
              style: _outlinedStyle(context),
              child: const Text('View all friendships'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildGroupSection(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final typography = context.typography;
    final bool offline = _controller.isOffline;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: spacing.space2,
          runSpacing: spacing.space2,
          children: <Widget>[
            Semantics(
              header: true,
              child: Text(
                'Friend groups',
                style: typography.title.copyWith(color: colors.textPrimary),
              ),
            ),
            TextButton(
              key: const ValueKey<String>('group-new'),
              onPressed: offline || _controller.isSavingGroup
                  ? null
                  : _controller.startCreateGroup,
              style: TextButton.styleFrom(
                foregroundColor: colors.lagoon700,
                disabledForegroundColor: colors.neutral500,
                minimumSize: Size(
                  sizing.controlTouchMin,
                  sizing.controlTouchMin,
                ),
                padding: EdgeInsets.symmetric(horizontal: spacing.space3),
                shape: RoundedRectangleBorder(borderRadius: context.radii.md),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    Icons.group_add_outlined,
                    size: sizing.iconSm,
                    color: offline ? colors.neutral500 : colors.lagoon700,
                  ),
                  SizedBox(width: spacing.space2),
                  Flexible(
                    child: Text(
                      'New group',
                      softWrap: true,
                      style: typography.label.copyWith(
                        color: offline ? colors.neutral500 : colors.lagoon700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        SizedBox(height: spacing.space2),
        if (_controller.isGroupComposerOpen) ...<Widget>[
          _buildGroupComposer(context),
          SizedBox(height: spacing.space3),
        ],
        if (_controller.friendGroups.isEmpty)
          _buildGroupsEmpty(context)
        else
          for (
            var index = 0;
            index < _controller.friendGroups.length;
            index++
          ) ...<Widget>[
            _buildGroupCard(context, _controller.friendGroups[index]),
            if (index < _controller.friendGroups.length - 1)
              SizedBox(height: spacing.space3),
          ],
      ],
    );
  }

  Widget _buildGroupsEmpty(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final typography = context.typography;
    final bool offline = _controller.isOffline;
    return Container(
      key: const ValueKey<String>('friend-groups-empty'),
      decoration: _cardDecoration(context),
      padding: EdgeInsets.all(spacing.space5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          ExcludeSemantics(
            child: Icon(
              Icons.folder_shared_outlined,
              size: sizing.iconLg,
              color: colors.lagoon700,
            ),
          ),
          SizedBox(height: spacing.space3),
          Text(
            'No friend groups yet',
            textAlign: TextAlign.center,
            style: typography.heading.copyWith(color: colors.textPrimary),
          ),
          SizedBox(height: spacing.space2),
          Text(
            'Create a first friend group from friends who have both consented '
            'to personal agent contact.',
            textAlign: TextAlign.center,
            style: typography.body.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.space4),
          _ActionButton(
            key: const ValueKey<String>('group-empty-create'),
            label: 'Create a friend group',
            onPressed: offline ? null : _controller.startCreateGroup,
          ),
        ],
      ),
    );
  }

  Widget _buildGroupComposer(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final typography = context.typography;
    final bool editing = _controller.editingGroupId != null;
    final bool offline = _controller.isOffline;
    final bool saving = _controller.isSavingGroup;
    final List<AccountSummary> candidates = _controller.consentingFriends;
    return Container(
      key: const ValueKey<String>('group-composer'),
      decoration: _cardDecoration(context),
      padding: EdgeInsets.all(spacing.space4),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(
              header: true,
              child: Text(
                editing ? 'Edit friend group' : 'Create friend group',
                style: typography.heading.copyWith(color: colors.textPrimary),
              ),
            ),
            if (offline) ...<Widget>[
              SizedBox(height: spacing.space3),
              const EnvoyNoticeBanner(
                tone: EnvoyNoticeTone.neutral,
                icon: Icons.cloud_off_outlined,
                message: "You're offline. Reconnect to save changes to friend groups.",
                liveRegion: false,
              ),
            ],
            if (_controller.groupError != null) ...<Widget>[
              SizedBox(height: spacing.space3),
              EnvoyNoticeBanner(
                tone: EnvoyNoticeTone.danger,
                icon: Icons.error_outline_rounded,
                message: _controller.groupError!,
                actionLabel: _controller.groupRetryAvailable && !offline
                    ? 'Try again'
                    : null,
                onAction: _controller.groupRetryAvailable && !offline
                    ? () => unawaited(_controller.saveGroup())
                    : null,
              ),
            ],
            SizedBox(height: spacing.space3),
            TextField(
              key: const ValueKey<String>('group-name-field'),
              controller: _groupNameField,
              enabled: !saving,
              maxLength: 50,
              textCapitalization: TextCapitalization.sentences,
              onChanged: _controller.updateGroupName,
              style: typography.body.copyWith(color: colors.textPrimary),
              decoration: InputDecoration(
                labelText: 'Group name',
                errorText: _controller.groupNameError,
                labelStyle: typography.body.copyWith(
                  color: colors.textSecondary,
                ),
                counterStyle: typography.caption.copyWith(
                  color: colors.textSecondary,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: radii.md,
                  borderSide: BorderSide(
                    color: colors.border,
                    width: sizing.focusRingWidth,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: radii.md,
                  borderSide: BorderSide(
                    color: colors.lagoon500,
                    width: sizing.focusRingWidth,
                  ),
                ),
                disabledBorder: OutlineInputBorder(
                  borderRadius: radii.md,
                  borderSide: BorderSide(
                    color: colors.neutral300,
                    width: sizing.focusRingWidth,
                  ),
                ),
                errorBorder: OutlineInputBorder(
                  borderRadius: radii.md,
                  borderSide: BorderSide(
                    color: colors.danger700,
                    width: sizing.focusRingWidth,
                  ),
                ),
                focusedErrorBorder: OutlineInputBorder(
                  borderRadius: radii.md,
                  borderSide: BorderSide(
                    color: colors.danger700,
                    width: sizing.focusRingWidth,
                  ),
                ),
              ),
            ),
            SizedBox(height: spacing.space3),
            Text(
              'Members',
              style: typography.label.copyWith(color: colors.textPrimary),
            ),
            SizedBox(height: spacing.space1),
            if (candidates.isEmpty)
              Text(
                'Friends appear here once both of you consent to personal agent '
                'contact. You can save this group now and add members later.',
                style: typography.caption.copyWith(color: colors.textSecondary),
              )
            else
              for (final AccountSummary friend in candidates)
                CheckboxListTile(
                  key: ValueKey<String>('group-member-${friend.id}'),
                  value: _controller.selectedMemberIds.contains(friend.id),
                  onChanged: saving || offline
                      ? null
                      : (bool? selected) {
                          _controller.toggleGroupMember(
                            friend.id,
                            selected ?? false,
                          );
                        },
                  title: Text(
                    friend.displayName,
                    style: typography.body.copyWith(
                      color: offline ? colors.neutral500 : colors.textPrimary,
                    ),
                  ),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  activeColor: colors.lagoon700,
                  checkColor: colors.lagoon100,
                  side: BorderSide(
                    color: offline ? colors.neutral300 : colors.border,
                    width: sizing.focusRingWidth,
                  ),
                  shape: RoundedRectangleBorder(borderRadius: radii.md),
                ),
            SizedBox(height: spacing.space4),
            Wrap(
              spacing: spacing.space2,
              runSpacing: spacing.space2,
              children: <Widget>[
                _ActionButton(
                  key: const ValueKey<String>('group-save'),
                  label: 'Save friend group',
                  busyLabel: 'Saving group…',
                  busy: saving,
                  onPressed: offline || saving
                      ? null
                      : () => unawaited(_controller.saveGroup()),
                ),
                OutlinedButton(
                  key: const ValueKey<String>('group-cancel'),
                  onPressed: saving ? null : _controller.closeGroupComposer,
                  style: _outlinedStyle(context),
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGroupCard(BuildContext context, FriendGroupView group) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final typography = context.typography;
    final bool offline = _controller.isOffline;
    final bool busy = _controller.isGroupBusy(group.friendGroup.id);
    final String members = group.members.isEmpty
        ? 'No members yet'
        : group.members
              .map((FriendGroupMemberView member) => member.member.displayName)
              .join(', ');
    return Container(
      key: ValueKey<String>('friend-group-${group.friendGroup.id}'),
      decoration: _cardDecoration(context),
      padding: EdgeInsets.all(spacing.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            group.friendGroup.name,
            style: typography.heading.copyWith(color: colors.textPrimary),
          ),
          SizedBox(height: spacing.space1),
          Text(
            'Members: $members',
            style: typography.body.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.space3),
          Wrap(
            spacing: spacing.space2,
            runSpacing: spacing.space2,
            children: <Widget>[
              OutlinedButton(
                key: ValueKey<String>('group-edit-${group.friendGroup.id}'),
                onPressed: offline || busy
                    ? null
                    : () => _controller.startEditGroup(group),
                style: _outlinedStyle(context),
                child: const Text('Edit'),
              ),
              TextButton(
                key: ValueKey<String>('group-delete-${group.friendGroup.id}'),
                onPressed: busy
                    ? null
                    : () => unawaited(_confirmDeleteGroup(group)),
                style: TextButton.styleFrom(
                  foregroundColor: colors.danger700,
                  disabledForegroundColor: colors.neutral500,
                  minimumSize: Size(
                    sizing.controlTouchMin,
                    sizing.controlTouchMin,
                  ),
                  padding: EdgeInsets.symmetric(horizontal: spacing.space3),
                  textStyle: typography.label,
                  shape: RoundedRectangleBorder(borderRadius: context.radii.md),
                ),
                child: const Text('Delete group'),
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
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final typography = context.typography;
    final Friendship friendship = view.friendship;
    final String name = view.otherAccount.displayName;
    final bool busy = controller.isFriendBusy(friendship.id);
    final bool receivedPending = controller.isReceivedPending(view);
    final bool sentPending = controller.isSentPending(view);
    final bool active = friendship.status == FriendshipStatus.active;
    final bool blocked = friendship.status == FriendshipStatus.blocked;
    final bool blockedByMe = controller.blockedByActingOwner(view);
    final bool canConsent = controller.canWrite(OfflineActionKind.consent);
    final bool canSafety = controller.canWrite(
      OfflineActionKind.safetyMutation,
    );

    final ({String label, IconData icon, Color background, Color foreground})
    status = _statusAppearance(context, view, blockedByMe);
    final String ownConsent = _consentLabel(controller.ownConsent(view));
    final String otherConsent = _consentLabel(controller.otherConsent(view));

    return Container(
      decoration: _cardDecoration(context),
      padding: EdgeInsets.all(spacing.space4),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  width: sizing.controlTouchMin,
                  height: sizing.controlTouchMin,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.surfaceSecondary,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    _initials(name),
                    style: typography.label.copyWith(color: colors.lagoon900),
                  ),
                ),
                SizedBox(width: spacing.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        name,
                        style: typography.heading.copyWith(
                          color: colors.textPrimary,
                        ),
                      ),
                      SizedBox(height: spacing.space1),
                      Text(
                        _relationshipLabel(view),
                        style: typography.caption.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  key: ValueKey<String>('friend-actions-${friendship.id}'),
                  tooltip: 'Actions for $name',
                  onPressed: busy ? null : onOpenOverflow,
                  icon: Icon(
                    Icons.more_horiz_rounded,
                    color: busy ? colors.neutral500 : colors.neutral700,
                  ),
                  constraints: BoxConstraints(
                    minWidth: sizing.controlTouchMin,
                    minHeight: sizing.controlTouchMin,
                  ),
                ),
              ],
            ),
            SizedBox(height: spacing.space3),
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: spacing.space3,
                  vertical: spacing.space1,
                ),
                decoration: BoxDecoration(
                  color: status.background,
                  borderRadius: radii.full,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      status.icon,
                      size: sizing.iconSm,
                      color: status.foreground,
                    ),
                    SizedBox(width: spacing.space1),
                    Flexible(
                      child: Text(
                        status.label,
                        style: typography.caption.copyWith(
                          color: status.foreground,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: spacing.space3),
            ExcludeSemantics(
              child: Column(
                children: <Widget>[
                  _ConsentLine(label: 'Your consent', value: ownConsent),
                  SizedBox(height: spacing.space1),
                  _ConsentLine(label: "$name's consent", value: otherConsent),
                ],
              ),
            ),
            if (receivedPending) ...<Widget>[
              SizedBox(height: spacing.space3),
              Divider(color: colors.border, height: spacing.space1),
              SizedBox(height: spacing.space2),
              Semantics(
                header: true,
                child: Text(
                  'Consent response',
                  style: typography.label.copyWith(color: colors.textPrimary),
                ),
              ),
              SizedBox(height: spacing.space1),
              RadioGroup<ConsentChoice>(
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
                          'consent-${friendship.id}-${choice.name}',
                        ),
                        value: choice,
                        enabled: !busy && canConsent,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        dense: true,
                        activeColor: colors.lagoon700,
                        title: Text(
                          _consentChoiceLabel(choice),
                          style: typography.body.copyWith(
                            color: busy || !canConsent
                                ? colors.neutral500
                                : colors.textPrimary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(height: spacing.space2),
              Align(
                alignment: Alignment.centerLeft,
                child: _ActionButton(
                  key: ValueKey<String>('consent-submit-${friendship.id}'),
                  label: 'Respond to invitation',
                  busyLabel: 'Saving consent…',
                  busy: busy,
                  onPressed:
                      controller.consentChoiceFor(friendship.id) == null ||
                          busy ||
                          !canConsent
                      ? null
                      : () => unawaited(
                          controller.respondToConsent(friendship.id),
                        ),
                ),
              ),
            ],
            if (sentPending) ...<Widget>[
              SizedBox(height: spacing.space3),
              Container(
                padding: EdgeInsets.all(spacing.space3),
                decoration: BoxDecoration(
                  color: colors.warning100,
                  borderRadius: radii.md,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    ExcludeSemantics(
                      child: Icon(
                        Icons.hourglass_empty_rounded,
                        size: sizing.iconSm,
                        color: colors.warning900,
                      ),
                    ),
                    SizedBox(width: spacing.space2),
                    Expanded(
                      child: Text(
                        'Waiting for $name to consent. Resend the invitation or '
                        'cancel it while it is pending.',
                        style: typography.caption.copyWith(
                          color: colors.warning900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: spacing.space3),
              Wrap(
                spacing: spacing.space2,
                runSpacing: spacing.space2,
                children: <Widget>[
                  OutlinedButton(
                    key: ValueKey<String>('resend-invite-${friendship.id}'),
                    onPressed: busy || !canConsent ? null : onOpenResend,
                    style: _outlinedStyle(context),
                    child: const Text('Resend invite'),
                  ),
                  OutlinedButton(
                    key: ValueKey<String>('cancel-invite-${friendship.id}'),
                    onPressed: busy || !canConsent
                        ? null
                        : () => unawaited(
                            controller.cancelInvitation(friendship.id),
                          ),
                    style: _outlinedStyle(context),
                    child: const Text('Cancel invite'),
                  ),
                ],
              ),
            ],
            if (active) ...<Widget>[
              SizedBox(height: spacing.space3),
              Text(
                'Personal agent contact is active under your rules.',
                style: typography.caption.copyWith(color: colors.textSecondary),
              ),
            ],
            if (blocked && blockedByMe) ...<Widget>[
              SizedBox(height: spacing.space3),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton(
                  key: ValueKey<String>('unblock-${friendship.id}'),
                  onPressed: busy || !canSafety
                      ? null
                      : () => unawaited(
                          controller.unblockFriendship(friendship.id),
                        ),
                  style: _outlinedStyle(context),
                  child: const Text('Unblock'),
                ),
              ),
            ],
            if (blocked && !blockedByMe) ...<Widget>[
              SizedBox(height: spacing.space3),
              Text(
                'Only the owner who blocked can unblock this connection.',
                style: typography.caption.copyWith(color: colors.textSecondary),
              ),
            ],
            if (friendship.status == FriendshipStatus.withdrawn) ...<Widget>[
              SizedBox(height: spacing.space3),
              Text(
                'This connection ended. Invite $name again by exact email to '
                'start over.',
                style: typography.caption.copyWith(color: colors.textSecondary),
              ),
            ],
          ],
        ),
      ),
    );
  }

  ({String label, IconData icon, Color background, Color foreground})
  _statusAppearance(
    BuildContext context,
    FriendshipView view,
    bool blockedByMe,
  ) {
    final colors = context.colors;
    final FriendshipStatus status = view.friendship.status;
    switch (status) {
      case FriendshipStatus.active:
        return (
          label: 'Active — both consented',
          icon: Icons.check_circle_outline_rounded,
          background: colors.success100,
          foreground: colors.success900,
        );
      case FriendshipStatus.pending:
        if (controller.isReceivedPending(view)) {
          return (
            label: 'Awaiting your response',
            icon: Icons.mark_email_unread_outlined,
            background: colors.lagoon100,
            foreground: colors.lagoon900,
          );
        }
        return (
          label: 'Waiting for ${view.otherAccount.displayName}',
          icon: Icons.hourglass_empty_rounded,
          background: colors.warning100,
          foreground: colors.warning900,
        );
      case FriendshipStatus.blocked:
        return (
          label: blockedByMe ? 'Blocked by you' : 'Blocked',
          icon: Icons.block_rounded,
          background: colors.danger100,
          foreground: colors.danger900,
        );
      case FriendshipStatus.withdrawn:
        return (
          label: 'Withdrawn',
          icon: Icons.link_off_rounded,
          background: colors.neutral300,
          foreground: colors.textPrimary,
        );
    }
  }

  static String _relationshipLabel(FriendshipView view) {
    switch (view.friendship.status) {
      case FriendshipStatus.active:
        return 'Friend connection';
      case FriendshipStatus.pending:
        return view.direction == FriendshipDirection.received
            ? 'Invitation from ${view.otherAccount.displayName}'
            : 'Invitation to ${view.otherAccount.displayName}';
      case FriendshipStatus.blocked:
        return 'Personal agent contact blocked';
      case FriendshipStatus.withdrawn:
        return 'Connection ended';
    }
  }

  static String _consentLabel(ConsentStatus status) {
    switch (status) {
      case ConsentStatus.pending:
        return 'Pending';
      case ConsentStatus.consented:
        return 'Consented';
      case ConsentStatus.declined:
        return 'Declined';
      case ConsentStatus.withdrawn:
        return 'Withdrawn';
    }
  }

  static String _consentChoiceLabel(ConsentChoice choice) {
    switch (choice) {
      case ConsentChoice.consent:
        return 'Accept';
      case ConsentChoice.decline:
        return 'Decline';
      case ConsentChoice.withdraw:
        return 'Withdraw';
    }
  }

  static String _initials(String name) {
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
    final colors = context.colors;
    final typography = context.typography;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: Text(
            label,
            style: typography.caption.copyWith(color: colors.textSecondary),
          ),
        ),
        SizedBox(width: context.spacing.space2),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: typography.label.copyWith(color: colors.textPrimary),
          ),
        ),
      ],
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.busyLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final String? busyLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final radii = context.radii;
    final typography = context.typography;
    final bool reduced = context.motion.isReduced;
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
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (!reduced)
                  SizedBox.square(
                    dimension: sizing.iconSm,
                    child: CircularProgressIndicator(
                      color: colors.lagoon100,
                      strokeWidth: sizing.focusRingWidth,
                    ),
                  )
                else
                  Icon(
                    Icons.hourglass_empty_rounded,
                    size: sizing.iconSm,
                    color: colors.lagoon100,
                  ),
                SizedBox(width: spacing.space2),
                Flexible(child: Text(busyLabel ?? 'Working…')),
              ],
            )
          : Text(label),
    );
  }
}

ButtonStyle _outlinedStyle(BuildContext context) {
  final colors = context.colors;
  final spacing = context.spacing;
  final sizing = context.sizing;
  final radii = context.radii;
  final typography = context.typography;
  return OutlinedButton.styleFrom(
    foregroundColor: colors.lagoon700,
    disabledForegroundColor: colors.neutral500,
    side: BorderSide(color: colors.border),
    minimumSize: Size(sizing.controlTouchMin, sizing.controlPrimary),
    padding: EdgeInsets.symmetric(horizontal: spacing.space4),
    textStyle: typography.label,
    shape: RoundedRectangleBorder(borderRadius: radii.md),
  );
}

BoxDecoration _cardDecoration(BuildContext context) {
  final colors = context.colors;
  final radii = context.radii;
  final elevation = context.elevation;
  return BoxDecoration(
    color: colors.surface,
    borderRadius: radii.lg,
    border: Border.all(color: colors.border),
    boxShadow: elevation.shadow1.outer,
  );
}
