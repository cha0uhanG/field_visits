# Field Visits

An offline-first Flutter app for field agents who visit shops all day. Log a visit with or without signal, see today's visits, and see at a glance which ones have reached the server.

## Run it

```bash
./tool/setup.sh        # generates android/ and ios/, adds iOS camera permissions, pub get
flutter run
flutter test
```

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

**When sync runs** (`SyncScheduler`):
- right after a visit is saved
- when connectivity comes back, or the simulated signal is restored (ignores backoff)
- when the app returns to the foreground (ignores backoff)
- on a timer for the next scheduled retry
- on pull-to-refresh or *Sync now* (ignores backoff)

**Edge cases handled**
- *Network drops mid-batch*: the engine stops at the first network error rather than trying every remaining visit against a dead connection. Routine retries then wait out the backoff, while a "network is back" event goes straight through.
- *App killed mid-upload*: rows stuck in `syncing` are reset to `pending` on startup.
- *Concurrent triggers*: only one sync pass runs at a time. A trigger that arrives during a pass queues one follow-up pass, so a visit saved mid-sync isn't left behind and nothing uploads twice in parallel.
- *Visits from earlier days still unsynced*: still synced, and counted in the banner even though the list shows today only.
- *Photos*: image_picker's file sits in a cache folder the OS can clear, so it's copied into the app's documents folder first. Only the file name is stored, because the iOS container path changes between installs.

## Project layout

```
lib/
  data/    visit.dart, visit_store.dart, sqflite_visit_store.dart,
           visit_api.dart (interface + FakeVisitApi), photo_storage.dart
  sync/    sync_engine.dart, retry_policy.dart, sync_scheduler.dart
  state/   visits_cubit.dart
  ui/      visits_screen.dart, log_visit_screen.dart, widgets/
test/
  sync_engine_test.dart    sync + retry logic, fake clock, scripted API
  retry_policy_test.dart   backoff growth, cap, jitter bounds
  sqflite_store_test.dart  real SQLite via FFI; close/reopen = app restart
```

`SyncEngine` has no timers, widgets or platform code. It takes a store, an API and a clock, which is why it can be tested deterministically. `SyncScheduler` holds the platform-dependent parts: timers, connectivity and app lifecycle.

## Tests

`flutter test` covers:
- pending → syncing → synced on success
- failure marks `failed`, keeps the visit, and retries only after the backoff
- backoff grows 5s → 10s → 20s
- network loss stops the batch, and untried visits stay `pending`
- offline gate: routine passes wait, a forced pass goes immediately
- oldest-first upload order
- concurrent `sync()` calls don't double-upload
- a visit saved during a sync gets picked up
- interrupted uploads re-queue on startup
- a lost server reply doesn't create a duplicate
- a full dead-zone scenario: 5 visits offline, all arrive after reconnecting
- SQLite persistence across close/reopen, plus the day, unsynced and reset queries

The SQLite tests use `sqflite_common_ffi` and need the host's SQLite library. macOS ships it; on Linux, install `libsqlite3-dev`.

## Swapping in a real backend

Implement `VisitApi.upload(Visit)` with Dio, for example a `PUT /visits/{id}` that is idempotent on ID, and map errors as follows:
- timeouts and socket errors → `NetworkUnavailable`
- 5xx → `ServerError`

Upload the photo as multipart, or with a separate idempotent call, using `PhotoStorage.resolve(visit.photoFile)`. Then change one line in `main.dart`.

## What I'd add next

- Background sync with `workmanager`, so visits upload even if the agent never reopens the app
- A "needs attention" state for permanent 4xx rejections, so they stop retrying and the agent can fix them
- Photo compression and a separate photo queue, so a big image doesn't block text-only visits on a weak connection

## Screen recording

_Add the link here after recording, e.g. `![demo](docs/demo.gif)`._
