import 'dart:math';

import 'package:flutter/foundation.dart';

import 'visit.dart';

sealed class SyncException implements Exception {
  const SyncException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// No route to the server (no signal, airplane mode, timeout).
/// The sync engine stops the current batch when it sees this: there's no
/// point hammering the remaining visits into the same dead network.
class NetworkUnavailable extends SyncException {
  const NetworkUnavailable([super.message = 'No network']);
}

/// The server answered but couldn't take the visit (e.g. 503).
class ServerError extends SyncException {
  const ServerError(this.statusCode) : super('Server error $statusCode');
  final int statusCode;
}

abstract interface class VisitApi {
  /// Must be idempotent on [Visit.id].
  Future<void> upload(Visit visit);
}

/// Local stand-in for the real backend.
///
/// - [serverReachable] is toggled from the app bar to simulate dead zones.
/// - [isDeviceOnline] reflects the phone's real connectivity, so airplane
///   mode also causes failures.
/// - [flakiness] makes some uploads fail with a 503.
/// - [lostResponseRate] makes the server keep the visit but the reply never
///   arrive — the case that requires idempotent uploads.
class FakeVisitApi implements VisitApi {
  FakeVisitApi({
    this.latency = const Duration(milliseconds: 700),
    this.flakiness = 0.2,
    this.lostResponseRate = 0.05,
    bool Function()? isDeviceOnline,
    Random? random,
  })  : _isDeviceOnline = isDeviceOnline ?? (() => true),
        _random = random ?? Random();

  Duration latency;
  double flakiness;
  double lostResponseRate;

  final bool Function() _isDeviceOnline;
  final Random _random;

  final ValueNotifier<bool> serverReachable = ValueNotifier(true);

  /// What the "server" has received, keyed by visit id.
  final Map<String, Map<String, Object?>> received = {};
  int uploadCalls = 0;

  @override
  Future<void> upload(Visit visit) async {
    uploadCalls++;
    await Future<void>.delayed(latency);

    if (!_isDeviceOnline() || !serverReachable.value) {
      throw const NetworkUnavailable();
    }
    if (_random.nextDouble() < flakiness) {
      throw const ServerError(503);
    }

    // Idempotent: a retry of an already-received visit is a no-op.
    received.putIfAbsent(visit.id, visit.toJson);

    if (_random.nextDouble() < lostResponseRate) {
      throw const NetworkUnavailable('Timed out waiting for server reply');
    }
  }
}
