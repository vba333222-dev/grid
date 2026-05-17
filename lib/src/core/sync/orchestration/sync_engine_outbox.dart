import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import 'package:grid_app/src/core/local_db/database_helper.dart';
import 'package:grid_app/src/core/sync/orchestration/idempotency_registry.dart';
import 'package:grid_app/src/core/sync/orchestration/mutation_context.dart';

final syncEngineOutboxProvider = Provider<SyncEngineOutbox>((ref) {
  return SyncEngineOutboxImpl(
    dbHelper: DatabaseHelper.instance,
    idempotencyRegistry: ref.watch(idempotencyRegistryProvider),
  );
});

abstract class SyncEngineOutbox {
  Future<void> enqueue(MutationContext context);
  Future<void> dequeue(String mutationId);
  Future<void> updateStatus(String mutationId, MutationStatus status);
  Future<void> markFailed(String mutationId, String error, {String errorCode = 'FATAL_SYNC_ERROR'});
  Future<List<MutationContext>> getPendingMutations({int limit = 50});
  Future<void> acquireOutboxLease(String mutationId, Duration lease);
  Future<void> releaseOutboxLease(String mutationId);
  Future<void> recordRetry(String mutationId, int newRetryCount, DateTime nextRetryAt);
  Future<void> recordTelemetry(String eventType, String? mutationId, String details);
  Future<void> reconcileStaleMutations(Duration timeout);
  Future<int> retryAllDeadLetters();
  Future<bool> retrySingleDeadLetter(String deadLetterId);
  Future<void> clearTelemetry({DateTime? before});
}

class SyncEngineOutboxImpl implements SyncEngineOutbox {
  final DatabaseHelper _dbHelper;
  final IdempotencyRegistry _idempotencyRegistry;
  final Map<String, DateTime> _activeLeases = {};

  SyncEngineOutboxImpl({
    required DatabaseHelper dbHelper,
    required IdempotencyRegistry idempotencyRegistry,
  })  : _dbHelper = dbHelper,
        _idempotencyRegistry = idempotencyRegistry;

  Future<Database> get _db async => await _dbHelper.database;

  @override
  Future<void> enqueue(MutationContext context) async {
    final db = await _db;
    String payloadString;
    if (context.payload is String) {
      payloadString = context.payload as String;
    } else if (context.payload is Map) {
      payloadString = jsonEncode(context.payload);
    } else {
      try {
        payloadString = jsonEncode((context.payload as dynamic).toJson());
      } catch (_) {
        try {
          payloadString = jsonEncode((context.payload as dynamic).toMap());
        } catch (_) {
          payloadString = jsonEncode(context.payload);
        }
      }
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    await db.insert(
      'sync_queue',
      {
        'id': context.mutationId,
        'operation_type': MutationTypeConverter.toSerialized(context.type),
        'entity_name': context.entityType,
        'entity_id': context.entityId,
        'payload': payloadString,
        'priority': context.priority, // Uses context priority for granular ordering
        'status': MutationStatusConverter.toSerialized(MutationStatus.pending),
        'created_at': context.createdAt.millisecondsSinceEpoch,
        'updated_at': now,
        'retry_count': 0,
        'next_retry_at': now,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await recordTelemetry('ENQUEUE', context.mutationId, 'Enqueued mutation for ${context.entityType}:${context.entityId}');
  }

  @override
  Future<void> dequeue(String mutationId) async {
    final db = await _db;
    await db.delete('sync_queue', where: 'id = ?', whereArgs: [mutationId]);
    _activeLeases.remove(mutationId);
    await recordTelemetry('DEQUEUE', mutationId, 'Dequeued completed mutation $mutationId');
  }

  @override
  Future<void> updateStatus(String mutationId, MutationStatus status) async {
    final db = await _db;
    await db.update(
      'sync_queue',
      {
        'status': MutationStatusConverter.toSerialized(status),
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [mutationId],
    );
  }

  @override
  Future<void> markFailed(String mutationId, String error, {String errorCode = 'FATAL_SYNC_ERROR'}) async {
    final db = await _db;
    final rows = await db.query('sync_queue', where: 'id = ?', whereArgs: [mutationId]);
    if (rows.isNotEmpty) {
      final row = rows.first;
      await db.insert(
        'sync_dead_letters',
        {
          'id': const Uuid().v4(),
          'sync_queue_id': mutationId,
          'entity_name': row['entity_name'],
          'entity_id': row['entity_id'],
          'payload': row['payload'],
          'error_code': errorCode,
          'error_message': error,
          'stack_trace': '',
          'failed_at': DateTime.now().millisecondsSinceEpoch,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      final currentRetries = (row['retry_count'] as num?)?.toInt() ?? 0;
      await db.update(
        'sync_queue',
        {
          'status': 'DEAD_LETTER',
          'retry_count': currentRetries + 1,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        },
        where: 'id = ?',
        whereArgs: [mutationId],
      );
      await recordTelemetry('DEAD_LETTER', mutationId, 'Poison pill moved to Dead Letter Queue: $error');
    }
    _activeLeases.remove(mutationId);
  }

  @override
  Future<List<MutationContext>> getPendingMutations({int limit = 50}) async {
    final db = await _db;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final rows = await db.query(
      'sync_queue',
      where: '(status = ? OR status = ? OR status = ? OR status = ?) AND next_retry_at <= ?',
      whereArgs: [
        MutationStatusConverter.toSerialized(MutationStatus.pending),
        MutationStatus.pending.name,
        MutationStatusConverter.toSerialized(MutationStatus.failed),
        MutationStatus.failed.name,
        nowMs,
      ],
      orderBy: 'priority DESC, created_at ASC',
      limit: limit,
    );

    final results = <MutationContext>[];
    for (final row in rows) {
      final mutationId = row['id'] as String;
      final entityId = row['entity_id'] as String;
      final entityType = row['entity_name'] as String;
      final operationTypeStr = row['operation_type'] as String;
      final payloadStr = row['payload'] as String;
      final createdAtMs = row['created_at'] as int;
      final retryCount = (row['retry_count'] as num?)?.toInt() ?? 0;

      final MutationType type;
      try {
        type = MutationTypeConverter.fromSerialized(operationTypeStr);
      } catch (e) {
        debugPrint('SyncEngineOutbox: Invalid operation_type "$operationTypeStr" for mutation $mutationId. Marking as failed.');
        await markFailed(mutationId, 'Invalid operation_type: $operationTypeStr');
        continue;
      }

      dynamic payloadObj;
      try {
        payloadObj = jsonDecode(payloadStr);
      } catch (_) {
        payloadObj = payloadStr;
      }

      final idempotencyKey = _idempotencyRegistry.generateKey(
        entityId,
        MutationTypeConverter.toSerialized(type),
        payloadStr,
      );

      results.add(
        MutationContext(
          mutationId: mutationId,
          entityId: entityId,
          entityType: entityType,
          type: type,
          payload: payloadObj,
          idempotencyKey: idempotencyKey,
          createdAt: DateTime.fromMillisecondsSinceEpoch(createdAtMs, isUtc: true),
          retryCount: retryCount,
        ),
      );
    }
    return results;
  }

  @override
  Future<void> acquireOutboxLease(String mutationId, Duration lease) async {
    final now = DateTime.now().toUtc();
    final nowMs = now.millisecondsSinceEpoch;
    final leaseExpiresAtMs = now.add(lease).millisecondsSinceEpoch;
    final workerId = const Uuid().v4();

    if (_activeLeases.containsKey(mutationId) && now.isBefore(_activeLeases[mutationId]!)) {
      throw OutboxLeaseException('Mutation $mutationId is already leased locally.');
    }

    final db = await _db;
    final rows = await db.query('sync_queue', where: 'id = ?', whereArgs: [mutationId]);
    if (rows.isEmpty) {
      throw OutboxLeaseException('Mutation $mutationId not found in database.');
    }

    final row = rows.first;
    final status = row['status'] as String;
    final dbLeaseExpiresAt = (row['lease_expires_at'] as num?)?.toInt();

    if (status == MutationStatusConverter.toSerialized(MutationStatus.inflight) || status == MutationStatus.inflight.name) {
      throw OutboxLeaseException('Mutation $mutationId is already inflight in database.');
    }

    if (dbLeaseExpiresAt != null && dbLeaseExpiresAt > nowMs) {
      throw OutboxLeaseException('Mutation $mutationId is already leased in database by ${row['leased_by']}.');
    }

    await db.update(
      'sync_queue',
      {
        'leased_by': workerId,
        'lease_expires_at': leaseExpiresAtMs,
        'updated_at': nowMs,
      },
      where: 'id = ?',
      whereArgs: [mutationId],
    );

    _activeLeases[mutationId] = now.add(lease);
  }

  @override
  Future<void> releaseOutboxLease(String mutationId) async {
    _activeLeases.remove(mutationId);
    final db = await _db;
    await db.update(
      'sync_queue',
      {
        'leased_by': null,
        'lease_expires_at': null,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [mutationId],
    );
  }

  @override
  Future<void> reconcileStaleMutations(Duration timeout) async {
    final db = await _db;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final cutoffMs = nowMs - timeout.inMilliseconds;

    final rows = await db.query(
      'sync_queue',
      where: '((status = ? OR status = ?) AND updated_at < ?) OR (lease_expires_at IS NOT NULL AND lease_expires_at < ?)',
      whereArgs: [MutationStatusConverter.toSerialized(MutationStatus.inflight), MutationStatus.inflight.name, cutoffMs, nowMs],
    );

    for (final row in rows) {
      final mutationId = row['id'] as String;
      await db.update(
        'sync_queue',
        {
          'status': MutationStatusConverter.toSerialized(MutationStatus.pending),
          'leased_by': null,
          'lease_expires_at': null,
          'updated_at': nowMs,
        },
        where: 'id = ?',
        whereArgs: [mutationId],
      );
      _activeLeases.remove(mutationId);
      await recordTelemetry('CRASH_RECOVERY', mutationId, 'Reconciled stale/interrupted mutation $mutationId back to pending');
    }
  }

  @override
  Future<int> retryAllDeadLetters() async {
    final db = await _db;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final deadLetters = await db.query('sync_dead_letters');

    if (deadLetters.isEmpty) return 0;

    int restoredCount = 0;
    await db.transaction((txn) async {
      for (final row in deadLetters) {
        final mutationId = row['sync_queue_id'] as String;
        final existing = await txn.query('sync_queue', where: 'id = ?', whereArgs: [mutationId]);
        
        if (existing.isNotEmpty) {
          await txn.update(
            'sync_queue',
            {
              'status': MutationStatusConverter.toSerialized(MutationStatus.pending),
              'retry_count': 0,
              'next_retry_at': nowMs,
              'updated_at': nowMs,
              'leased_by': null,
              'lease_expires_at': null,
            },
            where: 'id = ?',
            whereArgs: [mutationId],
          );
        } else {
          await txn.insert(
            'sync_queue',
            {
              'id': mutationId,
              'operation_type': 'UPDATE',
              'entity_name': row['entity_name'],
              'entity_id': row['entity_id'],
              'payload': row['payload'],
              'priority': 50,
              'status': MutationStatusConverter.toSerialized(MutationStatus.pending),
              'created_at': row['failed_at'],
              'updated_at': nowMs,
              'retry_count': 0,
              'next_retry_at': nowMs,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
        await txn.delete('sync_dead_letters', where: 'id = ?', whereArgs: [row['id']]);
        restoredCount++;
      }
    });

    await recordTelemetry('DLQ_RETRY', null, 'Successfully restored $restoredCount dead letters back to pending queue');
    return restoredCount;
  }

  @override
  Future<bool> retrySingleDeadLetter(String deadLetterId) async {
    final db = await _db;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final deadLetters = await db.query('sync_dead_letters', where: 'id = ?', whereArgs: [deadLetterId]);

    if (deadLetters.isEmpty) return false;

    final row = deadLetters.first;
    await db.transaction((txn) async {
      final mutationId = row['sync_queue_id'] as String;
      final existing = await txn.query('sync_queue', where: 'id = ?', whereArgs: [mutationId]);
      
      if (existing.isNotEmpty) {
        await txn.update(
          'sync_queue',
          {
            'status': MutationStatusConverter.toSerialized(MutationStatus.pending),
            'retry_count': 0,
            'next_retry_at': nowMs,
            'updated_at': nowMs,
            'leased_by': null,
            'lease_expires_at': null,
          },
          where: 'id = ?',
          whereArgs: [mutationId],
        );
      } else {
        await txn.insert(
          'sync_queue',
          {
            'id': mutationId,
            'operation_type': 'UPDATE',
            'entity_name': row['entity_name'],
            'entity_id': row['entity_id'],
            'payload': row['payload'],
            'priority': 80, // High priority for manual retry
            'status': MutationStatusConverter.toSerialized(MutationStatus.pending),
            'created_at': row['failed_at'],
            'updated_at': nowMs,
            'retry_count': 0,
            'next_retry_at': nowMs,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await txn.delete('sync_dead_letters', where: 'id = ?', whereArgs: [deadLetterId]);
    });

    await recordTelemetry('DLQ_RETRY_SINGLE', row['sync_queue_id'] as String?, 'Successfully restored dead letter $deadLetterId back to pending queue');
    return true;
  }

  @override
  Future<void> clearTelemetry({DateTime? before}) async {
    final db = await _db;
    if (before != null) {
      final beforeMs = before.millisecondsSinceEpoch;
      await db.delete('sync_replay_telemetry', where: 'recorded_at < ?', whereArgs: [beforeMs]);
      await recordTelemetry('TELEMETRY_CLEARED', null, 'Cleared telemetry records older than $before');
    } else {
      await db.delete('sync_replay_telemetry');
      await recordTelemetry('TELEMETRY_CLEARED', null, 'Cleared all telemetry records');
    }
  }

  @override
  Future<void> recordRetry(String mutationId, int newRetryCount, DateTime nextRetryAt) async {
    final db = await _db;
    await db.update(
      'sync_queue',
      {
        'status': MutationStatusConverter.toSerialized(MutationStatus.failed),
        'retry_count': newRetryCount,
        'next_retry_at': nextRetryAt.millisecondsSinceEpoch,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [mutationId],
    );
  }

  @override
  Future<void> recordTelemetry(String eventType, String? mutationId, String details) async {
    final db = await _db;
    try {
      await db.insert('sync_replay_telemetry', {
        'id': const Uuid().v4(),
        'event_type': eventType,
        'mutation_id': mutationId,
        'details': details,
        'recorded_at': DateTime.now().millisecondsSinceEpoch,
      });
    } catch (e) {
      debugPrint('SyncEngineOutbox: Failed to record telemetry: $e');
    }
  }
}

class OutboxLeaseException implements Exception {
  final String message;
  OutboxLeaseException(this.message);
  @override
  String toString() => 'OutboxLeaseException: $message';
}
