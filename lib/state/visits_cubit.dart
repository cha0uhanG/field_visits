import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../data/photo_storage.dart';
import '../data/visit.dart';
import '../data/visit_store.dart';
import '../sync/sync_engine.dart';
import '../sync/sync_scheduler.dart';

class VisitsState {
  const VisitsState({
    this.visits = const [],
    this.earlierUnsynced = 0,
    this.loading = true,
    this.syncing = false,
  });

  /// Today's visits, newest first.
  final List<Visit> visits;

  /// Visits from previous days that still haven't reached the server.
  final int earlierUnsynced;
  final bool loading;
  final bool syncing;

  int get syncedCount => visits.where((v) => v.isSynced).length;
  int get waitingCount => visits.length - syncedCount + earlierUnsynced;

  DateTime? get nextRetryAt {
    DateTime? earliest;
    for (final v in visits) {
      final at = v.nextAttemptAt;
      if (v.syncStatus == SyncStatus.failed && at != null) {
        if (earliest == null || at.isBefore(earliest)) earliest = at;
      }
    }
    return earliest;
  }

  VisitsState copyWith({
    List<Visit>? visits,
    int? earlierUnsynced,
    bool? loading,
    bool? syncing,
  }) =>
      VisitsState(
        visits: visits ?? this.visits,
        earlierUnsynced: earlierUnsynced ?? this.earlierUnsynced,
        loading: loading ?? this.loading,
        syncing: syncing ?? this.syncing,
      );
}

class VisitsCubit extends Cubit<VisitsState> {
  VisitsCubit({
    required VisitStore store,
    required SyncEngine engine,
    required SyncScheduler scheduler,
    required PhotoStorage photos,
    Clock? clock,
  })  : _store = store,
        _engine = engine,
        _scheduler = scheduler,
        _photos = photos,
        _clock = clock ?? DateTime.now,
        super(const VisitsState()) {
    _sub = _store.changes.listen((_) => _load());
    _engine.isSyncing.addListener(_onSyncingChanged);
    unawaited(_load());
  }

  final VisitStore _store;
  final SyncEngine _engine;
  final SyncScheduler _scheduler;
  final PhotoStorage _photos;
  final Clock _clock;
  late final StreamSubscription<void> _sub;

  /// Saves the visit on the phone first, then nudges sync. Returns as soon
  /// as the local write is done — the network never blocks the agent.
  Future<void> logVisit({
    required String shopName,
    required VisitOutcome outcome,
    required String note,
    String? photoPath,
  }) async {
    final id = const Uuid().v4();
    final photoFile =
        photoPath == null ? null : await _photos.keep(photoPath, id);
    await _store.save(Visit(
      id: id,
      shopName: shopName.trim(),
      outcome: outcome,
      note: note.trim(),
      photoFile: photoFile,
      createdAt: _clock(),
    ));
    unawaited(_scheduler.kick());
  }

  Future<void> syncNow() => _scheduler.kick(force: true);

  Future<void> _load() async {
    final now = _clock();
    final startOfDay = DateTime(now.year, now.month, now.day);
    final endOfDay = startOfDay.add(const Duration(days: 1));
    final today = await _store.createdBetween(startOfDay, endOfDay);
    final earlier = (await _store.unsynced())
        .where((v) => v.createdAt.isBefore(startOfDay))
        .length;
    if (isClosed) return;
    emit(state.copyWith(
      visits: today,
      earlierUnsynced: earlier,
      loading: false,
    ));
  }

  void _onSyncingChanged() {
    if (!isClosed) emit(state.copyWith(syncing: _engine.isSyncing.value));
  }

  @override
  Future<void> close() async {
    await _sub.cancel();
    _engine.isSyncing.removeListener(_onSyncingChanged);
    return super.close();
  }
}
