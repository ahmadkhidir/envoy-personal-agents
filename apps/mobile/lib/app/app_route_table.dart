/// Route builders for the eight Phase 1 product screens declared in
/// `docs/Envoy/screens.md` § Screen Inventory.
///
/// Each builder owns only navigation wiring, gate coordination, and app-level
/// shell bindings around the screen component. Future-phase declared routes are
/// intentionally absent until their feature phases supply real screens.
library;

import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' hide Notification;

import '../core/contracts/contracts.dart';
import '../features/auth/recover_access/recover_access.dart';
import '../features/auth/sign_in/sign_in.dart';
import '../features/auth/sign_up/sign_up.dart';
import '../features/friends/connections/friends_connections.dart';
import '../features/notifications/notifications.dart';
import '../features/onboarding/onboarding.dart';
import '../features/safety/safety.dart';
import '../features/settings/settings.dart';
import '../widgets/envoy_app_navigation_shell.dart';
import 'app_deep_links.dart';
import 'app_navigation.dart';
import 'app_route_error.dart';
import 'app_routes.dart';
import 'app_shell.dart';
import 'app_shell_controller.dart';
import 'app_shell_status.dart';

/// Decoded parameters passed to each Phase 1 route widget builder.
typedef Phase1RouteBuilder = Widget Function(
  BuildContext context,
  Map<String, String> parameters,
);

/// Builds the route table for every implemented Phase 1 screen.
Map<String, Phase1RouteBuilder> buildPhase1Routes() {
  return <String, Phase1RouteBuilder>{
    AppRoutes.signIn: (BuildContext context, Map<String, String> _) =>
        const _SignInRoute(),
    AppRoutes.signUp: (BuildContext context, Map<String, String> _) =>
        const _SignUpRoute(),
    AppRoutes.recoverAccess: (BuildContext context, Map<String, String> _) =>
        const _RecoverAccessRoute(),
    AppRoutes.onboarding: (BuildContext context, Map<String, String> _) =>
        const _OnboardingRoute(),
    AppRoutes.friendConnections: (
      BuildContext context,
      Map<String, String> _,
    ) => const _FriendConnectionsRoute(),
    AppRoutes.notifications: (BuildContext context, Map<String, String> _) =>
        const _NotificationsRoute(),
    AppRoutes.settings: (BuildContext context, Map<String, String> _) =>
        const _SettingsRoute(),
    AppRoutes.safetyHelp: (BuildContext context, Map<String, String> _) =>
        const _SafetyHelpRoute(),
  };
}

/// Builds the router error boundary for an unmatched location.
Widget buildRouteErrorView(BuildContext context, String location) =>
    AppRouteErrorView(location: location);

Platform _currentPlatform() => defaultTargetPlatform == TargetPlatform.android
    ? Platform.android
    : Platform.ios;

// -----------------------------------------------------------------------------
// Authentication screens
// -----------------------------------------------------------------------------

class _SignInRoute extends ConsumerStatefulWidget {
  const _SignInRoute();

  @override
  ConsumerState<_SignInRoute> createState() => _SignInRouteState();
}

class _SignInRouteState extends ConsumerState<_SignInRoute> {
  @override
  Widget build(BuildContext context) {
    ref.watch(appShellControllerProvider);
    final AppShellController shell = ref.read(
      appShellControllerProvider.notifier,
    );
    final GoRouterState routerState = GoRouterState.of(context);
    final String? from = routerState.uri.queryParameters['from'];
    final String? returnToRoute =
        from != null &&
            from.isNotEmpty &&
            from != AppRoutes.signIn &&
            from != AppRoutes.launch
        ? from
        : shell.returnToRoute;
    final Object? extra = routerState.extra;
    final String? initialFeedback = extra is String && extra.isNotEmpty
        ? extra
        : null;
    final SignInControllerConfig config = (
      deviceLabel: 'This device',
      platform: null,
      returnToRoute: returnToRoute,
    );

    return ProviderScope(
      key: ValueKey<String>('sign-in-${returnToRoute ?? ''}'),
      overrides: [
        signInControllerConfigProvider.overrideWithValue(config),
        signInControllerProvider.overrideWith(SignInController.new),
      ],
      child: _SignInRouteBody(shell: shell, initialFeedback: initialFeedback),
    );
  }
}

class _SignInRouteBody extends ConsumerStatefulWidget {
  const _SignInRouteBody({required this.shell, required this.initialFeedback});

  final AppShellController shell;
  final String? initialFeedback;

  @override
  ConsumerState<_SignInRouteBody> createState() => _SignInRouteBodyState();
}

class _SignInRouteBodyState extends ConsumerState<_SignInRouteBody> {
  @override
  void initState() {
    super.initState();
    final String? feedback = widget.initialFeedback;
    if (feedback != null && feedback.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          showAppFeedback(context, feedback);
        }
      });
    }
  }

  void _openSignUp() {
    if (!mounted) {
      return;
    }
    unawaited(appPush<void>(context, AppRoutes.signUp));
  }

  Future<void> _openRecoverAccess() async {
    final String? feedback = await appPush<String>(
      context,
      AppRoutes.recoverAccess,
    );
    if (!mounted || feedback == null || feedback.isEmpty) {
      return;
    }
    showAppFeedback(context, feedback);
  }

  void _handleSignedIn() {
    if (!mounted) {
      return;
    }
    final SignInController controller = ref.read(
      signInControllerProvider.notifier,
    );
    final SignInCompletion? completion = controller.completion;
    if (completion == null) {
      return;
    }
    final String destination = completion.account.onboardingCompletedAt == null
        ? AppRoutes.onboarding
        : controller.postSignInDestination;
    widget.shell.clearReturnToRoute();
    appGo(context, destination);
  }

  @override
  Widget build(BuildContext context) {
    return SignInScreen(
      onCreateAccount: _openSignUp,
      onForgotAccess: () => unawaited(_openRecoverAccess()),
      onSignedIn: _handleSignedIn,
    );
  }
}

class _SignUpRoute extends ConsumerWidget {
  const _SignUpRoute();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SignUpScreen(
      onBackToSignIn: () {
        if (!context.mounted) {
          return;
        }
        if (appCanPop(context)) {
          appPop(context);
          return;
        }
        appGo(context, AppRoutes.signIn);
      },
      onAccountCreated: () {
        if (!context.mounted) {
          return;
        }
        appGo(context, AppRoutes.onboarding);
      },
    );
  }
}

class _RecoverAccessRoute extends ConsumerWidget {
  const _RecoverAccessRoute();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return RecoverAccessScreen(
      onReturnToSignIn: (String? feedback) {
        if (!context.mounted) {
          return;
        }
        if (appCanPop(context)) {
          appPop<String>(context, feedback);
          return;
        }
        appGo(context, AppRoutes.signIn, extra: feedback);
      },
    );
  }
}

// -----------------------------------------------------------------------------
// Onboarding
// -----------------------------------------------------------------------------

class _OnboardingRoute extends ConsumerWidget {
  const _OnboardingRoute();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return OnboardingScreen(
      onStartSetup: () {
        if (context.mounted) {
          unawaited(appPush<void>(context, AppRoutes.agentControls));
        }
      },
      onOpenStep: (OnboardingStepKey step) {
        if (context.mounted) {
          unawaited(appPush<void>(context, onboardingStepRoutes[step]!));
        }
      },
      onCompleted: (OnboardingCompletion completion) {
        if (!context.mounted) {
          return;
        }
        final AppShellController shell = ref.read(
          appShellControllerProvider.notifier,
        );
        shell.markOnboardingCompleted();
        shell.clearReturnToRoute();
        appGo(context, completion.nextRoute);
      },
    );
  }
}

// -----------------------------------------------------------------------------
// Authenticated destinations
// -----------------------------------------------------------------------------

class _FriendConnectionsRoute extends ConsumerWidget {
  const _FriendConnectionsRoute();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FriendConnectionsScreen(
      onOpenSafetyHelp: () {
        if (context.mounted) {
          unawaited(appPush<void>(context, AppRoutes.safetyHelp));
        }
      },
    );
  }
}

class _NotificationsRoute extends ConsumerStatefulWidget {
  const _NotificationsRoute();

  @override
  ConsumerState<_NotificationsRoute> createState() =>
      _NotificationsRouteState();
}

class _NotificationsRouteState extends ConsumerState<_NotificationsRoute> {
  late final ValueChanged<int> _onUnreadCountChanged;

  @override
  void initState() {
    super.initState();
    _onUnreadCountChanged = (int count) {
      ref
          .read(appShellControllerProvider.notifier)
          .updateUnreadNotificationsCount(count);
    };
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(appShellControllerProvider);
    final AppShellController shell = ref.read(
      appShellControllerProvider.notifier,
    );
    final GoRouterState routerState = GoRouterState.of(context);
    final String? notificationId = AppDeepLinks.notificationIdFrom(
      routerState.uri,
    );
    final NotificationsControllerConfig config = (
      platform: _currentPlatform(),
      onUnreadCountChanged: _onUnreadCountChanged,
      pageSize: NotificationsController.defaultPageSize,
      now: null,
    );

    return ProviderScope(
      overrides: [
        notificationsControllerConfigProvider.overrideWithValue(config),
        notificationsControllerProvider.overrideWith(
          NotificationsController.new,
        ),
      ],
      child: _NotificationsRouteBody(
        notificationId: notificationId,
        shell: shell,
        pendingApprovalsCount: shell.pendingApprovalsCount,
        unreadNotificationsCount: shell.unreadNotificationsCount,
        agentStatus: shell.agentStatus,
        legalNotices: buildEnvoyLegalNotices(shell.pendingLegalDocuments),
        shellStatus: shell.loadStatus,
        shellStatusMessage: shell.statusMessage,
      ),
    );
  }
}

class _NotificationsRouteBody extends ConsumerStatefulWidget {
  const _NotificationsRouteBody({
    required this.notificationId,
    required this.shell,
    required this.pendingApprovalsCount,
    required this.unreadNotificationsCount,
    required this.agentStatus,
    required this.legalNotices,
    required this.shellStatus,
    required this.shellStatusMessage,
  });

  final String? notificationId;
  final AppShellController shell;
  final int pendingApprovalsCount;
  final int unreadNotificationsCount;
  final PersonalAgentStatus? agentStatus;
  final List<EnvoyLegalNotice> legalNotices;
  final AppShellLoadStatus shellStatus;
  final String? shellStatusMessage;

  @override
  ConsumerState<_NotificationsRouteBody> createState() =>
      _NotificationsRouteBodyState();
}

class _NotificationsRouteBodyState
    extends ConsumerState<_NotificationsRouteBody> {
  bool _deepLinkHandled = false;
  bool _deepLinkScheduled = false;

  @override
  void initState() {
    super.initState();
    if (widget.notificationId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _attemptDeepLink();
      });
    }
  }

  void _scheduleDeepLinkAttempt() {
    if (widget.notificationId == null ||
        _deepLinkHandled ||
        _deepLinkScheduled) {
      return;
    }
    _deepLinkScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _deepLinkScheduled = false;
      if (mounted) {
        _attemptDeepLink();
      }
    });
  }

  void _attemptDeepLink() {
    final String? id = widget.notificationId;
    if (id == null || _deepLinkHandled) {
      return;
    }
    final NotificationsController controller = ref.read(
      notificationsControllerProvider.notifier,
    );
    if (controller.loadState == NotificationsLoadState.idle ||
        controller.loadState == NotificationsLoadState.loading ||
        controller.isLoading) {
      return;
    }
    if (controller.loadState == NotificationsLoadState.error) {
      return;
    }
    _deepLinkHandled = true;
    unawaited(_openDeepLinkedNotification(id, controller));
  }

  Future<void> _openDeepLinkedNotification(
    String notificationId,
    NotificationsController controller,
  ) async {
    bool present = controller.items.any(
      (Notification item) => item.id == notificationId,
    );
    while (!present && controller.canLoadMore && mounted) {
      await controller.loadMore();
      if (!mounted || controller.failure != null) {
        return;
      }
      present = controller.items.any(
        (Notification item) => item.id == notificationId,
      );
    }
    if (!mounted) {
      return;
    }
    final NotificationOpenOutcome outcome = await controller.openNotification(
      notificationId,
    );
    if (!mounted) {
      return;
    }
    final NotificationDestination? destination = outcome.destination;
    if (destination != null) {
      _openDestination(destination);
    }
  }

  void _openDestination(NotificationDestination destination) {
    if (!mounted) {
      return;
    }
    unawaited(appPush<void>(context, destination.route));
  }

  Future<void> _openDeviceNotificationSettings() async {
    try {
      await const PlatformNotificationSettingsLauncher().open();
    } on SettingsPlatformException catch (error) {
      if (mounted) {
        showAppFeedback(context, error.message);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(notificationsControllerProvider);
    ref.listen<int>(notificationsControllerProvider, (int? previous, int next) {
      _scheduleDeepLinkAttempt();
    });
    _scheduleDeepLinkAttempt();

    return NotificationsScreen(
      onDestinationSelected: (EnvoyShellDestination destination) {
        appGo(context, destination.route);
      },
      onOpenDestination: _openDestination,
      onOpenDeviceSettings: () => unawaited(_openDeviceNotificationSettings()),
      onOpenSettings: () => appGo(context, AppRoutes.settings),
      onRetryShellStatus: () => unawaited(widget.shell.refreshStatus()),
      pendingApprovalsCount: widget.pendingApprovalsCount,
      agentStatus: widget.agentStatus,
      legalNotices: widget.legalNotices,
      shellStatus: widget.shellStatus,
      shellStatusMessage: widget.shellStatusMessage,
    );
  }
}

class _SettingsRoute extends ConsumerStatefulWidget {
  const _SettingsRoute();

  @override
  ConsumerState<_SettingsRoute> createState() => _SettingsRouteState();
}

class _SettingsRouteState extends ConsumerState<_SettingsRoute> {
  @override
  Widget build(BuildContext context) {
    ref.listen<int>(settingsControllerProvider, (int? previous, int next) {
      final SettingsController settings = ref.read(
        settingsControllerProvider.notifier,
      );
      final AppShellController shell = ref.read(
        appShellControllerProvider.notifier,
      );
      if (settings.legalStatuses.isNotEmpty &&
          !settings.requiresLegalReacceptance &&
          shell.legalReacceptanceRequired) {
        unawaited(shell.refreshStatus());
      }
    });

    return SettingsScreen(
      onOpenRoute: (String route) {
        if (context.mounted) {
          unawaited(appPush<void>(context, route));
        }
      },
      onSignedOut: () {
        final AppShellController shell = ref.read(
          appShellControllerProvider.notifier,
        );
        shell.clearReturnToRoute();
        if (context.mounted) {
          appGo(context, AppRoutes.signIn);
        }
      },
    );
  }
}

class _SafetyHelpRoute extends ConsumerWidget {
  const _SafetyHelpRoute();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(appShellControllerProvider);
    final AppShellController shell = ref.read(
      appShellControllerProvider.notifier,
    );
    return SafetyHelpScreen(
      onDestinationSelected: (EnvoyShellDestination destination) {
        appGo(context, destination.route);
      },
      onOpenSettings: () => appGo(context, AppRoutes.settings),
      onRetryShellStatus: () => unawaited(shell.refreshStatus()),
      pendingApprovalsCount: shell.pendingApprovalsCount,
      unreadNotificationsCount: shell.unreadNotificationsCount,
      agentStatus: shell.agentStatus,
      legalNotices: buildEnvoyLegalNotices(shell.pendingLegalDocuments),
      shellStatus: shell.loadStatus,
      shellStatusMessage: shell.statusMessage,
    );
  }
}
