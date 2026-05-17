import 'package:uuid/uuid.dart';
import 'package:sqflite/sqflite.dart';
import 'unified_locking_layer.dart';

/// Distributed lease-based mutex managing synchronization concurrency
/// across foreground Flutter isolates and background headless worker isolates.
class SyncMutex {
  final UnifiedLockingLayer _lockingLayer;
  final String _workerId;
  final int _leaseDurationMs;
  bool _hasLock = false;

  SyncMutex(Database? explicitDb, {int leaseDurationMs = 30000, UnifiedLockingLayer? lockingLayer}) 
      : _workerId = const Uuid().v4(),
        _leaseDurationMs = leaseDurationMs,
        _lockingLayer = lockingLayer ?? UnifiedLockingLayerImpl(explicitDb: explicitDb);

  String get workerId => _workerId;
  bool get hasLock => _hasLock;

  /// Attempts to acquire the distributed synchronization lease.
  /// Returns true if successfully acquired, false if locked by another active isolate.
  Future<bool> acquire() async {
    _hasLock = await _lockingLayer.acquireGlobalExecutionLease(
      workerId: _workerId,
      leaseDuration: Duration(milliseconds: _leaseDurationMs),
    );
    return _hasLock;
  }

  /// Heartbeat mechanism to extend lease during long-running sync batches.
  Future<bool> renew() async {
    if (!_hasLock) return false;
    _hasLock = await _lockingLayer.renewGlobalExecutionLease(
      workerId: _workerId,
      leaseDuration: Duration(milliseconds: _leaseDurationMs),
    );
    return _hasLock;
  }

  /// Releases the distributed lock.
  Future<void> release() async {
    if (!_hasLock) return;
    await _lockingLayer.releaseGlobalExecutionLease(workerId: _workerId);
    _hasLock = false;
  }
}
