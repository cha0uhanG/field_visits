import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'data/photo_storage.dart';
import 'data/visit_api.dart';
import 'state/visits_cubit.dart';
import 'ui/visits_screen.dart';

/// Wraps the real device connectivity so widgets can read it by type.
class DeviceOnline {
  const DeviceOnline(this.notifier);
  final ValueNotifier<bool> notifier;
}

class FieldVisitsApp extends StatelessWidget {
  const FieldVisitsApp({
    super.key,
    required this.cubit,
    required this.photos,
    required this.api,
    required this.deviceOnline,
  });

  final VisitsCubit cubit;
  final PhotoStorage photos;
  final FakeVisitApi api;
  final ValueNotifier<bool> deviceOnline;

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: photos),
        RepositoryProvider.value(value: api),
        RepositoryProvider.value(value: DeviceOnline(deviceOnline)),
      ],
      child: BlocProvider.value(
        value: cubit,
        child: MaterialApp(
          title: 'Field Visits',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            colorSchemeSeed: const Color(0xFF1E6B52),
            useMaterial3: true,
          ),
          home: const VisitsScreen(),
        ),
      ),
    );
  }
}
