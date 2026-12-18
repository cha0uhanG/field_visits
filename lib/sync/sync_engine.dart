import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/visit.dart';
import '../data/visit_api.dart';
import '../data/visit_store.dart';
import 'retry_policy.dart';

typedef Clock = DateTime Function();

@immutable
class SyncResult {
  const SyncResult({this.synced = 0, this.failed = 0, this.wentOffline = false});

  final int synced;
  final int failed;
  final bool wentOffline;

  SyncResult operator +(SyncResult other) => SyncResult(
        synced: synced + other.synced,
        failed: failed + other.failed,
        wentOffline: wentOffline || other.wentOffline,
      );

  @override
  String toString() =>
      'SyncResult(synced: $synced, failed: $failed, offline: $wentOffline)';
}

/// Pushes unsynced visits to the server, one at a time, oldest first.
///
/// Pure logic: no timers, no connectivity, no widgets. [SyncScheduler]
/// decides *when* to call [sync]; this class decides *what* happens.
/// That split is what makes it testable with a fake clock.
class SyncEngine {
  SyncEngine({
    required VisitStore store,
    required VisitApi api,
    RetryPolicy? retryPolicy,
    Clock? clock,
  })  : _store = store,
        _api = api,
        _policy = retryPolicy ?? RetryPolicy(),
        _clock = clock ?? DateTime.now;

  final VisitStore _store;
  final VisitApi _api;
  final RetryPolicy _policy;
  final Clock _clock;

  final ValueNotifier<bool> _isSyncing = ValueNotifier(false);
  ValueListenable<bool> get isSyncing => _isSyncing;

  Future<SyncResult>? _current;
  DateTime? _offlineUntil;
  bool _rerunRequested = false;
  bool _rerunForce = false;

  /// Runs one sync pass.
  ///
  /// [force] ignores backoff — used when the network just came back or the
  /// user pulled to refresh.
  ///
  /// Only one pass runs at a time. A call made during a pass is folded into
  /// a follow-up pass, so a visit saved mid-sync is never left behind and
  /// nothing is uploaded twice concurrently.
  Future<SyncResult> sync({bool force = false}) {
    final current = _current;
    if (current != null) {
      _rerunRequested = true;
      _rerunForce = _rerunForce || force;
      return current;
    }
    final run = _run(force).whenComplete(() {
      _current = null;
      // A request that arrived after the loop's last check.
      if (_rerunRequested) {
        final f = _rerunForce;
        _rerunRequested = false;
        _rerunForce = false;
        unawaited(sync(force: f));
      }
    });
    _current = run;
    return run;
  }

  /// When the earliest backed-off visit becomes due, or null if none.
  Future<DateTime?> nextRetryAt() async {
    final unsynced = await _store.unsynced();
    if (unsynced.isEmpty) return null;
    DateTime? earliest;
    for (final v in unsynced) {
      final at = v.nextAttemptAt ?? _clock(); // never tried: due now
      if (earliest == null || at.isBefore(earliest)) earliest = at;
    }
    final offlineUntil = _offlineUntil;
    if (offlineUntil != null && offlineUntil.isAfter(earliest!)) {
      return offlineUntil;
    }
    return earliest;
  }

  Future<SyncResult> _run(bool force) async {
    _isSyncing.value = true;
    var total = const SyncResult();
    try {
      var f = force;
      while (true) {
        total = total + await _pass(force: f);
        if (!_rerunRequested) break;
        f = _rerunForce;
        _rerunRequested = false;
        _rerunForce = false;
      }
    } finally {
      _isSyncing.value = false;
    }
    return total;
  }

  Future<SyncResult> _pass({required bool force}) async {
    final now = _clock();
    // After a network failure, routine passes wait out the backoff instead
    // of trying every other visit against the same dead network. A forced
    // pass (network back, pull-to-refresh) goes straight through.
    final offlineUntil = _offlineUntil;
    if (!force && offlineUntil != null && offlineUntil.isAfter(now)) {
      return const SyncResult(wentOffline: true);
    }
    _offlineUntil = null;

    final due = (await _store.unsynced())
        .where((v) => force || v.isDueAt(now))
        .toList();

    var synced = 0;
    var failed = 0;
    for (final visit in due) {
      await _store.save(visit.markSyncing());
      try {
        await _api.upload(visit);
        await _store.save(visit.markSynced(_clock()));
        synced++;
      } catch (e) {
        final attempt = visit.attempts + 1;
        final retryAt = _clock().add(_policy.delayFor(attempt));
        final message = e is SyncException ? e.message : e.toString();
        await _store.save(visit.markFailed(message, retryAt));
        failed++;
        if (e is NetworkUnavailable) {
          // Remaining visits keep their state and go next time.
          _offlineUntil = retryAt;
          return SyncResult(synced: synced, failed: failed, wentOffline: true);
        }
      }
    }
    return SyncResult(synced: synced, failed: failed);
  }
}
