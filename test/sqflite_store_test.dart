import 'dart:io';

import 'package:field_visits/data/sqflite_visit_store.dart';
import 'package:field_visits/data/visit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Runs the real SQLite store on the host via FFI (needs libsqlite3, which
/// macOS ships; on Linux: `sudo apt install libsqlite3-dev`).
void main() {
  late Directory tmp;
  late String dbPath;

  setUpAll(sqfliteFfiInit);

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('visits_test');
    dbPath = p.join(tmp.path, 'visits.db');
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  Future<SqfliteVisitStore> open() =>
      SqfliteVisitStore.open(factory: databaseFactoryFfi, path: dbPath);

  test('visits survive closing and reopening the database (app restart)',
      () async {
    final created = DateTime(2026, 12, 19, 11, 30);
    final failedAt = DateTime(2026, 12, 19, 11, 31);
    final v = Visit(
      id: 'abc-123',
      shopName: 'Verma Medical',
      outcome: VisitOutcome.followUp,
      note: 'Owner back on Monday',
      photoFile: 'abc-123.jpg',
      createdAt: created,
    ).markFailed('No network', failedAt);

    var store = await open();
    await store.save(v);
    await store.close();

    store = await open(); // "restart"
    final loaded = await store.byId('abc-123');
    await store.close();

    expect(loaded, isNotNull);
    expect(loaded!.shopName, 'Verma Medical');
    expect(loaded.outcome, VisitOutcome.followUp);
    expect(loaded.note, 'Owner back on Monday');
    expect(loaded.photoFile, 'abc-123.jpg');
    expect(loaded.createdAt, created);
    expect(loaded.syncStatus, SyncStatus.failed);
    expect(loaded.attempts, 1);
    expect(loaded.lastError, 'No network');
    expect(loaded.nextAttemptAt, failedAt);
  });

  test('today query, unsynced query and interrupted reset', () async {
    final store = await open();
    final day = DateTime(2026, 12, 19);
    Visit at(String id, DateTime t) => Visit(
        id: id,
        shopName: id,
        outcome: VisitOutcome.order,
        note: '',
        createdAt: t);

    await store.save(at('yesterday', day.subtract(const Duration(hours: 2))));
    await store.save(at('morning', day.add(const Duration(hours: 9))));
    await store.save(at('noon', day.add(const Duration(hours: 12)))
        .markSynced(day.add(const Duration(hours: 12, minutes: 1))));
    await store.save(at('evening', day.add(const Duration(hours: 18)))
        .markSyncing());

    final today =
        await store.createdBetween(day, day.add(const Duration(days: 1)));
    expect(today.map((v) => v.id), ['evening', 'noon', 'morning']);

    final unsynced = await store.unsynced();
    expect(unsynced.map((v) => v.id), ['yesterday', 'morning', 'evening']);

    expect(await store.resetInterrupted(), 1);
    expect((await store.byId('evening'))!.syncStatus, SyncStatus.pending);
    await store.close();
  });
}
