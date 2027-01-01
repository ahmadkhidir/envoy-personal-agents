import 'dart:convert';

import 'package:envoy/app/app_shell_controller.dart';
import 'package:envoy/core/auth/auth.dart';
import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/providers.dart';
import 'package:envoy/features/settings/settings.dart';
import 'package:envoy/l10n/l10n.dart';
import 'package:envoy/theme/theme.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/fake_auth_gateway.dart';
import '../../core/network/fake_core_transport.dart';
import '../../core/platform/fake_export_file_gateway.dart';
import '../../core/platform/fake_notification_settings_gateway.dart';

/// Records shell refresh requests without hitting the Core Service.
class RecordingSettingsShellController extends AppShellController {
  int refreshCalls = 0;
  List<LegalAcceptanceStatus> pendingLegal = const <LegalAcceptanceStatus>[];

  @override
  List<LegalAcceptanceStatus> get pendingLegalDocuments => pendingLegal;

  @override
  Future<void> refreshStatus() async {
    refreshCalls++;
  }
}

/// Deterministic harness for Screen 13 controller and widget tests.
///
/// No live Core Service, Authentication Service, or platform calls occur.
/// The Core session is authenticated as `acc_1` with session id `ses_current`.
class SettingsTestHarness {
  SettingsTestHarness({
    ConnectionStatus connection = ConnectionStatus.online,
    FakeNotificationSettingsGateway? notificationSettingsGateway,
    FakeExportFileGateway? exportFileGateway,
    String? deviceRegistrationId = 'dev_1',
    bool withOfflineCache = true,
    InMemoryOfflineCacheStore? cacheStore,
    RecordingSettingsShellController? shell,
    DateTime Function()? clock,
    AuthIdentity? identity,
    bool includeAuth = true,
  }) : connectivity = ManualConnectivityMonitor(initial: connection),
       notificationSettings =
           notificationSettingsGateway ?? FakeNotificationSettingsGateway(),
       exportGateway = exportFileGateway ?? FakeExportFileGateway(),
       shell = shell ?? RecordingSettingsShellController(),
       sessionManager = CoreSessionManager(initialSession: settingsSession()),
       offlineStore = cacheStore ?? InMemoryOfflineCacheStore() {
    auth = includeAuth
        ? FakeAuthGateway(
            identity:
                identity ??
                const AuthIdentity(
                  email: 'maya@example.com',
                  emailVerified: true,
                  displayName: 'Maya',
                ),
          )
        : null;
    transport = FakeCoreTransport();
    client = CoreServiceClient(
      baseUri: Uri.parse('https://api.test/v1'),
      transport: transport,
      sessionManager: sessionManager,
      correlationIdGenerator: () => 'corr-settings-test',
    );
    offlineCache = withOfflineCache ? OfflineCache(store: offlineStore) : null;
    controller = SettingsController(
      coreClient: client,
      authGateway: auth,
      notificationSettingsGateway: notificationSettings,
      exportFileGateway: exportGateway,
      connectivityMonitor: connectivity,
      offlineCache: offlineCache,
      deviceRegistrationId: deviceRegistrationId,
      clock: clock,
    );
  }

  final ManualConnectivityMonitor connectivity;
  final FakeNotificationSettingsGateway notificationSettings;
  final FakeExportFileGateway exportGateway;
  final RecordingSettingsShellController shell;
  final CoreSessionManager sessionManager;
  final InMemoryOfflineCacheStore offlineStore;
  late final FakeAuthGateway? auth;
  late final FakeCoreTransport transport;
  late final CoreServiceClient client;
  late final OfflineCache? offlineCache;
  late final SettingsController controller;

  /// Enqueues C-011, C-014, C-008, and C-016 responses and loads them.
  Future<void> loadInitial({
    Map<String, Object?>? account,
    List<Map<String, Object?>> sessions = const <Map<String, Object?>>[],
    List<Map<String, Object?>> legalStatuses = const <Map<String, Object?>>[],
    List<Map<String, Object?>> privacyRequests = const <Map<String, Object?>>[],
  }) async {
    transport.enqueueJson(200, body: account ?? settingsAccountJson());
    transport.enqueueJson(200, body: <String, Object?>{'items': sessions});
    transport.enqueueJson(200, body: <String, Object?>{'items': legalStatuses});
    transport.enqueueJson(
      200,
      body: <String, Object?>{'items': privacyRequests},
    );
    await controller.initialize();
  }

  Future<void> dispose() async {
    controller.dispose();
    await connectivity.dispose();
    await auth?.dispose();
    await sessionManager.dispose();
    await client.close();
  }
}

CoreSession settingsSession() {
  return CoreSession(
    accessToken: 'access-settings',
    refreshToken: 'refresh-settings',
    expiresAt: DateTime.utc(2027),
    accountSession: AccountSession.fromJson(sessionJson(id: 'ses_current')),
  );
}

Map<String, Object?> settingsAccountJson({
  String id = 'acc_1',
  String email = 'maya@example.com',
  String? pendingEmail,
  String? emailVerifiedAt = '2026-12-29T09:05:00.000Z',
  String displayName = 'Maya',
  String locale = 'en-US',
  String status = 'active',
  bool? mfaEnabled = false,
  String? credentialUpdatedAt,
  String? onboardingCompletedAt = '2026-12-29T10:00:00.000Z',
}) {
  return <String, Object?>{
    'id': id,
    'email': email,
    'pendingEmail': ?pendingEmail,
    'emailVerifiedAt': ?emailVerifiedAt,
    'displayName': displayName,
    'status': status,
    'locale': locale,
    'mfaEnabled': ?mfaEnabled,
    'credentialUpdatedAt': ?credentialUpdatedAt,
    'onboardingCompletedAt': ?onboardingCompletedAt,
    'createdAt': '2026-12-29T09:00:00.000Z',
    'updatedAt': '2026-12-29T09:00:00.000Z',
  };
}

Map<String, Object?> settingsSessionJson({
  String id = 'ses_other',
  String deviceLabel = 'Maya Pixel',
  String platform = 'android',
  String status = 'active',
  String lastActiveAt = '2026-12-30T08:00:00.000Z',
  String? revokedAt,
}) {
  return <String, Object?>{
    'id': id,
    'accountId': 'acc_1',
    'deviceLabel': deviceLabel,
    'platform': platform,
    'lastActiveAt': lastActiveAt,
    'status': status,
    'revokedAt': ?revokedAt,
    'createdAt': '2026-12-29T09:00:00.000Z',
    'updatedAt': '2026-12-29T09:00:00.000Z',
  };
}

Map<String, Object?> settingsLegalDocumentJson({
  required String documentType,
  String version = '1.0',
  String? title,
  String bodyText = 'Full legal document text.',
}) {
  final String prefix = switch (documentType) {
    'terms' => 'terms',
    'privacy' => 'privacy',
    _ => 'ai',
  };
  final String resolvedTitle =
      title ??
      switch (documentType) {
        'terms' => 'Terms of Service',
        'privacy' => 'Privacy Policy',
        _ => 'AI Disclosure',
      };
  return <String, Object?>{
    'id': 'doc_${prefix}_$version',
    'documentType': documentType,
    'version': version,
    'title': resolvedTitle,
    'bodyText': bodyText,
    'effectiveAt': '2026-12-01T00:00:00.000Z',
    'createdAt': '2026-12-01T00:00:00.000Z',
    'updatedAt': '2026-12-01T00:00:00.000Z',
  };
}

Map<String, Object?> settingsLegalAcceptanceJson({
  String id = 'la_1',
  required String documentType,
  String documentVersion = '1.0',
}) {
  return <String, Object?>{
    'id': id,
    'accountId': 'acc_1',
    'documentType': documentType,
    'documentVersion': documentVersion,
    'acceptedAt': '2026-12-29T09:10:00.000Z',
    'createdAt': '2026-12-29T09:10:00.000Z',
  };
}

Map<String, Object?> settingsLegalStatusJson({
  required String documentType,
  String currentVersion = '1.0',
  String? acceptedVersion = '1.0',
  bool requiresAcceptance = false,
  String? acceptedId,
}) {
  return <String, Object?>{
    'currentDocument': settingsLegalDocumentJson(
      documentType: documentType,
      version: currentVersion,
    ),
    if (acceptedVersion != null)
      'accepted': settingsLegalAcceptanceJson(
        id: acceptedId ?? 'la_$documentType',
        documentType: documentType,
        documentVersion: acceptedVersion,
      ),
    'requiresAcceptance': requiresAcceptance,
  };
}

List<Map<String, Object?>> settingsCurrentLegalStatuses() {
  return <Map<String, Object?>>[
    settingsLegalStatusJson(documentType: 'terms'),
    settingsLegalStatusJson(documentType: 'privacy'),
    settingsLegalStatusJson(documentType: 'aiDisclosure'),
  ];
}

Map<String, Object?> settingsPrivacyRequestJson({
  String id = 'pr_1',
  String requestType = 'export',
  String status = 'open',
  String requestedAt = '2026-12-30T09:00:00.000Z',
  String? completedAt,
}) {
  return <String, Object?>{
    'id': id,
    'accountId': 'acc_1',
    'requestType': requestType,
    'status': status,
    'requestedAt': requestedAt,
    'completedAt': ?completedAt,
    'updatedAt': completedAt ?? requestedAt,
  };
}

Map<String, Object?> settingsPrivacyExportJson({
  String exportedAt = '2026-12-30T10:00:00.000Z',
}) {
  return <String, Object?>{
    'exportedAt': exportedAt,
    'account': <String, Object?>{'id': 'acc_1', 'displayName': 'Maya'},
    'personalAgent': <String, Object?>{'id': 'pa_1', 'status': 'active'},
    'ownerProfile': <String, Object?>{'availabilityText': ''},
    'responseDesign': <String, Object?>{'tone': 'warm'},
    'legalAcceptances': <Object?>[],
    'friendships': <Object?>[],
    'friendGroups': <Object?>[],
    'friendGroupMembers': <Object?>[],
    'ownerSessions': <Object?>[],
    'sessionMessages': <Object?>[],
    'friendThreads': <Object?>[],
    'threadParticipants': <Object?>[],
    'threadMessages': <Object?>[],
    'confirmedMemories': <Object?>[],
    'policyRules': <Object?>[],
    'approvals': <Object?>[],
    'connectedAccounts': <Object?>[],
    'connectedActions': <Object?>[],
    'actionLogEntries': <Object?>[],
    'notifications': <Object?>[],
    'safetyReports': <Object?>[],
    'privacyRequests': <Object?>[],
    'paymentMethods': <Object?>[],
    'modelUsageRecords': <Object?>[],
  };
}

CoreHttpResponse settingsJsonResponse(int status, Object? body) {
  return CoreHttpResponse(
    statusCode: status,
    headers: const <String, String>{'content-type': 'application/json'},
    body: jsonEncode(body),
  );
}

CoreHttpResponse settingsNoContent() {
  return CoreHttpResponse(
    statusCode: 204,
    headers: const <String, String>{},
    body: '',
  );
}

CoreHttpResponse settingsExportResponse(
  String privacyRequestId,
  Map<String, Object?> export,
) {
  return CoreHttpResponse(
    statusCode: 200,
    headers: <String, String>{
      'content-type': 'application/json',
      'content-disposition':
          'attachment; filename="envoy-export-$privacyRequestId.json"',
    },
    body: jsonEncode(export),
  );
}

Widget wrapSettingsWidget(
  SettingsTestHarness harness,
  Widget child, {
  ThemeMode themeMode = ThemeMode.light,
  double textScale = 1.0,
  bool disableAnimations = false,
  Locale locale = const Locale('en'),
  ValueChanged<String>? onNavigate,
}) {
  return ProviderScope(
    overrides: [
      coreServiceClientProvider.overrideWithValue(harness.client),
      connectivityMonitorProvider.overrideWithValue(harness.connectivity),
      offlineCacheProvider.overrideWithValue(harness.offlineCache),
      activeAppShellControllerProvider.overrideWithValue(harness.shell),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: EnvoyTheme.light(),
      darkTheme: EnvoyTheme.dark(),
      themeMode: themeMode,
      locale: locale,
      supportedLocales: envoySupportedLocales,
      localizationsDelegates: <LocalizationsDelegate<dynamic>>[
        ...envoyLocalizationsDelegates,
        ...settingsLocalizationsDelegates,
      ],
      builder: (BuildContext context, Widget? inner) {
        final MediaQueryData data = MediaQuery.of(context);
        return MediaQuery(
          data: data.copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: disableAnimations,
          ),
          child: inner ?? const SizedBox.shrink(),
        );
      },
      home: Builder(
        builder: (BuildContext context) => EnvoyNavigationShell(
          title: context.settingsL10n.settingsTitle,
          selectedRoute: AppRoutes.settings,
          onNavigate: onNavigate ?? (String _) {},
          scrollable: true,
          child: child,
        ),
      ),
    ),
  );
}

/// Sets the test surface size and pumps [widget] with a clean exception check.
Future<void> pumpSettingsSurface(
  WidgetTester tester,
  Widget widget, {
  required Size size,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  await tester.pumpWidget(widget);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 450));
}
