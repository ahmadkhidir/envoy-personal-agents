import 'dart:async';

import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/auth/recover_access/recover_access.dart';

import '../../../core/auth/fake_auth_gateway.dart';
import '../../../core/network/fake_core_transport.dart';

/// Deterministic cooldown ticker driven by the test's fake clock.
class ManualRecoveryTicker implements RecoveryCooldownTicker {
  void Function()? _onTick;

  bool running = false;
  int startCount = 0;
  Duration? interval;

  @override
  void start({required Duration interval, required void Function() onTick}) {
    this.interval = interval;
    _onTick = onTick;
    running = true;
    startCount++;
  }

  @override
  void stop() {
    running = false;
    _onTick = null;
  }

  void tick() {
    if (running) {
      _onTick?.call();
    }
  }
}

/// Deterministic harness for Screen 17 recovery logic and widget tests.
///
/// No live provider or Core Service calls are made; [transport] answers any
/// queued `C-005` recovery completion responses.
class RecoverAccessHarness {
  RecoverAccessHarness({
    ConnectionStatus connection = ConnectionStatus.online,
    DateTime? start,
    int resendCooldownSeconds = 30,
    int lockoutThresholdSeconds = 900,
    FakeAuthGateway? auth,
  }) : auth = auth ?? FakeAuthGateway(),
       connectivity = ManualConnectivityMonitor(initial: connection),
       now = start ?? DateTime.utc(2026, 12, 29, 12) {
    transport = FakeCoreTransport();
    client = CoreServiceClient(
      baseUri: Uri.parse('https://api.test/v1'),
      transport: transport,
      sessionManager: sessions,
      correlationIdGenerator: () => 'corr-recover-test',
    );
    controller = RecoverAccessController(
      authGateway: this.auth,
      coreClient: client,
      connectivity: connectivity,
      now: () => now,
      cooldownTicker: ticker,
      resendCooldownSeconds: resendCooldownSeconds,
      lockoutThresholdSeconds: lockoutThresholdSeconds,
    );
  }

  final FakeAuthGateway auth;
  final ManualConnectivityMonitor connectivity;
  final ManualRecoveryTicker ticker = ManualRecoveryTicker();
  final CoreSessionManager sessions = CoreSessionManager();
  DateTime now;
  late final FakeCoreTransport transport;
  late final CoreServiceClient client;
  late final RecoverAccessController controller;

  void enterEmail(String email) => controller.updateEmail(email);

  /// Advances the fake clock by [seconds] and fires the cooldown ticker.
  void advance(int seconds) {
    now = now.add(Duration(seconds: seconds));
    ticker.tick();
  }

  /// Lets queued provider and contract futures complete.
  Future<void> settle() async {
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
  }

  Future<void> dispose() async {
    controller.dispose();
    await auth.dispose();
    await connectivity.dispose();
    await sessions.dispose();
    await client.close();
  }
}

CoreHttpResponse recoveryNoContentResponse() {
  return CoreHttpResponse(statusCode: 204);
}
