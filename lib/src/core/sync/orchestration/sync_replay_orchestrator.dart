import 'dart:async';
import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:grid_app/src/core/sync/concurrency/entity_concurrency_guard.dart';
import 'package:grid_app/src/core/sync/orchestration/idempotency_registry.dart';
import 'package:grid_app/src/core/sync/orchestration/mutation_context.dart';
import 'package:grid_app/src/core/sync/orchestration/sync_engine_outbox.dart';

final syncReplayOrchestratorProvider = Provider<SyncReplayOrchestrator>((ref) {
  return SyncReplayOrchestratorImpl(
    outboxEngine: ref.watch(syncEngineOutboxProvider),
    concurrencyGuard: ref.watch(entityConcurrencyGuardProvider),
    idempotencyRegistry: ref.watch(idempotencyRegistryProvider),
  );
});

abstract class SyncReplayOrchestrator {
  Future<bool> processOutboxQueue({required Future<bool> Function(MutationContext) syncDispatcher});
  Duration calculateBackoff(int attempt);
  Future<int> retryAllDeadLetters();
  Future<bool> retrySingleDeadLetter(String deadLetterId);
  Future<void> clearTelemetry({DateTime? before});
}

class SyncReplayOrchestratorImpl implements SyncReplayOrchestrator {
  final SyncEngineOutbox _outboxEngine;
  final EntityConcurrencyGuard _concurrencyGuard;
  final IdempotencyRegistry _idempotencyRegistry;
  final Random _random = Random();

  SyncReplayOrchestratorImpl({
    required SyncEngineOutbox outboxEngine,
    required EntityConcurrencyGuard concurrencyGuard,
    required IdempotencyRegistry idempotencyRegistry,
  })  : _outboxEngine = outboxEngine,
        _concurrencyGuard = concurrencyGuard,
        _idempotencyRegistry = idempotencyRegistry;

  @override
  Future<bool> processOutboxQueue({required Future<bool> Function(MutationContext) syncDispatcher}) async {
    // 0. Reconcile stale inflight mutations / expired leases from past crashes or interrupted workers
    await _outboxEngine.reconcileStaleMutations(const Duration(minutes: 5));

    final pendingItems = await _outboxEngine.getPendingMutations(limit: 20);
    if (pendingItems.isEmpty) return true;

    await _outboxEngine.recordTelemetry('REPLAY_STARTED', null, 'Starting outbox replay for ${pendingItems.length} items');
    bool allSuccessful = true;

    for (final item in pendingItems) {
      // 1. Acquire Outbox Execution Lease (Prevents multi-worker collisions)
      try {
        await _outboxEngine.acquireOutboxLease(item.mutationId, const Duration(minutes: 2));
      } catch (_) {
        continue; // Item already locked by another worker thread/isolate
      }

      // 2. Acquire Entity Concurrency Guard Lock (Replaces passive isLocked check)
      final lockAcquired = await _concurrencyGuard.acquireLock(
        entityId: item.entityId,
        mutationId: item.mutationId,
        leaseDuration: const Duration(minutes: 2),
      );
      if (!lockAcquired) {
        await _outboxEngine.releaseOutboxLease(item.mutationId);
        allSuccessful = false;
        continue; // Skip item; currently locked by active foreground UI mutation or another worker
      }

      try {
        // 3. Verify Idempotency Registry
        final isDup = await _idempotencyRegistry.isDuplicate(item.idempotencyKey);
        if (isDup) {
          await _outboxEngine.dequeue(item.mutationId);
          continue; // Skip duplicate; already processed successfully
        }

        // 4. Dispatch Synchronization Execution
        await _outboxEngine.updateStatus(item.mutationId, MutationStatus.inflight);
        final success = await syncDispatcher(item);

        if (success) {
          await _outboxEngine.dequeue(item.mutationId);
          await _idempotencyRegistry.recordSuccessfulExecution(item.idempotencyKey);
          await _outboxEngine.recordTelemetry('DISPATCH_SUCCESS', item.mutationId, 'Successfully dispatched and dequeued mutation ${item.mutationId}');
        } else {
          allSuccessful = false;
          final newRetryCount = item.retryCount + 1;
          if (newRetryCount >= 10) {
            await _outboxEngine.markFailed(item.mutationId, 'Max retries exceeded ($newRetryCount)', errorCode: 'MAX_RETRIES_EXCEEDED');
            await _outboxEngine.recordTelemetry('DEAD_LETTER', item.mutationId, 'Max retries exceeded ($newRetryCount). Moved to Dead Letter Queue.');
          } else {
            final backoff = calculateBackoff(newRetryCount);
            final nextRetryAt = DateTime.now().add(backoff);
            await _outboxEngine.recordRetry(item.mutationId, newRetryCount, nextRetryAt);
            await _outboxEngine.recordTelemetry('DISPATCH_FAILED', item.mutationId, 'Dispatch failed. Scheduled retry $newRetryCount in ${backoff.inMilliseconds}ms');
          }
        }
      } catch (e) {
        allSuccessful = false;
        final newRetryCount = item.retryCount + 1;
        if (newRetryCount >= 10) {
          await _outboxEngine.markFailed(item.mutationId, 'Fatal exception: $e', errorCode: 'MAX_RETRIES_EXCEEDED');
          await _outboxEngine.recordTelemetry('DEAD_LETTER', item.mutationId, 'Max retries exceeded ($newRetryCount) with exception: $e. Moved to Dead Letter Queue.');
        } else {
          final backoff = calculateBackoff(newRetryCount);
          final nextRetryAt = DateTime.now().add(backoff);
          await _outboxEngine.recordRetry(item.mutationId, newRetryCount, nextRetryAt);
          await _outboxEngine.recordTelemetry('DISPATCH_FAILED', item.mutationId, 'Execution error: $e. Scheduled retry $newRetryCount in ${backoff.inMilliseconds}ms');
        }
      } finally {
        await _concurrencyGuard.releaseLock(entityId: item.entityId, mutationId: item.mutationId);
        await _outboxEngine.releaseOutboxLease(item.mutationId);
      }
    }

    await _outboxEngine.recordTelemetry('REPLAY_COMPLETED', null, 'Finished outbox replay. All successful: $allSuccessful');
    return allSuccessful;
  }

  @override
  Duration calculateBackoff(int attempt) {
    // Exponential backoff with Full Jitter: base * 2^attempt + jitter
    const base = 2000; // 2 seconds
    const maxBackoff = 300000; // 5 minutes
    final calculated = base * pow(2, attempt);
    final sleep = min(maxBackoff, calculated.toInt());
    final jitter = _random.nextInt(sleep ~/ 2 + 1);
    return Duration(milliseconds: sleep + jitter);
  }

  @override
  Future<int> retryAllDeadLetters() async {
    return await _outboxEngine.retryAllDeadLetters();
  }

  @override
  Future<bool> retrySingleDeadLetter(String deadLetterId) async {
    return await _outboxEngine.retrySingleDeadLetter(deadLetterId);
  }

  @override
  Future<void> clearTelemetry({DateTime? before}) async {
    await _outboxEngine.clearTelemetry(before: before);
  }
}
