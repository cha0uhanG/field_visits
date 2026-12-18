import 'dart:async';

import 'package:field_visits/data/visit.dart';
import 'package:field_visits/data/visit_api.dart';

/// An API whose responses are scripted per call.
///
/// Each entry in [script] is consumed by one upload: `null` means success,
/// an exception is thrown. When the script runs out, uploads succeed.
class ScriptedApi implements VisitApi {
  ScriptedApi([List<Object?>? script]) : script = script ?? [];

  final List<Object?> script;
  final List<String> calls = [];

  /// If set, uploads wait on this before answering, to test concurrency.
  Completer<void>? gate;

  @override
  Future<void> upload(Visit visit) async {
    calls.add(visit.id);
    final g = gate;
    if (g != null) await g.future;
    if (script.isEmpty) return;
    final next = script.removeAt(0);
    if (next != null) throw next;
  }
}
