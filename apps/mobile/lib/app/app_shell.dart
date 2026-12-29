import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/contracts/contracts.dart';
import '../widgets/envoy_app_navigation_shell.dart';
import 'app_navigation.dart';
import 'app_shell_controller.dart';

/// Authenticated app shell boundary that binds controller state to the shared
/// navigation shell component.
///
/// When no destination callback is supplied, selecting a destination pushes
/// its declared route name; route wiring can override that with
/// [onDestinationSelected].
class AppShell extends ConsumerWidget {
  const AppShell({
    super.key,
    required this.child,
    this.selectedDestination,
    this.title,
    this.onDestinationSelected,
    this.onOpenSettings,
  });

  final Widget child;
  final EnvoyShellDestination? selectedDestination;
  final String? title;
  final ValueChanged<EnvoyShellDestination>? onDestinationSelected;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(appShellControllerProvider);
    final AppShellController controller = ref.read(
      appShellControllerProvider.notifier,
    );
    void openDestination(EnvoyShellDestination destination) {
      final ValueChanged<EnvoyShellDestination>? callback =
          onDestinationSelected;
      if (callback != null) {
        callback(destination);
        return;
      }
      unawaited(appPush<void>(context, destination.route));
    }

    return EnvoyAppNavigationShell(
      selectedDestination: selectedDestination,
      title: title,
      onDestinationSelected: openDestination,
      onOpenSettings:
          onOpenSettings ??
          () => openDestination(EnvoyShellDestination.settings),
      onRetryStatus: () {
        unawaited(controller.refreshStatus());
      },
      agentStatus: controller.agentStatus,
      legalNotices: <EnvoyLegalNotice>[
        for (final LegalAcceptanceStatus status
            in controller.pendingLegalDocuments)
          EnvoyLegalNotice(
            documentLabel: _legalDocumentLabel(
              status.currentDocument.documentType,
            ),
            acceptedVersion: status.accepted?.documentVersion,
          ),
      ],
      pendingApprovalsCount: controller.pendingApprovalsCount,
      unreadNotificationsCount: controller.unreadNotificationsCount,
      status: controller.loadStatus,
      statusMessage: controller.statusMessage,
      child: child,
    );
  }

  static String _legalDocumentLabel(LegalDocumentType type) {
    switch (type) {
      case LegalDocumentType.terms:
        return 'Terms';
      case LegalDocumentType.privacy:
        return 'Privacy Policy';
      case LegalDocumentType.aiDisclosure:
        return 'AI disclosure';
    }
  }
}
