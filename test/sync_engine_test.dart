import 'dart:async';
import 'dart:math';

import 'package:field_visits/data/visit.dart';
import 'package:field_visits/data/visit_api.dart';
import 'package:field_visits/sync/retry_policy.dart';
import 'package:field_visits/sync/sync_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/in_memory_visit_store.dart';
import 'support/scripted_api.dart';

void main() {
  late DateTime now;
  late InMemoryVisitStore store;
  late ScriptedApi api;
  late SyncEngine engine;

  var seq = 0;
  Visit visit(String shop) => Visit(
        id: 'v${seq++}',
        shopName: shop,
        outcome: VisitOutcome.order,
        note: '',
        createdAt: now.add(Duration(seconds: seq)),
      );

  SyncEngine buildEngine(VisitApi api) => SyncEngine(
        store: store,
        api: api,
        retryPolicy: RetryPolicy(
          base: const Duration(seconds: 5),
          max: const Duration(minutes: 5),
          jitter: 0,
        ),
        clock: () => now,
      );

  setUp(() {
    seq = 0;
    now = DateTime(2026, 12, 19, 10);
    store = InMemoryVisitStore();
    api = ScriptedApi();
    engine = buildEngine(api);
  });

  test('a saved visit starts pending and becomes synced after upload',
      () async {
    final v = visit('Sharma General Store');
    await store.save(v);
    expect(store.rows[v.id]!.syncStatus, SyncStatus.pending);

    final result = await engine.sync();

    expect(result.synced, 1);
    final saved = store.rows[v.id]!;
    expect(saved.syncStatus, SyncStatus.synced);
    expect(saved.attempts, 1);
    expect(saved.syncedAt, now);
    expect(store.history[v.id],
        [SyncStatus.pending, SyncStatus.syncing, SyncStatus.synced]);
  });

  test('a failed upload is kept, marked failed, and retried after backoff',
      () async {
    final v = visit('Gupta Kirana');
    await store.save(v);
    api.script.add(const ServerError(503));

    await engine.sync();
    var saved = store.rows[v.id]!;
    expect(saved.syncStatus, SyncStatus.failed);
    expect(saved.attempts, 1);
    expect(saved.lastError, 'Server error 503');
    expect(saved.nextAttemptAt, now.add(const Duration(seconds: 5)));

    // Before the backoff expires, a routine pass leaves it alone.
    now = now.add(const Duration(seconds: 3));
    await engine.sync();
    expect(api.calls, hasLength(1));

    // After it expires, it is retried and goes through.
    now = now.add(const Duration(seconds: 2));
    await engine.sync();
    saved = store.rows[v.id]!;
    expect(api.calls, hasLength(2));
    expect(saved.syncStatus, SyncStatus.synced);
    expect(saved.attempts, 2);
    expect(saved.lastError, isNull);
  });

  test('backoff grows with each consecutive failure', () async {
    final v = visit('Patel Stores');
    await store.save(v);
    api.script.addAll(const [ServerError(500), ServerError(500), ServerError(500)]);

    final delays = <Duration>[];
    for (var i = 0; i < 3; i++) {
      await engine.sync(force: true);
      delays.add(store.rows[v.id]!.nextAttemptAt!.difference(now));
    }
    expect(delays, const [
      Duration(seconds: 5),
      Duration(seconds: 10),
      Duration(seconds: 20),
    ]);
  });

  test('losing the network stops the batch; other visits stay queued',
      () async {
    final a = visit('A');
    final b = visit('B');
    final c = visit('C');
    for (final v in [a, b, c]) {
      await store.save(v);
    }
    api.script.addAll([null, const NetworkUnavailable()]);

    final result = await engine.sync();

    expect(result.wentOffline, isTrue);
    expect(api.calls, [a.id, b.id]); // C was never attempted
    expect(store.rows[a.id]!.syncStatus, SyncStatus.synced);
    expect(store.rows[b.id]!.syncStatus, SyncStatus.failed);
    expect(store.rows[c.id]!.syncStatus, SyncStatus.pending);
  });

  test('while offline, routine passes wait; a forced pass goes immediately',
      () async {
    final a = visit('A');
    final b = visit('B');
    await store.save(a);
    await store.save(b);
    api.script.add(const NetworkUnavailable());

    await engine.sync();
    expect(api.calls, [a.id]);

    // B has never been tried, but we know the network is down: wait.
    await engine.sync();
    expect(api.calls, [a.id]);
    expect(await engine.nextRetryAt(), now.add(const Duration(seconds: 5)));

    // Network back (forced): both go, ignoring backoff.
    final result = await engine.sync(force: true);
    expect(result.synced, 2);
    expect(store.rows.values.every((v) => v.isSynced), isTrue);
  });

  test('visits are uploaded oldest first', () async {
    final first = visit('First');
    final second = visit('Second');
    await store.save(second);
    await store.save(first);

    await engine.sync();

    expect(api.calls, [first.id, second.id]);
  });

  test('concurrent sync calls never upload the same visit twice', () async {
    final v = visit('Mehta Traders');
    await store.save(v);
    api.gate = Completer<void>();

    final f1 = engine.sync();
    final f2 = engine.sync();
    final f3 = engine.sync(force: true);
    api.gate!.complete();
    await Future.wait([f1, f2, f3]);

    expect(api.calls, [v.id]);
    expect(store.rows[v.id]!.syncStatus, SyncStatus.synced);
  });

  test('a visit logged during a sync is picked up without another trigger',
      () async {
    final a = visit('A');
    await store.save(a);
    api.gate = Completer<void>();

    final running = engine.sync();
    final b = visit('B');
    await store.save(b);
    unawaited(engine.sync()); // what the cubit does after saving
    api.gate!.complete();
    await running;

    expect(api.calls, [a.id, b.id]);
    expect(store.rows[b.id]!.syncStatus, SyncStatus.synced);
  });

  test('uploads interrupted by an app kill are re-queued on startup',
      () async {
    final v = visit('Killed mid-upload');
    await store.save(v.markSyncing());

    final reset = await store.resetInterrupted();
    expect(reset, 1);
    expect(store.rows[v.id]!.syncStatus, SyncStatus.pending);

    await engine.sync();
    expect(store.rows[v.id]!.syncStatus, SyncStatus.synced);
  });

  test('a lost server reply does not create a duplicate on retry', () async {
    final fake = FakeVisitApi(
      latency: Duration.zero,
      flakiness: 0,
      lostResponseRate: 1, // server stores it, reply never arrives
      random: Random(1),
    );
    engine = buildEngine(fake);
    final v = visit('Lost reply');
    await store.save(v);

    await engine.sync();
    expect(store.rows[v.id]!.syncStatus, SyncStatus.failed);
    expect(fake.received.keys, [v.id]);

    fake.lostResponseRate = 0;
    await engine.sync(force: true);

    expect(store.rows[v.id]!.syncStatus, SyncStatus.synced);
    expect(fake.uploadCalls, 2);
    expect(fake.received, hasLength(1)); // still exactly one on the server
  });

  test('simulated dead zone: nothing is lost, everything syncs after',
      () async {
    final fake = FakeVisitApi(
      latency: Duration.zero,
      flakiness: 0,
      lostResponseRate: 0,
    );
    engine = buildEngine(fake);
    fake.serverReachable.value = false;

    final visits = [for (var i = 0; i < 5; i++) visit('Shop $i')];
    for (final v in visits) {
      await store.save(v);
      await engine.sync();
    }
    expect(fake.received, isEmpty);
    expect(store.rows.values.where((v) => v.isSynced), isEmpty);

    fake.serverReachable.value = true;
    await engine.sync(force: true);

    expect(fake.received.keys.toSet(), visits.map((v) => v.id).toSet());
    expect(store.rows.values.every((v) => v.isSynced), isTrue);
  });
}
