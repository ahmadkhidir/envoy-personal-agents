/// Correlation id generation for Core Service requests
/// (`docs/Envoy/analytics.md` § Error & Performance Monitoring).
library;

import 'dart:math';

/// Generates a 32-character lowercase hex correlation id.
String generateCorrelationId() {
  final Random random = Random.secure();
  final StringBuffer buffer = StringBuffer();
  for (var index = 0; index < 16; index++) {
    buffer.write(random.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}
