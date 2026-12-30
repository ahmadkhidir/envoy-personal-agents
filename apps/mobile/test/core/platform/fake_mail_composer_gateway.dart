import 'package:envoy/core/platform/platform.dart';

/// Deterministic [MailComposerGateway] fake with no platform channel calls.
class FakeMailComposerGateway implements MailComposerGateway {
  FakeMailComposerGateway({
    this.result = MailComposerResult.opened,
    this.error,
  });

  MailComposerResult result;
  Object? error;
  int callCount = 0;
  final List<String> addresses = <String>[];

  @override
  Future<MailComposerResult> openMailComposer({
    String address = supportEmailAddress,
  }) async {
    callCount++;
    addresses.add(address);
    final Object? failure = error;
    if (failure != null) {
      throw failure;
    }
    return result;
  }
}
