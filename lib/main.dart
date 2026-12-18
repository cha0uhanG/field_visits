import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'data/photo_storage.dart';
import 'data/sqflite_visit_store.dart';
import 'data/visit_api.dart';
import 'state/visits_cubit.dart';
import 'sync/sync_engine.dart';
import 'sync/sync_scheduler.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final store = await SqfliteVisitStore.open();
  // If the app was killed mid-upload, those visits go back in the queue.
  await store.resetInterrupted();

  final photos = await PhotoStorage.create();

  // Real device connectivity. It only tells us there's a network interface,
  // not that the server is reachable — retries cover the gap.
  final connectivity = Connectivity();
  final deviceOnline = ValueNotifier<bool>(true);
  try {
    final initial = await connectivity.checkConnectivity();
    deviceOnline.value = !initial.contains(ConnectivityResult.none);
  } catch (_) {
    // Unknown: assume online and let the upload tell us otherwise.
  }
  connectivity.onConnectivityChanged.listen((results) {
    deviceOnline.value = !results.contains(ConnectivityResult.none);
  });

  final api = FakeVisitApi(isDeviceOnline: () => deviceOnline.value);
  final engine = SyncEngine(store: store, api: api);
  final scheduler = SyncScheduler(
    engine: engine,
    onlineSignals: [deviceOnline, api.serverReachable],
  )..start();

  final cubit = VisitsCubit(
    store: store,
    engine: engine,
    scheduler: scheduler,
    photos: photos,
  );

  runApp(FieldVisitsApp(
    cubit: cubit,
    photos: photos,
    api: api,
    deviceOnline: deviceOnline,
  ));
}
