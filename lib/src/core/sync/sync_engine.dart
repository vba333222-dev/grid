import 'package:sqflite/sqflite.dart';
import 'package:flutter/foundation.dart';
import 'dart:math';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import 'concurrency/sync_mutex.dart';
import 'resumable/resumable_upload_manager.dart';

/// Master synchronization orchestrator governing queue processing,
/// distributed mutex locking, exponential backoff with jitter, circuit breaking,
/// and dead letter queue routing.
class SyncEngine {
  final Database _db;
  final http.Client _httpClient;
  late final SyncMutex _mutex;
  late final ResumableUploadManager _resumableManager;
  
  bool _isCircuitBreakerTripped = false;
  DateTime? _circuitBreakerResetTime;

  // Supabase Configuration (Injected via Environment / AppConstants fallback)
  final String _supabaseUrl;
  final String _supabaseAnonKey;

  SyncEngine(
    this._db, {
    http.Client? httpClient,
    String? supabaseUrl,
    String? supabaseAnonKey,
  })  : _httpClient = httpClient ?? http.Client(),
        _supabaseUrl = supabaseUrl ?? const String.fromEnvironment('SUPABASE_URL'),
        _supabaseAnonKey = supabaseAnonKey ?? const String.fromEnvironment('SUPABASE_ANON_KEY') {
    _mutex = SyncMutex(_db);
    _resumableManager = ResumableUploadManager(_db, _httpClient);
  }

  /// Main entrypoint to process the synchronization queue.
  /// Guarantees mutual exclusion and causal dependency ordering.
  Future<bool> processQueue() async {
    // 1. Check Circuit Breaker
    if (_isCircuitBreakerTripped) {
      if (DateTime.now().isBefore(_circuitBreakerResetTime!)) {
        debugPrint('SyncEngine: Circuit breaker active. Aborting sync loop.');
        return false;
      } else {
        _isCircuitBreakerTripped = false; // Reset breaker
      }
    }

    // 2. Acquire Distributed Mutex Lease
    final acquired = await _mutex.acquire();
    if (!acquired) {
      debugPrint('SyncEngine: Mutex lock held by another isolate. Aborting.');
      return false;
    }

    try {
      // 3. Reconcile stale IN_FLIGHT items from past crashes
      await _reconcileStaleInFlightItems();

      // 4. Process Standard JSON Delta Queue
      final bool standardSyncSuccess = await _processStandardQueue();

      // 5. Process Resumable Binary Attachment Queue
      final bool resumableSyncSuccess = await _resumableManager.processPendingUploads(_supabaseUrl, _supabaseAnonKey);

      return standardSyncSuccess && resumableSyncSuccess;
    } catch (e, stack) {
      debugPrint('SyncEngine: Fatal error in processQueue: $e\n$stack');
      return false;
    } finally {
      await _mutex.release();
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
    int batchCount = 0;

    while (true) {
      // Periodic lease renewal
      if (batchCount > 0 && batchCount % 5 == 0) {
        final renewed = await _mutex.renew();
        if (!renewed) {
          debugPrint('SyncEngine: Failed to renew mutex lease. Halting batch.');
          return false;
        }
      }

      // Query next batch of pending operations adhering to causal dependencies
      final List<Map<String, dynamic>> pending = await _db.rawQuery('''
        SELECT q.* FROM sync_queue q
        LEFT JOIN sync_queue parent ON q.dependency_id = parent.id
        WHERE q.status IN ('PENDING', 'FAILED') 
          AND q.next_retry_at <= ?
          AND (q.dependency_id IS NULL OR parent.status = 'COMPLETED')
        ORDER BY q.priority ASC, q.created_at ASC
        LIMIT 10
      ''', [DateTime.now().millisecondsSinceEpoch]);

      if (pending.isEmpty) break; // Queue fully drained

      for (final row in pending) {
        batchCount++;
        final success = await _dispatchOperation(row);
        if (!success) {
          allSuccess = false;
          if (_isCircuitBreakerTripped) return false; // Early exit on total outage
        }
      }
    }

    return allSuccess;
  }

  Future<bool> _dispatchOperation(Map<String, dynamic> item) async {
    final String id = item['id'];
    final String opType = item['operation_type'];
    final String entity = item['entity_name'];
    final String payloadStr = item['payload'];

    try {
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

      switch (opType) {
        case 'INSERT':
          response = await _httpClient.post(uri, headers: headers, body: payloadStr);
          break;
        case 'UPDATE':
          final String entityId = item['entity_id'];
          final updateUri = Uri.parse('$_supabaseUrl/rest/v1/$entity?id=eq.$entityId');
          response = await _httpClient.patch(updateUri, headers: headers, body: payloadStr);
          break;
        case 'DELETE':
          final String entityId = item['entity_id'];
          final deleteUri = Uri.parse('$_supabaseUrl/rest/v1/$entity?id=eq.$entityId');
          response = await _httpClient.delete(deleteUri, headers: headers);
          break;
        default:
          throw ArgumentError('Unsupported operation_type: $opType');
      }

      // Handle Response Codes
      if (response.statusCode >= 200 && response.statusCode < 300) {
        await _db.update(
          'sync_queue', 
          {'status': 'COMPLETED', 'updated_at': DateTime.now().millisecondsSinceEpoch}, 
          where: 'id = ?', 
          whereArgs: [id],
        );
        return true;
      } else if (response.statusCode == 429 || response.statusCode == 503) {
        _tripCircuitBreaker();
        await _handleFailure(item, 'HTTP_${response.statusCode}', response.body);
        return false;
      } else if (response.statusCode == 400 || response.statusCode == 422) {
        // Unrecoverable Poison Pill
        await _deadLetterItem(item, 'HTTP_${response.statusCode}', response.body);
        return false;
      } else {
        await _handleFailure(item, 'HTTP_${response.statusCode}', response.body);
        return false;
      }
    } on SocketException catch (e) {
      await _handleFailure(item, 'NETWORK_ERROR', e.toString());
      return false;
    } catch (e, stack) {
      await _handleFailure(item, 'UNEXPECTED_ERROR', '$e\n$stack');
      return false;
    }
  }

  void _tripCircuitBreaker() {
    _isCircuitBreakerTripped = true;
    _circuitBreakerResetTime = DateTime.now().add(const Duration(seconds: 60));
    debugPrint('SyncEngine: Circuit breaker tripped. Pausing queue for 60s.');
  }

  Future<void> _handleFailure(Map<String, dynamic> item, String errorCode, String errorMessage) async {
    final String id = item['id'];
    final int currentRetries = item['retry_count'];

    if (currentRetries >= 10) {
      await _deadLetterItem(item, 'MAX_RETRIES_EXCEEDED', errorMessage);
      return;
    }

    // Calculate Full Jitter Backoff
    final int baseBackoff = 2000; // 2 seconds
    final int maxBackoff = 3600000; // 1 hour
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
