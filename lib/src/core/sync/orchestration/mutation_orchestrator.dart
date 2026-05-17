import 'dart:async';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:grid_app/src/core/sync/concurrency/entity_concurrency_guard.dart';
import 'package:grid_app/src/core/sync/orchestration/idempotency_registry.dart';
import 'package:grid_app/src/core/sync/orchestration/mutation_context.dart';
import 'package:grid_app/src/core/sync/orchestration/optimistic_rollback_manager.dart';
import 'package:grid_app/src/core/sync/orchestration/sync_engine_outbox.dart';

final mutationOrchestratorProvider = Provider<MutationOrchestrator>((ref) {
  return MutationOrchestratorImpl(
    concurrencyGuard: ref.watch(entityConcurrencyGuardProvider),
    outboxEngine: ref.watch(syncEngineOutboxProvider),
    idempotencyRegistry: ref.watch(idempotencyRegistryProvider),
    rollbackManager: ref.watch(optimisticRollbackManagerProvider),
  );
});

abstract class MutationOrchestrator {
  Future<MutationStatus> executeMutation<T>({
    required String entityId,
    required String entityType,
    required MutationType type,
    required T payload,
    required Future<T> Function(T payload, String idempotencyKey) remoteOperation,
    required void Function(T payload) optimisticUpdate,
    required T Function() getCurrentState,
    required void Function(T restoredState) onRollback,
    Duration lockTimeout = const Duration(seconds: 30),
  });
}

// Using SnapshotWrapper from optimistic_rollback_manager.dart

class MutationOrchestratorImpl implements MutationOrchestrator {
  final EntityConcurrencyGuard _concurrencyGuard;
  final SyncEngineOutbox _outboxEngine;
  final IdempotencyRegistry _idempotencyRegistry;
  final OptimisticRollbackManager _rollbackManager;
  final Uuid _uuid = const Uuid();

  MutationOrchestratorImpl({
    required EntityConcurrencyGuard concurrencyGuard,
    required SyncEngineOutbox outboxEngine,
    required IdempotencyRegistry idempotencyRegistry,
    required OptimisticRollbackManager rollbackManager,
  })  : _concurrencyGuard = concurrencyGuard,
        _outboxEngine = outboxEngine,
        _idempotencyRegistry = idempotencyRegistry,
        _rollbackManager = rollbackManager;

  @override
  Future<MutationStatus> executeMutation<T>({
    required String entityId,
    required String entityType,
    required MutationType type,
    required T payload,
    required Future<T> Function(T payload, String idempotencyKey) remoteOperation,
    required void Function(T payload) optimisticUpdate,
    required T Function() getCurrentState,
    required void Function(T restoredState) onRollback,
    Duration lockTimeout = const Duration(seconds: 30),
  }) async {
    final mutationId = _uuid.v4();

    String payloadPredicate;
    if (payload is String) {
      payloadPredicate = payload;
    } else if (payload is Map) {
      payloadPredicate = jsonEncode(payload);
    } else {
      try {
        payloadPredicate = jsonEncode((payload as dynamic).toJson());
      } catch (_) {
        payloadPredicate = payload.hashCode.toString();
      }
    }
    final idempotencyKey = _idempotencyRegistry.generateKey(entityId, MutationTypeConverter.toSerialized(type), payloadPredicate);

    // 1. Concurrency Verification & Lock Acquisition
    final lockAcquired = await _concurrencyGuard.acquireLock(
      entityId: entityId,
      mutationId: mutationId,
      leaseDuration: lockTimeout,
    );

    if (!lockAcquired) {
      throw ConcurrentMutationException('Entity $entityId is currently locked by an inflight mutation.');
    }

    // 2. Capture Snapshot & Create Context
    final previousState = getCurrentState();
    final context = MutationContext<T>(
      mutationId: mutationId,
      entityId: entityId,
      entityType: entityType,
      type: type,
      payload: payload,
      previousState: previousState,
      idempotencyKey: idempotencyKey,
      createdAt: DateTime.now().toUtc(),
    );

    // 3. Register Snapshot for Rollback Protection
    await _rollbackManager.registerSnapshot(
      entityId: entityId,
      entityType: entityType,
      mutationId: mutationId,
      snapshotState: SnapshotWrapper(previousState),
      rollbackCallback: (wrapper) => onRollback((wrapper as SnapshotWrapper).state as T),
    );

    // 4. Apply Optimistic Update Local Memory
    try {
      optimisticUpdate(payload);
    } catch (e) {
      await _concurrencyGuard.releaseLock(entityId: entityId, mutationId: mutationId);
      await _rollbackManager.discardSnapshot(entityId: entityId, mutationId: mutationId);
      rethrow;
    }

    // 5. Enqueue Outbox Persistence (SQLite)
    await _outboxEngine.enqueue(context);

    // 6. Asynchronous Remote Execution (Non-blocking for UI)
    _executeRemotePhase<T>(context, remoteOperation).ignore();

    return MutationStatus.pending;
  }

  Future<void> _executeRemotePhase<T>(
    MutationContext<T> context,
    Future<T> Function(T payload, String idempotencyKey) remoteOperation,
  ) async {
    try {
      await _outboxEngine.updateStatus(context.mutationId, MutationStatus.inflight);

      await remoteOperation(context.payload, context.idempotencyKey);

      // Commit operation
      await _outboxEngine.dequeue(context.mutationId);
      await _rollbackManager.commitSnapshot(entityId: context.entityId, mutationId: context.mutationId);
      await _concurrencyGuard.releaseLock(entityId: context.entityId, mutationId: context.mutationId);
      await _idempotencyRegistry.recordSuccessfulExecution(context.idempotencyKey);
    } on TimeoutException catch (_) {
      // Network timeout - leave in outbox for background sync retry engine
      await _outboxEngine.updateStatus(context.mutationId, MutationStatus.pending);
      await _concurrencyGuard.releaseLock(entityId: context.entityId, mutationId: context.mutationId);
    } on NonRetriableSyncException catch (e) {
      // 400/403/409 Fatal Conflicts - Trigger Cascading Rollback
      await _rollbackManager.executeRollback(entityId: context.entityId, failedMutationId: context.mutationId);
      await _outboxEngine.markFailed(context.mutationId, e.toString());
      await _concurrencyGuard.releaseLock(entityId: context.entityId, mutationId: context.mutationId);
    } catch (e) {
      // Generic retriable failure (e.g. 503, SocketException)
      await _outboxEngine.updateStatus(context.mutationId, MutationStatus.pending);
      await _concurrencyGuard.releaseLock(entityId: context.entityId, mutationId: context.mutationId);
    }
  }
}

class ConcurrentMutationException implements Exception {
  final String message;
  ConcurrentMutationException(this.message);
  @override
  String toString() => 'ConcurrentMutationException: $message';
}

class NonRetriableSyncException implements Exception {
  final String message;
  final int statusCode;
  NonRetriableSyncException(this.message, this.statusCode);
  @override
  String toString() => 'NonRetriableSyncException [$statusCode]: $message';
}
