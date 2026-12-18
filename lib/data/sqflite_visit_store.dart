import 'dart:async';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'visit.dart';
import 'visit_store.dart';

class SqfliteVisitStore implements VisitStore {
  SqfliteVisitStore._(this._db);

  final Database _db;
  final _changes = StreamController<void>.broadcast();

  static const _table = 'visits';

  /// [factory] and [path] are injectable so tests can use sqflite_common_ffi
  /// with a temp file.
  static Future<SqfliteVisitStore> open({
    DatabaseFactory? factory,
    String? path,
  }) async {
    final dbFactory = factory ?? databaseFactory;
    final dbPath = path ?? p.join(await getDatabasesPath(), 'field_visits.db');
    final db = await dbFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE $_table (
              id TEXT PRIMARY KEY,
              shop_name TEXT NOT NULL,
              outcome TEXT NOT NULL,
              note TEXT NOT NULL,
              photo_file TEXT,
              created_at INTEGER NOT NULL,
              sync_status TEXT NOT NULL,
              attempts INTEGER NOT NULL DEFAULT 0,
              last_error TEXT,
              next_attempt_at INTEGER,
              synced_at INTEGER
            )
          ''');
          await db.execute(
              'CREATE INDEX idx_visits_created ON $_table (created_at)');
          await db.execute(
              'CREATE INDEX idx_visits_status ON $_table (sync_status)');
        },
      ),
    );
    return SqfliteVisitStore._(db);
  }

  @override
  Stream<void> get changes => _changes.stream;

  @override
  Future<void> save(Visit visit) async {
    await _db.insert(
      _table,
      visit.toRow(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    _changes.add(null);
  }

  @override
  Future<Visit?> byId(String id) async {
    final rows = await _db.query(_table, where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : Visit.fromRow(rows.first);
  }

  @override
  Future<List<Visit>> createdBetween(DateTime start, DateTime end) async {
    final rows = await _db.query(
      _table,
      where: 'created_at >= ? AND created_at < ?',
      whereArgs: [
        start.toUtc().millisecondsSinceEpoch,
        end.toUtc().millisecondsSinceEpoch,
      ],
      orderBy: 'created_at DESC',
    );
    return rows.map(Visit.fromRow).toList();
  }

  @override
  Future<List<Visit>> unsynced() async {
    final rows = await _db.query(
      _table,
      where: 'sync_status != ?',
      whereArgs: [SyncStatus.synced.name],
      orderBy: 'created_at ASC',
    );
    return rows.map(Visit.fromRow).toList();
  }

  @override
  Future<int> resetInterrupted() async {
    final count = await _db.update(
      _table,
      {'sync_status': SyncStatus.pending.name},
      where: 'sync_status = ?',
      whereArgs: [SyncStatus.syncing.name],
    );
    if (count > 0) _changes.add(null);
    return count;
  }

  Future<void> close() async {
    await _changes.close();
    await _db.close();
  }
}
