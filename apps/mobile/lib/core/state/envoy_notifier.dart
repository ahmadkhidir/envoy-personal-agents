/// Base Riverpod notifier for Envoy feature controllers.
///
/// Each controller owns its feature state behind a [NotifierProvider]; the
/// exposed `int` state is a revision that increments on every change so widgets
/// rebuild through `ref.watch`. Methods and read-only getters stay on the
/// notifier so feature code keeps one controller seam per screen.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

abstract class EnvoyNotifier extends Notifier<int> {
  bool _disposed = false;

  bool get isDisposed => _disposed;

  @override
  int build() {
    _disposed = false;
    return 0;
  }

  /// Notifies Riverpod watchers when controller state changed.
  void notifyChanged() {
    if (!_disposed) {
      state = state + 1;
    }
  }

  /// Marks resources released from `ref.onDispose`.
  void markDisposed() {
    _disposed = true;
  }
}
