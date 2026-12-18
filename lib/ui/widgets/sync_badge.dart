import 'package:flutter/material.dart';

import '../../data/visit.dart';
import '../format.dart';
import 'ticking.dart';

/// Small icon + label showing where one visit is in the sync journey.
class SyncBadge extends StatelessWidget {
  const SyncBadge({super.key, required this.visit});

  final Visit visit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (Widget icon, String label, Color color) = switch (visit.syncStatus) {
      SyncStatus.synced => (
          const Icon(Icons.cloud_done, size: 20),
          'Synced',
          const Color(0xFF2E7D32),
        ),
      SyncStatus.pending => (
          const Icon(Icons.schedule, size: 20),
          'Waiting',
          scheme.outline,
        ),
      SyncStatus.syncing => (
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          'Syncing',
          scheme.primary,
        ),
      SyncStatus.failed => (
          const Icon(Icons.sync_problem, size: 20),
          'Retry',
          const Color(0xFFE65100),
        ),
    };

    final labelWidget = visit.syncStatus == SyncStatus.failed &&
            visit.nextAttemptAt != null
        ? Ticking(
            builder: (_) => Text(
              'Retry ${untilLabel(visit.nextAttemptAt!, DateTime.now())}',
              style: TextStyle(fontSize: 11, color: color),
            ),
          )
        : Text(label, style: TextStyle(fontSize: 11, color: color));

    return Semantics(
      label: 'Sync status: $label',
      child: SizedBox(
        width: 72,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconTheme(data: IconThemeData(color: color), child: icon),
            const SizedBox(height: 2),
            labelWidget,
          ],
        ),
      ),
    );
  }
}
