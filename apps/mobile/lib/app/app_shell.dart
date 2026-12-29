import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/contracts/contracts.dart';
import '../widgets/envoy_app_navigation_shell.dart';
import 'app_shell_controller.dart';

/// Authenticated app shell boundary that binds controller state to the shared
/// navigation shell component.
///
/// When no destination callback is supplied, selecting a destination pushes
/// its declared route name; route wiring can override that with
/// [onDestinationSelected].
class AppShell extends StatelessWidget {
  const AppShell({
    super.key,
    required this.controller,
    required this.child,
    this.selectedDestination,
    this.title,
    this.onDestinationSelected,
    this.onOpenSettings,
  });

  final AppShellController controller;
  final Widget child;
  final EnvoyShellDestination? selectedDestination;
  final String? title;
  final ValueChanged<EnvoyShellDestination>? onDestinationSelected;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (BuildContext context, Widget? _) {
        void openDestination(EnvoyShellDestination destination) {
          final ValueChanged<EnvoyShellDestination>? callback =
              onDestinationSelected;
          if (callback != null) {
            callback(destination);
            return;
          }
          Navigator.of(context).pushNamed(destination.route);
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
      },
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
