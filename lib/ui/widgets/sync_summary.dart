import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../app.dart';
import '../../data/visit_api.dart';
import '../../state/visits_cubit.dart';
import '../format.dart';
import 'ticking.dart';

/// Banner at the top of today's list: are we connected, and is everything
/// safely on the server yet?
class SyncSummary extends StatelessWidget {
  const SyncSummary({super.key, required this.state});

  final VisitsState state;

  @override
  Widget build(BuildContext context) {
    final api = context.read<FakeVisitApi>();
    final device = context.read<DeviceOnline>().notifier;

    return ListenableBuilder(
      listenable: Listenable.merge([api.serverReachable, device]),
      builder: (context, _) {
        final online = api.serverReachable.value && device.value;
        final waiting = state.waitingCount;
        final allSynced = waiting == 0;

        final Color bg;
        final IconData icon;
        final String title;
        if (!online) {
          bg = const Color(0xFFFFF3E0);
          icon = Icons.cloud_off;
          title = 'Offline: visits are saved on this phone';
        } else if (allSynced) {
          bg = const Color(0xFFE8F5E9);
          icon = Icons.cloud_done;
          title = 'All visits synced';
        } else {
          bg = const Color(0xFFE3F2FD);
          icon = Icons.cloud_upload;
          title = state.syncing ? 'Syncing…' : 'Waiting to sync';
        }

        return Card(
          color: bg,
          margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, color: Colors.black87),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: Colors.black87)),
                          const SizedBox(height: 2),
                          _Details(state: state),
                        ],
                      ),
                    ),
                    if (!allSynced)
                      TextButton(
                        onPressed: state.syncing
                            ? null
                            : () => context.read<VisitsCubit>().syncNow(),
                        child: const Text('Sync now'),
                      ),
                  ],
                ),
                if (state.syncing) ...[
                  const SizedBox(height: 8),
                  const LinearProgressIndicator(),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({required this.state});

  final VisitsState state;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 13, color: Colors.black54);
    final parts = <String>[
      '${state.syncedCount} of ${state.visits.length} synced today',
      if (state.earlierUnsynced > 0)
        '${state.earlierUnsynced} from earlier days waiting',
    ];
    final next = state.nextRetryAt;
    if (next == null || state.syncing) {
      return Text(parts.join(' · '), style: style);
    }
    return Ticking(
      builder: (_) => Text(
        [...parts, 'next retry ${untilLabel(next, DateTime.now())}']
            .join(' · '),
        style: style,
      ),
    );
  }
}
