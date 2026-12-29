import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';
import '../widgets/state_views.dart';
import 'app_navigation.dart';
import 'app_routes.dart';

/// Error boundary shown when a location has no registered screen.
///
/// Phase 1 registers only the eight implemented product screens; declared
/// future-phase routes are not given placeholder screens. This boundary keeps
/// the owner oriented and offers a way back instead of a raw router error.
class AppRouteErrorView extends StatelessWidget {
  const AppRouteErrorView({super.key, required this.location});

  final String location;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.surface,
      body: SafeArea(
        child: EnvoyStateView.error(
          title: 'Screen not found',
          message:
              "We couldn't open that screen. Go back and choose another "
              'destination.',
          retryLabel: 'Go back',
          onRetry: () {
            if (appCanPop(context)) {
              appPop(context);
              return;
            }
            appGo(context, AppRoutes.signIn);
          },
        ),
      ),
    );
  }
}
