import 'visit.dart';

/// Local, durable storage for visits. The phone is the source of truth;
/// the server is a copy that catches up.
abstract interface class VisitStore {
  /// Fires after every write so the UI can refresh.
  Stream<void> get changes;

  /// Insert or replace by id.
  Future<void> save(Visit visit);

  Future<Visit?> byId(String id);

  /// Newest first. [end] is exclusive.
  Future<List<Visit>> createdBetween(DateTime start, DateTime end);

  /// Everything the server doesn't have yet, oldest first.
  Future<List<Visit>> unsynced();

  /// Visits left in `syncing` by a crash or force-quit go back to `pending`.
  /// Returns how many were reset.
  Future<int> resetInterrupted();
}
