import 'package:uuid/uuid.dart';
import 'package:sqflite/sqflite.dart';
import 'package:flutter/foundation.dart';

/// Distributed lease-based mutex managing synchronization concurrency
/// across foreground Flutter isolates and background headless worker isolates.
class SyncMutex {
  final Database _db;
  final String _workerId;
  final int _leaseDurationMs;
  bool _hasLock = false;

  SyncMutex(this._db, {int leaseDurationMs = 30000}) 
      : _workerId = const Uuid().v4(),
        _leaseDurationMs = leaseDurationMs;

  String get workerId => _workerId;
  bool get hasLock => _hasLock;

  /// Attempts to acquire the distributed synchronization lease.
  /// Returns true if successfully acquired, false if locked by another active isolate.
  Future<bool> acquire() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final expiresAt = now + _leaseDurationMs;

    try {
      return await _db.transaction((txn) async {
        final List<Map<String, dynamic>> locks = await txn.query(
          'sync_lock',
          where: 'id = 1',
        );

        if (locks.isEmpty) {
          // Initialize singleton lock row
          await txn.insert('sync_lock', {
            'id': 1,
            'acquired_by': _workerId,
            'acquired_at': now,
            'expires_at': expiresAt,
          });
          _hasLock = true;
          return true;
        }

        final currentLock = locks.first;
        final currentExpiry = currentLock['expires_at'] as int;
        final currentOwner = currentLock['acquired_by'] as String;

        // If lock is expired OR owned by us, re-acquire / extend lease
        if (now >= currentExpiry || currentOwner == _workerId) {
          final count = await txn.update(
            'sync_lock',
            {
              'acquired_by': _workerId,
              'acquired_at': now,
              'expires_at': expiresAt,
            },
            where: 'id = 1',
          );
          _hasLock = count > 0;
          return _hasLock;
        }

        // Lock is active and held by another isolate
        _hasLock = false;
        return false;
      });
    } catch (e, stack) {
      debugPrint('SyncMutex acquire failed: $e\n$stack');
      _hasLock = false;
      return false;
    }
  }

  /// Heartbeat mechanism to extend lease during long-running sync batches.
  Future<bool> renew() async {
    if (!_hasLock) return false;
    final now = DateTime.now().millisecondsSinceEpoch;
    final expiresAt = now + _leaseDurationMs;

    try {
      final count = await _db.update(
        'sync_lock',
        {
          'expires_at': expiresAt,
        },
        where: 'id = 1 AND acquired_by = ?',
        whereArgs: [_workerId],
      );
      _hasLock = count > 0;
      return _hasLock;
    } catch (e) {
      debugPrint('SyncMutex renew failed: $e');
      _hasLock = false;
      return false;
    }
  }

  /// Releases the distributed lock.
  Future<void> release() async {
    if (!_hasLock) return;
    try {
      await _db.update(
        'sync_lock',
        {
          'expires_at': 0, // Immediately expire
        },
        where: 'id = 1 AND acquired_by = ?',
        whereArgs: [_workerId],
      );
    } catch (e) {
      debugPrint('SyncMutex release failed: $e');
    } finally {
      _hasLock = false;
    }
  }
}
