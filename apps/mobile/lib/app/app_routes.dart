/// Route paths from `docs/Envoy/screens.md` § Screen Inventory.
///
/// The catalog declares every product destination; `lib/app/app_router.dart`
/// registers every Phase 1 and Phase 2 screen and keeps later-phase targets as
/// declared paths without placeholder screens.
abstract final class AppRoutes {
  static const String launch = '/';
  static const String signIn = '/sign-in';
  static const String ownerSessions = '/sessions';
  static const String ownerSessionPattern = '/sessions/:id';
  static const String friendConnections = '/friends';
  static const String friendThreadPattern = '/threads/:id';
  static const String agentControls = '/agent-controls';
  static const String memory = '/memory';
  static const String approvals = '/approvals';
  static const String actionLog = '/action-log';
  static const String signUp = '/sign-up';
  static const String onboarding = '/onboarding';
  static const String notifications = '/notifications';
  static const String settings = '/settings';
  static const String ownerProfile = '/profile';
  static const String paymentMethods = '/payments';
  static const String safetyHelp = '/safety';
  static const String recoverAccess = '/recover-access';

  /// Every declared product route, in screen-number order.
  static const List<String> declaredScreenRoutes = <String>[
    signIn,
    ownerSessions,
    ownerSessionPattern,
    friendConnections,
    friendThreadPattern,
    agentControls,
    memory,
    approvals,
    actionLog,
    signUp,
    onboarding,
    notifications,
    settings,
    ownerProfile,
    paymentMethods,
    safetyHelp,
    recoverAccess,
  ];

  /// Builds the concrete Owner Session route `/sessions/:id`.
  static String ownerSession(String id) =>
      ownerSessionPattern.replaceFirst(':id', Uri.encodeComponent(id));

  /// Builds the concrete Friend Thread route `/threads/:id`.
  static String friendThread(String id) =>
      friendThreadPattern.replaceFirst(':id', Uri.encodeComponent(id));
}
