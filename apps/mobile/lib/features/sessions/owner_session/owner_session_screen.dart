/// Screen 3: Owner Session (`/sessions/:id`;
/// `docs/Envoy/screens/03-owner-session.md`; `FEAT-003`, `FEAT-010`;
/// `C-026`, `C-027`, `C-043`;
/// `docs/Envoy/user-flow/02-direct-personal-agent.md`).
///
/// Implements the Phase 2 slice: the session title with rename, the message
/// conversation as visual focus with owner and personal-agent disclosure,
/// current-session search, the message composer turn submission, the Agent
/// activity motion or static reduced-motion working status, the remembered
/// detail prompt, display-only offline cached messages with the local draft
/// kept, and every declared Phase 2 state. Join confirmation and Add
/// participant proposal overlays belong to FEAT-004/Phase 3 and are
/// intentionally absent with no placeholder controls.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_routes.dart';
import '../../../core/contracts/contracts.dart';
import '../../../core/offline/offline.dart';
import '../../../core/providers.dart';
import '../../../l10n/l10n.dart';
import '../../../theme/theme.dart';
import '../../../widgets/widgets.dart';
import 'l10n/owner_session_l10n.dart';
import 'owner_session_controller.dart';
import 'owner_session_messages.dart';

/// Route builder for `AppRoutes.ownerSessionPattern` (`/sessions/:id`).
Widget ownerSessionRoute(BuildContext context, Map<String, String> parameters) {
  return OwnerSessionScreen(sessionId: parameters['id'] ?? '');
}

/// Screen 3 Owner Session.
class OwnerSessionScreen extends ConsumerStatefulWidget {
  const OwnerSessionScreen({
    super.key,
    required this.sessionId,
    this.controller,
    this.onNavigate,
  });

  final String sessionId;

  /// Optional injected controller for deterministic widget tests. When null,
  /// the screen builds one from the app providers and owns its lifecycle.
  final OwnerSessionController? controller;

  /// Navigation callback for declared routes. Defaults to `go_router` when
  /// present.
  final ValueChanged<String>? onNavigate;

  @override
  ConsumerState<OwnerSessionScreen> createState() => _OwnerSessionScreenState();
}

class _OwnerSessionScreenState extends ConsumerState<OwnerSessionScreen> {
  late final TextEditingController _composerField;
  late final TextEditingController _searchField;
  late final TextEditingController _titleField;
  late final TextEditingController _memoryLabelField;
  late final TextEditingController _memoryDetailField;
  final FocusNode _titleFocus = FocusNode();
  late final OwnerSessionController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _composerField = TextEditingController();
    _searchField = TextEditingController();
    _titleField = TextEditingController();
    _memoryLabelField = TextEditingController();
    _memoryDetailField = TextEditingController();
    final OwnerSessionController? injected = widget.controller;
    if (injected != null) {
      _controller = injected;
      _ownsController = false;
    } else {
      _controller = OwnerSessionController(
        coreClient: ref.read(coreServiceClientProvider),
        sessionId: widget.sessionId,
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
    _composerField.dispose();
    _searchField.dispose();
    _titleField.dispose();
    _memoryLabelField.dispose();
    _memoryDetailField.dispose();
    _titleFocus.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) {
      return;
    }
    _syncFields();
    setState(() {});
  }

  void _syncFields() {
    _syncText(_composerField, _controller.composerDraft);
    _syncText(_searchField, _controller.searchQuery);
    _syncText(
      _titleField,
      _controller.isRenamingTitle ? _controller.titleDraft : '',
    );
    _syncText(
      _memoryLabelField,
      _controller.hasMemoryPrompt ? _controller.memoryLabelDraft : '',
    );
    _syncText(
      _memoryDetailField,
      _controller.hasMemoryPrompt ? _controller.memoryDetailDraft : '',
    );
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

  void _navigate(String route) {
    final ValueChanged<String>? callback = widget.onNavigate;
    if (callback != null) {
      callback(route);
      return;
    }
    GoRouter.maybeOf(context)?.go(route);
  }

  void _openRenameTitle() {
    if (!_controller.canRenameTitle || _controller.isRenamingTitle) {
      return;
    }
    _controller.startRenameTitle();
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      if (mounted) {
        _titleFocus.requestFocus();
      }
    });
  }

  /// The session title shown in the app bar and body header: the loaded
  /// session name with only its first character uppercased, or the localized
  /// Screen 3 fallback while no session title is available.
  String _displayTitle(OwnerSessionLocalizations l10n) {
    if (!_controller.hasLoaded) {
      return l10n.ownerSessionScreenTitle;
    }
    final String title = _controller.sessionTitle;
    if (title.trim().isEmpty) {
      return l10n.ownerSessionScreenTitle;
    }
    return title[0].toUpperCase() + title.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final OwnerSessionLocalizations l10n = context.ownerSessionL10n;
    final EnvoyLocalizations sharedL10n = context.l10n;
    final String displayTitle = _displayTitle(l10n);

    return EnvoyNavigationShell(
      title: displayTitle,
      selectedRoute: AppRoutes.ownerSessions,
      onNavigate: _navigate,
      scrollable: false,
      showBackButton: true,
      actions: <Widget>[
        EnvoyIconButton(
          key: const ValueKey<String>('owner-session-rename-open'),
          icon: LucideIcons.pencil,
          label: l10n.ownerSessionRenameAction,
          onPressed: _controller.canRenameTitle && !_controller.isRenamingTitle
              ? _openRenameTitle
              : null,
        ),
      ],
      child: _buildShellBody(context, l10n, sharedL10n, displayTitle),
    );
  }

  /// Pins the composer at the bottom while notices, the title/rename editor,
  /// search, the conversation, and the remembered-detail prompt scroll above it
  /// (`docs/Envoy/screens/03-owner-session.md`; Screen 3 `/sessions/:id`).
  Widget _buildShellBody(
    BuildContext context,
    OwnerSessionLocalizations l10n,
    EnvoyLocalizations sharedL10n,
    String displayTitle,
  ) {
    final EnvoySpacing spacing = context.spacing;
    final bool hasLoaded = _controller.hasLoaded;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double maxComposerHeight = constraints.maxHeight * 0.7;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    ..._buildNotices(context, l10n, sharedL10n),
                    if (hasLoaded)
                      _buildLoadedContent(
                        context,
                        l10n,
                        sharedL10n,
                        displayTitle,
                      )
                    else
                      _buildUnloadedBody(context, l10n, sharedL10n),
                  ],
                ),
              ),
            ),
            if (hasLoaded) ...<Widget>[
              SizedBox(height: spacing.space3),
              // The composer stays pinned to the bottom; at extreme enlarged
              // text its own status content scrolls instead of crowding out the
              // conversation or overflowing the viewport.
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxComposerHeight),
                child: SingleChildScrollView(
                  child: _buildComposer(context, l10n, sharedL10n),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  List<Widget> _buildNotices(
    BuildContext context,
    OwnerSessionLocalizations l10n,
    EnvoyLocalizations sharedL10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    final List<Widget> notices = <Widget>[];
    if (_controller.isOffline) {
      notices.add(
        EnvoyNoticeBanner(
          title: l10n.ownerSessionOfflineTitle,
          message: _controller.hasLoaded
              ? l10n.ownerSessionOfflineMessage
              : l10n.ownerSessionOfflineNoCacheMessage,
          tone: EnvoyStatusTone.warning,
          icon: LucideIcons.wifiOff,
          liveRegion: false,
        ),
      );
      notices.add(SizedBox(height: spacing.space2));
      notices.add(
        EnvoyBlockedActionReason(reason: l10n.ownerSessionOfflineBlockedReason),
      );
      notices.add(SizedBox(height: spacing.space4));
    } else if (_controller.hasLoaded &&
        !_controller.canWrite(OfflineActionKind.ownerSessionTurn)) {
      final OfflineWriteDecision decision = _controller.writeDecision(
        OfflineActionKind.ownerSessionTurn,
      );
      notices.add(
        EnvoyBlockedActionReason(
          reason: ownerSessionBlockedReason(l10n, decision.blockReason),
        ),
      );
      notices.add(SizedBox(height: spacing.space3));
    }

    final OwnerSessionIssue? loadIssue = _controller.loadIssue;
    if (loadIssue != null && _controller.hasLoaded) {
      final bool canRetry =
          _controller.canRetryLoad && ownerSessionIssueIsRetryable(loadIssue);
      notices.add(
        EnvoyNoticeBanner(
          title: l10n.ownerSessionRefreshErrorTitle,
          message: ownerSessionIssueMessage(l10n, loadIssue),
          tone: EnvoyStatusTone.danger,
          actionLabel: canRetry ? sharedL10n.commonRetry : null,
          onAction: canRetry ? () => unawaited(_controller.refresh()) : null,
        ),
      );
      notices.add(SizedBox(height: spacing.space3));
    }

    if (_controller.memorySavedNotice) {
      notices.add(
        EnvoyNoticeBanner(
          title: l10n.ownerSessionMemorySavedTitle,
          message: l10n.ownerSessionMemorySavedMessage,
          tone: EnvoyStatusTone.success,
          icon: LucideIcons.circleCheck,
        ),
      );
      notices.add(SizedBox(height: spacing.space3));
    }
    return notices;
  }

  Widget _buildUnloadedBody(
    BuildContext context,
    OwnerSessionLocalizations l10n,
    EnvoyLocalizations sharedL10n,
  ) {
    if (_controller.isOffline) {
      return _buildOfflineUnavailable(context, l10n);
    }
    final OwnerSessionIssue? issue = _controller.loadIssue;
    if (issue != null) {
      final bool canRetry =
          _controller.canRetryLoad && ownerSessionIssueIsRetryable(issue);
      return EnvoyCard(
        child: EnvoyErrorView(
          title: l10n.ownerSessionLoadErrorTitle,
          message: ownerSessionIssueMessage(l10n, issue),
          retryLabel: sharedL10n.commonRetry,
          onRetry: canRetry ? () => unawaited(_controller.refresh()) : null,
        ),
      );
    }
    return EnvoyCard(
      child: EnvoyLoadingView(message: l10n.ownerSessionLoading),
    );
  }

  Widget _buildLoadedContent(
    BuildContext context,
    OwnerSessionLocalizations l10n,
    EnvoyLocalizations sharedL10n,
    String displayTitle,
  ) {
    final EnvoySpacing spacing = context.spacing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (_controller.isRefreshing) ...<Widget>[
          Semantics(
            liveRegion: true,
            label: l10n.ownerSessionLoading,
            child: ExcludeSemantics(
              child: ClipRRect(
                borderRadius: context.radii.full,
                child: const LinearProgressIndicator(),
              ),
            ),
          ),
          SizedBox(height: spacing.space3),
        ],
        _buildTitleHeader(context, displayTitle),
        if (_controller.isRenamingTitle) ...<Widget>[
          SizedBox(height: spacing.space3),
          _buildRenameEditor(context, l10n, sharedL10n),
        ],
        SizedBox(height: spacing.space4),
        _buildSearchSection(context, l10n, sharedL10n),
        SizedBox(height: spacing.space5),
        _buildConversation(context, l10n, sharedL10n),
        if (_controller.hasMemoryPrompt) ...<Widget>[
          SizedBox(height: spacing.space5),
          _buildMemoryPrompt(context, l10n, sharedL10n),
        ],
      ],
    );
  }

  Widget _buildOfflineUnavailable(
    BuildContext context,
    OwnerSessionLocalizations l10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    return EnvoyCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ExcludeSemantics(
            child: Icon(
              LucideIcons.wifiOff,
              size: context.sizing.iconLg,
              color: colors.neutral700,
            ),
          ),
          SizedBox(height: spacing.space3),
          Text(
            l10n.ownerSessionOfflineUnavailableTitle,
            textAlign: TextAlign.center,
            style: context.typography.heading.copyWith(
              color: colors.textPrimary,
            ),
          ),
          SizedBox(height: spacing.space1),
          Text(
            l10n.ownerSessionOfflineNoCacheMessage,
            textAlign: TextAlign.center,
            style: context.typography.body.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  /// Body title header. The rename action lives in the app bar actions so the
  /// header itself shows only the session title, using the same capitalised
  /// display as the app bar.
  Widget _buildTitleHeader(BuildContext context, String displayTitle) {
    final EnvoyColors colors = context.colors;
    return Semantics(
      key: const ValueKey<String>('owner-session-title-header'),
      header: true,
      child: Text(
        displayTitle,
        key: const ValueKey<String>('owner-session-title'),
        style: context.typography.title.copyWith(color: colors.textPrimary),
      ),
    );
  }

  Widget _buildRenameEditor(
    BuildContext context,
    OwnerSessionLocalizations l10n,
    EnvoyLocalizations sharedL10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final bool saving = _controller.isSavingTitle;
    final OfflineWriteDecision decision = _controller.writeDecision(
      OfflineActionKind.ownerSessionMutation,
    );
    final OwnerSessionIssue? issue = _controller.titleIssue;
    final OwnerSessionIssue? bannerIssue =
        issue != null && !ownerSessionTitleIssueIsValidation(issue)
        ? issue
        : null;
    final bool saveEnabled = _controller.canRenameTitle && !saving;
    final bool canRetryBanner =
        bannerIssue != null &&
        _controller.canRetryTitle &&
        ownerSessionIssueIsRetryable(bannerIssue) &&
        decision.isAllowed;
    final String blockedReason = _controller.isOffline
        ? l10n.ownerSessionTitleOfflineBlocked
        : ownerSessionBlockedReason(l10n, decision.blockReason);

    return EnvoyCard(
      key: const ValueKey<String>('owner-session-rename-editor'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            l10n.ownerSessionRenameHeading,
            style: context.typography.heading.copyWith(
              color: colors.textPrimary,
            ),
          ),
          SizedBox(height: spacing.space3),
          EnvoyTextField(
            key: const ValueKey<String>('owner-session-title-field'),
            label: l10n.ownerSessionTitleLabel,
            helper: l10n.ownerSessionTitleHelper,
            controller: _titleField,
            focusNode: _titleFocus,
            enabled: !saving,
            maxLength: 100,
            textInputAction: TextInputAction.done,
            errorText: ownerSessionTitleFieldError(l10n, issue),
            onChanged: _controller.updateTitleDraft,
            onSubmitted: (_) {
              if (saveEnabled) {
                unawaited(_controller.saveTitle());
              }
            },
          ),
          if (bannerIssue != null) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              title: l10n.ownerSessionTitleErrorTitle,
              message: ownerSessionIssueMessage(l10n, bannerIssue),
              tone: EnvoyStatusTone.danger,
              actionLabel: canRetryBanner ? sharedL10n.commonRetry : null,
              onAction: canRetryBanner
                  ? () => unawaited(_controller.retryTitleRename())
                  : null,
            ),
          ],
          if (!decision.isAllowed) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyBlockedActionReason(reason: blockedReason),
          ],
          SizedBox(height: spacing.space3),
          Wrap(
            spacing: spacing.space2,
            runSpacing: spacing.space2,
            children: <Widget>[
              EnvoyPrimaryButton(
                key: const ValueKey<String>('owner-session-title-save'),
                label: l10n.ownerSessionTitleSaveAction,
                loading: saving,
                onPressed: saveEnabled
                    ? () => unawaited(_controller.saveTitle())
                    : null,
              ),
              EnvoySecondaryButton(
                key: const ValueKey<String>('owner-session-title-cancel'),
                label: sharedL10n.commonCancel,
                onPressed: saving ? null : _controller.cancelRenameTitle,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSearchSection(
    BuildContext context,
    OwnerSessionLocalizations l10n,
    EnvoyLocalizations sharedL10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    final bool searching = _controller.isSearching;
    final OfflineWriteDecision decision = _controller.writeDecision(
      OfflineActionKind.ownerSessionTurn,
    );
    final bool canSearch = _controller.canSearch;
    final OwnerSessionIssue? issue = _controller.searchIssue;
    final bool canClear =
        !searching &&
        (_controller.searchQuery.isNotEmpty ||
            _controller.hasSearchResults ||
            issue != null);
    final bool canRetry =
        issue != null &&
        _controller.canRetrySearch &&
        ownerSessionIssueIsRetryable(issue);
    final String searchBlockedReason = _controller.isOffline
        ? l10n.ownerSessionSearchOfflineReason
        : ownerSessionBlockedReason(l10n, decision.blockReason);
    final bool showClear =
        _controller.searchQuery.isNotEmpty ||
        _controller.hasSearchResults ||
        issue != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          key: const ValueKey<String>('owner-session-search-row'),
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Expanded(
              child: EnvoyTextField(
                key: const ValueKey<String>('owner-session-search-field'),
                label: l10n.ownerSessionSearchLabel,
                hint: l10n.ownerSessionSearchHint,
                controller: _searchField,
                enabled: canSearch,
                textInputAction: TextInputAction.search,
                onChanged: _controller.updateSearchQuery,
                onSubmitted: (_) {
                  if (canSearch && _controller.searchQuery.trim().isNotEmpty) {
                    unawaited(_controller.submitSearch());
                  }
                },
              ),
            ),
            SizedBox(width: spacing.space2),
            _buildCompactIconAction(
              key: const ValueKey<String>('owner-session-search-submit'),
              icon: LucideIcons.search,
              label: l10n.ownerSessionSearchAction,
              busyLabel: sharedL10n.buttonBusySemantics(
                l10n.ownerSessionSearchAction,
              ),
              loading: searching,
              onPressed: canSearch && _controller.searchQuery.trim().isNotEmpty
                  ? () => unawaited(_controller.submitSearch())
                  : null,
            ),
            if (showClear) ...<Widget>[
              SizedBox(width: spacing.space2),
              EnvoyIconButton(
                key: const ValueKey<String>('owner-session-search-clear'),
                icon: LucideIcons.x,
                label: l10n.ownerSessionSearchClearAction,
                onPressed: canClear ? _controller.clearSearch : null,
              ),
            ],
          ],
        ),
        if (!decision.isAllowed) ...<Widget>[
          SizedBox(height: spacing.space2),
          EnvoyBlockedActionReason(reason: searchBlockedReason),
        ],
        if (issue != null) ...<Widget>[
          SizedBox(height: spacing.space3),
          EnvoyNoticeBanner(
            title: l10n.ownerSessionSearchErrorTitle,
            message: ownerSessionIssueMessage(l10n, issue),
            tone: EnvoyStatusTone.danger,
            actionLabel: canRetry ? sharedL10n.commonRetry : null,
            onAction: canRetry
                ? () => unawaited(_controller.retrySearch())
                : null,
          ),
        ],
        if (_controller.hasSearchResults) ...<Widget>[
          SizedBox(height: spacing.space3),
          _buildSearchResults(context, l10n),
        ],
      ],
    );
  }

  /// Compact icon-only action that keeps its accessible label and overlays a
  /// token-sized progress indicator while [loading] without changing the
  /// button's footprint.
  Widget _buildCompactIconAction({
    required Key key,
    required IconData icon,
    required String label,
    required String busyLabel,
    required bool loading,
    required VoidCallback? onPressed,
  }) {
    final EnvoySizing sizing = context.sizing;
    final EnvoyColors colors = context.colors;
    final Widget button = EnvoyIconButton(
      key: key,
      icon: icon,
      label: loading ? busyLabel : label,
      onPressed: loading ? null : onPressed,
    );
    if (!loading) {
      return button;
    }
    return Stack(
      alignment: Alignment.center,
      children: <Widget>[
        Opacity(opacity: 0, child: button),
        ExcludeSemantics(
          child: SizedBox(
            width: sizing.controlTouchMin,
            height: sizing.controlTouchMin,
            child: Center(
              child: SizedBox(
                width: sizing.iconSm,
                height: sizing.iconSm,
                child: CircularProgressIndicator(
                  strokeWidth: sizing.focusRingWidth,
                  color: colors.neutral700,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSearchResults(
    BuildContext context,
    OwnerSessionLocalizations l10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final List<SessionMessage> results = _controller.searchResults!;
    return Semantics(
      container: true,
      liveRegion: true,
      child: EnvoyCard(
        key: const ValueKey<String>('owner-session-search-results'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Semantics(
              header: true,
              child: Text(
                l10n.ownerSessionSearchResultsHeading,
                style: context.typography.heading.copyWith(
                  color: colors.textPrimary,
                ),
              ),
            ),
            SizedBox(height: spacing.space1),
            Text(
              l10n.ownerSessionSearchResultsCount(results.length),
              style: context.typography.label.copyWith(
                color: colors.textSecondary,
              ),
            ),
            SizedBox(height: spacing.space1),
            Text(
              l10n.ownerSessionSearchScopeNote,
              style: context.typography.caption.copyWith(
                color: colors.textSecondary,
              ),
            ),
            SizedBox(height: spacing.space3),
            if (results.isEmpty)
              _buildSearchEmpty(context, l10n)
            else
              for (var index = 0; index < results.length; index++) ...<Widget>[
                DecoratedBox(
                  key: ValueKey<String>(
                    'owner-session-search-result-${results[index].id}',
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceSecondary,
                    borderRadius: context.radii.sm,
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(spacing.space3),
                    child: _MessageContent(message: results[index]),
                  ),
                ),
                if (index < results.length - 1)
                  SizedBox(height: spacing.space2),
              ],
          ],
        ),
      ),
    );
  }

  Widget _buildSearchEmpty(
    BuildContext context,
    OwnerSessionLocalizations l10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ExcludeSemantics(
          child: Icon(
            LucideIcons.inbox,
            size: context.sizing.iconLg,
            color: colors.lagoon700,
          ),
        ),
        SizedBox(height: spacing.space2),
        Text(
          l10n.ownerSessionSearchEmptyTitle,
          textAlign: TextAlign.center,
          style: context.typography.heading.copyWith(color: colors.textPrimary),
        ),
        SizedBox(height: spacing.space1),
        Text(
          l10n.ownerSessionSearchEmptyMessage,
          textAlign: TextAlign.center,
          style: context.typography.body.copyWith(color: colors.textSecondary),
        ),
      ],
    );
  }

  Widget _buildConversation(
    BuildContext context,
    OwnerSessionLocalizations l10n,
    EnvoyLocalizations sharedL10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    final List<SessionMessage> messages = _controller.messages;
    final bool working = _controller.isAgentWorking;
    return Column(
      key: const ValueKey<String>('owner-session-conversation'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (messages.isEmpty && !working)
          _buildEmptyPrompt(context, l10n)
        else
          for (var index = 0; index < messages.length; index++) ...<Widget>[
            _SessionMessageCard(
              key: ValueKey<String>(
                'owner-session-message-${messages[index].id}',
              ),
              message: messages[index],
            ),
            if (index < messages.length - 1) SizedBox(height: spacing.space3),
          ],
        if (working) ...<Widget>[
          if (messages.isNotEmpty) SizedBox(height: spacing.space3),
          KeyedSubtree(
            key: const ValueKey<String>('owner-session-working'),
            child: EnvoyAgentActivityMotion(
              agentName: sharedL10n.agentIdentityOwn,
              workState: l10n.ownerSessionWorkingState,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildEmptyPrompt(
    BuildContext context,
    OwnerSessionLocalizations l10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    return EnvoyCard(
      key: const ValueKey<String>('owner-session-empty'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: ExcludeSemantics(
              child: Icon(
                LucideIcons.messageSquare,
                size: context.sizing.iconLg,
                color: colors.lagoon700,
              ),
            ),
          ),
          SizedBox(height: spacing.space3),
          Text(
            l10n.ownerSessionEmptyTitle,
            style: context.typography.title.copyWith(color: colors.textPrimary),
          ),
          SizedBox(height: spacing.space2),
          Text(
            l10n.ownerSessionEmptyMessage,
            style: context.typography.body.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMemoryPrompt(
    BuildContext context,
    OwnerSessionLocalizations l10n,
    EnvoyLocalizations sharedL10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final bool saving = _controller.isSavingMemory;
    final OfflineWriteDecision decision = _controller.writeDecision(
      OfflineActionKind.memoryMutation,
    );
    final OwnerSessionIssue? issue = _controller.memorySaveIssue;
    final bool canEdit = _controller.canEditMemoryPrompt;
    final bool canConfirm = _controller.canConfirmMemory;
    final bool canRetry =
        issue != null &&
        _controller.canRetryMemory &&
        ownerSessionIssueIsRetryable(issue) &&
        canConfirm;
    final String blockedReason = _controller.isOffline
        ? l10n.ownerSessionMemoryOfflineBlockedReason
        : ownerSessionBlockedReason(l10n, decision.blockReason);

    return EnvoyCard(
      key: const ValueKey<String>('owner-session-memory-prompt'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ExcludeSemantics(
                child: Icon(
                  LucideIcons.brain,
                  size: context.sizing.iconMd,
                  color: colors.lagoon700,
                ),
              ),
              SizedBox(width: spacing.space2),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    l10n.ownerSessionMemoryPromptHeading,
                    style: context.typography.heading.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: spacing.space2),
          Text(
            l10n.ownerSessionMemoryPromptIntro,
            style: context.typography.body.copyWith(
              color: colors.textSecondary,
            ),
          ),
          if (issue != null) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              title: l10n.ownerSessionMemorySaveErrorTitle,
              message: ownerSessionIssueMessage(l10n, issue),
              tone: EnvoyStatusTone.danger,
              actionLabel: canRetry ? sharedL10n.commonRetry : null,
              onAction: canRetry
                  ? () => unawaited(_controller.retrySaveMemory())
                  : null,
            ),
          ],
          if (!decision.isAllowed) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyBlockedActionReason(reason: blockedReason),
          ],
          SizedBox(height: spacing.space3),
          EnvoyTextField(
            key: const ValueKey<String>('owner-session-memory-label'),
            label: l10n.ownerSessionMemoryLabelLabel,
            controller: _memoryLabelField,
            enabled: canEdit,
            maxLength: 100,
            errorText: ownerSessionMemoryLabelFieldError(
              l10n,
              _controller.memoryLabelIssue,
            ),
            onChanged: _controller.updateMemoryLabelDraft,
          ),
          SizedBox(height: spacing.space3),
          EnvoyTextField(
            key: const ValueKey<String>('owner-session-memory-detail'),
            label: l10n.ownerSessionMemoryDetailLabel,
            controller: _memoryDetailField,
            enabled: canEdit,
            maxLength: 5000,
            minLines: 3,
            maxLines: 6,
            keyboardType: TextInputType.multiline,
            errorText: ownerSessionMemoryDetailFieldError(
              l10n,
              _controller.memoryDetailIssue,
            ),
            onChanged: _controller.updateMemoryDetailDraft,
          ),
          SizedBox(height: spacing.space4),
          Wrap(
            spacing: spacing.space2,
            runSpacing: spacing.space2,
            children: <Widget>[
              EnvoyPrimaryButton(
                key: const ValueKey<String>('owner-session-memory-confirm'),
                label: l10n.ownerSessionMemoryConfirmAction,
                icon: LucideIcons.check,
                loading: saving,
                onPressed: canConfirm
                    ? () => unawaited(_controller.saveMemory())
                    : null,
              ),
              EnvoySecondaryButton(
                key: const ValueKey<String>('owner-session-memory-dismiss'),
                label: l10n.ownerSessionMemoryDismissAction,
                onPressed: _controller.canDismissMemoryPrompt
                    ? _controller.dismissMemoryPrompt
                    : null,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildComposer(
    BuildContext context,
    OwnerSessionLocalizations l10n,
    EnvoyLocalizations sharedL10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    final bool working = _controller.isSubmittingTurn;
    final OfflineWriteDecision decision = _controller.writeDecision(
      OfflineActionKind.ownerSessionTurn,
    );
    final OwnerSessionIssue? issue = _controller.turnIssue;
    final OwnerSessionIssue? bannerIssue =
        issue != null && !ownerSessionTurnIssueIsValidation(issue)
        ? issue
        : null;
    final bool canSend =
        _controller.canSubmitTurn &&
        _controller.composerDraft.trim().isNotEmpty &&
        !working;
    final bool canRetry =
        bannerIssue != null &&
        _controller.turnRetryAvailable &&
        _controller.canRetryTurn &&
        ownerSessionIssueIsRetryable(bannerIssue) &&
        decision.isAllowed &&
        _controller.composerDraft.trim().isNotEmpty;
    final String bannerTitle =
        bannerIssue?.kind == OwnerSessionIssueKind.turnFailed
        ? l10n.ownerSessionIssueTurnFailedTitle
        : l10n.ownerSessionTurnErrorTitle;
    final String blockedReason = _controller.isOffline
        ? l10n.ownerSessionTurnOfflineBlocked
        : ownerSessionBlockedReason(l10n, decision.blockReason);

    return EnvoyCard(
      key: const ValueKey<String>('owner-session-composer'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (bannerIssue != null) ...<Widget>[
            EnvoyNoticeBanner(
              key: const ValueKey<String>('owner-session-turn-error'),
              title: bannerTitle,
              message: ownerSessionIssueMessage(l10n, bannerIssue),
              tone: EnvoyStatusTone.danger,
              actionLabel: canRetry ? sharedL10n.commonRetry : null,
              onAction: canRetry
                  ? () => unawaited(_controller.retryTurn())
                  : null,
            ),
            SizedBox(height: spacing.space3),
          ],
          Row(
            key: const ValueKey<String>('owner-session-composer-row'),
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Expanded(
                child: EnvoyTextField(
                  key: const ValueKey<String>('owner-session-composer-field'),
                  label: l10n.ownerSessionComposerLabel,
                  controller: _composerField,
                  enabled: !working,
                  maxLength: 10000,
                  minLines: 1,
                  maxLines: 3,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  errorText: ownerSessionMessageFieldError(l10n, issue),
                  onChanged: _controller.updateComposerDraft,
                ),
              ),
              SizedBox(width: spacing.space2),
              _buildCompactIconAction(
                key: const ValueKey<String>('owner-session-send'),
                icon: LucideIcons.send,
                label: l10n.ownerSessionSendAction,
                busyLabel: sharedL10n.buttonBusySemantics(
                  l10n.ownerSessionSendAction,
                ),
                loading: working,
                onPressed: canSend
                    ? () => unawaited(_controller.submitTurn())
                    : null,
              ),
            ],
          ),
          if (!decision.isAllowed) ...<Widget>[
            SizedBox(height: spacing.space2),
            EnvoyBlockedActionReason(reason: blockedReason),
          ],
        ],
      ),
    );
  }
}

class _SessionMessageCard extends StatelessWidget {
  const _SessionMessageCard({super.key, required this.message});

  final SessionMessage message;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    return EnvoyCard(
      backgroundColor: message.senderKind == SessionMessageSenderKind.owner
          ? colors.surfaceSecondary
          : colors.surface,
      child: _MessageContent(message: message),
    );
  }
}

class _MessageContent extends StatelessWidget {
  const _MessageContent({required this.message});

  final SessionMessage message;

  @override
  Widget build(BuildContext context) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final bool isAgent =
        message.senderKind == SessionMessageSenderKind.personalAgent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        EnvoyMessageDisclosure(
          sender: isAgent
              ? EnvoyMessageSenderKind.personalAgent
              : EnvoyMessageSenderKind.owner,
          agentId: isAgent ? message.senderPersonalAgentId : null,
        ),
        SizedBox(height: spacing.space2),
        Text(
          message.body,
          style: context.typography.body.copyWith(color: colors.textPrimary),
        ),
        SizedBox(height: spacing.space2),
        EnvoyRowMeta(
          text: context.formats.dateTime(message.createdAt),
          icon: LucideIcons.clock,
        ),
      ],
    );
  }
}
