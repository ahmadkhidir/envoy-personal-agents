/// Screen 2: Owner Sessions (`/sessions`;
/// `docs/Envoy/screens/02-owner-sessions.md`; `FEAT-003`; `C-025`, `C-026`;
/// `docs/Envoy/user-flow/02-direct-personal-agent.md`).
///
/// The owner session list owns the screen: cards are grouped by activity date,
/// each showing its capitalised title and (only when not active) status, with
/// an actions menu opening edit and delete popup modals. Starting a fresh session calls `C-025` and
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

enum _SessionMenuAction { edit, delete }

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

  Future<void> _openEditModal(OwnerSession session) async {
    if (!_controller.canWrite(OfflineActionKind.ownerSessionMutation)) {
      return;
    }
    _controller.startRename(session.id);
    final Future<bool?> future = showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        return _EditSessionDialog(
          controller: _controller,
          sessionId: session.id,
          fieldController: _renameField,
          focusNode: _renameFocus,
        );
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      if (mounted) {
        _renameFocus.requestFocus();
      }
    });
    final bool? saved = await future;
    if (!mounted) {
      return;
    }
    if (saved != true) {
      _controller.cancelRename();
    }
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
    final List<(DateTime, List<OwnerSession>)> groups =
        <(DateTime, List<OwnerSession>)>[];
    for (final OwnerSession session in _controller.sessions) {
      final DateTime local = session.updatedAt.toLocal();
      final DateTime day = DateTime(local.year, local.month, local.day);
      if (groups.isEmpty || groups.last.$1 != day) {
        groups.add((day, <OwnerSession>[session]));
      } else {
        groups.last.$2.add(session);
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var groupIndex = 0; groupIndex < groups.length; groupIndex++) ...[
          if (groupIndex > 0) SizedBox(height: spacing.space4),
          _buildDateGroupHeader(context, groups[groupIndex].$1, groups[groupIndex].$2.first.updatedAt),
          SizedBox(height: spacing.space2),
          for (var index = 0; index < groups[groupIndex].$2.length; index++) ...[
            if (index > 0) SizedBox(height: spacing.space3),
            _buildSessionCard(
              context,
              l10n,
              groups[groupIndex].$2[index],
            ),
          ],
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

  Widget _buildDateGroupHeader(
    BuildContext context,
    DateTime day,
    DateTime sample,
  ) {
    final String label = context.formats.date(sample);
    final String keyPart =
        '${day.year.toString().padLeft(4, '0')}-'
        '${day.month.toString().padLeft(2, '0')}-'
        '${day.day.toString().padLeft(2, '0')}';
    return Padding(
      padding: EdgeInsets.only(bottom: context.spacing.space1),
      child: Semantics(
        header: true,
        child: Text(
          label,
          key: ValueKey<String>('owner-sessions-day-$keyPart'),
          style: context.typography.label.copyWith(
            color: context.colors.textSecondary,
          ),
        ),
      ),
    );
  }

  String _displayTitle(String title) {
    final String trimmed = title.trim();
    if (trimmed.isEmpty) {
      return title;
    }
    return trimmed[0].toUpperCase() + trimmed.substring(1);
  }

  Widget _buildSessionCard(
    BuildContext context,
    OwnerSessionsLocalizations l10n,
    OwnerSession session,
  ) {
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    final EnvoySizing sizing = context.sizing;
    final bool canMutate = _controller.canWrite(
      OfflineActionKind.ownerSessionMutation,
    );
    final bool deleting = _controller.isDeleting(session.id);
    final String title = _displayTitle(session.title);
    final bool showStatus = session.status != OwnerSessionStatus.active;
    final ({EnvoyStatusTone tone, IconData icon}) statusAppearance =
        _statusAppearance(session.status);
    final String statusLabel = ownerSessionsStatusLabel(l10n, session.status);
    final bool menuEnabled = canMutate && !deleting;

    return KeyedSubtree(
      key: ValueKey<String>('owner-session-open-${session.id}'),
      child: EnvoyCard(
        key: ValueKey<String>('owner-session-${session.id}'),
        padding: EdgeInsets.zero,
        onTap: canMutate && !deleting ? () => _openSession(session) : null,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  spacing.space4,
                  spacing.space3,
                  spacing.space2,
                  spacing.space3,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        title,
                        key: ValueKey<String>(
                          'owner-session-card-title-${session.id}',
                        ),
                        style: context.typography.body.copyWith(
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                    if (showStatus) ...<Widget>[
                      SizedBox(width: spacing.space2),
                      EnvoyStatusPill(
                        label: statusLabel,
                        tone: statusAppearance.tone,
                        icon: statusAppearance.icon,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.only(right: spacing.space1),
              child: PopupMenuButton<_SessionMenuAction>(
                key: ValueKey<String>('owner-session-menu-${session.id}'),
                enabled: menuEnabled,
                tooltip: l10n.ownerSessionsMenuFor(title),
                position: PopupMenuPosition.under,
                color: colors.surface,
                surfaceTintColor: colors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: context.radii.md,
                ),
                icon: Icon(
                  LucideIcons.ellipsisVertical,
                  size: sizing.iconMd,
                  color: menuEnabled ? colors.neutral700 : colors.neutral500,
                ),
                onSelected: (_SessionMenuAction action) {
                  switch (action) {
                    case _SessionMenuAction.edit:
                      unawaited(_openEditModal(session));
                    case _SessionMenuAction.delete:
                      unawaited(_confirmDelete(session));
                  }
                },
                itemBuilder: (BuildContext context) {
                  return <PopupMenuEntry<_SessionMenuAction>>[
                    PopupMenuItem<_SessionMenuAction>(
                      key: ValueKey<String>('owner-session-edit-${session.id}'),
                      value: _SessionMenuAction.edit,
                      child: Row(
                        children: <Widget>[
                          Icon(
                            LucideIcons.pencil,
                            size: sizing.iconSm,
                            color: colors.neutral700,
                          ),
                          SizedBox(width: spacing.space2),
                          Text(
                            l10n.ownerSessionsMenuEditAction,
                            style: context.typography.body.copyWith(
                              color: colors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuItem<_SessionMenuAction>(
                      key: ValueKey<String>(
                        'owner-session-delete-${session.id}',
                      ),
                      value: _SessionMenuAction.delete,
                      child: Row(
                        children: <Widget>[
                          Icon(
                            LucideIcons.trash2,
                            size: sizing.iconSm,
                            color: colors.danger700,
                          ),
                          SizedBox(width: spacing.space2),
                          Text(
                            l10n.ownerSessionsMenuDeleteAction,
                            style: context.typography.body.copyWith(
                              color: colors.danger700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ];
                },
              ),
            ),
          ],
        ),
      ),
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

class _EditSessionDialog extends StatelessWidget {
  const _EditSessionDialog({
    required this.controller,
    required this.sessionId,
    required this.fieldController,
    required this.focusNode,
  });

  final OwnerSessionsController controller;
  final String sessionId;
  final TextEditingController fieldController;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) {
    final OwnerSessionsLocalizations l10n = context.ownerSessionsL10n;
    final EnvoyLocalizations sharedL10n = context.l10n;
    final EnvoyColors colors = context.colors;
    final EnvoySpacing spacing = context.spacing;
    return ListenableBuilder(
      listenable: controller,
      builder: (BuildContext context, Widget? _) {
        final bool saving = controller.isRenaming;
        final OfflineWriteDecision decision = controller.writeDecision(
          OfflineActionKind.ownerSessionMutation,
        );
        final OwnerSessionsIssue? issue = controller.renameIssue;
        final bool canWrite = decision.isAllowed && !saving;
        final bool canRetry =
            issue != null &&
            controller.canRetryRename &&
            decision.isAllowed &&
            ownerSessionsIssueIsRetryable(issue);
        final String blockedReason = controller.isOffline
            ? l10n.ownerSessionsOfflineBlockedReason
            : ownerSessionsBlockedReason(l10n, decision.blockReason);
        Future<void> save() async {
          final OwnerSessionsActionResult result = await controller.saveRename();
          if (result.isSuccess && context.mounted) {
            Navigator.of(context).pop(true);
          }
        }

        return PopScope(
          canPop: !saving,
          child: AlertDialog(
            backgroundColor: colors.surface,
            surfaceTintColor: colors.surface,
            shape: RoundedRectangleBorder(borderRadius: context.radii.lg),
            insetPadding: EdgeInsets.all(spacing.space4),
            titlePadding: EdgeInsets.fromLTRB(
              spacing.space5,
              spacing.space5,
              spacing.space5,
              spacing.space3,
            ),
            contentPadding: EdgeInsets.only(
              left: spacing.space5,
              right: spacing.space5,
              bottom: spacing.space3,
            ),
            actionsPadding: EdgeInsets.only(
              left: spacing.space5,
              right: spacing.space5,
              bottom: spacing.space5,
            ),
            title: Text(
              l10n.ownerSessionsEditTitle,
              style: context.typography.title.copyWith(
                color: colors.textPrimary,
              ),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  EnvoyTextField(
                    key: ValueKey<String>(
                      'owner-session-rename-field-$sessionId',
                    ),
                    label: l10n.ownerSessionsRenameFieldLabel,
                    helper: l10n.ownerSessionsRenameHelper,
                    controller: fieldController,
                    focusNode: focusNode,
                    enabled: !saving,
                    maxLength: _maxSessionTitleLength,
                    textInputAction: TextInputAction.done,
                    onChanged: controller.updateRenameDraft,
                    onSubmitted: (_) {
                      if (canWrite) {
                        unawaited(save());
                      }
                    },
                  ),
                  if (saving) ...<Widget>[
                    SizedBox(height: spacing.space2),
                    _OwnerSessionsProgressRow(
                      label: l10n.ownerSessionsRenameSaving,
                    ),
                  ],
                  if (!decision.isAllowed) ...<Widget>[
                    SizedBox(height: spacing.space2),
                    EnvoyBlockedActionReason(reason: blockedReason),
                  ],
                  if (issue != null) ...<Widget>[
                    SizedBox(height: spacing.space3),
                    EnvoyNoticeBanner(
                      title: l10n.ownerSessionsRenameErrorTitle,
                      message: ownerSessionsIssueMessage(l10n, issue),
                      tone: EnvoyStatusTone.danger,
                      actionLabel: canRetry ? sharedL10n.commonRetry : null,
                      onAction: canRetry ? () => unawaited(save()) : null,
                    ),
                  ],
                ],
              ),
            ),
            actions: <Widget>[
              EnvoySecondaryButton(
                key: const ValueKey<String>('owner-session-rename-cancel'),
                label: sharedL10n.commonCancel,
                onPressed: saving
                    ? null
                    : () {
                        controller.cancelRename();
                        Navigator.of(context).pop(false);
                      },
              ),
              EnvoyPrimaryButton(
                key: const ValueKey<String>('owner-session-rename-save'),
                label: l10n.ownerSessionsRenameSaveAction,
                loading: saving,
                onPressed: canWrite ? () => unawaited(save()) : null,
              ),
            ],
          ),
        );
      },
    );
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
