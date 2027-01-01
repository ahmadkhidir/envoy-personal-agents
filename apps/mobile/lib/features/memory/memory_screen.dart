/// Screen 7: Memory (`/memory`;
/// `docs/Envoy/screens/07-memory.md`; `FEAT-010`; `C-043`, `C-044`).
///
/// The confirmed memory list owns the first view as the screen's Visual Focus.
/// A new detail opens a blank editor above the list and a selected detail edits
/// in place; deletion opens the shared blocking confirmation overlay naming the
/// selected detail. Every declared state composes the shared theme tokens,
/// navigation shell, state views, notices, and confirmation overlay.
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
import 'l10n/memory_l10n.dart';
import 'memory_controller.dart';
import 'memory_messages.dart';

/// Route builder for `AppRoutes.memory` (`/memory`).
Widget memoryRoute(BuildContext context, Map<String, String> parameters) {
  return const MemoryScreen();
}

class _ActionFailed implements Exception {
  const _ActionFailed();
}

/// Screen 7 Memory.
class MemoryScreen extends ConsumerStatefulWidget {
  const MemoryScreen({super.key, this.controller, this.onNavigate});

  /// Optional injected controller for deterministic widget tests. When null,
  /// the screen builds one from the app providers and owns its lifecycle.
  final MemoryController? controller;

  /// Navigation callback for declared routes. Defaults to `go_router` when
  /// present.
  final ValueChanged<String>? onNavigate;

  @override
  ConsumerState<MemoryScreen> createState() => _MemoryScreenState();
}

class _MemoryScreenState extends ConsumerState<MemoryScreen> {
  late final MemoryController _controller;
  late final bool _ownsController;
  late final TextEditingController _labelField;
  late final TextEditingController _detailField;
  final FocusNode _labelFocus = FocusNode();
  bool _drainScheduled = false;

  @override
  void initState() {
    super.initState();
    _labelField = TextEditingController();
    _detailField = TextEditingController();
    final MemoryController? injected = widget.controller;
    if (injected != null) {
      _controller = injected;
      _ownsController = false;
    } else {
      _controller = MemoryController(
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
    _labelField.dispose();
    _detailField.dispose();
    _labelFocus.dispose();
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
    _syncText(_labelField, _controller.labelDraft);
    _syncText(_detailField, _controller.detailDraft);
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
    final MemoryLocalizations l10n = context.memoryL10n;
    MemoryFeedback? feedback = _controller.takeFeedback();
    while (feedback != null) {
      ScaffoldMessenger.of(context).clearSnackBars();
      EnvoyFeedback.show(
        context,
        message: memoryFeedbackMessage(l10n, feedback),
        tone: EnvoyStatusTone.success,
      );
      feedback = _controller.takeFeedback();
    }
  }

  void _navigate(String route) {
    final ValueChanged<String>? callback = widget.onNavigate;
    if (callback != null) {
      callback(route);
      return;
    }
    GoRouter.maybeOf(context)?.go(route);
  }

  void _startCreate() {
    _controller.startCreate();
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      if (mounted && _controller.isCreatingNew) {
        _labelFocus.requestFocus();
      }
    });
  }

  void _selectMemory(String memoryId) {
    _controller.selectMemory(memoryId);
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      if (mounted && _controller.selectedMemoryId == memoryId) {
        _labelFocus.requestFocus();
      }
    });
  }

  Future<void> _saveEditor() async {
    if (_controller.isSaving) {
      return;
    }
    await _controller.saveEditor();
  }

  Future<void> _confirmDelete(ConfirmedMemory memory) async {
    final MemoryLocalizations l10n = context.memoryL10n;
    final EnvoyLocalizations sharedL10n = context.l10n;
    _controller.clearDeleteIssue();
    await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return ListenableBuilder(
          listenable: _controller,
          builder: (BuildContext context, Widget? _) {
            final OfflineWriteDecision decision = _controller.writeDecision(
              OfflineActionKind.memoryMutation,
            );
            final bool blocked = !decision.isAllowed;
            final String blockedReason = _controller.isOffline
                ? l10n.memoryDeleteOfflineReason
                : memoryBlockedReason(l10n, decision.blockReason);
            return EnvoyDestructiveConfirmation(
              title: l10n.memoryDeleteTitle,
              message: l10n.memoryDeleteMessage(memory.label),
              consequence: l10n.memoryDeleteConsequence,
              confirmLabel: l10n.memoryDeleteConfirm,
              cancelLabel: sharedL10n.commonCancel,
              errorMessage: l10n.memoryDeleteErrorMessage,
              isOffline: blocked,
              offlineReason: blocked ? blockedReason : null,
              onConfirm: () async {
                final MemoryActionResult result = await _controller
                    .deleteMemory(memory.id);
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
    final MemoryLocalizations l10n = context.memoryL10n;
    final EnvoyLocalizations sharedL10n = context.l10n;
    final EnvoySpacing spacing = context.spacing;
    return EnvoyNavigationShell(
      title: l10n.memoryTitle,
      selectedRoute: AppRoutes.memory,
      onNavigate: _navigate,
      scrollable: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ..._buildStatusNotices(context, l10n, sharedL10n),
          _buildContent(context, l10n, sharedL10n),
          SizedBox(height: spacing.space4),
        ],
      ),
    );
  }

  List<Widget> _buildStatusNotices(
    BuildContext context,
    MemoryLocalizations l10n,
    EnvoyLocalizations sharedL10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    final List<Widget> notices = <Widget>[];
    if (_controller.isOffline) {
      notices.add(
        EnvoyNoticeBanner(
          key: const ValueKey<String>('memory-offline-notice'),
          title: l10n.memoryOfflineTitle,
          message: _controller.hasLoaded
              ? l10n.memoryOfflineMessage
              : l10n.memoryOfflineNoCacheMessage,
          tone: EnvoyStatusTone.warning,
          icon: LucideIcons.wifiOff,
          liveRegion: false,
        ),
      );
      notices.add(SizedBox(height: spacing.space2));
      if (_controller.hasLoaded) {
        notices.add(
          EnvoyBlockedActionReason(
            key: const ValueKey<String>('memory-offline-blocked-reason'),
            reason: l10n.memoryOfflineBlockedReason,
          ),
        );
        notices.add(SizedBox(height: spacing.space4));
      } else {
        notices.add(SizedBox(height: spacing.space2));
      }
    } else if (_controller.hasLoaded &&
        !_controller.isLoading &&
        !_controller.canWrite(OfflineActionKind.memoryMutation)) {
      final OfflineWriteDecision decision = _controller.writeDecision(
        OfflineActionKind.memoryMutation,
      );
      notices.add(
        EnvoyBlockedActionReason(
          reason: memoryBlockedReason(l10n, decision.blockReason),
        ),
      );
      notices.add(SizedBox(height: spacing.space3));
    }

    final MemoryIssue? loadIssue = _controller.loadIssue;
    if (loadIssue != null && _controller.hasLoaded) {
      final bool canRetry =
          _controller.canRetryLoad && memoryIssueIsRetryable(loadIssue);
      notices.add(
        EnvoyNoticeBanner(
          key: const ValueKey<String>('memory-refresh-error'),
          title: l10n.memoryRefreshErrorTitle,
          message: memoryIssueMessage(l10n, loadIssue),
          tone: EnvoyStatusTone.danger,
          actionLabel: canRetry ? sharedL10n.commonRetry : null,
          onAction: canRetry
              ? () => unawaited(_controller.retryLoad())
              : null,
        ),
      );
      notices.add(SizedBox(height: spacing.space3));
    }
    return notices;
  }

  Widget _buildContent(
    BuildContext context,
    MemoryLocalizations l10n,
    EnvoyLocalizations sharedL10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    if (!_controller.hasLoaded) {
      if (_controller.isOffline) {
        return _buildOfflineUnavailable(context, l10n);
      }
      if (_controller.loadIssue != null) {
        final MemoryIssue issue = _controller.loadIssue!;
        return EnvoyCard(
          key: const ValueKey<String>('memory-load-error'),
          child: EnvoyErrorView(
            title: l10n.memoryLoadErrorTitle,
            message: memoryIssueMessage(l10n, issue),
            retryLabel: sharedL10n.commonRetry,
            onRetry: _controller.canRetryLoad
                ? () => unawaited(_controller.retryLoad())
                : null,
          ),
        );
      }
      return EnvoyCard(
        key: const ValueKey<String>('memory-loading'),
        child: EnvoyLoadingView(message: l10n.memoryLoading),
      );
    }

    final List<ConfirmedMemory> memories = _controller.memories;
    final bool empty = memories.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _buildListHeader(context, l10n),
        SizedBox(height: spacing.space4),
        if (_controller.isCreatingNew) ...<Widget>[
          _buildEditorCard(context, l10n, sharedL10n, creating: true),
          SizedBox(height: spacing.space4),
        ],
        if (empty)
          if (!_controller.isCreatingNew)
            EnvoyCard(
              key: const ValueKey<String>('memory-empty'),
              child: EnvoyEmptyView(
                illustration: EnvoyRouteAsset.noConfirmedMemoryRoute,
                title: l10n.memoryEmptyTitle,
                message: l10n.memoryEmptyMessage,
                actionLabel: l10n.memoryEmptyAction,
                onAction: () => _navigate(AppRoutes.ownerSessions),
              ),
            )
          else
            const SizedBox.shrink()
        else
          for (var index = 0; index < memories.length; index++) ...<Widget>[
            if (index > 0) SizedBox(height: spacing.space3),
            _buildMemoryItem(context, l10n, sharedL10n, memories[index]),
          ],
      ],
    );
  }

  Widget _buildOfflineUnavailable(
    BuildContext context,
    MemoryLocalizations l10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    return EnvoyCard(
      key: const ValueKey<String>('memory-offline-unavailable'),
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
            l10n.memoryOfflineTitle,
            textAlign: TextAlign.center,
            style: context.typography.heading.copyWith(
              color: context.colors.textPrimary,
            ),
          ),
          SizedBox(height: spacing.space1),
          Text(
            l10n.memoryOfflineNoCacheMessage,
            textAlign: TextAlign.center,
            style: context.typography.body.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildListHeader(
    BuildContext context,
    MemoryLocalizations l10n,
  ) {
    final EnvoySpacing spacing = context.spacing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(
            l10n.memoryListHeading,
            style: context.typography.title.copyWith(
              color: context.colors.textPrimary,
            ),
          ),
        ),
        SizedBox(height: spacing.space1),
        Text(
          l10n.memoryListDescription,
          style: context.typography.body.copyWith(
            color: context.colors.textSecondary,
          ),
        ),
        SizedBox(height: spacing.space3),
        EnvoySecondaryButton(
          key: const ValueKey<String>('memory-add-detail'),
          label: l10n.memoryAddAction,
          icon: LucideIcons.plus,
          onPressed: _controller.canStartCreate ? _startCreate : null,
          expand: true,
        ),
      ],
    );
  }

  Widget _buildMemoryItem(
    BuildContext context,
    MemoryLocalizations l10n,
    EnvoyLocalizations sharedL10n,
    ConfirmedMemory memory,
  ) {
    final bool selected = _controller.selectedMemoryId == memory.id;
    if (selected) {
      return _buildEditorCard(
        context,
        l10n,
        sharedL10n,
        creating: false,
        memoryId: memory.id,
      );
    }
    final EnvoySpacing spacing = context.spacing;
    final EnvoyColors colors = context.colors;
    final EnvoyTypography typography = context.typography;
    final bool canEdit = _controller.canEditSelection;
    final bool deleteBusy = _controller.isDeleting;
    return EnvoyCard(
      key: ValueKey<String>('memory-item-${memory.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(
              memory.label,
              style: typography.heading.copyWith(color: colors.textPrimary),
            ),
          ),
          SizedBox(height: spacing.space1),
          Text(
            memory.detailText,
            style: typography.body.copyWith(color: colors.textPrimary),
          ),
          SizedBox(height: spacing.space2),
          EnvoyRowMeta(
            text: l10n.memoryUpdatedAt(
              context.formats.dateTime(memory.updatedAt),
            ),
          ),
          SizedBox(height: spacing.space2),
          Wrap(
            spacing: spacing.space2,
            runSpacing: spacing.space2,
            children: <Widget>[
              EnvoyTextButton(
                key: ValueKey<String>('memory-edit-${memory.id}'),
                label: l10n.memoryEditAction,
                icon: LucideIcons.pencil,
                onPressed: canEdit ? () => _selectMemory(memory.id) : null,
              ),
              EnvoyTextButton(
                key: ValueKey<String>('memory-delete-${memory.id}'),
                label: l10n.memoryDeleteAction,
                icon: LucideIcons.trash2,
                onPressed: deleteBusy
                    ? null
                    : () => unawaited(_confirmDelete(memory)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEditorCard(
    BuildContext context,
    MemoryLocalizations l10n,
    EnvoyLocalizations sharedL10n, {
    required bool creating,
    String? memoryId,
  }) {
    final EnvoySpacing spacing = context.spacing;
    final EnvoyColors colors = context.colors;
    final EnvoyTypography typography = context.typography;
    final MemoryIssue? labelIssue = _controller.labelIssue;
    final MemoryIssue? detailIssue = _controller.detailIssue;
    final MemoryIssue? saveIssue = _controller.saveIssue;
    final OfflineWriteDecision decision = _controller.writeDecision(
      OfflineActionKind.memoryMutation,
    );
    final bool blocked = !decision.isAllowed;
    final String blockedReason = _controller.isOffline
        ? l10n.memoryEditorOfflineReason
        : memoryBlockedReason(l10n, decision.blockReason);
    final bool saving = _controller.isSaving;
    final bool canSave = _controller.canSaveEditor;
    final bool showRetry =
        saveIssue != null &&
        memoryIssueIsRetryable(saveIssue) &&
        _controller.canRetrySave;
    final String keyName = creating
        ? 'memory-editor-new'
        : 'memory-editor-$memoryId';
    return EnvoyCard(
      key: ValueKey<String>(keyName),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(
              creating
                  ? l10n.memoryEditorNewTitle
                  : l10n.memoryEditorEditTitle,
              style: typography.heading.copyWith(color: colors.textPrimary),
            ),
          ),
          SizedBox(height: spacing.space3),
          EnvoyTextField(
            key: const ValueKey<String>('memory-label-field'),
            label: l10n.memoryLabelFieldLabel,
            helper: l10n.memoryLabelFieldHelper,
            controller: _labelField,
            focusNode: _labelFocus,
            enabled: !saving,
            errorText: labelIssue == null
                ? null
                : memoryIssueMessage(l10n, labelIssue),
            maxLength: MemoryController.labelMaxLength,
            showCounter: true,
            textInputAction: TextInputAction.next,
            onChanged: _controller.updateLabelDraft,
          ),
          SizedBox(height: spacing.space3),
          EnvoyTextField(
            key: const ValueKey<String>('memory-detail-field'),
            label: l10n.memoryDetailFieldLabel,
            helper: l10n.memoryDetailFieldHelper,
            controller: _detailField,
            enabled: !saving,
            errorText: detailIssue == null
                ? null
                : memoryIssueMessage(l10n, detailIssue),
            maxLength: MemoryController.detailMaxLength,
            showCounter: true,
            minLines: 3,
            maxLines: 6,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
            onChanged: _controller.updateDetailDraft,
          ),
          if (saveIssue != null) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyNoticeBanner(
              key: const ValueKey<String>('memory-editor-error'),
              title: l10n.memoryEditorSaveErrorTitle,
              message: memoryIssueMessage(l10n, saveIssue),
              tone: EnvoyStatusTone.danger,
              actionLabel: showRetry ? sharedL10n.commonRetry : null,
              onAction: showRetry ? () => unawaited(_saveEditor()) : null,
            ),
          ],
          if (blocked) ...<Widget>[
            SizedBox(height: spacing.space3),
            EnvoyBlockedActionReason(
              key: const ValueKey<String>('memory-editor-blocked'),
              reason: blockedReason,
            ),
          ],
          SizedBox(height: spacing.space4),
          EnvoyPrimaryButton(
            key: const ValueKey<String>('memory-save-button'),
            label: saving
                ? l10n.memorySavingAction
                : creating
                ? l10n.memorySaveNewAction
                : l10n.memorySaveCorrectionAction,
            loading: saving,
            onPressed: canSave ? () => unawaited(_saveEditor()) : null,
            expand: true,
          ),
          SizedBox(height: spacing.space2),
          EnvoyTextButton(
            key: const ValueKey<String>('memory-cancel-edit'),
            label: l10n.memoryCancelAction,
            onPressed: saving ? null : _controller.closeEditor,
            expand: true,
          ),
        ],
      ),
    );
  }
}
