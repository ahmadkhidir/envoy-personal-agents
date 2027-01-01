/// Screen 2: Owner Sessions (`/sessions`;
/// `docs/Envoy/screens/02-owner-sessions.md`; `FEAT-003`; `C-025`, `C-026`;
/// `docs/Envoy/user-flow/02-direct-personal-agent.md`).
///
/// The owner session list owns the screen: each resumable session shows its
/// title, latest-message preview, activity time, and status, with open,
/// rename, and delete actions. Starting a fresh session calls `C-025` and
/// navigates to the declared `/sessions/:id` route, while delete runs through
/// the shared destructive confirmation overlay with consequence text. Every
/// declared state composes shared theme tokens, shell, state views, notices,
/// and feature-local copy.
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
import 'l10n/owner_sessions_l10n.dart';
import 'owner_sessions_controller.dart';
import 'owner_sessions_messages.dart';

const int _maxSessionTitleLength = 100;

/// Route builder for `AppRoutes.ownerSessions` (`/sessions`).
Widget ownerSessionsRoute(
  BuildContext context,
  Map<String, String> parameters,
) {
  return const OwnerSessionsScreen();
}

class _ActionFailed implements Exception {
  const _ActionFailed();
}

/// Screen 2 Owner Sessions.
class OwnerSessionsScreen extends ConsumerStatefulWidget {
  const OwnerSessionsScreen({super.key, this.controller, this.onNavigate});

  /// Optional injected controller for deterministic widget tests. When null,
  /// the screen builds one from the app providers and owns its lifecycle.
  final OwnerSessionsController? controller;

  /// Navigation callback for declared routes. Defaults to `go_router` when
  /// present.
  final ValueChanged<String>? onNavigate;

  @override
  ConsumerState<OwnerSessionsScreen> createState() =>
      _OwnerSessionsScreenState();
}

class _OwnerSessionsScreenState extends ConsumerState<OwnerSessionsScreen> {
  late final TextEditingController _renameField;
  final FocusNode _renameFocus = FocusNode();
  late final OwnerSessionsController _controller;
  late final bool _ownsController;
  bool _drainScheduled = false;

  @override
  void initState() {
    super.initState();
    _renameField = TextEditingController();
    final OwnerSessionsController? injected = widget.controller;
    if (injected != null) {
      _controller = injected;
      _ownsController = false;
    } else {
      _controller = OwnerSessionsController(
        coreClient: ref.read(coreServiceClientProvider),
        connectivityMonitor: ref.read(connectivityMonitorProvider),
        offlineCache: ref.read(offlineCacheProvider),
      );
      _ownsController = true;
    }
    _controller.addListener(_onControllerChanged);
    _syncRenameField();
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
    _renameField.dispose();
    _renameFocus.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) {
      return;
    }
    _syncRenameField();
    setState(() {});
    _scheduleDrainFeedback();
  }

  void _syncRenameField() {
    final String draft = _controller.renameDraft;
    if (_renameField.text == draft) {
      return;
    }
    _renameField.value = TextEditingValue(
      text: draft,
      selection: TextSelection.collapsed(offset: draft.length),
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
    OwnerSessionsFeedback? latest;
    while (true) {
      final OwnerSessionsFeedback? next = _controller.takeFeedback();
      if (next == null) {
        break;
      }
      latest = next;
    }
    if (latest == null) {
      return;
    }
    final OwnerSessionsLocalizations l10n = context.ownerSessionsL10n;
    ScaffoldMessenger.of(context).clearSnackBars();
    EnvoyFeedback.show(
      context,
      message: ownerSessionsFeedbackMessage(l10n, latest),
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

  Future<void> _createSession() async {
    if (_controller.isCreating ||
        !_controller.canWrite(OfflineActionKind.ownerSessionMutation)) {
      return;
    }
    final OwnerSessionsActionResult result = await _controller.createSession();
    if (!mounted) {
      return;
    }
    final OwnerSession? created = result.session;
    if (result.isSuccess && created != null) {
      _navigate(AppRoutes.ownerSession(created.id));
    }
  }

  void _openSession(OwnerSession session) {
    if (!_controller.canWrite(OfflineActionKind.ownerSessionMutation)) {
      return;
    }
    _navigate(AppRoutes.ownerSession(session.id));
  }

  void _startRename(OwnerSession session) {
    if (!_controller.canWrite(OfflineActionKind.ownerSessionMutation)) {
      return;
    }
    _controller.startRename(session.id);
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      if (mounted && _controller.renamingSessionId == session.id) {
        _renameFocus.requestFocus();
      }
    });
  }

  Future<void> _confirmDelete(OwnerSession session) async {
    final OwnerSessionsLocalizations l10n = context.ownerSessionsL10n;
    final String title = session.title;
    await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return ListenableBuilder(
          listenable: _controller,
          builder: (BuildContext context, Widget? _) {
            final OfflineWriteDecision decision = _controller.writeDecision(
              OfflineActionKind.ownerSessionMutation,
            );
            final String blockedReason = _controller.isOffline
                ? l10n.ownerSessionsDeleteOfflineReason
                : ownerSessionsBlockedReason(l10n, decision.blockReason);
            return EnvoyDestructiveConfirmation(
              title: l10n.ownerSessionsDeleteConfirmTitle,
              message: l10n.ownerSessionsDeleteConfirmMessage(title),
              consequence: l10n.ownerSessionsDeleteConfirmConsequence,
              confirmLabel: l10n.ownerSessionsDeleteConfirmAction,
              errorMessage: l10n.ownerSessionsDeleteError(title),
              isOffline: !decision.isAllowed,
              offlineReason: blockedReason,
              onConfirm: () async {
                final OwnerSessionsActionResult result = await _controller
                    .deleteSession(session.id);
                if (!result.isSuccess) {
                  throw const _ActionFailed();
                }
              },
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final OwnerSessionsLocalizations l10n = context.ownerSessionsL10n;
    final EnvoyLocalizations sharedL10n = context.l10n;
    final EnvoySpacing spacing = context.spacing;
    final bool canCreate =
        _controller.canWrite(OfflineActionKind.ownerSessionMutation) &&
        !_controller.isCreating;

    return EnvoyNavigationShell(
      title: l10n.ownerSessionsTitle,
      selectedRoute: AppRoutes.ownerSessions,
      onNavigate: _navigate,
      scrollable: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ..._buildStatusNotices(context, l10n, sharedL10n),
          EnvoyPrimaryButton(
            key: const ValueKey<String>('owner-sessions-new-action'),
            label: l10n.ownerSessionsNewAction,
            icon: LucideIcons.plus,
            loading: _controller.isCreating,
            onPressed: canCreate ? () => unawaited(_createSession()) : null,
            expand: true,
          ),
          if (_controller.isCreating) ...<Widget>[
            SizedBox(height: spacing.space2),
            _OwnerSessionsProgressRow(label: l10n.ownerSessionsStarting),
          ],
          if (_controller.createIssue != null) ...<Widget>[
            SizedBox(height: spacing.space3),
            _buildCreateIssue(context, l10n, sharedL10n),
          ],
          SizedBox(height: spacing.space4),
          _buildContent(context, l10n, sharedL10n),
        ],
      ),
    );
  }

  List<Widget> _buildStatusNotices(
    BuildContext context,
    OwnerSessionsLocalizations l10n,
    EnvoyLocalizations sharedL10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    final List<Widget> notices = <Widget>[];
    final OfflineWriteDecision decision = _controller.writeDecision(
      OfflineActionKind.ownerSessionMutation,
    );
    if (_controller.isOffline) {
      notices.add(
        EnvoyNoticeBanner(
          title: l10n.ownerSessionsOfflineTitle,
          message: _controller.hasLoaded
              ? l10n.ownerSessionsOfflineMessage
              : l10n.ownerSessionsOfflineNoCacheMessage,
          tone: EnvoyStatusTone.warning,
          icon: LucideIcons.wifiOff,
          liveRegion: true,
        ),
      );
      notices.add(SizedBox(height: spacing.space2));
      notices.add(
        EnvoyBlockedActionReason(
          reason: l10n.ownerSessionsOfflineBlockedReason,
        ),
      );
      notices.add(SizedBox(height: spacing.space4));
    } else if (!decision.isAllowed) {
      notices.add(
        EnvoyBlockedActionReason(
          reason: ownerSessionsBlockedReason(l10n, decision.blockReason),
        ),
      );
      notices.add(SizedBox(height: spacing.space3));
    }

    final OwnerSessionsIssue? loadIssue = _controller.loadIssue;
    if (loadIssue != null && _controller.hasLoaded) {
      final bool canRetry =
          !_controller.isLoading &&
          !_controller.isOffline &&
          ownerSessionsIssueIsRetryable(loadIssue);
      notices.add(
        EnvoyNoticeBanner(
          title: l10n.ownerSessionsRefreshErrorTitle,
          message: ownerSessionsIssueMessage(l10n, loadIssue),
          tone: EnvoyStatusTone.danger,
          actionLabel: canRetry ? sharedL10n.commonRetry : null,
          onAction: canRetry ? () => unawaited(_controller.refresh()) : null,
        ),
      );
      notices.add(SizedBox(height: spacing.space3));
    }
    return notices;
  }

  Widget _buildCreateIssue(
    BuildContext context,
    OwnerSessionsLocalizations l10n,
    EnvoyLocalizations sharedL10n,
  ) {
    final OwnerSessionsIssue issue = _controller.createIssue!;
    final bool canRetry =
        _controller.canRetryCreate &&
        ownerSessionsIssueIsRetryable(issue) &&
        _controller.canWrite(OfflineActionKind.ownerSessionMutation);
    return EnvoyNoticeBanner(
      title: l10n.ownerSessionsCreateErrorTitle,
      message: ownerSessionsIssueMessage(l10n, issue),
      tone: EnvoyStatusTone.danger,
      actionLabel: canRetry ? sharedL10n.commonRetry : null,
      onAction: canRetry ? () => unawaited(_createSession()) : null,
    );
  }

  Widget _buildContent(
    BuildContext context,
    OwnerSessionsLocalizations l10n,
    EnvoyLocalizations sharedL10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    if (!_controller.hasLoaded) {
      if (_controller.isOffline) {
        return _buildOfflineEmpty(context, l10n);
      }
      final OwnerSessionsIssue? loadIssue = _controller.loadIssue;
      if (loadIssue != null && !_controller.isInitialLoading) {
        return EnvoyErrorView(
          key: const ValueKey<String>('owner-sessions-error'),
          title: l10n.ownerSessionsLoadErrorTitle,
          message: ownerSessionsIssueMessage(l10n, loadIssue),
          retryLabel: sharedL10n.commonRetry,
          onRetry: () => unawaited(_controller.refresh()),
        );
      }
      return EnvoyLoadingView(
        key: const ValueKey<String>('owner-sessions-loading'),
        message: l10n.ownerSessionsLoading,
      );
    }
    if (_controller.sessions.isEmpty) {
      final bool canCreate =
          _controller.canWrite(OfflineActionKind.ownerSessionMutation) &&
          !_controller.isCreating;
      return EnvoyEmptyView(
        key: const ValueKey<String>('owner-sessions-empty'),
        illustration: EnvoyRouteAsset.noOwnerSessionsRoute,
        title: l10n.ownerSessionsEmptyTitle,
        message: l10n.ownerSessionsEmptyMessage,
        actionLabel: l10n.ownerSessionsEmptyAction,
        onAction: canCreate ? () => unawaited(_createSession()) : null,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var index = 0; index < _controller.sessions.length; index++) ...[
          if (index > 0) SizedBox(height: spacing.space3),
          _buildSessionCard(
            context,
            l10n,
            sharedL10n,
            _controller.sessions[index],
          ),
        ],
      ],
    );
  }

  Widget _buildOfflineEmpty(
    BuildContext context,
    OwnerSessionsLocalizations l10n,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    return EnvoyCard(
      key: const ValueKey<String>('owner-sessions-offline-empty'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ExcludeSemantics(
            child: Icon(
              LucideIcons.wifiOff,
              size: context.sizing.iconLg,
              color: colors.lagoon700,
            ),
          ),
          SizedBox(height: spacing.space3),
          Text(
            l10n.ownerSessionsOfflineEmptyTitle,
            textAlign: TextAlign.center,
            style: context.typography.heading.copyWith(
              color: colors.textPrimary,
            ),
          ),
          SizedBox(height: spacing.space2),
          Text(
            l10n.ownerSessionsOfflineEmptyMessage,
            textAlign: TextAlign.center,
            style: context.typography.body.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSessionCard(
    BuildContext context,
    OwnerSessionsLocalizations l10n,
    EnvoyLocalizations sharedL10n,
    OwnerSession session,
  ) {
    final EnvoySpacing spacing = context.spacing;
    final bool canMutate = _controller.canWrite(
      OfflineActionKind.ownerSessionMutation,
    );
    final bool isRenaming = _controller.renamingSessionId == session.id;
    final bool deleting = _controller.isDeleting(session.id);
    final String preview = (session.previewText?.trim().isNotEmpty ?? false)
        ? session.previewText!.trim()
        : l10n.ownerSessionsNoPreview;
    final String activityTime = context.formats.dateTime(session.updatedAt);
    final ({EnvoyStatusTone tone, IconData icon}) statusAppearance =
        _statusAppearance(session.status);
    final String statusLabel = ownerSessionsStatusLabel(l10n, session.status);

    return EnvoyCard(
      key: ValueKey<String>('owner-session-${session.id}'),
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          EnvoyListRow(
            key: ValueKey<String>('owner-session-open-${session.id}'),
            title: session.title,
            subtitle: preview,
            onTap: canMutate && !isRenaming
                ? () => _openSession(session)
                : null,
          ),
          Padding(
            padding: EdgeInsets.only(
              left: spacing.space3,
              right: spacing.space3,
              bottom: spacing.space3,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Wrap(
                  spacing: spacing.space2,
                  runSpacing: spacing.space1,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    EnvoyStatusPill(
                      label: statusLabel,
                      tone: statusAppearance.tone,
                      icon: statusAppearance.icon,
                    ),
                    EnvoyRowMeta(icon: LucideIcons.clock, text: activityTime),
                  ],
                ),
                SizedBox(height: spacing.space2),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    EnvoyIconButton(
                      key: ValueKey<String>(
                        'owner-session-rename-${session.id}',
                      ),
                      icon: LucideIcons.pencil,
                      label: l10n.ownerSessionsRenameFor(session.title),
                      onPressed:
                          canMutate &&
                              !deleting &&
                              !isRenaming &&
                              !_controller.isRenaming
                          ? () => _startRename(session)
                          : null,
                    ),
                    SizedBox(width: spacing.space1),
                    EnvoyIconButton(
                      key: ValueKey<String>(
                        'owner-session-delete-${session.id}',
                      ),
                      icon: LucideIcons.trash2,
                      label: l10n.ownerSessionsDeleteFor(session.title),
                      onPressed: canMutate && !deleting && !isRenaming
                          ? () => unawaited(_confirmDelete(session))
                          : null,
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (isRenaming)
            _buildRenameComposer(context, l10n, sharedL10n, session),
        ],
      ),
    );
  }

  Widget _buildRenameComposer(
    BuildContext context,
    OwnerSessionsLocalizations l10n,
    EnvoyLocalizations sharedL10n,
    OwnerSession session,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;
    final OfflineWriteDecision decision = _controller.writeDecision(
      OfflineActionKind.ownerSessionMutation,
    );
    final bool canWrite = decision.isAllowed && !_controller.isRenaming;
    final OwnerSessionsIssue? issue = _controller.renameIssue;
    final bool canRetry =
        issue != null &&
        _controller.canRetryRename &&
        decision.isAllowed &&
        ownerSessionsIssueIsRetryable(issue);

    return Column(
      key: ValueKey<String>('owner-session-rename-composer-${session.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Divider(color: colors.border, height: sizing.focusRingWidth),
        Padding(
          padding: EdgeInsets.all(spacing.space3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              EnvoyTextField(
                key: ValueKey<String>(
                  'owner-session-rename-field-${session.id}',
                ),
                label: l10n.ownerSessionsRenameFieldLabel,
                helper: l10n.ownerSessionsRenameHelper,
                controller: _renameField,
                focusNode: _renameFocus,
                enabled: !_controller.isRenaming,
                maxLength: _maxSessionTitleLength,
                textInputAction: TextInputAction.done,
                onChanged: _controller.updateRenameDraft,
                onSubmitted: (_) {
                  if (canWrite) {
                    unawaited(_controller.saveRename());
                  }
                },
              ),
              if (_controller.isRenaming) ...<Widget>[
                SizedBox(height: spacing.space2),
                _OwnerSessionsProgressRow(
                  label: l10n.ownerSessionsRenameSaving,
                ),
              ],
              if (!decision.isAllowed) ...<Widget>[
                SizedBox(height: spacing.space2),
                EnvoyBlockedActionReason(
                  reason: _controller.isOffline
                      ? l10n.ownerSessionsOfflineBlockedReason
                      : ownerSessionsBlockedReason(l10n, decision.blockReason),
                ),
              ],
              if (issue != null) ...<Widget>[
                SizedBox(height: spacing.space3),
                EnvoyNoticeBanner(
                  title: l10n.ownerSessionsRenameErrorTitle,
                  message: ownerSessionsIssueMessage(l10n, issue),
                  tone: EnvoyStatusTone.danger,
                  actionLabel: canRetry ? sharedL10n.commonRetry : null,
                  onAction: canRetry
                      ? () => unawaited(_controller.saveRename())
                      : null,
                ),
              ],
              SizedBox(height: spacing.space3),
              Wrap(
                spacing: spacing.space2,
                runSpacing: spacing.space2,
                children: <Widget>[
                  EnvoyPrimaryButton(
                    label: l10n.ownerSessionsRenameSaveAction,
                    loading: _controller.isRenaming,
                    onPressed: canWrite
                        ? () => unawaited(_controller.saveRename())
                        : null,
                  ),
                  EnvoySecondaryButton(
                    label: sharedL10n.commonCancel,
                    onPressed: _controller.isRenaming
                        ? null
                        : _controller.cancelRename,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  ({EnvoyStatusTone tone, IconData icon}) _statusAppearance(
    OwnerSessionStatus status,
  ) {
    return switch (status) {
      OwnerSessionStatus.active => (
        tone: EnvoyStatusTone.success,
        icon: LucideIcons.circleCheck,
      ),
      OwnerSessionStatus.closed => (
        tone: EnvoyStatusTone.neutral,
        icon: LucideIcons.circlePause,
      ),
      OwnerSessionStatus.deleted => (
        tone: EnvoyStatusTone.danger,
        icon: LucideIcons.trash2,
      ),
    };
  }
}

class _OwnerSessionsProgressRow extends StatelessWidget {
  const _OwnerSessionsProgressRow({required this.label});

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
