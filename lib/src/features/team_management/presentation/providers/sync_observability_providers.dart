import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grid_app/src/core/local_db/database_helper.dart';
import 'package:grid_app/src/core/sync/sync_engine.dart';

final syncObservabilityDiagnosticsProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final engine = await ref.watch(syncEngineProvider.future);
  return await engine.getReplayOwnershipDiagnostics();
});

final syncTelemetryLogsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final dbHelper = DatabaseHelper.instance;
  final db = await dbHelper.database;
  final List<Map<String, dynamic>> logs = await db.query(
    'sync_replay_telemetry',
    orderBy: 'recorded_at DESC',
    limit: 200,
  );
  return logs;
});

final syncDeadLettersProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final dbHelper = DatabaseHelper.instance;
  final db = await dbHelper.database;
  final List<Map<String, dynamic>> items = await db.query(
    'sync_dead_letters',
    orderBy: 'failed_at DESC',
  );
  return items;
});

final syncQueueItemsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final dbHelper = DatabaseHelper.instance;
  final db = await dbHelper.database;
  final List<Map<String, dynamic>> items = await db.query(
    'sync_queue',
    orderBy: 'priority DESC, created_at ASC',
  );
  return items;
});
