import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';
import '../widgets/state_views.dart';
import 'app_shell_controller.dart';

/// Builder for a gated surface, receiving the current gate decision.
typedef AppGateWidgetBuilder = Widget Function(
  BuildContext context,
  AppGateDecision decision,
);

/// Makes [AppShellController] available to authenticated feature screens.
class AppShellScope extends InheritedNotifier<AppShellController> {
  const AppShellScope({
    super.key,
    required AppShellController controller,
    required super.child,
  }) : super(notifier: controller);

  /// Reads the app shell controller and rebuilds when it notifies.
  static AppShellController of(BuildContext context) {
    final AppShellScope? scope = context
        .dependOnInheritedWidgetOfExactType<AppShellScope>();
    assert(scope != null, 'No AppShellScope found in context.');
    return scope!.notifier!;
  }

  /// Reads the app shell controller when present.
  static AppShellController? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<AppShellScope>()
        ?.notifier;
  }
}

/// Applies the authentication gate and exposes the gate decision to the
/// signed-out and authenticated surfaces.
///
/// The signed-out builder is supplied by route wiring (Sign In); this shell
/// never implements a declared product screen itself.
class AppShellGate extends StatelessWidget {
  const AppShellGate({
    super.key,
    required this.controller,
    required this.signedOutBuilder,
    required this.signedInBuilder,
    this.loadingTitle = 'Loading Envoy',
    this.loadingMessage = 'Checking your session and account status.',
  });

  final AppShellController controller;
  final AppGateWidgetBuilder signedOutBuilder;
  final AppGateWidgetBuilder signedInBuilder;
  final String loadingTitle;
  final String loadingMessage;

  @override
  Widget build(BuildContext context) {
    return AppShellScope(
      controller: controller,
      child: Builder(
        builder: (BuildContext context) {
          final AppShellController current = AppShellScope.of(context);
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
        },
      ),
    );
  }
}
