/// Shared legal document overlay reading C-007 published legal documents
/// (`docs/Envoy/screens/01-sign-in.md`, `10-sign-up.md`, `13-settings.md`;
/// `.contracts/api/paths/C-007-legal-documents.yaml`; NFR-027).
///
/// The overlay reads [LegalDocument] through C-007 only, shows title and full
/// text when loaded, keeps loading, inline error with retry, and offline
/// states inside the overlay, and surfaces a cached title when available while
/// offline.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/contracts/contracts.dart';
import '../core/network/network.dart';
import '../core/providers.dart';
import '../l10n/l10n.dart';
import '../theme/theme.dart';
import 'buttons.dart';
import 'state_views.dart';

/// Loads published legal documents through C-007, optionally filtered by type.
typedef LegalDocumentLoader = Future<List<LegalDocument>> Function({
  LegalDocumentType? documentType,
});

enum _LegalOverlayPhase { loading, loaded, error, offline }

/// Full-screen legal document overlay with loading, error, and offline states.
class EnvoyLegalDocumentOverlay extends ConsumerStatefulWidget {
  const EnvoyLegalDocumentOverlay({
    super.key,
    required this.documentType,
    this.cachedDocument,
    this.loader,
    this.onClose,
  });

  final LegalDocumentType documentType;

  /// Last cached document for this type, shown as the title while offline.
  final LegalDocument? cachedDocument;

  /// Optional C-007 loader; defaults to the shared Core Service client.
  final LegalDocumentLoader? loader;

  /// Optional close handler; defaults to popping the overlay route.
  final VoidCallback? onClose;

  @override
  ConsumerState<EnvoyLegalDocumentOverlay> createState() =>
      _EnvoyLegalDocumentOverlayState();
}

class _EnvoyLegalDocumentOverlayState
    extends ConsumerState<EnvoyLegalDocumentOverlay> {
  _LegalOverlayPhase _phase = _LegalOverlayPhase.loading;
  LegalDocument? _document;
  int _requestEpoch = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final int epoch = ++_requestEpoch;
    if (_phase != _LegalOverlayPhase.loading) {
      setState(() {
        _phase = _LegalOverlayPhase.loading;
      });
    }
    try {
      final List<LegalDocument> documents = await _fetch();
      if (!mounted || epoch != _requestEpoch) {
        return;
      }
      LegalDocument? match;
      for (final LegalDocument document in documents) {
        if (document.documentType == widget.documentType) {
          match = document;
          break;
        }
      }
      if (match == null) {
        setState(() {
          _phase = _LegalOverlayPhase.error;
        });
        return;
      }
      setState(() {
        _document = match;
        _phase = _LegalOverlayPhase.loaded;
      });
    } on CoreTransportException {
      if (!mounted || epoch != _requestEpoch) {
        return;
      }
      setState(() {
        _phase = _LegalOverlayPhase.offline;
      });
    } catch (_) {
      if (!mounted || epoch != _requestEpoch) {
        return;
      }
      setState(() {
        _phase = _LegalOverlayPhase.error;
      });
    }
  }

  Future<List<LegalDocument>> _fetch() {
    final LegalDocumentLoader? loader = widget.loader;
    if (loader != null) {
      return loader(documentType: widget.documentType);
    }
    return ref
        .read(coreServiceClientProvider)
        .listLegalDocuments(documentType: widget.documentType);
  }

  void _close() {
    final VoidCallback? onClose = widget.onClose;
    if (onClose != null) {
      onClose();
      return;
    }
    Navigator.of(context).maybePop();
  }

  String _typeLabel(EnvoyLocalizations l10n) {
    return switch (widget.documentType) {
      LegalDocumentType.terms => l10n.legalDocumentTypeTerms,
      LegalDocumentType.privacy => l10n.legalDocumentTypePrivacy,
      LegalDocumentType.aiDisclosure => l10n.legalDocumentTypeAiDisclosure,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final spacing = context.spacing;
    final typography = context.typography;
    final LegalDocument? document = _document;
    final LegalDocument? cached = widget.cachedDocument;
    final String title = document?.title ?? cached?.title ?? _typeLabel(l10n);
    return Material(
      color: colors.surface,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                spacing.space4,
                spacing.space3,
                spacing.space2,
                spacing.space3,
              ),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.fileText,
                    size: context.sizing.iconMd,
                    color: colors.lagoon700,
                  ),
                  SizedBox(width: spacing.space3),
                  Expanded(
                    child: Text(
                      title,
                      style: typography.title.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  EnvoyIconButton(
                    icon: LucideIcons.x,
                    label: l10n.legalDocumentClose,
                    onPressed: _close,
                  ),
                ],
              ),
            ),
            Divider(height: context.sizing.focusRingWidth),
            Expanded(child: _buildBody(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    final colors = context.colors;
    switch (_phase) {
      case _LegalOverlayPhase.loading:
        return Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(spacing.space4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                EnvoyLoadingView(message: l10n.legalDocumentLoading),
                Text(
                  l10n.legalDocumentAcceptancePaused,
                  textAlign: TextAlign.center,
                  style: context.typography.caption.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        );
      case _LegalOverlayPhase.error:
        return Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(spacing.space4),
            child: EnvoyErrorView(
              title: l10n.legalDocumentErrorTitle,
              message: l10n.legalDocumentErrorMessage,
              onRetry: _load,
            ),
          ),
        );
      case _LegalOverlayPhase.offline:
        return SingleChildScrollView(
          padding: EdgeInsets.all(spacing.space4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              EnvoyOfflineNoticeView(
                title: l10n.legalDocumentOfflineTitle,
                message: l10n.legalDocumentOfflineMessage,
                blockedActionsReason: l10n.commonReconnectToContinue,
                onRetry: _load,
              ),
              if (widget.cachedDocument != null) ...[
                SizedBox(height: spacing.space3),
                Text(
                  l10n.legalDocumentCachedTitleNote,
                  style: context.typography.caption.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        );
      case _LegalOverlayPhase.loaded:
        final LegalDocument document = _document!;
        return SingleChildScrollView(
          padding: EdgeInsets.all(spacing.space4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: spacing.space3,
                runSpacing: spacing.space1,
                children: [
                  Text(
                    l10n.legalDocumentVersion(document.version),
                    style: context.typography.label.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                  Text(
                    l10n.legalDocumentEffective(
                      context.formats.date(document.effectiveAt),
                    ),
                    style: context.typography.label.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
              SizedBox(height: spacing.space4),
              SelectionArea(
                child: Text(
                  document.bodyText,
                  style: context.typography.body.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        );
    }
  }
}

/// Opens [EnvoyLegalDocumentOverlay] as a full-screen modal overlay that
/// closes back to the screen that opened it.
Future<void> showEnvoyLegalDocumentOverlay(
  BuildContext context, {
  required LegalDocumentType documentType,
  LegalDocument? cachedDocument,
  LegalDocumentLoader? loader,
  VoidCallback? onClose,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (BuildContext dialogContext) {
      return Dialog.fullscreen(
        child: EnvoyLegalDocumentOverlay(
          documentType: documentType,
          cachedDocument: cachedDocument,
          loader: loader,
          onClose: onClose,
        ),
      );
    },
  );
}
