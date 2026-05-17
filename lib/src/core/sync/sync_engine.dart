import 'dart:async';
import 'package:sqflite/sqflite.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:math';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../local_db/database_helper.dart';
import 'concurrency/entity_concurrency_guard.dart';
import 'concurrency/sync_mutex.dart';
import 'observability/field_validation_instrumentation.dart';
import 'orchestration/mutation_context.dart';
import 'resumable/resumable_upload_manager.dart';

final syncEngineProvider = FutureProvider<SyncEngine>((ref) async {
  final dbHelper = DatabaseHelper.instance;
  final db = await dbHelper.database;
  final concurrencyGuard = ref.watch(entityConcurrencyGuardProvider);
  final fieldInstrumentation = ref.watch(fieldValidationInstrumentationProvider);
  final engine = SyncEngine(db, concurrencyGuard: concurrencyGuard, fieldInstrumentation: fieldInstrumentation);
  ref.onDispose(() {
    engine.dispose();
  });
  return engine;
});

/// Exception thrown when a worker loses single replay ownership.
class ReplayOwnershipException implements Exception {
  final String message;
  ReplayOwnershipException(this.message);
  @override
  String toString() => 'ReplayOwnershipException: $message';
}

/// Master synchronization orchestrator governing queue processing,
/// distributed mutex locking, exponential backoff with jitter, circuit breaking,
/// dead letter queue routing, background lease polling, and single replay ownership.
class SyncEngine {
  final Database _db;
  final http.Client _httpClient;
  late final SyncMutex _mutex;
  late final ResumableUploadManager _resumableManager;
  late final EntityConcurrencyGuard _concurrencyGuard;
  bool _ownsConcurrencyGuard = false;
  
  bool _isCircuitBreakerTripped = false;
  DateTime? _circuitBreakerResetTime;

  // Background Lease Polling Lifecycle Fields
  Timer? _pollingTimer;
  bool _isRunningBackgroundPolling = false;
  bool _isProcessingQueue = false;
  bool _isShuttingDown = false;
  int _pollingIntervalMs = 10000;
  int _consecutivePollingFailures = 0;
  int _lastBatchProcessedCount = 0;

  // Supabase Configuration (Injected via Environment / AppConstants fallback)
  final String _supabaseUrl;
  final String _supabaseAnonKey;
  final FieldValidationInstrumentationService? fieldInstrumentation;

  SyncEngine(
    this._db, {
    http.Client? httpClient,
    String? supabaseUrl,
    String? supabaseAnonKey,
    EntityConcurrencyGuard? concurrencyGuard,
    this.fieldInstrumentation,
  })  : _httpClient = httpClient ?? http.Client(),
        _supabaseUrl = supabaseUrl ?? const String.fromEnvironment('SUPABASE_URL'),
        _supabaseAnonKey = supabaseAnonKey ?? const String.fromEnvironment('SUPABASE_ANON_KEY') {
    _mutex = SyncMutex(_db);
    _resumableManager = ResumableUploadManager(_db, _httpClient, fieldInstrumentation: fieldInstrumentation);
    if (concurrencyGuard != null) {
      _concurrencyGuard = concurrencyGuard;
      _ownsConcurrencyGuard = false;
    } else {
      _concurrencyGuard = EntityConcurrencyGuardImpl(explicitDb: _db);
      _ownsConcurrencyGuard = true;
    }
  }

  bool get isRunningBackgroundPolling => _isRunningBackgroundPolling;
  bool get isProcessingQueue => _isProcessingQueue;
  bool get isShuttingDown => _isShuttingDown;
  SyncMutex get mutex => _mutex;

  // ─── Background Lease Polling & Replay Ownership ───────────────────────────

  /// Starts the background lease polling loop to maintain single replay ownership.
  Future<bool> startBackgroundLeasePolling({int intervalMs = 10000}) async {
    if (_isRunningBackgroundPolling) {
      await _logTelemetry('DUPLICATE_WORKER_PREVENTION', 'Background polling already running for worker ${_mutex.workerId}');
      debugPrint('SyncEngine: Background polling already active.');
      return false;
    }
    _isRunningBackgroundPolling = true;
    _isShuttingDown = false;
    _pollingIntervalMs = intervalMs;
    _consecutivePollingFailures = 0;

    // Attempt initial lock acquisition / orphan takeover
    final acquired = await _acquireOrTakeoverLease();
    if (!acquired) {
      await _logTelemetry('POLLING_START_FAILED', 'Could not acquire initial lease for worker ${_mutex.workerId}');
      _isRunningBackgroundPolling = false;
      return false;
    }

    await _logTelemetry('POLLING_STARTED', 'Background lease polling started for worker ${_mutex.workerId}');
    _scheduleNextPoll(_pollingIntervalMs);
    
    // Trigger initial queue processing
    _triggerProcessQueueAsync();
    return true;
  }

  /// Pauses the background lease polling loop (e.g. during app backgrounding).
  Future<void> pauseBackgroundLeasePolling() async {
    if (!_isRunningBackgroundPolling) return;
    _pollingTimer?.cancel();
    _isRunningBackgroundPolling = false;
    await _logTelemetry('POLLING_PAUSED', 'Background lease polling paused for worker ${_mutex.workerId}');
    debugPrint('SyncEngine: Background lease polling paused.');
  }

  /// Resumes background lease polling after app background/resume cycles.
  Future<bool> resumeBackgroundLeasePolling() async {
    if (_isRunningBackgroundPolling) return true;
    _isRunningBackgroundPolling = true;
    _isShuttingDown = false;
    _consecutivePollingFailures = 0;

    await _logTelemetry('RESUME_AFTER_BACKGROUND', 'Attempting to resume background lease polling for worker ${_mutex.workerId}');

    final acquired = await _acquireOrTakeoverLease();
    if (!acquired) {
      await _logTelemetry('RESUME_FAILED', 'Could not re-acquire lease during resume for worker ${_mutex.workerId}');
      _isRunningBackgroundPolling = false;
      return false;
    }

    _scheduleNextPoll(_pollingIntervalMs);
    wakeReplay();
    return true;
  }

  /// Gracefully stops background lease polling and releases ownership.
  Future<void> stopBackgroundLeasePolling() async {
    _isShuttingDown = true;
    _isRunningBackgroundPolling = false;
    _pollingTimer?.cancel();
    _pollingTimer = null;

    // Wait for any active queue processing to complete
    while (_isProcessingQueue) {
      await Future.delayed(const Duration(milliseconds: 100));
    }

    if (_mutex.hasLock) {
      await _mutex.release();
    }
    await _logTelemetry('SHUTDOWN', 'Graceful replay shutdown completed for worker ${_mutex.workerId}');
    debugPrint('SyncEngine: Background lease polling stopped gracefully.');
  }

  /// Disposes resources, cancels polling timers, and releases locks.
  void dispose() {
    _isShuttingDown = true;
    _isRunningBackgroundPolling = false;
    _pollingTimer?.cancel();
    _pollingTimer = null;

    if (_mutex.hasLock) {
      _mutex.release().catchError((e) {
        debugPrint('SyncEngine: Error releasing mutex during dispose: $e');
      });
    }

    if (_ownsConcurrencyGuard) {
      _concurrencyGuard.dispose();
    }
  }

  /// Wakes the replay engine (e.g. from push notification or background fetch).
  Future<bool> wakeReplay({String wakeSource = 'MANUAL'}) async {
    final wakeStartTime = DateTime.now();
    await _logTelemetry('WAKE_ATTEMPT', 'Wake replay requested for worker ${_mutex.workerId}');
    if (_isShuttingDown) {
      await _logTelemetry('WAKE_REJECTED', 'Cannot wake replay while shutting down.');
      return false;
    }

    if (!_isRunningBackgroundPolling) {
      final started = await startBackgroundLeasePolling(intervalMs: _pollingIntervalMs);
      if (started) {
        fieldInstrumentation?.recordReplayWakeLatency(DateTime.now().difference(wakeStartTime), wakeSource);
        await _logTelemetry('WAKE_SUCCESS', 'Wake replay successfully started background polling.');
        return true;
      }
      await _logTelemetry('WAKE_FAILURE', 'Wake replay failed to start background polling.');
      return false;
    }

    bool hasValidLease = false;
    try {
      await assertReplayOwnership();
      hasValidLease = true;
    } catch (_) {
      hasValidLease = await _acquireOrTakeoverLease();
    }

    if (hasValidLease) {
      fieldInstrumentation?.recordReplayWakeLatency(DateTime.now().difference(wakeStartTime), wakeSource);
      await _logTelemetry('WAKE_SUCCESS', 'Wake replay synchronized. Triggering queue processing.');
      _triggerProcessQueueAsync();
      return true;
    } else {
      await _logTelemetry('WAKE_FAILURE', 'Wake replay failed to acquire or assert lease.');
      return false;
    }
  }

  void _scheduleNextPoll(int delayMs) {
    if (!_isRunningBackgroundPolling || _isShuttingDown) return;
    _pollingTimer?.cancel();
    _pollingTimer = Timer(Duration(milliseconds: delayMs), () => _onPollHeartbeat());
  }

  Future<void> _onPollHeartbeat() async {
    if (!_isRunningBackgroundPolling || _isShuttingDown) return;

    try {
      bool renewed = false;
      if (_mutex.hasLock) {
        renewed = await _mutex.renew();
      } else {
        renewed = await _acquireOrTakeoverLease();
      }

      if (renewed) {
        _consecutivePollingFailures = 0;
        await _logTelemetry('HEARTBEAT_SUCCESS', 'Lease renewed successfully for worker ${_mutex.workerId}');
        _scheduleNextPoll(_pollingIntervalMs);
      } else {
        _consecutivePollingFailures++;
        final backoffMs = min(60000, _pollingIntervalMs * pow(2, _consecutivePollingFailures).toInt());
        await _logTelemetry('HEARTBEAT_FAILURE', 'Failed to renew lease. Backoff scheduled in ${backoffMs}ms. Failures: $_consecutivePollingFailures');
        _scheduleNextPoll(backoffMs);
      }
    } catch (e) {
      _consecutivePollingFailures++;
      final backoffMs = min(60000, _pollingIntervalMs * pow(2, _consecutivePollingFailures).toInt());
      await _logTelemetry('HEARTBEAT_ERROR', 'Error during heartbeat: $e. Backoff: ${backoffMs}ms');
      _scheduleNextPoll(backoffMs);
    }
  }

  Future<bool> _acquireOrTakeoverLease() async {
    try {
      final List<Map<String, dynamic>> locks = await _db.query('sync_lock', where: 'id = 1');
      final now = DateTime.now().millisecondsSinceEpoch;

      if (locks.isNotEmpty) {
        final currentLock = locks.first;
        final currentExpiry = currentLock['expires_at'] as int;
        final currentOwner = currentLock['acquired_by'] as String;

        if (currentOwner != _mutex.workerId && currentExpiry > 0 && now >= currentExpiry) {
          await _logTelemetry('STALE_LEASE_DETECTED', 'Stale lease found from worker $currentOwner expired at $currentExpiry. Initiating takeover.');
          final acquired = await _mutex.acquire();
          if (acquired) {
            await _logTelemetry('ORPHAN_TAKEOVER', 'Successfully took over orphan lease from $currentOwner by worker ${_mutex.workerId}');
            return true;
          }
          return false;
        } else if (currentOwner != _mutex.workerId && currentExpiry > now) {
          await _logTelemetry('DUPLICATE_WORKER_PREVENTION', 'Active lease held by $currentOwner expiring at $currentExpiry. Worker ${_mutex.workerId} yielding.');
          return false;
        }
      }

      final acquired = await _mutex.acquire();
      if (acquired) {
        await _logTelemetry('LEASE_ACQUIRED', 'Lease acquired by worker ${_mutex.workerId}');
        return true;
      }
      return false;
    } catch (e, stack) {
      await _logTelemetry('LEASE_ACQUIRE_ERROR', 'Error acquiring lease: $e\n$stack');
      return false;
    }
  }

  /// Asserts that the current worker still holds exclusive replay ownership.
  Future<void> assertReplayOwnership() async {
    if (!_mutex.hasLock) {
      throw ReplayOwnershipException('Worker ${_mutex.workerId} does not hold the in-memory mutex lock.');
    }
    try {
      final List<Map<String, dynamic>> locks = await _db.query('sync_lock', where: 'id = 1');
      if (locks.isEmpty) {
        throw ReplayOwnershipException('No active lock found in sync_lock table.');
      }
      final currentLock = locks.first;
      final currentOwner = currentLock['acquired_by'] as String;
      final currentExpiry = currentLock['expires_at'] as int;
      final now = DateTime.now().millisecondsSinceEpoch;

      if (currentOwner != _mutex.workerId) {
        throw ReplayOwnershipException('Replay ownership lost. Current owner in DB is $currentOwner, expected ${_mutex.workerId}.');
      }
      if (now >= currentExpiry) {
        throw ReplayOwnershipException('Replay ownership expired. Lease expired at $currentExpiry, now $now.');
      }
    } catch (e) {
      if (e is ReplayOwnershipException) rethrow;
      throw ReplayOwnershipException('Failed to assert replay ownership due to DB error: $e');
    }
  }

  Future<Map<String, dynamic>> getReplayOwnershipDiagnostics() async {
    Map<String, dynamic> dbLockInfo = {};
    try {
      final List<Map<String, dynamic>> locks = await _db.query('sync_lock', where: 'id = 1');
      if (locks.isNotEmpty) {
        dbLockInfo = locks.first;
      }
    } catch (e) {
      dbLockInfo = {'error': e.toString()};
    }

    bool isTrippedDb = _isCircuitBreakerTripped;
    try {
      final List<Map<String, dynamic>> cbRows = await _db.query('sync_circuit_breaker', where: 'id = 1');
      if (cbRows.isNotEmpty) {
        final int isTripped = cbRows.first['is_tripped'] as int? ?? 0;
        final int resetAt = cbRows.first['reset_at'] as int? ?? 0;
        if (isTripped == 1 && DateTime.now().millisecondsSinceEpoch < resetAt) {
          isTrippedDb = true;
        }
      }
    } catch (_) {}

    return {
      'worker_id': _mutex.workerId,
      'has_memory_lock': _mutex.hasLock,
      'is_running_background_polling': _isRunningBackgroundPolling,
      'is_processing_queue': _isProcessingQueue,
      'is_shutting_down': _isShuttingDown,
      'polling_interval_ms': _pollingIntervalMs,
      'consecutive_polling_failures': _consecutivePollingFailures,
      'circuit_breaker_tripped': isTrippedDb,
      'db_lock_info': dbLockInfo,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    };
  }

  Future<void> _logTelemetry(String eventType, String details, {String? mutationId}) async {
    try {
      await _db.insert('sync_replay_telemetry', {
        'id': const Uuid().v4(),
        'event_type': eventType,
        'mutation_id': mutationId,
        'details': details,
        'recorded_at': DateTime.now().millisecondsSinceEpoch,
      });
    } catch (e) {
      debugPrint('SyncEngine: Failed to log telemetry: $e');
    }
  }

  void _triggerProcessQueueAsync() {
    Future.microtask(() async {
      if (!_isProcessingQueue) {
        await processQueue();
      }
    });
  }

  // ─── Queue Processing ────────────────────────────────────────────────────

  /// Main entrypoint to process the synchronization queue.
  /// Guarantees mutual exclusion, single replay ownership, and causal dependency ordering.
  Future<bool> processQueue() async {
    if (_isProcessingQueue) {
      debugPrint('SyncEngine: processQueue already running. Skipping.');
      return false;
    }
    _isProcessingQueue = true;
    bool wasLeaseAcquiredHere = false;
    final startTime = DateTime.now();

    try {
      // 1. Check Circuit Breaker from DB and in-memory
      try {
        final List<Map<String, dynamic>> cbRows = await _db.query('sync_circuit_breaker', where: 'id = 1');
        if (cbRows.isNotEmpty) {
          final int isTripped = cbRows.first['is_tripped'] as int? ?? 0;
          final int resetAt = cbRows.first['reset_at'] as int? ?? 0;
          if (isTripped == 1) {
            if (DateTime.now().millisecondsSinceEpoch < resetAt) {
              _isCircuitBreakerTripped = true;
              _circuitBreakerResetTime = DateTime.fromMillisecondsSinceEpoch(resetAt);
              debugPrint('SyncEngine: DB Circuit breaker active. Aborting sync loop.');
              return false;
            } else {
              await resetCircuitBreaker();
            }
          }
        }
      } catch (e) {
        debugPrint('SyncEngine: Error checking DB circuit breaker: $e');
      }

      if (_isCircuitBreakerTripped) {
        if (_circuitBreakerResetTime != null && DateTime.now().isBefore(_circuitBreakerResetTime!)) {
          debugPrint('SyncEngine: In-memory Circuit breaker active. Aborting sync loop.');
          return false;
        } else {
          await resetCircuitBreaker();
        }
      }

      // 2. Manage Lease Ownership
      if (_isRunningBackgroundPolling) {
        await assertReplayOwnership();
      } else {
        final acquired = await _mutex.acquire();
        if (!acquired) {
          debugPrint('SyncEngine: Mutex lock held by another isolate. Aborting.');
          return false;
        }
        wasLeaseAcquiredHere = true;
      }

      if (_isRunningBackgroundPolling) {
        fieldInstrumentation?.startBackgroundReplay();
      }

      // 3. Reconcile stale IN_FLIGHT items from past crashes
      await _reconcileStaleInFlightItems();

      if (_isShuttingDown) return false;

      // 4. Process Standard JSON Delta Queue
      final bool standardSyncSuccess = await _processStandardQueue();

      if (_isShuttingDown) return false;

      // 5. Process Resumable Binary Attachment Queue
      final bool resumableSyncSuccess = await _resumableManager.processPendingUploads(
        _supabaseUrl, 
        _supabaseAnonKey,
        isShuttingDown: () => _isShuttingDown,
      );

      final duration = DateTime.now().difference(startTime);
      fieldInstrumentation?.recordReplayThroughput(_lastBatchProcessedCount, duration);
      if (_isRunningBackgroundPolling) {
        fieldInstrumentation?.endBackgroundReplay(_lastBatchProcessedCount);
      }

      return standardSyncSuccess && resumableSyncSuccess;
    } catch (e, stack) {
      debugPrint('SyncEngine: Fatal error in processQueue: $e\n$stack');
      return false;
    } finally {
      if (wasLeaseAcquiredHere) {
        await _mutex.release();
      }
      _isProcessingQueue = false;
    }
  }

  Future<void> _reconcileStaleInFlightItems() async {
    await _db.update(
      'sync_queue',
      {'status': 'PENDING', 'updated_at': DateTime.now().millisecondsSinceEpoch},
      where: 'status = ?',
      whereArgs: ['IN_FLIGHT'],
    );
  }

  Future<bool> _processStandardQueue() async {
    bool allSuccess = true;
    _lastBatchProcessedCount = 0;
    int batchCount = 0;

    while (true) {
      if (_isShuttingDown) {
        allSuccess = false;
        break;
      }

      // Periodic lease check / renewal
      if (batchCount > 0 && batchCount % 5 == 0) {
        if (_isRunningBackgroundPolling) {
          try {
            await assertReplayOwnership();
          } catch (e) {
            debugPrint('SyncEngine: Replay ownership lost during batch: $e');
            return false;
          }
        } else {
          final renewed = await _mutex.renew();
          if (!renewed) {
            debugPrint('SyncEngine: Failed to renew mutex lease. Halting batch.');
            return false;
          }
        }
      }

      // Query next batch of pending operations adhering to causal dependencies
      final List<Map<String, dynamic>> pending = await _db.rawQuery('''
        SELECT q.* FROM sync_queue q
        LEFT JOIN sync_queue parent ON q.dependency_id = parent.id
        WHERE q.status IN ('PENDING', 'FAILED') 
          AND q.next_retry_at <= ?
          AND (q.dependency_id IS NULL OR parent.status = 'COMPLETED')
        ORDER BY q.priority DESC, q.created_at ASC
        LIMIT 10
      ''', [DateTime.now().millisecondsSinceEpoch]);

      if (pending.isEmpty) break; // Queue fully drained

      for (final row in pending) {
        if (_isShuttingDown) {
          allSuccess = false;
          break;
        }
        batchCount++;
        final success = await _dispatchOperation(row);
        if (success) {
          _lastBatchProcessedCount++;
        }
        if (!success) {
          allSuccess = false;
          if (_isCircuitBreakerTripped || _isShuttingDown) return false; // Early exit on total outage or shutdown
        }
      }
      if (_isShuttingDown) break;
    }

    return allSuccess;
  }

  Future<bool> _dispatchOperation(Map<String, dynamic> item) async {
    if (_isShuttingDown) return false;

    final String id = item['id'];
    final String opTypeStr = item['operation_type'];
    final String entity = item['entity_name'];
    final String payloadStr = item['payload'];
    final String entityId = item['entity_id'];
    final opStartTime = DateTime.now();

    // Acquire Entity Concurrency Guard Lock
    final lockAcquired = await _concurrencyGuard.acquireLock(
      entityId: entityId,
      mutationId: id,
      leaseDuration: const Duration(minutes: 2),
    );

    if (!lockAcquired) {
      debugPrint('SyncEngine: Entity $entityId is locked by another active mutation. Skipping item $id.');
      return false;
    }

    try {
      if (_isShuttingDown) return false;

      if (_isRunningBackgroundPolling) {
        await assertReplayOwnership();
      }

      // Mark IN_FLIGHT
      await _db.update(
        'sync_queue', 
        {'status': 'IN_FLIGHT', 'updated_at': DateTime.now().millisecondsSinceEpoch}, 
        where: 'id = ?', 
        whereArgs: [id],
      );

      final uri = Uri.parse('$_supabaseUrl/rest/v1/$entity');
      final headers = {
        'Authorization': 'Bearer $_supabaseAnonKey',
        'apikey': _supabaseAnonKey,
        'Content-Type': 'application/json',
        'Prefer': 'return=minimal',
      };

      http.Response response;

      final MutationType opType;
      try {
        opType = MutationTypeConverter.fromSerialized(opTypeStr);
      } catch (e) {
        await _deadLetterItem(item, 'INVALID_OPERATION_TYPE', e.toString());
        return false;
      }

      switch (opType) {
        case MutationType.create:
          response = await _httpClient.post(uri, headers: headers, body: payloadStr);
          break;
        case MutationType.update:
        case MutationType.move:
          final String entityId = item['entity_id'];
          final updateUri = Uri.parse('$_supabaseUrl/rest/v1/$entity?id=eq.$entityId');
          response = await _httpClient.patch(updateUri, headers: headers, body: payloadStr);
          break;
        case MutationType.delete:
          final String entityId = item['entity_id'];
          final deleteUri = Uri.parse('$_supabaseUrl/rest/v1/$entity?id=eq.$entityId');
          response = await _httpClient.delete(deleteUri, headers: headers);
          break;
      }

      // Handle Response Codes
      if (response.statusCode >= 200 && response.statusCode < 300) {
        await _db.update(
          'sync_queue', 
          {'status': 'COMPLETED', 'updated_at': DateTime.now().millisecondsSinceEpoch}, 
          where: 'id = ?', 
          whereArgs: [id],
        );
        fieldInstrumentation?.recordReplayLatency(id, DateTime.now().difference(opStartTime));
        return true;
      } else if (response.statusCode == 429 || response.statusCode == 503) {
        await _tripCircuitBreaker();
        fieldInstrumentation?.recordNetworkQualityState(id, 'THROTTLED/UNAVAILABLE', 'HTTP_${response.statusCode}: ${response.body}');
        await _handleFailure(item, 'HTTP_${response.statusCode}', response.body);
        return false;
      } else if (response.statusCode == 400 || response.statusCode == 422) {
        await _deadLetterItem(item, 'HTTP_${response.statusCode}', response.body);
        return false;
      } else {
        await _handleFailure(item, 'HTTP_${response.statusCode}', response.body);
        return false;
      }
    } on ReplayOwnershipException catch (e) {
      debugPrint('SyncEngine: Yielding operation $id due to lost replay ownership: $e');
      return false;
    } on SocketException catch (e) {
      fieldInstrumentation?.recordNetworkQualityState(id, 'OFFLINE/UNSTABLE', e.toString());
      await _handleFailure(item, 'NETWORK_ERROR', e.toString());
      return false;
    } catch (e, stack) {
      fieldInstrumentation?.recordFatalCrash('SyncEngine_dispatchOperation', e, stack, mutationId: id);
      fieldInstrumentation?.recordNetworkQualityState(id, 'UNKNOWN', e.toString());
      await _handleFailure(item, 'UNEXPECTED_ERROR', '$e\n$stack');
      return false;
    } finally {
      await _concurrencyGuard.releaseLock(entityId: entityId, mutationId: id);
    }
  }

  Future<void> _tripCircuitBreaker() async {
    _isCircuitBreakerTripped = true;
    final resetTime = DateTime.now().add(const Duration(seconds: 60));
    _circuitBreakerResetTime = resetTime;
    try {
      await _db.insert('sync_circuit_breaker', {
        'id': 1,
        'is_tripped': 1,
        'reset_at': resetTime.millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    } catch (e) {
      debugPrint('SyncEngine: Failed to trip circuit breaker in DB: $e');
    }
    debugPrint('SyncEngine: Circuit breaker tripped. Pausing queue for 60s.');
  }

  Future<void> resetCircuitBreaker() async {
    _isCircuitBreakerTripped = false;
    _circuitBreakerResetTime = null;
    try {
      await _db.insert('sync_circuit_breaker', {
        'id': 1,
        'is_tripped': 0,
        'reset_at': 0,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    } catch (e) {
      debugPrint('SyncEngine: Failed to reset circuit breaker in DB: $e');
    }
    debugPrint('SyncEngine: Circuit breaker manually reset.');
  }

  Future<void> _handleFailure(Map<String, dynamic> item, String errorCode, String errorMessage) async {
    final String id = item['id'];
    final int currentRetries = item['retry_count'];

    if (currentRetries >= 10) {
      await _deadLetterItem(item, 'MAX_RETRIES_EXCEEDED', errorMessage);
      return;
    }

    final int baseBackoff = 2000;
    final int maxBackoff = 3600000;
    final num calculatedBackoff = min(maxBackoff, baseBackoff * pow(2, currentRetries));
    final int jitteredSleep = Random().nextInt(calculatedBackoff.toInt() + 1);
    final int nextRetryAt = DateTime.now().millisecondsSinceEpoch + jitteredSleep;

    await _db.update(
      'sync_queue',
      {
        'status': 'FAILED',
        'retry_count': currentRetries + 1,
        'next_retry_at': nextRetryAt,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [id],
    );

    debugPrint('SyncEngine: Item $id failed ($errorCode). Backoff scheduled in ${jitteredSleep}ms.');
  }

  Future<void> _deadLetterItem(Map<String, dynamic> item, String errorCode, String errorMessage) async {
    final String id = item['id'];
    final now = DateTime.now().millisecondsSinceEpoch;

    await _db.transaction((txn) async {
      await txn.insert('sync_dead_letters', {
        'id': const Uuid().v4(),
        'sync_queue_id': id,
        'entity_name': item['entity_name'],
        'entity_id': item['entity_id'],
        'payload': item['payload'],
        'error_code': errorCode,
        'error_message': errorMessage,
        'failed_at': now,
      });

      await txn.update(
        'sync_queue', 
        {'status': 'DEAD_LETTER', 'updated_at': now}, 
        where: 'id = ?', 
        whereArgs: [id],
      );
    });

    debugPrint('SyncEngine: Poison pill $id moved to Dead Letter Queue.');
  }
}

