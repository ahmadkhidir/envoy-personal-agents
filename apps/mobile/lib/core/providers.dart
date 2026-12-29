/// Riverpod dependency providers for the mobile app's platform boundaries.
///
/// Tests override these providers with deterministic fakes through
/// `ProviderContainer(overrides: ...)` or `ProviderScope(overrides: ...)`.
/// Authentication and push provider SDKs stay isolated behind [AuthGateway]
/// and [PushGateway] (`ADR-003`; `apps/mobile/AGENTS.md` contract conformance).
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth/auth.dart';
import 'network/network.dart';
import 'offline/offline.dart';
import 'push/push.dart';

/// Provider-neutral Authentication Service boundary.
///
/// The production Firebase binding is injected in `lib/main.dart` and tests
/// override this provider with a deterministic fake (`ADR-003`).
final authGatewayProvider = Provider<AuthGateway>((Ref ref) {
  throw StateError(
    'authGatewayProvider must be overridden with an AuthGateway binding.',
  );
});

/// Provider-neutral Push Notification Service boundary.
///
/// The production Firebase binding is injected in `lib/main.dart` and tests
/// override this provider with a deterministic fake (`ADR-003`).
final pushGatewayProvider = Provider<PushGateway>((Ref ref) {
  throw StateError(
    'pushGatewayProvider must be overridden with a PushGateway binding.',
  );
});

/// Persistent rotating Core Service session store (`NFR-017`).
final coreSessionStoreProvider = Provider<CoreSessionStore>((ref) {
  return SecureCoreSessionStore();
});

/// Single app-level source for rotating Core Service session state.
final coreSessionManagerProvider = Provider<CoreSessionManager>((ref) {
  final CoreSessionManager manager = CoreSessionManager(
    store: ref.watch(coreSessionStoreProvider),
  );
  unawaited(manager.restore());
  ref.onDispose(manager.dispose);
  return manager;
});

/// HTTPS transport for the Core Service contract client.
final coreHttpTransportProvider = Provider<CoreHttpTransport>((ref) {
  final CoreHttpTransport transport = DartIoCoreHttpTransport();
  ref.onDispose(transport.close);
  return transport;
});

/// Base URI of the deployed Core Service.
final coreServiceBaseUriProvider = Provider<Uri>((ref) {
  return Uri.parse(
    const String.fromEnvironment(
      'CORE_SERVICE_BASE_URI',
      defaultValue: 'https://api.envoy.example',
    ),
  );
});

/// Single typed Core Service contract client (`C-###`).
final coreServiceClientProvider = Provider<CoreServiceClient>((ref) {
  final CoreServiceClient client = CoreServiceClient(
    baseUri: ref.watch(coreServiceBaseUriProvider),
    transport: ref.watch(coreHttpTransportProvider),
    sessionManager: ref.watch(coreSessionManagerProvider),
  );
  ref.onDispose(client.close);
  return client;
});

/// Platform connectivity source backed by `connectivity_plus`.
final connectivityMonitorProvider = Provider<ConnectivityMonitor>((ref) {
  final ConnectivityPlusMonitor monitor = ConnectivityPlusMonitor();
  unawaited(monitor.start());
  ref.onDispose(monitor.dispose);
  return monitor;
});

/// Display-only offline cache backed by the platform secret store.
final offlineCacheProvider = Provider<OfflineCache?>((ref) {
  return OfflineCache(store: SecureOfflineCacheStore());
});
