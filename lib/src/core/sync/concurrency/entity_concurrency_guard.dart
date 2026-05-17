import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import '../../local_db/database_helper.dart';
import '../../observability/app_logger.dart';
import 'unified_locking_layer.dart';

final entityConcurrencyGuardProvider = Provider<EntityConcurrencyGuard>((ref) {
  return ref.watch(unifiedLockingLayerProvider);
});

class EntityLockLease {
  final String entityId;
  final String holderMutationId;
  final DateTime expiresAt;
  final int reentrantCount;

  EntityLockLease({
    required this.entityId,
    required this.holderMutationId,
    required this.expiresAt,
    this.reentrantCount = 1,
  });

  EntityLockLease copyWith({
    DateTime? expiresAt,
    int? reentrantCount,
  }) {
    return EntityLockLease(
      entityId: entityId,
      holderMutationId: holderMutationId,
      expiresAt: expiresAt ?? this.expiresAt,
      reentrantCount: reentrantCount ?? this.reentrantCount,
    );
  }

  bool get isExpired => DateTime.now().toUtc().isAfter(expiresAt);
}

abstract class EntityConcurrencyGuard {
  Future<bool> acquireLock({
    required String entityId,
    required String mutationId,
    Duration leaseDuration = const Duration(seconds: 30),
    String? workerId,
  });
  Future<void> releaseLock({required String entityId, required String mutationId, String? workerId});
  Future<bool> isLocked(String entityId);
  Future<bool> isLockedBy(String entityId, String mutationId, String workerId);
  void evictExpiredLocks();
  void dispose();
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

class EntityConcurrencyGuardImpl implements EntityConcurrencyGuard {
  final AppLogger _logger;
  final Database? _explicitDb;
  Timer? _pruningTimer;

  EntityConcurrencyGuardImpl({AppLogger? logger, Database? explicitDb}) 
      : _logger = logger ?? _ConsoleAppLogger(),
        _explicitDb = explicitDb {
    _pruningTimer = Timer.periodic(const Duration(seconds: 10), (_) => evictExpiredLocks());
  }

  Future<Database> get _db async => _explicitDb ?? await DatabaseHelper.instance.database;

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
    _logger.debug('EntityConcurrencyGuard disposed');
  }
}

