import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';
import '../widgets/state_views.dart';
import 'app_shell_controller.dart';

/// Builder for a gated surface, receiving the current gate decision.
typedef AppGateWidgetBuilder = Widget Function(
  BuildContext context,
  AppGateDecision decision,
);

/// Applies the authentication gate and exposes the gate decision to the
/// signed-out and authenticated surfaces.
///
/// The signed-out builder is supplied by route wiring (Sign In); this shell
/// never implements a declared product screen itself.
class AppShellGate extends ConsumerWidget {
  const AppShellGate({
    super.key,
    required this.signedOutBuilder,
    required this.signedInBuilder,
    this.loadingTitle = 'Loading Envoy',
    this.loadingMessage = 'Checking your session and account status.',
  });

  final AppGateWidgetBuilder signedOutBuilder;
  final AppGateWidgetBuilder signedInBuilder;
  final String loadingTitle;
  final String loadingMessage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(appShellControllerProvider);
    final AppShellController current = ref.read(
      appShellControllerProvider.notifier,
    );
    final AppGateDecision decision = current.gate;
    switch (decision.stage) {
      case AppGateStage.loading:
        return Scaffold(
          backgroundColor: context.colors.surface,
          body: SafeArea(
            child: EnvoyStateView.loading(
              title: loadingTitle,
              message: loadingMessage,
            ),
          ),
        );
      case AppGateStage.signIn:
        return signedOutBuilder(context, decision);
      case AppGateStage.authenticated:
        return signedInBuilder(context, decision);
    }
  }
}
