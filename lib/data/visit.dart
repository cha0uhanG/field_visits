import 'package:flutter/foundation.dart';

enum VisitOutcome {
  order('Order placed'),
  followUp('Follow-up needed'),
  noSale('No sale'),
  closed('Shop closed');

  const VisitOutcome(this.label);
  final String label;
}

/// Where a visit is in its journey to the server.
///
/// pending  -> saved on the phone, never tried yet
/// syncing  -> an upload is in flight right now
/// failed   -> last attempt failed; will retry at [Visit.nextAttemptAt]
/// synced   -> the server has it
enum SyncStatus { pending, syncing, failed, synced }

/// A single shop visit.
///
/// [id] is generated on the phone (UUID v4) and doubles as the idempotency
/// key: if an upload reaches the server but the response is lost, the retry
/// carries the same id and the server ignores the duplicate.
@immutable
class Visit {
  const Visit({
    required this.id,
    required this.shopName,
    required this.outcome,
    required this.note,
    required this.createdAt,
    this.photoFile,
    this.syncStatus = SyncStatus.pending,
    this.attempts = 0,
    this.lastError,
    this.nextAttemptAt,
    this.syncedAt,
  });

  final String id;
  final String shopName;
  final VisitOutcome outcome;
  final String note;
  final DateTime createdAt;

  /// File name (not full path) inside the app's photo folder. We store only
  /// the name because the iOS app container path changes between installs.
  final String? photoFile;

  final SyncStatus syncStatus;
  final int attempts;
  final String? lastError;
  final DateTime? nextAttemptAt;
  final DateTime? syncedAt;

  bool get isSynced => syncStatus == SyncStatus.synced;

  bool isDueAt(DateTime now) =>
      !isSynced && (nextAttemptAt == null || !nextAttemptAt!.isAfter(now));

  Visit markSyncing() => _with(syncStatus: SyncStatus.syncing);

  Visit markSynced(DateTime at) => Visit(
        id: id,
        shopName: shopName,
        outcome: outcome,
        note: note,
        createdAt: createdAt,
        photoFile: photoFile,
        syncStatus: SyncStatus.synced,
        attempts: attempts + 1,
        syncedAt: at,
      );

  Visit markFailed(String error, DateTime retryAt) => Visit(
        id: id,
        shopName: shopName,
        outcome: outcome,
        note: note,
        createdAt: createdAt,
        photoFile: photoFile,
        syncStatus: SyncStatus.failed,
        attempts: attempts + 1,
        lastError: error,
        nextAttemptAt: retryAt,
      );

  /// Used on startup for uploads that were cut off by the app being killed.
  Visit markInterrupted() => _with(syncStatus: SyncStatus.pending);

  Visit _with({required SyncStatus syncStatus}) => Visit(
        id: id,
        shopName: shopName,
        outcome: outcome,
        note: note,
        createdAt: createdAt,
        photoFile: photoFile,
        syncStatus: syncStatus,
        attempts: attempts,
        lastError: lastError,
        nextAttemptAt: nextAttemptAt,
        syncedAt: syncedAt,
      );

  /// Payload sent to the server.
  Map<String, Object?> toJson() => {
        'id': id,
        'shop_name': shopName,
        'outcome': outcome.name,
        'note': note,
        'created_at': createdAt.toUtc().toIso8601String(),
        'has_photo': photoFile != null,
      };

  Map<String, Object?> toRow() => {
        'id': id,
        'shop_name': shopName,
        'outcome': outcome.name,
        'note': note,
        'photo_file': photoFile,
        'created_at': _ms(createdAt),
        'sync_status': syncStatus.name,
        'attempts': attempts,
        'last_error': lastError,
        'next_attempt_at': _ms(nextAttemptAt),
        'synced_at': _ms(syncedAt),
      };

  factory Visit.fromRow(Map<String, Object?> row) => Visit(
        id: row['id']! as String,
        shopName: row['shop_name']! as String,
        outcome: VisitOutcome.values.byName(row['outcome']! as String),
        note: row['note']! as String,
        photoFile: row['photo_file'] as String?,
        createdAt: _time(row['created_at'])!,
        syncStatus: SyncStatus.values.byName(row['sync_status']! as String),
        attempts: row['attempts']! as int,
        lastError: row['last_error'] as String?,
        nextAttemptAt: _time(row['next_attempt_at']),
        syncedAt: _time(row['synced_at']),
      );

  static int? _ms(DateTime? t) => t?.toUtc().millisecondsSinceEpoch;

  static DateTime? _time(Object? value) => value == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(value as int, isUtc: true)
          .toLocal();
}
