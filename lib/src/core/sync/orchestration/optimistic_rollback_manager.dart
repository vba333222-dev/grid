import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import '../../local_db/database_helper.dart';
import '../concurrency/entity_concurrency_guard.dart';
import 'entity_factory_registry.dart';

final optimisticRollbackManagerProvider = Provider<OptimisticRollbackManager>((ref) {
  final manager = OptimisticRollbackManagerImpl(
    factoryRegistry: ref.watch(entityFactoryRegistryProvider),
    concurrencyGuard: ref.watch(entityConcurrencyGuardProvider),
  );
  ref.onDispose(() {
    manager.dispose();
  });
  return manager;
});

class EntitySnapshotRecord {
  final String mutationId;
  final String entityId;
  final String entityType;
  final Object snapshotState;
  final Function(Object) rollbackCallback;
  final DateTime capturedAt;

  EntitySnapshotRecord({
    required this.mutationId,
    required this.entityId,
    required this.entityType,
    required this.snapshotState,
    required this.rollbackCallback,
    required this.capturedAt,
  });
}

abstract class OptimisticRollbackManager {
  Future<void> registerSnapshot({
    required String entityId,
    required String entityType,
    required String mutationId,
    required Object snapshotState,
    required Function(Object) rollbackCallback,
    String? workerId,
  });
  Future<void> commitSnapshot({required String entityId, required String mutationId, String? workerId});
  Future<void> discardSnapshot({required String entityId, required String mutationId, String? workerId});
  Future<void> executeRollback({required String entityId, required String failedMutationId, String? workerId});
  bool hasActiveSnapshot(String entityId);
  Future<void> evictStaleSnapshots(Duration retentionPeriod);
  void dispose();
}

class OptimisticRollbackManagerImpl implements OptimisticRollbackManager {
  final EntityFactoryRegistry _factoryRegistry;
  final EntityConcurrencyGuard _concurrencyGuard;
  final Map<String, List<EntitySnapshotRecord>> _snapshotStacks = {};
  Timer? _cleanupTimer;

  OptimisticRollbackManagerImpl({
    required EntityFactoryRegistry factoryRegistry,
    required EntityConcurrencyGuard concurrencyGuard,
  })  : _factoryRegistry = factoryRegistry,
        _concurrencyGuard = concurrencyGuard {
    _cleanupTimer = Timer.periodic(const Duration(minutes: 15), (_) {
      evictStaleSnapshots(const Duration(hours: 24));
    });
  }

  @override
  Future<void> registerSnapshot({
    required String entityId,
    required String entityType,
    required String mutationId,
    required Object snapshotState,
    required Function(Object) rollbackCallback,
    String? workerId,
  }) async {
    final wid = workerId ?? 'default_worker';
    final isLocked = await _concurrencyGuard.isLockedBy(entityId, mutationId, wid);
    if (!isLocked) {
      debugPrint('OptimisticRollbackManager: Register snapshot aborted for entity $entityId. Lock not held by $mutationId:$wid.');
      throw StateError('Cannot register snapshot: lock not held by $mutationId:$wid');
    }

    if (_snapshotStacks.length >= 1000 && !_snapshotStacks.containsKey(entityId)) {
      String? oldestKey;
      DateTime? oldestTime;
      for (final entry in _snapshotStacks.entries) {
        if (entry.value.isNotEmpty) {
          final time = entry.value.first.capturedAt;
          if (oldestTime == null || time.isBefore(oldestTime)) {
            oldestTime = time;
            oldestKey = entry.key;
          }
        }
      }
      if (oldestKey != null) {
        _snapshotStacks.remove(oldestKey);
      }
    }

    _snapshotStacks.putIfAbsent(entityId, () => []);
    _snapshotStacks[entityId]!.add(
      EntitySnapshotRecord(
        mutationId: mutationId,
        entityId: entityId,
        entityType: entityType,
        snapshotState: snapshotState,
        rollbackCallback: rollbackCallback,
        capturedAt: DateTime.now().toUtc(),
      ),
    );

    // Persist to SQLite
    final db = await DatabaseHelper.instance.database;
    String payloadString;
    Object? rawState = snapshotState;
    if (rawState is SnapshotWrapper) {
      rawState = rawState.state;
    }

    if (rawState is String) {
      payloadString = rawState;
    } else if (rawState is Map) {
      payloadString = jsonEncode(rawState);
    } else if (rawState != null) {
      try {
        payloadString = jsonEncode((rawState as dynamic).toJson());
      } catch (_) {
        payloadString = jsonEncode(rawState.toString());
      }
    } else {
      payloadString = '{}';
    }

    await db.insert(
      'sync_rollback_snapshots',
      {
        'mutation_id': mutationId,
        'entity_id': entityId,
        'entity_type': entityType,
        'snapshot_payload': payloadString,
        'captured_at': DateTime.now().toUtc().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> commitSnapshot({required String entityId, required String mutationId, String? workerId}) async {
    final wid = workerId ?? 'default_worker';
    final isLocked = await _concurrencyGuard.isLockedBy(entityId, mutationId, wid);
    if (!isLocked) {
      debugPrint('OptimisticRollbackManager: Commit aborted for entity $entityId. Lock no longer held by $mutationId:$wid.');
      return;
    }

    final stack = _snapshotStacks[entityId];
    if (stack != null && stack.isNotEmpty) {
      stack.removeWhere((record) => record.mutationId == mutationId);
      if (stack.isEmpty) {
        _snapshotStacks.remove(entityId);
      }
    }

    final db = await DatabaseHelper.instance.database;
    await db.delete(
      'sync_rollback_snapshots',
      where: 'mutation_id = ?',
      whereArgs: [mutationId],
    );
  }

  @override
  Future<void> discardSnapshot({required String entityId, required String mutationId, String? workerId}) async {
    final wid = workerId ?? 'default_worker';
    final isLocked = await _concurrencyGuard.isLockedBy(entityId, mutationId, wid);
    if (!isLocked) {
      debugPrint('OptimisticRollbackManager: Discard aborted for entity $entityId. Lock no longer held by $mutationId:$wid.');
      return;
    }

    final stack = _snapshotStacks[entityId];
    if (stack != null) {
      stack.removeWhere((record) => record.mutationId == mutationId);
      if (stack.isEmpty) _snapshotStacks.remove(entityId);
    }

    final db = await DatabaseHelper.instance.database;
    await db.delete(
      'sync_rollback_snapshots',
      where: 'mutation_id = ?',
      whereArgs: [mutationId],
    );
  }

  @override
  Future<void> executeRollback({required String entityId, required String failedMutationId, String? workerId}) async {
    final wid = workerId ?? 'default_worker';
    final isLocked = await _concurrencyGuard.isLockedBy(entityId, failedMutationId, wid);
    if (!isLocked) {
      debugPrint('OptimisticRollbackManager: Rollback aborted for entity $entityId. Lock no longer held by $failedMutationId:$wid.');
      return;
    }

    // 1. Check in-memory stack
    final stack = _snapshotStacks[entityId];
    if (stack != null && stack.isNotEmpty) {
      final failedIndex = stack.indexWhere((record) => record.mutationId == failedMutationId);
      if (failedIndex != -1) {
        final baselineRecord = stack[failedIndex];
        baselineRecord.rollbackCallback(baselineRecord.snapshotState);

        stack.removeAt(failedIndex);
        if (stack.isEmpty) {
          _snapshotStacks.remove(entityId);
        }

        final db = await DatabaseHelper.instance.database;
        await db.delete(
          'sync_rollback_snapshots',
          where: 'mutation_id = ?',
          whereArgs: [failedMutationId],
        );
        return;
      }
    }

    // 2. If not in memory, fallback to SQLite (survived app restart)
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      'sync_rollback_snapshots',
      where: 'mutation_id = ?',
      whereArgs: [failedMutationId],
    );

    if (rows.isNotEmpty) {
      final row = rows.first;
      final entityType = row['entity_type'] as String;
      final payloadStr = row['snapshot_payload'] as String;

      final handler = _factoryRegistry.getHandler(entityType);
      if (handler != null) {
        try {
          final decoded = jsonDecode(payloadStr);
          final entity = handler.fromJson(decoded);
          await handler.restoreEntity(entity);
        } catch (e) {
          // Log or handle deserialization failure
        }
      }

      await db.delete(
        'sync_rollback_snapshots',
        where: 'mutation_id = ?',
        whereArgs: [failedMutationId],
      );
    }
  }

  @override
  bool hasActiveSnapshot(String entityId) {
    final stack = _snapshotStacks[entityId];
    return stack != null && stack.isNotEmpty;
  }

  @override
  Future<void> evictStaleSnapshots(Duration retentionPeriod) async {
    final db = await DatabaseHelper.instance.database;
    final cutoff = DateTime.now().toUtc().subtract(retentionPeriod).millisecondsSinceEpoch;
    await db.delete(
      'sync_rollback_snapshots',
      where: 'captured_at < ?',
      whereArgs: [cutoff],
    );

    final cutoffDate = DateTime.now().toUtc().subtract(retentionPeriod);
    _snapshotStacks.forEach((key, stack) {
      stack.removeWhere((record) => record.capturedAt.isBefore(cutoffDate));
    });
    _snapshotStacks.removeWhere((key, stack) => stack.isEmpty);
  }

  @override
  void dispose() {
    _cleanupTimer?.cancel();
    _snapshotStacks.clear();
  }
}

class SnapshotWrapper {
  final Object? state;
  const SnapshotWrapper(this.state);
}
