# Field Visits

An offline-first Flutter app for field agents who visit shops all day. Log a visit with or without signal, see today's visits, and see at a glance which ones have reached the server.



Flutter 3.24+ (Dart 3.5+). No backend needed: sync goes to an in-app fake server.

## Try the offline behaviour

1. Tap the **signal icon** in the app bar to simulate no signal (or turn on airplane mode).
2. Log a few visits. They appear straight away with a **Waiting**/**Retry in Xs** badge, and the banner says *Offline: visits are saved on this phone*.
3. Kill the app and reopen it. The visits are still there.
4. Restore signal. Everything syncs without you doing anything, and each badge turns to **Synced**.

The fake server also fails about 20% of uploads with a 503, and 5% of the time it keeps the visit but the reply is lost. So you'll see retries happen even with "signal".

Tap any visit to see its sync history: attempts, last error, next retry time and ID.

## Screens

- **Today's visits**: a sync banner (synced count, waiting count, countdown to the next retry, *Sync now*), then the list with a per-visit sync badge. Pull to refresh forces a sync.
- **Log a visit**: shop name, outcome (Order placed / Follow-up / No sale / Shop closed), note, and an optional shop-front photo.

## How it works

```
UI (Cubit)  ──save──▶  SQLite (source of truth)  ◀──read/update──  SyncEngine ──▶ VisitApi
                                 ▲                                      ▲
                                 └──────── changes stream ──────        │
                                                          SyncScheduler (when to sync)
```

**The phone's database is the source of truth.** Logging a visit is a local write and nothing else. The save button never waits on the network. Sync is a background process that copies unsynced rows to the server.

**Each visit carries its own sync state** (`pending → syncing → synced`, or `failed` with `attempts`, `lastError` and `nextAttemptAt`). That state lives in the same row as the visit, so it survives restarts.

**Idempotent uploads.** The visit ID is a UUID generated on the phone. If the server stores a visit but the reply is lost, the retry sends the same ID and the server ignores the duplicate. There's a test for this.

**Retry policy.** Exponential backoff (5s, 10s, 20s … capped at 5 min) with ±20% jitter. There's no "give up" limit, because a visit must never be dropped.

**When sync runs** :
- right after a visit is saved
- when connectivity comes back, or the simulated signal is restored (ignores backoff)
- when the app returns to the foreground (ignores backoff)
- on a timer for the next scheduled retry
- on pull-to-refresh or *Sync now* (ignores backoff)
