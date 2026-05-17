import 'dart:async';
import 'dart:collection';
import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import 'package:grid_app/src/core/error/result.dart';
import 'package:grid_app/src/core/local_db/database_helper.dart';
import 'package:grid_app/src/core/observability/app_logger.dart';
import 'package:grid_app/src/core/sync/concurrency/entity_concurrency_guard.dart';
import 'package:grid_app/src/core/sync/observability/field_validation_instrumentation.dart';
import 'package:grid_app/src/core/sync/orchestration/conflict_resolution_engine.dart';
import 'package:grid_app/src/core/sync/orchestration/sync_engine_outbox.dart';
import 'package:grid_app/src/core/sync/orchestration/version_vector_guard.dart';
import 'package:grid_app/src/core/sync/sync_engine.dart';
import 'package:grid_app/src/features/kanban/data/datasources/task_local_data_source.dart';
import 'package:grid_app/src/features/kanban/data/datasources/task_remote_data_source.dart';
import 'package:grid_app/src/features/kanban/domain/models/kanban_models.dart';
import 'package:grid_app/src/features/kanban/presentation/providers/kanban_providers.dart';

final supabaseRealtimeReconcilerProvider = Provider<SupabaseRealtimeReconciler>((ref) {
  final reconciler = SupabaseRealtimeReconciler(
    supabaseClient: Supabase.instance.client,
    dbHelper: DatabaseHelper.instance,
    concurrencyGuard: ref.watch(entityConcurrencyGuardProvider),
    outboxEngine: ref.watch(syncEngineOutboxProvider),
    localDataSource: ref.watch(taskLocalDataSourceProvider),
    remoteDataSource: ref.watch(taskRemoteDataSourceProvider),
    conflictEngine: ref.watch(conflictResolutionEngineProvider),
    versionGuard: ref.watch(versionVectorGuardProvider),
    logger: ref.watch(appLoggerProvider),
    fieldInstrumentation: ref.watch(fieldValidationInstrumentationProvider),
    ref: ref,
  );

  ref.onDispose(() {
    reconciler.dispose();
  });

  return reconciler;
});

class SupabaseRealtimeReconciler {
  final SupabaseClient _supabaseClient;
  final DatabaseHelper _dbHelper;
  final EntityConcurrencyGuard _concurrencyGuard;
  final TaskLocalDataSource _localDataSource;
  final TaskRemoteDataSource _remoteDataSource;
  final ConflictResolutionEngine _conflictEngine;
  final VersionVectorGuard _versionGuard;
  final AppLogger _logger;
  final FieldValidationInstrumentationService? fieldInstrumentation;
  final Ref _ref;

  RealtimeChannel? _channel; 

  // Ordering Guarantees Buffer (Focus Area 6)
  final Map<String, List<PostgresChangePayload>> _pendingRealtimeBuffer = {};
  Timer? _bufferFlushTimer;

  // Duplicate Event Suppression Cache (Focus Area 7)
  final LinkedHashSet<String> _processedEventIds = LinkedHashSet<String>();
  static const int _maxDeduplicationCacheSize = 1000;

  bool _isReconnecting = false;
  bool _isDisposed = false;

  int _consecutiveReconnectFailures = 0;
  DateTime _lastReconnectAttempt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime? _lastDisconnectTime;

  SupabaseRealtimeReconciler({
    required SupabaseClient supabaseClient,
    required DatabaseHelper dbHelper,
    required EntityConcurrencyGuard concurrencyGuard,
    required SyncEngineOutbox outboxEngine,
    required TaskLocalDataSource localDataSource,
    required TaskRemoteDataSource remoteDataSource,
    required ConflictResolutionEngine conflictEngine,
    required VersionVectorGuard versionGuard,
    required AppLogger logger,
    this.fieldInstrumentation,
    required Ref ref,
  })  : _supabaseClient = supabaseClient,
        _dbHelper = dbHelper,
        _concurrencyGuard = concurrencyGuard,
        _localDataSource = localDataSource,
        _remoteDataSource = remoteDataSource,
        _conflictEngine = conflictEngine,
        _versionGuard = versionGuard,
        _logger = logger,
        _ref = ref;

  // ─── 1. Websocket Reconciliation ─────────────────────────────────────────

  void start() {
    if (_isDisposed) return;
    _logger.info('SupabaseRealtimeReconciler: Starting realtime subscription pipeline.');

    try {
      _channel = _supabaseClient.channel('public:kanban_realtime');
      _channel!
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'tasks',
            callback: _onPostgresChangeCallback,
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'board_columns',
            callback: _onPostgresChangeCallback,
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'projects',
            callback: _onPostgresChangeCallback,
          )
          .subscribe(_onSubscribeStatusChanged);

      _bufferFlushTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
        _flushPendingBuffer();
      });
    } catch (e, st) {
      _logger.error('SupabaseRealtimeReconciler: Failed to initialize realtime channel', error: e, stackTrace: st);
    }
  }

  Future<void> _onPostgresChangeCallback(PostgresChangePayload payload) async {
    if (_isDisposed) return;

    final table = payload.table;
    final eventType = payload.eventType;
    final newRecord = payload.newRecord;
    final oldRecord = payload.oldRecord;

    final entityId = (newRecord['id'] ?? oldRecord['id'])?.toString();
    if (entityId == null || entityId.isEmpty) {
      _logger.warn('SupabaseRealtimeReconciler: Received realtime event with null entityId. Discarding.');
      return;
    }

    // ─── 7. Duplicate Event Suppression ──────────────────────────────────────
    final timestamp = newRecord['updated_at'] ?? newRecord['created_at'] ?? DateTime.now().millisecondsSinceEpoch;
    final dedupKey = '${table}_${entityId}_${eventType.name}_$timestamp';

    if (_processedEventIds.contains(dedupKey)) {
      _logger.info('SupabaseRealtimeReconciler: [Duplicate Suppression] Event $dedupKey already processed. Skipping.');
      return;
    }

    _processedEventIds.add(dedupKey);
    if (_processedEventIds.length > _maxDeduplicationCacheSize) {
      _processedEventIds.remove(_processedEventIds.first);
    }

    // ─── 5. Realtime Queue Pressure Monitoring & Overflow Telemetry ──────────
    int totalBuffered = _pendingRealtimeBuffer.values.fold(0, (sum, list) => sum + list.length);
    if (totalBuffered >= 50) {
      _logger.warn('SupabaseRealtimeReconciler: [Realtime Pressure] Buffer overflow detected ($totalBuffered items). Logging REALTIME_OVERFLOW telemetry.');
      fieldInstrumentation?.recordRuntimeStress('REALTIME_OVERFLOW', 'Buffer overflow: $totalBuffered items');
      await _logTelemetry('REALTIME_OVERFLOW', 'Realtime buffer exceeded threshold ($totalBuffered items). Shedding oldest events.');
      
      // Keep buffer bounded by removing oldest entry from the largest entity queue
      String? largestEntity;
      int maxLen = -1;
      for (final entry in _pendingRealtimeBuffer.entries) {
        if (entry.value.length > maxLen) {
          maxLen = entry.value.length;
          largestEntity = entry.key;
        }
      }
      if (largestEntity != null && _pendingRealtimeBuffer[largestEntity]!.isNotEmpty) {
        _pendingRealtimeBuffer[largestEntity]!.removeAt(0);
      }
    }

    // ─── 6. Replay/Realtime Ordering Guarantees (Lock Check) ─────────────────
    final isLocked = await _concurrencyGuard.isLocked(entityId);
    if (isLocked) {
      _logger.info('SupabaseRealtimeReconciler: [Ordering Guarantees] Entity $entityId is currently locked by active mutation. Buffering realtime event.');
      _pendingRealtimeBuffer.putIfAbsent(entityId, () => []).add(payload);
      return;
    }

    await _processRealtimePayload(payload, entityId);
  }

  Future<void> _processRealtimePayload(PostgresChangePayload payload, String entityId) async {
    final table = payload.table;
    final eventType = payload.eventType;
    final newRecord = payload.newRecord;

    final db = await _dbHelper.database;

    // ─── 3. Optimistic Update Reconciliation ─────────────────────────────────
    final outboxCountMap = await db.rawQuery(
      "SELECT COUNT(*) as count FROM sync_queue WHERE entity_id = ? AND status IN ('PENDING', 'IN_FLIGHT')",
      [entityId],
    );
    final outboxCount = (outboxCountMap.first['count'] as int?) ?? 0;

    if (outboxCount > 0) {
      _logger.info('SupabaseRealtimeReconciler: [Optimistic Reconciliation] Entity $entityId has active outbox mutations. Suppressing realtime echo to prevent UI overwrite.');
      return;
    }

    final localResults = await db.query(table, where: 'id = ?', whereArgs: [entityId]);
    final Map<String, dynamic>? localRecord = localResults.isNotEmpty ? localResults.first : null;

    if (localRecord != null && eventType != PostgresChangeEvent.delete) {
      bool isExactMatch = true;
      for (final key in newRecord.keys) {
        if (key != 'updated_at' && key != 'created_at' && key != 'version' && key != 'hlc_timestamp') {
          if (localRecord[key] != newRecord[key]) {
            isExactMatch = false;
            break;
          }
        }
      }

      if (isExactMatch) {
        _logger.info('SupabaseRealtimeReconciler: [Optimistic Reconciliation] Incoming realtime event matches local SQLite state exactly. Suppressing redundant update.');
        return;
      }
    }

    // ─── 5. Stale Realtime Event Prevention ──────────────────────────────────
    if (localRecord != null && eventType != PostgresChangeEvent.delete) {
      final localVersion = (localRecord['version'] as int?) ?? 1;
      final localHlc = (localRecord['hlc_timestamp'] as String?) ?? _versionGuard.getLocalClock().time;

      final incomingVersion = (newRecord['version'] as int?) ?? 1;
      final incomingHlc = (newRecord['hlc_timestamp'] as String?) ?? _versionGuard.getLocalClock().time;

      final localEntityWrapper = MergedEntityWrapper(
        id: entityId,
        version: localVersion,
        hlcTimestamp: localHlc,
        data: localRecord,
      );

      final incomingEntityWrapper = MergedEntityWrapper(
        id: entityId,
        version: incomingVersion,
        hlcTimestamp: incomingHlc,
        data: newRecord,
      );

      if (_versionGuard.isMutationObsolete(incomingEntityWrapper, localEntityWrapper)) {
        _logger.warn('SupabaseRealtimeReconciler: [Stale Prevention] Incoming realtime event for $entityId is obsolete compared to local HLC/version. Dropping event.');
        return;
      }
    }

    // ─── 2. Realtime vs Replay Conflict Handling ─────────────────────────────
    if (eventType == PostgresChangeEvent.delete) {
      _logger.info('SupabaseRealtimeReconciler: Applying remote delete for $table:$entityId');
      await db.delete(table, where: 'id = ?', whereArgs: [entityId]);
      _ref.invalidate(kanbanBoardProvider);
      return;
    }

    if (localRecord == null) {
      _logger.info('SupabaseRealtimeReconciler: Applying remote insert for $table:$entityId');
      final sanitized = _sanitizeRecord(table, newRecord);
      await db.insert(table, sanitized, conflictAlgorithm: ConflictAlgorithm.replace);
      _ref.invalidate(kanbanBoardProvider);
      return;
    }

    final localVersion = (localRecord['version'] as int?) ?? 1;
    final localHlc = (localRecord['hlc_timestamp'] as String?) ?? _versionGuard.getLocalClock().time;

    final incomingVersion = (newRecord['version'] as int?) ?? 1;
    final incomingHlc = (newRecord['hlc_timestamp'] as String?) ?? _versionGuard.getLocalClock().time;

    final baseEntityWrapper = MergedEntityWrapper(
      id: entityId,
      version: min(localVersion, incomingVersion),
      hlcTimestamp: localHlc,
      data: localRecord,
    );

    final localEntityWrapper = MergedEntityWrapper(
      id: entityId,
      version: localVersion,
      hlcTimestamp: localHlc,
      data: localRecord,
    );

    final remoteEntityWrapper = MergedEntityWrapper(
      id: entityId,
      version: incomingVersion,
      hlcTimestamp: incomingHlc,
      data: newRecord,
    );

    final resolvedEntity = _conflictEngine.resolveConflict(
      baseEntity: baseEntityWrapper,
      localEntity: localEntityWrapper,
      remoteEntity: remoteEntityWrapper,
      strategy: ConflictStrategy.lastWriteWins,
    );

    final resolvedData = resolvedEntity.toJson();
    final sanitizedData = _sanitizeRecord(table, resolvedData);

    _logger.info('SupabaseRealtimeReconciler: [Conflict Resolution] Merged state for $table:$entityId successfully. Updating SQLite.');
    await db.update(table, sanitizedData, where: 'id = ?', whereArgs: [entityId]);
    _ref.invalidate(kanbanBoardProvider);
  }

  Map<String, dynamic> _sanitizeRecord(String table, Map<String, dynamic> map) {
    try {
      if (table == 'tasks') {
        return Task.fromMap(map).toMap();
      } else if (table == 'board_columns') {
        return BoardColumn.fromMap(map).toMap();
      } else if (table == 'projects') {
        return Project.fromMap(map).toMap();
      }
    } catch (e, st) {
      _logger.warn('SupabaseRealtimeReconciler: Failed to sanitize record for $table. Using raw map.', error: e, stackTrace: st);
    }
    return map;
  }

  Future<void> _flushPendingBuffer() async {
    if (_isDisposed || _pendingRealtimeBuffer.isEmpty) return;

    final keys = _pendingRealtimeBuffer.keys.toList();
    for (final entityId in keys) {
      final isLocked = await _concurrencyGuard.isLocked(entityId);
      if (!isLocked) {
        final payloads = _pendingRealtimeBuffer.remove(entityId);
        if (payloads != null && payloads.isNotEmpty) {
          _logger.info('SupabaseRealtimeReconciler: [Ordering Guarantees] Lock released for $entityId. Processing ${payloads.length} buffered realtime events.');
          for (final payload in payloads) {
            await _processRealtimePayload(payload, entityId);
          }
        }
      }
    }
  }

  void _onSubscribeStatusChanged(RealtimeSubscribeStatus status, [Object? error]) {
    _logger.info('SupabaseRealtimeReconciler: Realtime subscription status changed to: ${status.name}');

    if (status == RealtimeSubscribeStatus.subscribed) {
      _logger.info('SupabaseRealtimeReconciler: Successfully subscribed to realtime channel. Initiating reconnect reconciliation and replay.');
      if (_lastDisconnectTime != null) {
        final offlineDuration = DateTime.now().difference(_lastDisconnectTime!);
        fieldInstrumentation?.recordRealtimeReconnect(offlineDuration, _consecutiveReconnectFailures + 1);
        _lastDisconnectTime = null;
      }
      handleReconnect();
    } else if (status == RealtimeSubscribeStatus.closed || status == RealtimeSubscribeStatus.channelError || status == RealtimeSubscribeStatus.timedOut) {
      _lastDisconnectTime ??= DateTime.now();
      fieldInstrumentation?.recordWebsocketSuspension(const Duration(seconds: 0), status.name);
      _logger.warn('SupabaseRealtimeReconciler: Realtime subscription disconnected or errored (${status.name}). Will reconcile upon reconnect.', error: error);
    }
  }

  // ─── Telemetry Helper ────────────────────────────────────────────────────

  Future<void> _logTelemetry(String eventType, String details) async {
    try {
      final db = await _dbHelper.database;
      await db.insert('sync_replay_telemetry', {
        'id': const Uuid().v4(),
        'event_type': eventType,
        'details': details,
        'recorded_at': DateTime.now().millisecondsSinceEpoch,
      });
    } catch (e, st) {
      _logger.error('SupabaseRealtimeReconciler: Failed to log telemetry', error: e, stackTrace: st);
    }
  }

  // ─── 4. Reconnect Synchronization Correctness & 8. Reconnect Replay ──────

  Future<void> handleReconnect() async {
    if (_isDisposed || _isReconnecting) return;

    final now = DateTime.now();
    if (now.difference(_lastReconnectAttempt) < const Duration(seconds: 3)) {
      _logger.warn('SupabaseRealtimeReconciler: [Reconnect Storm Prevention] Reconnect attempt throttled. Debouncing.');
      return;
    }
    _lastReconnectAttempt = now;
    _isReconnecting = true;

    // Apply jittered backoff if there have been consecutive failures
    if (_consecutiveReconnectFailures > 0) {
      final baseBackoff = 1000;
      final maxBackoff = 30000;
      final calculatedBackoff = min(maxBackoff, baseBackoff * pow(2, _consecutiveReconnectFailures));
      final jitteredSleep = Random().nextInt(calculatedBackoff.toInt() + 1);
      _logger.info('SupabaseRealtimeReconciler: [Jittered Backoff] Reconnecting after ${jitteredSleep}ms backoff (failures: $_consecutiveReconnectFailures).');
      await Future.delayed(Duration(milliseconds: jitteredSleep));
      if (_isDisposed) {
        _isReconnecting = false;
        return;
      }
    }

    _logger.info('SupabaseRealtimeReconciler: [Reconnect Synchronization] Starting full state reconciliation.');

    try {
      final db = await _dbHelper.database;

      final remoteColumnsResult = await _remoteDataSource.fetchColumns('proj_default');
      if (remoteColumnsResult is Success<List<BoardColumn>>) {
        final remoteCols = remoteColumnsResult.data;
        for (final remoteCol in remoteCols) {
          final localResults = await db.query('board_columns', where: 'id = ?', whereArgs: [remoteCol.id]);
          if (localResults.isEmpty) {
            await _localDataSource.upsertColumns([remoteCol]);
          } else {
            final localColMap = localResults.first;
            final baseWrapper = MergedEntityWrapper(id: remoteCol.id, version: 1, hlcTimestamp: _versionGuard.getLocalClock().time, data: localColMap);
            final localWrapper = MergedEntityWrapper(id: remoteCol.id, version: 1, hlcTimestamp: _versionGuard.getLocalClock().time, data: localColMap);
            final remoteWrapper = MergedEntityWrapper(id: remoteCol.id, version: 1, hlcTimestamp: _versionGuard.getLocalClock().time, data: remoteCol.toMap());

            final resolved = _conflictEngine.resolveConflict(
              baseEntity: baseWrapper,
              localEntity: localWrapper,
              remoteEntity: remoteWrapper,
              strategy: ConflictStrategy.lastWriteWins,
            );
            final sanitized = _sanitizeRecord('board_columns', resolved.toJson());
            await db.update('board_columns', sanitized, where: 'id = ?', whereArgs: [remoteCol.id]);
          }
        }
      } else {
        throw Exception('Failed to fetch remote columns during reconnect reconciliation.');
      }

      final localCols = await _localDataSource.getColumns('proj_default');
      final colIds = localCols.map((e) => e.id).toList();

      if (colIds.isNotEmpty) {
        final remoteTasksResult = await _remoteDataSource.fetchTasksForColumns(colIds);
        if (remoteTasksResult is Success<List<Task>>) {
          final remoteTasks = remoteTasksResult.data;
          for (final remoteTask in remoteTasks) {
            final localResults = await db.query('tasks', where: 'id = ?', whereArgs: [remoteTask.id]);
            if (localResults.isEmpty) {
              await _localDataSource.upsertTask(remoteTask);
            } else {
              final localTaskMap = localResults.first;
              final baseWrapper = MergedEntityWrapper(id: remoteTask.id, version: 1, hlcTimestamp: _versionGuard.getLocalClock().time, data: localTaskMap);
              final localWrapper = MergedEntityWrapper(id: remoteTask.id, version: 1, hlcTimestamp: _versionGuard.getLocalClock().time, data: localTaskMap);
              final remoteWrapper = MergedEntityWrapper(id: remoteTask.id, version: 1, hlcTimestamp: _versionGuard.getLocalClock().time, data: remoteTask.toMap());

              final resolved = _conflictEngine.resolveConflict(
                baseEntity: baseWrapper,
                localEntity: localWrapper,
                remoteEntity: remoteWrapper,
                strategy: ConflictStrategy.lastWriteWins,
              );
              final sanitized = _sanitizeRecord('tasks', resolved.toJson());
              await db.update('tasks', sanitized, where: 'id = ?', whereArgs: [remoteTask.id]);
            }
          }
        } else {
          throw Exception('Failed to fetch remote tasks during reconnect reconciliation.');
        }
      }

      _ref.invalidate(kanbanBoardProvider);
      _logger.info('SupabaseRealtimeReconciler: [Reconnect Synchronization] Remote state successfully reconciled with local SQLite.');

      // ─── 8. Reconnect Replay ─────────────────────────────────────────────────
      _logger.info('SupabaseRealtimeReconciler: [Reconnect Replay] Flushing pending background outbox queue.');
      final syncEngine = await _ref.read(syncEngineProvider.future);
      await syncEngine.processQueue();
      _consecutiveReconnectFailures = 0;
      _logger.info('SupabaseRealtimeReconciler: [Reconnect Replay] Outbox queue flush completed successfully.');

    } catch (e, st) {
      _consecutiveReconnectFailures++;
      _logger.error('SupabaseRealtimeReconciler: [Reconnect Synchronization] Failed during reconnect reconciliation (failures: $_consecutiveReconnectFailures)', error: e, stackTrace: st);
    } finally {
      _isReconnecting = false;
    }
  }

  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _logger.info('SupabaseRealtimeReconciler: Disposing realtime reconciliation service.');
    _bufferFlushTimer?.cancel();
    if (_channel != null) {
      _supabaseClient.removeChannel(_channel!);
    }
    _pendingRealtimeBuffer.clear();
    _processedEventIds.clear();
  }
}
