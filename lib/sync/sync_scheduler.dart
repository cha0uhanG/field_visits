import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'sync_engine.dart';

/// Decides when to sync:
/// - on start
/// - right after a visit is logged
/// - when any [onlineSignals] flips to true (network back) — ignores backoff
/// - when the app comes back to the foreground — ignores backoff
/// - on a timer for the next backed-off retry
class SyncScheduler {
  SyncScheduler({
    required SyncEngine engine,
    List<ValueListenable<bool>> onlineSignals = const [],
  })  : _engine = engine,
        _onlineSignals = onlineSignals;

  final SyncEngine _engine;
  final List<ValueListenable<bool>> _onlineSignals;
  final List<VoidCallback> _listeners = [];

  Timer? _timer;
  AppLifecycleListener? _lifecycle;

  void start() {
    for (final signal in _onlineSignals) {
      void listener() {
        if (signal.value) unawaited(kick(force: true));
      }

      signal.addListener(listener);
      _listeners.add(listener);
    }
    _lifecycle = AppLifecycleListener(onResume: () => kick(force: true));
    unawaited(kick());
  }

  Future<void> kick({bool force = false}) async {
    _timer?.cancel();
    try {
      await _engine.sync(force: force);
    } finally {
      await _scheduleNext();
    }
  }

  Future<void> _scheduleNext() async {
    final next = await _engine.nextRetryAt();
    _timer?.cancel();
    if (next == null) return;
    var delay = next.difference(DateTime.now());
    if (delay.isNegative) delay = Duration.zero;
    _timer = Timer(delay, kick);
  }

  void dispose() {
    _timer?.cancel();
    _lifecycle?.dispose();
    for (var i = 0; i < _onlineSignals.length; i++) {
      _onlineSignals[i].removeListener(_listeners[i]);
    }
  }
}
