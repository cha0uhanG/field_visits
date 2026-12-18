import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/photo_storage.dart';
import '../data/visit.dart';
import '../data/visit_api.dart';
import '../state/visits_cubit.dart';
import 'format.dart';
import 'log_visit_screen.dart';
import 'widgets/sync_badge.dart';
import 'widgets/sync_summary.dart';

class VisitsScreen extends StatelessWidget {
  const VisitsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("Today's visits"),
            Text(
              dayLabel(DateTime.now()),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        actions: const [_SimulateOfflineButton()],
      ),
      body: BlocBuilder<VisitsCubit, VisitsState>(
        builder: (context, state) {
          if (state.loading) {
            return const Center(child: CircularProgressIndicator());
          }
          return RefreshIndicator(
            onRefresh: () => context.read<VisitsCubit>().syncNow(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                SyncSummary(state: state),
                if (state.visits.isEmpty)
                  const _EmptyState()
                else
                  for (final visit in state.visits) VisitTile(visit: visit),
              ],
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const LogVisitScreen()),
        ),
        icon: const Icon(Icons.add_business),
        label: const Text('Log visit'),
      ),
    );
  }
}

/// Demo control: makes the fake server unreachable, like walking into a
/// dead zone. Real airplane mode works too.
class _SimulateOfflineButton extends StatelessWidget {
  const _SimulateOfflineButton();

  @override
  Widget build(BuildContext context) {
    final reachable = context.read<FakeVisitApi>().serverReachable;
    return ValueListenableBuilder<bool>(
      valueListenable: reachable,
      builder: (context, online, _) => IconButton(
        tooltip: online ? 'Simulate no signal' : 'Restore signal',
        icon: Icon(online ? Icons.signal_cellular_alt : Icons.signal_cellular_off),
        color: online ? null : const Color(0xFFE65100),
        onPressed: () {
          reachable.value = !online;
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(
              content: Text(online
                  ? 'Simulating no signal. Visits will queue on the phone.'
                  : 'Signal back. Syncing queued visits.'),
              duration: const Duration(seconds: 2),
            ));
        },
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 64, 32, 0),
      child: Column(
        children: [
          Icon(Icons.storefront,
              size: 56, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 12),
          Text('No visits yet today',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          const Text(
            'Tap "Log visit" after each shop. It saves even without signal.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

IconData _outcomeIcon(VisitOutcome o) => switch (o) {
      VisitOutcome.order => Icons.shopping_cart_checkout,
      VisitOutcome.followUp => Icons.event_repeat,
      VisitOutcome.noSale => Icons.remove_shopping_cart,
      VisitOutcome.closed => Icons.door_front_door,
    };

class VisitTile extends StatelessWidget {
  const VisitTile({super.key, required this.visit});

  final Visit visit;

  @override
  Widget build(BuildContext context) {
    final photos = context.read<PhotoStorage>();
    final photo = visit.photoFile;
    final leading = photo != null
        ? ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.file(
              photos.resolve(photo),
              width: 48,
              height: 48,
              fit: BoxFit.cover,
              cacheWidth: 144,
              errorBuilder: (_, __, ___) => _OutcomeAvatar(visit.outcome),
            ),
          )
        : _OutcomeAvatar(visit.outcome);

    return ListTile(
      leading: leading,
      title: Text(visit.shopName, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          '${visit.outcome.label} · ${hhmm(visit.createdAt)}',
          if (visit.note.isNotEmpty) visit.note,
        ].join('\n'),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      isThreeLine: visit.note.isNotEmpty,
      trailing: SyncBadge(visit: visit),
      onTap: () => _showDetails(context, visit),
    );
  }
}

class _OutcomeAvatar extends StatelessWidget {
  const _OutcomeAvatar(this.outcome);

  final VisitOutcome outcome;

  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: 24,
        child: Icon(_outcomeIcon(outcome)),
      );
}

void _showDetails(BuildContext context, Visit visit) {
  final photos = context.read<PhotoStorage>();
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final rows = <(String, String)>[
        ('Outcome', visit.outcome.label),
        ('Logged at', hhmmss(visit.createdAt)),
        if (visit.note.isNotEmpty) ('Note', visit.note),
        ('Sync status', visit.syncStatus.name),
        ('Upload attempts', '${visit.attempts}'),
        if (visit.lastError != null) ('Last error', visit.lastError!),
        if (visit.nextAttemptAt != null && !visit.isSynced)
          ('Next retry', hhmmss(visit.nextAttemptAt!)),
        if (visit.syncedAt != null) ('Synced at', hhmmss(visit.syncedAt!)),
        ('Visit ID', visit.id),
      ];
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(visit.shopName,
                  style: Theme.of(sheetContext).textTheme.titleLarge),
              const SizedBox(height: 12),
              if (visit.photoFile != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.file(
                    photos.resolve(visit.photoFile!),
                    height: 200,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) =>
                        const Text('Photo file is missing on this phone.'),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              for (final (label, value) in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 120,
                        child: Text(label,
                            style: const TextStyle(color: Colors.black54)),
                      ),
                      Expanded(child: SelectableText(value)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}
