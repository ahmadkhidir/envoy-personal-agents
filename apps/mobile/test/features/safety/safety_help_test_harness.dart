import 'dart:async';
import 'dart:convert';

import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/providers.dart';
import 'package:envoy/features/safety/safety.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/fake_core_transport.dart';

/// Deterministic harness for Screen 16 Safety & Help logic and widget tests.
///
/// No live Core Service calls are made; [transport] answers C-019, C-054,
/// C-011, and C-022 routes from mutable overrides and a shared display-only
/// offline cache.
class SafetyHelpHarness {
  SafetyHelpHarness({
    ConnectionStatus connection = ConnectionStatus.online,
    List<Map<String, Object?>>? blockedItems,
    List<Map<String, Object?>>? reportItems,
    String locale = 'en-US',
    OfflineCache? cache,
    bool useSupportOpener = true,
    this.supportOpener,
  }) : connectivity = ManualConnectivityMonitor(initial: connection),
       cache = cache ?? OfflineCache(store: InMemoryOfflineCacheStore()) {
    blockedBody = <String, Object?>{
      'items': blockedItems ?? <Map<String, Object?>>[blockedViewJson()],
    };
    reportsBody = <String, Object?>{
      'items': reportItems ?? <Map<String, Object?>>[safetyReportJson()],
    };
    accountBody = accountJson(locale: locale);
    transport = FakeCoreTransport()..handler = _handle;
    client = CoreServiceClient(
      baseUri: Uri.parse('https://api.test/v1'),
      transport: transport,
      sessionManager: sessions,
      correlationIdGenerator: () => 'corr-safety-test',
    );
    sessions.establish(
      CoreSession(
        accessToken: 'access-1',
        refreshToken: 'refresh-1',
        expiresAt: DateTime.utc(2027),
        accountSession: AccountSession.fromJson(sessionJson()),
      ),
    );
    container = ProviderContainer(
      overrides: [
        connectivityMonitorProvider.overrideWithValue(connectivity),
        coreSessionManagerProvider.overrideWithValue(sessions),
        coreServiceClientProvider.overrideWithValue(client),
        offlineCacheProvider.overrideWithValue(this.cache),
        safetyHelpControllerConfigProvider.overrideWithValue((
          supportContactOpener:
              supportOpener ?? (useSupportOpener ? _openSupport : null),
          supportContactAddress: safetySupportAddress,
        )),
      ],
    );
    controller = container.read(safetyHelpControllerProvider.notifier);
  }

  final ManualConnectivityMonitor connectivity;
  final OfflineCache cache;
  final SafetySupportContactOpener? supportOpener;
  final CoreSessionManager sessions = CoreSessionManager();
  late final FakeCoreTransport transport;
  late final CoreServiceClient client;
  late final ProviderContainer container;
  late final SafetyHelpController controller;

  final List<String> supportCalls = <String>[];
  Object? supportError;
  Completer<void>? supportCompleter;

  Map<String, Object?> blockedBody = const <String, Object?>{};
  Map<String, Object?> reportsBody = const <String, Object?>{};
  Map<String, Object?> accountBody = const <String, Object?>{};

  CoreHttpResponse? blockedResponse;
  CoreHttpResponse? reportsResponse;
  CoreHttpResponse? accountResponse;
  CoreHttpResponse? unblockResponse;

  Future<CoreHttpResponse> Function(CoreHttpRequest request)? blockedHandler;
  Future<CoreHttpResponse> Function(CoreHttpRequest request)? reportsHandler;
  Future<CoreHttpResponse> Function(CoreHttpRequest request)? accountHandler;
  Future<CoreHttpResponse> Function(CoreHttpRequest request)? unblockHandler;

  bool blockedThrowsTransport = false;
  bool reportsThrowsTransport = false;
  bool accountThrowsTransport = false;
  bool unblockThrowsTransport = false;

  Future<void> dispose() async {
    container.dispose();
    await connectivity.dispose();
    await sessions.dispose();
    await client.close();
  }

  Future<void> _openSupport(String address) async {
    supportCalls.add(address);
    final Completer<void>? pending = supportCompleter;
    if (pending != null) {
      await pending.future;
    }
    final Object? error = supportError;
    if (error != null) {
      throw error;
    }
  }

  Future<CoreHttpResponse> _handle(CoreHttpRequest request, int index) async {
    final String path = request.uri.path;
    if (path.endsWith('/friendships') && request.method == CoreHttpMethod.get) {
      if (blockedThrowsTransport) {
        throw const CoreTransportException(message: 'No connection.');
      }
      final Future<CoreHttpResponse> Function(CoreHttpRequest)? handler =
          blockedHandler;
      if (handler != null) {
        return handler(request);
      }
      final CoreHttpResponse? override = blockedResponse;
      if (override != null) {
        return override;
      }
      return jsonResponse(200, blockedBody);
    }
    final RegExpMatch? blockMatch = RegExp(r'/friendships/([^/]+)/block$')
        .firstMatch(path);
    if (blockMatch != null && request.method == CoreHttpMethod.delete) {
      if (unblockThrowsTransport) {
        throw const CoreTransportException(message: 'No connection.');
      }
      final Future<CoreHttpResponse> Function(CoreHttpRequest)? handler =
          unblockHandler;
      if (handler != null) {
        return handler(request);
      }
      final CoreHttpResponse? override = unblockResponse;
      if (override != null) {
        return override;
      }
      return jsonResponse(
        200,
        unblockedViewJson(id: Uri.decodeComponent(blockMatch.group(1)!)),
      );
    }
    if (path.endsWith('/safety-reports') &&
        request.method == CoreHttpMethod.get) {
      if (reportsThrowsTransport) {
        throw const CoreTransportException(message: 'No connection.');
      }
      final Future<CoreHttpResponse> Function(CoreHttpRequest)? handler =
          reportsHandler;
      if (handler != null) {
        return handler(request);
      }
      final CoreHttpResponse? override = reportsResponse;
      if (override != null) {
        return override;
      }
      return jsonResponse(200, reportsBody);
    }
    if (path.endsWith('/account') && request.method == CoreHttpMethod.get) {
      if (accountThrowsTransport) {
        throw const CoreTransportException(message: 'No connection.');
      }
      final Future<CoreHttpResponse> Function(CoreHttpRequest)? handler =
          accountHandler;
      if (handler != null) {
        return handler(request);
      }
      final CoreHttpResponse? override = accountResponse;
      if (override != null) {
        return override;
      }
      return jsonResponse(200, accountBody);
    }
    if (path.endsWith('/auth/session')) {
      return errorResponse(401);
    }
    return errorResponse(404);
  }

  Iterable<CoreHttpRequest> requestsFor(
    CoreHttpMethod method,
    String pathSuffix,
  ) {
    return transport.requests.where(
      (CoreHttpRequest request) =>
          request.method == method && request.uri.path.endsWith(pathSuffix),
    );
  }
}

Map<String, Object?> blockedViewJson({
  String id = 'fr_1',
  String otherAccountId = 'acc_2',
  String displayName = 'Sam',
  String blockedByAccountId = 'acc_1',
  String updatedAt = '2026-12-29T09:30:00.000Z',
}) {
  return <String, Object?>{
    'friendship': <String, Object?>{
      'id': id,
      'accountAId': 'acc_1',
      'accountBId': otherAccountId,
      'accountAConsentStatus': 'withdrawn',
      'accountBConsentStatus': 'withdrawn',
      'blockedByAccountId': blockedByAccountId,
      'status': 'blocked',
      'createdAt': '2026-12-29T09:00:00.000Z',
      'updatedAt': updatedAt,
    },
    'otherAccount': <String, Object?>{
      'id': otherAccountId,
      'displayName': displayName,
    },
    'direction': 'sent',
  };
}

Map<String, Object?> unblockedViewJson({
  String id = 'fr_1',
  String otherAccountId = 'acc_2',
  String displayName = 'Sam',
}) {
  return <String, Object?>{
    'friendship': <String, Object?>{
      'id': id,
      'accountAId': 'acc_1',
      'accountBId': otherAccountId,
      'accountAConsentStatus': 'pending',
      'accountBConsentStatus': 'pending',
      'status': 'pending',
      'createdAt': '2026-12-29T09:00:00.000Z',
      'updatedAt': '2026-12-29T10:15:00.000Z',
    },
    'otherAccount': <String, Object?>{
      'id': otherAccountId,
      'displayName': displayName,
    },
    'direction': 'sent',
  };
}

Map<String, Object?> safetyReportJson({
  String id = 'sr_1',
  String? reasonCode = 'spam',
  String status = 'open',
  String createdAt = '2026-12-29T09:00:00.000Z',
  String? closedAt,
}) {
  return <String, Object?>{
    'id': id,
    'reporterAccountId': 'acc_1',
    'reasonCode': ?reasonCode,
    'status': status,
    'createdAt': createdAt,
    'closedAt': ?closedAt,
  };
}

CoreHttpResponse jsonResponse(int statusCode, Object? body) {
  return CoreHttpResponse(
    statusCode: statusCode,
    headers: const <String, String>{'content-type': 'application/json'},
    body: jsonEncode(body),
  );
}

CoreHttpResponse errorResponse(
  int statusCode, {
  String code = 'request_failed',
  String message = 'The request could not be completed.',
  int? retryAfterSeconds,
}) {
  return jsonResponse(
    statusCode,
    errorJson(
      code: code,
      message: message,
      retryAfterSeconds: retryAfterSeconds,
      correlationId: 'corr-safety-test',
    ),
  );
}
