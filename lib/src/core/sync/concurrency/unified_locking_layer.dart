import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import '../../local_db/database_helper.dart';
import '../../observability/app_logger.dart';
import 'entity_concurrency_guard.dart';
import '../orchestration/sync_engine_outbox.dart';

final unifiedLockingLayerProvider = Provider<UnifiedLockingLayer>((ref) {
  final logger = ref.watch(appLoggerProvider);
  final layer = UnifiedLockingLayerImpl(logger: logger);
  ref.onDispose(() {
    layer.dispose();
  });
  return layer;
});

abstract class UnifiedLockingLayer implements EntityConcurrencyGuard {
  // Global Execution Lease (SyncMutex replacement/unification)
  Future<bool> acquireGlobalExecutionLease({required String workerId, Duration leaseDuration = const Duration(seconds: 30)});
  Future<bool> renewGlobalExecutionLease({required String workerId, Duration leaseDuration = const Duration(seconds: 30)});
  Future<void> releaseGlobalExecutionLease({required String workerId});

  // Outbox Item Lease (SQLite backed)
  Future<void> acquireOutboxLease({required String mutationId, required String workerId, Duration leaseDuration = const Duration(minutes: 2)});
  Future<void> releaseOutboxLease({required String mutationId, required String workerId});
}

class _ConsoleAppLogger implements AppLogger {
  @override
  void debug(String message, {Map<String, dynamic>? tags}) {
    if (kDebugMode) print('[DEBUG] $message $tags');
  }
  @override
  void info(String message, {Map<String, dynamic>? tags}) {
    if (kDebugMode) print('[INFO] $message $tags');
  }
  @override
  void warn(String message, {Map<String, dynamic>? tags, Object? error, StackTrace? stackTrace}) {
    if (kDebugMode) print('[WARN] $message $error $stackTrace');
  }
  @override
  void error(String message, {required Object error, StackTrace? stackTrace, Map<String, dynamic>? tags}) {
    if (kDebugMode) print('[ERROR] $message $error $stackTrace');
  }
  @override
  void critical(String message, {required Object error, StackTrace? stackTrace, Map<String, dynamic>? tags}) {
    if (kDebugMode) print('[CRITICAL] $message $error $stackTrace');
  }
  @override
  void logSyncEvent(String syncId, String operation, String status, {Map<String, dynamic>? metadata}) {}
}

class UnifiedLockingLayerImpl implements UnifiedLockingLayer {
  final AppLogger _logger;
  final Database? _explicitDb;
  Timer? _pruningTimer;

  UnifiedLockingLayerImpl({AppLogger? logger, Database? explicitDb}) 
      : _logger = logger ?? _ConsoleAppLogger(),
        _explicitDb = explicitDb {
    _pruningTimer = Timer.periodic(const Duration(seconds: 10), (_) => evictExpiredLocks());
  }

  Future<Database> get _db async => _explicitDb ?? await DatabaseHelper.instance.database;

  // ─── EntityConcurrencyGuard Implementation ─────────────────────────────────

  @override
  Future<bool> acquireLock({
    required String entityId,
    required String mutationId,
    Duration leaseDuration = const Duration(seconds: 30),
    String? workerId,
  }) async {
    evictExpiredLocks();
    final wid = workerId ?? 'default_worker';
    final lockHolderId = '$mutationId:$wid';
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final expiresAt = now + leaseDuration.inMilliseconds;

    try {
      final db = await _db;
      return await db.transaction((txn) async {
        final rows = await txn.query('sync_entity_locks', where: 'entity_id = ?', whereArgs: [entityId]);

        if (rows.isEmpty) {
          await txn.insert('sync_entity_locks', {
            'entity_id': entityId,
            'holder_mutation_id': lockHolderId,
            'expires_at': expiresAt,
            'reentrant_count': 1,
          });
          _logger.debug('Entity lock acquired', tags: {
            'entity_id': entityId,
            'holder_id': lockHolderId,
            'lease_duration_ms': leaseDuration.inMilliseconds,
          });
          return true;
        }

        final row = rows.first;
        final currentExpiry = row['expires_at'] as int;
        final currentHolder = row['holder_mutation_id'] as String;
        final currentCount = row['reentrant_count'] as int;

        if (now >= currentExpiry) {
          // Expired lock, overwrite
          await txn.update(
            'sync_entity_locks',
            {
              'holder_mutation_id': lockHolderId,
              'expires_at': expiresAt,
              'reentrant_count': 1,
            },
            where: 'entity_id = ?',
            whereArgs: [entityId],
          );
          _logger.debug('Entity lock acquired over expired lock', tags: {
            'entity_id': entityId,
            'holder_id': lockHolderId,
            'lease_duration_ms': leaseDuration.inMilliseconds,
          });
          return true;
        }

        if (currentHolder == lockHolderId) {
          // Re-entrant renewal by the EXACT SAME worker and mutation
          final nextCount = currentCount + 1;
          await txn.update(
            'sync_entity_locks',
            {
              'expires_at': expiresAt,
              'reentrant_count': nextCount,
            },
            where: 'entity_id = ?',
            whereArgs: [entityId],
          );
          _logger.debug('Entity lock re-entrant renewal', tags: {
            'entity_id': entityId,
            'holder_id': lockHolderId,
            'reentrant_count': nextCount,
          });
          return true;
        }

        _logger.warn('Entity lock acquisition conflict', tags: {
          'entity_id': entityId,
          'requesting_holder_id': lockHolderId,
          'holding_holder_id': currentHolder,
        });
        return false;
      });
    } catch (e, stack) {
      _logger.error('Failed to acquire entity lock', error: e, stackTrace: stack, tags: {'entity_id': entityId});
      return false;
    }
  }

  @override
  Future<void> releaseLock({required String entityId, required String mutationId, String? workerId}) async {
    final wid = workerId ?? 'default_worker';
    final lockHolderId = '$mutationId:$wid';
    try {
      final db = await _db;
      await db.transaction((txn) async {
        final rows = await txn.query('sync_entity_locks', where: 'entity_id = ?', whereArgs: [entityId]);
        if (rows.isNotEmpty) {
          final row = rows.first;
          final currentHolder = row['holder_mutation_id'] as String;
          final currentCount = row['reentrant_count'] as int;

          if (currentHolder == lockHolderId) {
            if (currentCount > 1) {
              final nextCount = currentCount - 1;
              await txn.update(
                'sync_entity_locks',
                {'reentrant_count': nextCount},
                where: 'entity_id = ?',
                whereArgs: [entityId],
              );
              _logger.debug('Entity lock re-entrant decrement', tags: {
                'entity_id': entityId,
                'holder_id': lockHolderId,
                'remaining_reentrant_count': nextCount,
              });
            } else {
              await txn.delete('sync_entity_locks', where: 'entity_id = ?', whereArgs: [entityId]);
              _logger.debug('Entity lock released', tags: {
                'entity_id': entityId,
                'holder_id': lockHolderId,
                'remaining_reentrant_count': 0,
              });
            }
          }
        }
      });
    } catch (e, stack) {
      _logger.error('Failed to release entity lock', error: e, stackTrace: stack, tags: {'entity_id': entityId});
    }
  }

  @override
  Future<bool> isLocked(String entityId) async {
    try {
      final db = await _db;
      final now = DateTime.now().toUtc().millisecondsSinceEpoch;
      final rows = await db.query('sync_entity_locks', where: 'entity_id = ?', whereArgs: [entityId]);
      if (rows.isEmpty) return false;
      final row = rows.first;
      final currentExpiry = row['expires_at'] as int;
      if (now >= currentExpiry) {
        await db.delete('sync_entity_locks', where: 'entity_id = ?', whereArgs: [entityId]);
        _logger.debug('Expired entity lock removed on isLocked check', tags: {
          'entity_id': entityId,
          'holding_holder_id': row['holder_mutation_id'],
        });
        return false;
      }
      return true;
    } catch (e, stack) {
      _logger.error('Failed to check isLocked', error: e, stackTrace: stack, tags: {'entity_id': entityId});
      return false;
    }
  }

  @override
  Future<bool> isLockedBy(String entityId, String mutationId, String workerId) async {
    try {
      final db = await _db;
      final now = DateTime.now().toUtc().millisecondsSinceEpoch;
      final rows = await db.query('sync_entity_locks', where: 'entity_id = ?', whereArgs: [entityId]);
      if (rows.isEmpty) return false;
      final row = rows.first;
      final currentExpiry = row['expires_at'] as int;
      final currentHolder = row['holder_mutation_id'] as String;
      if (now >= currentExpiry) return false;
      return currentHolder == '$mutationId:$workerId';
    } catch (_) {
      return false;
    }
  }

  @override
  void evictExpiredLocks() {
    _evictAsync().ignore();
  }

  Future<void> _evictAsync() async {
    try {
      final db = await _db;
      final now = DateTime.now().toUtc().millisecondsSinceEpoch;
      final count = await db.delete('sync_entity_locks', where: 'expires_at < ?', whereArgs: [now]);
      if (count > 0) {
        _logger.info('Evicted expired entity locks', tags: {'evicted_count': count});
      }
    } catch (e, stack) {
      _logger.error('Failed to evict expired entity locks', error: e, stackTrace: stack);
    }
  }

  @override
  void dispose() {
    _pruningTimer?.cancel();
    _logger.debug('UnifiedLockingLayer disposed');
  }

  // ─── Global Execution Lease Implementation (SyncMutex) ─────────────────────

  @override
  Future<bool> acquireGlobalExecutionLease({required String workerId, Duration leaseDuration = const Duration(seconds: 30)}) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final expiresAt = now + leaseDuration.inMilliseconds;

    try {
      final db = await _db;
      return await db.transaction((txn) async {
        final List<Map<String, dynamic>> locks = await txn.query(
          'sync_lock',
          where: 'id = 1',
        );

        if (locks.isEmpty) {
          await txn.insert('sync_lock', {
            'id': 1,
            'acquired_by': workerId,
            'acquired_at': now,
            'expires_at': expiresAt,
          });
          return true;
        }

        final currentLock = locks.first;
        final currentExpiry = currentLock['expires_at'] as int;
        final currentOwner = currentLock['acquired_by'] as String;

        if (now >= currentExpiry || currentOwner == workerId) {
          final count = await txn.update(
            'sync_lock',
            {
              'acquired_by': workerId,
              'acquired_at': now,
              'expires_at': expiresAt,
            },
            where: 'id = 1',
          );
          return count > 0;
        }

        return false;
      });
    } catch (e, stack) {
      _logger.error('Global execution lease acquire failed', error: e, stackTrace: stack);
      return false;
    }
  }

  @override
  Future<bool> renewGlobalExecutionLease({required String workerId, Duration leaseDuration = const Duration(seconds: 30)}) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final expiresAt = now + leaseDuration.inMilliseconds;

    try {
      final db = await _db;
      final count = await db.update(
        'sync_lock',
        {
          'expires_at': expiresAt,
        },
        where: 'id = 1 AND acquired_by = ?',
        whereArgs: [workerId],
      );
      return count > 0;
    } catch (e, stack) {
      _logger.error('Global execution lease renew failed', error: e, stackTrace: stack);
      return false;
    }
  }

  @override
  Future<void> releaseGlobalExecutionLease({required String workerId}) async {
    try {
      final db = await _db;
      await db.update(
        'sync_lock',
        {
          'expires_at': 0,
        },
        where: 'id = 1 AND acquired_by = ?',
        whereArgs: [workerId],
      );
    } catch (e, stack) {
      _logger.error('Global execution lease release failed', error: e, stackTrace: stack);
    }
  }

  // ─── Outbox Item Lease Implementation (SQLite backed) ──────────────────────

  @override
  Future<void> acquireOutboxLease({required String mutationId, required String workerId, Duration leaseDuration = const Duration(minutes: 2)}) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final expiresAt = now + leaseDuration.inMilliseconds;

    final db = await _db;
    await db.transaction((txn) async {
      final rows = await txn.query('sync_queue', where: 'id = ?', whereArgs: [mutationId]);
      if (rows.isEmpty) {
        throw OutboxLeaseException('Mutation $mutationId not found in sync_queue.');
      }

      final row = rows.first;
      final status = row['status'] as String;
      final leasedBy = row['leased_by'] as String?;
      final leaseExpiresAt = row['lease_expires_at'] as int?;

      if (status == 'IN_FLIGHT' && leasedBy != workerId) {
        throw OutboxLeaseException('Mutation $mutationId is already inflight.');
      }

      if (leasedBy != null && leaseExpiresAt != null && now < leaseExpiresAt && leasedBy != workerId) {
        throw OutboxLeaseException('Mutation $mutationId is already leased by $leasedBy.');
      }

      await txn.update(
        'sync_queue',
        {
          'leased_by': workerId,
          'lease_expires_at': expiresAt,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [mutationId],
      );
    });
  }

  @override
  Future<void> releaseOutboxLease({required String mutationId, required String workerId}) async {
    try {
      final db = await _db;
      await db.update(
        'sync_queue',
        {
          'leased_by': null,
          'lease_expires_at': null,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        },
        where: 'id = ? AND leased_by = ?',
        whereArgs: [mutationId, workerId],
      );
    } catch (e, stack) {
      _logger.error('Failed to release outbox lease', error: e, stackTrace: stack, tags: {'mutation_id': mutationId});
    }
  }
}
