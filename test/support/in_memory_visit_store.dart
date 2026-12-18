import 'dart:async';

import 'package:field_visits/data/visit.dart';
import 'package:field_visits/data/visit_store.dart';

class InMemoryVisitStore implements VisitStore {
  final Map<String, Visit> rows = {};
  final _changes = StreamController<void>.broadcast();

  /// Every status a visit has passed through, in order.
  final Map<String, List<SyncStatus>> history = {};

  @override
  Stream<void> get changes => _changes.stream;

  @override
  Future<void> save(Visit visit) async {
    rows[visit.id] = visit;
    history.putIfAbsent(visit.id, () => []).add(visit.syncStatus);
    _changes.add(null);
  }

  @override
  Future<Visit?> byId(String id) async => rows[id];

  @override
  Future<List<Visit>> createdBetween(DateTime start, DateTime end) async =>
      rows.values
          .where((v) => !v.createdAt.isBefore(start) && v.createdAt.isBefore(end))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  @override
  Future<List<Visit>> unsynced() async =>
      rows.values.where((v) => !v.isSynced).toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  @override
  Future<int> resetInterrupted() async {
    var n = 0;
    for (final v in rows.values.toList()) {
      if (v.syncStatus == SyncStatus.syncing) {
        await save(v.markInterrupted());
        n++;
      }
    }
    return n;
  }
}
