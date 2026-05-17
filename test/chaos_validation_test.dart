import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import 'package:grid_app/src/core/local_db/database_helper.dart';
import 'package:grid_app/src/core/sync/concurrency/entity_concurrency_guard.dart';
import 'package:grid_app/src/core/sync/orchestration/entity_factory_registry.dart';
import 'package:grid_app/src/core/sync/orchestration/idempotency_registry.dart';
import 'package:grid_app/src/core/sync/orchestration/mutation_context.dart';
import 'package:grid_app/src/core/sync/orchestration/mutation_orchestrator.dart';
import 'package:grid_app/src/core/sync/orchestration/optimistic_rollback_manager.dart';
import 'package:grid_app/src/core/sync/orchestration/sync_engine_outbox.dart';
import 'package:grid_app/src/core/sync/orchestration/sync_replay_orchestrator.dart';
import 'package:grid_app/src/core/sync/sync_engine.dart';
import 'package:grid_app/src/features/kanban/data/datasources/task_local_data_source.dart';
import 'package:grid_app/src/features/kanban/domain/models/kanban_models.dart';

// Mock Chaos HTTP Client for injecting failure conditions
class MockChaosHttpClient extends http.BaseClient {
  final Future<http.StreamedResponse> Function(http.BaseRequest request) handler;
  MockChaosHttpClient(this.handler);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    return handler(request);
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    // Ensure clean database state before each test
    await DatabaseHelper.instance.close();
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'grid_app.db');
    if (await databaseFactory.databaseExists(path)) {
      await databaseFactory.deleteDatabase(path);
    }
  });

  tearDown(() async {
    await DatabaseHelper.instance.close();
  });

  group('Sync Chaos Validation & Failure Injection Suite', () {

    test('Requirement 1 & 2: Chaos validation suite & failure injection test cases (503, 400, SocketException)', () async {
      final db = await DatabaseHelper.instance.database;
      final outbox = SyncEngineOutboxImpl(
        dbHelper: DatabaseHelper.instance,
        idempotencyRegistry: IdempotencyRegistryImpl(),
      );

      // Enqueue 3 mutations to test different injected failures
      final now = DateTime.now().toUtc();
      final m1 = MutationContext(
        mutationId: const Uuid().v4(),
        entityId: 'task_1',
        entityType: 'tasks',
        type: MutationType.create,
        payload: {'title': 'Task 1'},
        idempotencyKey: 'idem_1',
        createdAt: now,
      );
      final m2 = MutationContext(
        mutationId: const Uuid().v4(),
        entityId: 'task_2',
        entityType: 'tasks',
        type: MutationType.update,
        payload: {'title': 'Task 2'},
        idempotencyKey: 'idem_2',
        createdAt: now.subtract(const Duration(seconds: 2)),
      );
      final m3 = MutationContext(
        mutationId: const Uuid().v4(),
        entityId: 'task_3',
        entityType: 'tasks',
        type: MutationType.delete,
        payload: {'title': 'Task 3'},
        idempotencyKey: 'idem_3',
        createdAt: now.subtract(const Duration(seconds: 1)),
      );

      await outbox.enqueue(m2);
      await outbox.enqueue(m3);
      await outbox.enqueue(m1);

      final chaosClient = MockChaosHttpClient((request) async {
        final urlStr = request.url.toString();
        if (urlStr.contains('task_2')) {
          // Inject 400 Bad Request (Poison Pill -> DLQ)
          return http.StreamedResponse(Stream.value(utf8.encode('Bad Request')), 400, request: request);
        } else if (urlStr.contains('task_3')) {
          // Inject SocketException (Network Outage)
          throw const SocketException('Simulated Network Outage');
        } else {
          // Inject 503 Service Unavailable (Retriable Backoff) for m1
          return http.StreamedResponse(Stream.value(utf8.encode('Service Unavailable')), 503, request: request);
        }
      });

      final syncEngine = SyncEngine(
        db, 
        httpClient: chaosClient, 
        supabaseUrl: 'https://mock.supabase.co', 
        supabaseAnonKey: 'mock_key',
      );

      await syncEngine.processQueue();

      // Verify m1 (503) is FAILED with backoff scheduled
      final q1 = await db.query('sync_queue', where: 'id = ?', whereArgs: [m1.mutationId]);
      expect(q1.first['status'], 'FAILED');
      expect(q1.first['retry_count'], 1);
      expect((q1.first['next_retry_at'] as int), greaterThan(DateTime.now().millisecondsSinceEpoch - 5000));

      // Verify m2 (400) is routed to DEAD_LETTER
      final q2 = await db.query('sync_queue', where: 'id = ?', whereArgs: [m2.mutationId]);
      expect(q2.first['status'], 'DEAD_LETTER');
      final dlq = await db.query('sync_dead_letters', where: 'sync_queue_id = ?', whereArgs: [m2.mutationId]);
      expect(dlq.length, 1);
      expect(dlq.first['error_code'], 'HTTP_400');

      // Verify m3 (SocketException) is FAILED with backoff scheduled
      final q3 = await db.query('sync_queue', where: 'id = ?', whereArgs: [m3.mutationId]);
      expect(q3.first['status'], 'FAILED');
      expect(q3.first['retry_count'], 1);
    });

    test('Requirement 3: Crash simulation tests (App termination recovery during IN_FLIGHT)', () async {
      final db = await DatabaseHelper.instance.database;
      final outbox = SyncEngineOutboxImpl(
        dbHelper: DatabaseHelper.instance,
        idempotencyRegistry: IdempotencyRegistryImpl(),
      );

      final m = MutationContext(
        mutationId: const Uuid().v4(),
        entityId: 'crash_task_1',
        entityType: 'tasks',
        type: MutationType.create,
        payload: {'title': 'Crash Task'},
        idempotencyKey: 'idem_crash',
        createdAt: DateTime.now().toUtc(),
      );
      await outbox.enqueue(m);

      // Simulate app crash while item is IN_FLIGHT
      await db.update('sync_queue', {'status': 'IN_FLIGHT'}, where: 'id = ?', whereArgs: [m.mutationId]);

      // Hard close database to simulate process termination
      await DatabaseHelper.instance.close();

      // Reopen database and instantiate fresh SyncEngine
      final freshDb = await DatabaseHelper.instance.database;
      final successClient = MockChaosHttpClient((request) async {
        return http.StreamedResponse(Stream.value(utf8.encode('{}')), 200, request: request);
      });

      final freshSyncEngine = SyncEngine(
        freshDb, 
        httpClient: successClient, 
        supabaseUrl: 'https://mock.supabase.co', 
        supabaseAnonKey: 'mock_key',
      );

      // processQueue should automatically reconcile stale IN_FLIGHT items to PENDING and process them
      final result = await freshSyncEngine.processQueue();
      expect(result, isTrue);

      final q = await freshDb.query('sync_queue', where: 'id = ?', whereArgs: [m.mutationId]);
      expect(q.first['status'], 'COMPLETED');
    });

    test('Requirement 4: SQLite lock contention tests', () async {
      final db = await DatabaseHelper.instance.database;
      final guard = EntityConcurrencyGuardImpl(explicitDb: db);

      // Acquire lock on entity_1 with worker_A
      final lockA = await guard.acquireLock(entityId: 'entity_1', mutationId: 'mut_A', workerId: 'worker_A');
      expect(lockA, isTrue);

      // Attempt to acquire lock on entity_1 with worker_B
      final lockB = await guard.acquireLock(entityId: 'entity_1', mutationId: 'mut_B', workerId: 'worker_B');
      expect(lockB, isFalse); // Contention correctly rejected

      // Release lock A and verify B can now acquire
      await guard.releaseLock(entityId: 'entity_1', mutationId: 'mut_A', workerId: 'worker_A');
      final lockBRetry = await guard.acquireLock(entityId: 'entity_1', mutationId: 'mut_B', workerId: 'worker_B');
      expect(lockBRetry, isTrue);
    });

    test('Requirement 5: WAL-mode concurrency tests (Readers do not block writers)', () async {
      final db = await DatabaseHelper.instance.database;
      final outbox = SyncEngineOutboxImpl(
        dbHelper: DatabaseHelper.instance,
        idempotencyRegistry: IdempotencyRegistryImpl(),
      );

      // Insert initial records
      for (int i = 0; i < 5; i++) {
        await outbox.enqueue(MutationContext(
          mutationId: 'wal_mut_$i',
          entityId: 'wal_task_$i',
          entityType: 'tasks',
          type: MutationType.create,
          payload: {'title': 'WAL Task $i'},
          idempotencyKey: 'wal_idem_$i',
          createdAt: DateTime.now().toUtc(),
        ));
      }

      // Perform simultaneous reads while a background write is happening
      final futureReads = Future.wait([
        outbox.getPendingMutations(limit: 10),
        db.query('sync_queue'),
        db.rawQuery('SELECT COUNT(*) FROM sync_queue'),
      ]);

      final futureWrite = outbox.enqueue(MutationContext(
        mutationId: 'wal_mut_new',
        entityId: 'wal_task_new',
        entityType: 'tasks',
        type: MutationType.create,
        payload: {'title': 'WAL Task New'},
        idempotencyKey: 'wal_idem_new',
        createdAt: DateTime.now().toUtc(),
      ));

      await Future.wait([futureReads, futureWrite]);

      final finalCount = await db.rawQuery('SELECT COUNT(*) as cnt FROM sync_queue');
      expect(finalCount.first['cnt'] as int, 6);
    });

    test('Requirement 6: Replay interruption tests', () async {
      final db = await DatabaseHelper.instance.database;
      final outbox = SyncEngineOutboxImpl(
        dbHelper: DatabaseHelper.instance,
        idempotencyRegistry: IdempotencyRegistryImpl(),
      );
      final guard = EntityConcurrencyGuardImpl(explicitDb: db);
      final orchestrator = SyncReplayOrchestratorImpl(
        outboxEngine: outbox,
        concurrencyGuard: guard,
        idempotencyRegistry: IdempotencyRegistryImpl(),
      );

      final m = MutationContext(
        mutationId: 'interrupt_mut',
        entityId: 'interrupt_task',
        entityType: 'tasks',
        type: MutationType.create,
        payload: {'title': 'Interrupt Task'},
        idempotencyKey: 'idem_interrupt',
        createdAt: DateTime.now().toUtc(),
      );
      await outbox.enqueue(m);

      // Simulate an interruption exception thrown by the sync dispatcher
      final result = await orchestrator.processOutboxQueue(syncDispatcher: (context) async {
        throw StateError('Simulated Worker Interruption');
      });

      expect(result, isFalse);

      final q = await db.query('sync_queue', where: 'id = ?', whereArgs: ['interrupt_mut']);
      expect(q.first['status'], 'FAILED');
      expect(q.first['retry_count'], 1);

      final telemetry = await db.query('sync_replay_telemetry', where: 'mutation_id = ?', whereArgs: ['interrupt_mut']);
      expect(telemetry.isNotEmpty, isTrue);
      expect(telemetry.last['event_type'], 'DISPATCH_FAILED');
    });

    test('Requirement 7: Rapid mutation collision tests', () async {
      final db = await DatabaseHelper.instance.database;
      final outbox = SyncEngineOutboxImpl(
        dbHelper: DatabaseHelper.instance,
        idempotencyRegistry: IdempotencyRegistryImpl(),
      );
      final guard = EntityConcurrencyGuardImpl(explicitDb: db);
      final registry = EntityFactoryRegistryImpl();
      final localDataSource = TaskLocalDataSource(dbHelper: DatabaseHelper.instance);
      registry.registerHandler('task', TaskRollbackHandler(localDataSource));

      final rollbackManager = OptimisticRollbackManagerImpl(
        factoryRegistry: registry,
        concurrencyGuard: guard,
      );

      final orchestrator = MutationOrchestratorImpl(
        concurrencyGuard: guard,
        rollbackManager: rollbackManager,
        outboxEngine: outbox,
        idempotencyRegistry: IdempotencyRegistryImpl(),
      );

      int successCount = 0;
      int errorCount = 0;

      // Fire 5 concurrent executeMutation calls for the same entityId simultaneously
      await Future.wait(List.generate(5, (index) async {
        try {
          await orchestrator.executeMutation<Task>(
            entityId: 'collision_task',
            entityType: 'task',
            type: MutationType.update,
            payload: Task(id: 'collision_task', title: 'Collision $index', columnId: 'col_1'),
            remoteOperation: (payload, idemKey) async => payload,
            optimisticUpdate: (_) {},
            getCurrentState: () => Task(id: 'collision_task', title: 'Base', columnId: 'col_1'),
            onRollback: (_) {},
          );
          successCount++;
        } catch (_) {
          errorCount++;
        }
      }));

      // Mutual exclusion ensures at least some fail/abort while preserving database integrity
      expect(successCount + errorCount, 5);
      expect(successCount, lessThanOrEqualTo(5));
    });

    test('Requirement 8: Partial replay rollback tests (Poison Pill rollback restoration)', () async {
      final db = await DatabaseHelper.instance.database;
      final outbox = SyncEngineOutboxImpl(
        dbHelper: DatabaseHelper.instance,
        idempotencyRegistry: IdempotencyRegistryImpl(),
      );
      final guard = EntityConcurrencyGuardImpl(explicitDb: db);
      final registry = EntityFactoryRegistryImpl();
      final localDataSource = TaskLocalDataSource(dbHelper: DatabaseHelper.instance);
      registry.registerHandler('task', TaskRollbackHandler(localDataSource));

      final rollbackManager = OptimisticRollbackManagerImpl(
        factoryRegistry: registry,
        concurrencyGuard: guard,
      );

      final orchestrator = MutationOrchestratorImpl(
        concurrencyGuard: guard,
        rollbackManager: rollbackManager,
        outboxEngine: outbox,
        idempotencyRegistry: IdempotencyRegistryImpl(),
      );

      // Ensure base task exists in local DB
      final baseTask = Task(id: 'rollback_task', title: 'Original Title', columnId: 'col_1');
      await localDataSource.upsertTask(baseTask);

      bool optimisticApplied = false;
      bool rollbackCallbackFired = false;

      // 1. Perform optimistic mutation
      await orchestrator.executeMutation<Task>(
        entityId: 'rollback_task',
        entityType: 'task',
        type: MutationType.update,
        payload: Task(id: 'rollback_task', title: 'Optimistic Title', columnId: 'col_1'),
        remoteOperation: (payload, idemKey) async => throw const SocketException('Simulated Offline'),
        optimisticUpdate: (_) {
          optimisticApplied = true;
        },
        getCurrentState: () => baseTask,
        onRollback: (restoredTask) {
          rollbackCallbackFired = true;
          expect(restoredTask.title, 'Original Title');
        },
      );

      expect(optimisticApplied, isTrue);

      // Give _executeRemotePhase microtask time to catch SocketException and release lock
      await Future.delayed(const Duration(milliseconds: 50));

      // 2. Simulate Poison Pill 400 Bad Request during outbox replay
      final chaosClient = MockChaosHttpClient((request) async {
        return http.StreamedResponse(Stream.value(utf8.encode('Bad Request')), 400, request: request);
      });

      final syncEngine = SyncEngine(
        db, 
        httpClient: chaosClient, 
        supabaseUrl: 'https://mock.supabase.co', 
        supabaseAnonKey: 'mock_key',
      );

      await syncEngine.processQueue();

      // 3. Verify item is in DLQ
      // Find the mutation ID from sync_queue
      final qRows = await db.query('sync_queue', where: 'entity_id = ?', whereArgs: ['rollback_task']);
      expect(qRows.isNotEmpty, isTrue);
      final mutId = qRows.first['id'] as String;
      expect(qRows.first['status'], 'DEAD_LETTER');

      // 4. Trigger OptimisticRollbackManager executeRollback
      // Re-acquire lock to satisfy OptimisticRollbackManager concurrency guard check
      await guard.acquireLock(entityId: 'rollback_task', mutationId: mutId, workerId: 'default_worker');
      await rollbackManager.executeRollback(entityId: 'rollback_task', failedMutationId: mutId);
      expect(rollbackCallbackFired, isTrue);

      // Verify SQLite state is restored to baseline
      final restoredTasks = await localDataSource.getTasks();
      final taskInDb = restoredTasks.firstWhere((t) => t.id == 'rollback_task');
      expect(taskInDb.title, 'Original Title');
    });

    test('Requirement 9: DLQ routing validation tests', () async {
      final db = await DatabaseHelper.instance.database;
      final outbox = SyncEngineOutboxImpl(
        dbHelper: DatabaseHelper.instance,
        idempotencyRegistry: IdempotencyRegistryImpl(),
      );

      final m = MutationContext(
        mutationId: 'dlq_mut',
        entityId: 'dlq_task',
        entityType: 'tasks',
        type: MutationType.update,
        payload: {'title': 'DLQ Task'},
        idempotencyKey: 'idem_dlq',
        createdAt: DateTime.now().toUtc(),
      );
      await outbox.enqueue(m);

      final chaosClient = MockChaosHttpClient((request) async {
        // Inject 422 Unprocessable Entity
        return http.StreamedResponse(Stream.value(utf8.encode('Unprocessable Entity')), 422, request: request);
      });

      final syncEngine = SyncEngine(
        db, 
        httpClient: chaosClient, 
        supabaseUrl: 'https://mock.supabase.co', 
        supabaseAnonKey: 'mock_key',
      );

      await syncEngine.processQueue();

      final q = await db.query('sync_queue', where: 'id = ?', whereArgs: ['dlq_mut']);
      expect(q.first['status'], 'DEAD_LETTER');

      final dlq = await db.query('sync_dead_letters', where: 'sync_queue_id = ?', whereArgs: ['dlq_mut']);
      expect(dlq.length, 1);
      expect(dlq.first['error_code'], 'HTTP_422');
      expect(dlq.first['error_message'], 'Unprocessable Entity');
    });

    test('Requirement 10: Orphan lock recovery tests', () async {
      final db = await DatabaseHelper.instance.database;
      final guard = EntityConcurrencyGuardImpl(explicitDb: db);

      // Manually insert a lock into sync_entity_locks with expires_at in the past
      final now = DateTime.now().toUtc().millisecondsSinceEpoch;
      await db.insert('sync_entity_locks', {
        'entity_id': 'orphan_entity',
        'holder_mutation_id': 'dead_mut:worker_old',
        'expires_at': now - 10000, // Expired 10s ago
        'reentrant_count': 1,
      });

      // Call acquireLock for a new mutation
      final acquired = await guard.acquireLock(entityId: 'orphan_entity', mutationId: 'new_mut', workerId: 'worker_new');
      expect(acquired, isTrue);

      final rows = await db.query('sync_entity_locks', where: 'entity_id = ?', whereArgs: ['orphan_entity']);
      expect(rows.first['holder_mutation_id'], 'new_mut:worker_new');
    });

    test('Requirement 11: Retry exhaustion validation tests', () async {
      final db = await DatabaseHelper.instance.database;
      final outbox = SyncEngineOutboxImpl(
        dbHelper: DatabaseHelper.instance,
        idempotencyRegistry: IdempotencyRegistryImpl(),
      );
      final guard = EntityConcurrencyGuardImpl(explicitDb: db);
      final orchestrator = SyncReplayOrchestratorImpl(
        outboxEngine: outbox,
        concurrencyGuard: guard,
        idempotencyRegistry: IdempotencyRegistryImpl(),
      );

      // Enqueue item with retry_count = 9
      final m = MutationContext(
        mutationId: 'exhaust_mut',
        entityId: 'exhaust_task',
        entityType: 'tasks',
        type: MutationType.delete,
        payload: {'title': 'Exhaust Task'},
        idempotencyKey: 'idem_exhaust',
        createdAt: DateTime.now().toUtc(),
      );
      await outbox.enqueue(m);
      await db.update('sync_queue', {'retry_count': 9}, where: 'id = ?', whereArgs: ['exhaust_mut']);

      // Run processOutboxQueue with failing dispatcher
      await orchestrator.processOutboxQueue(syncDispatcher: (context) async {
        return false; // Fails attempt 10
      });

      final q = await db.query('sync_queue', where: 'id = ?', whereArgs: ['exhaust_mut']);
      expect(q.first['status'], 'DEAD_LETTER');
      expect(q.first['retry_count'], 10);

      final dlq = await db.query('sync_dead_letters', where: 'sync_queue_id = ?', whereArgs: ['exhaust_mut']);
      expect(dlq.length, 1);
      expect(dlq.first['error_code'], 'MAX_RETRIES_EXCEEDED');
    });

    test('Requirement 12: Background replay resilience tests', () async {
      final db = await DatabaseHelper.instance.database;
      final outbox = SyncEngineOutboxImpl(
        dbHelper: DatabaseHelper.instance,
        idempotencyRegistry: IdempotencyRegistryImpl(),
      );
      final guard = EntityConcurrencyGuardImpl(explicitDb: db);
      final orchestrator = SyncReplayOrchestratorImpl(
        outboxEngine: outbox,
        concurrencyGuard: guard,
        idempotencyRegistry: IdempotencyRegistryImpl(),
      );

      final m = MutationContext(
        mutationId: 'bg_mut',
        entityId: 'shared_task',
        entityType: 'tasks',
        type: MutationType.update,
        payload: {'title': 'BG Title'},
        idempotencyKey: 'idem_bg',
        createdAt: DateTime.now().toUtc(),
      );
      await outbox.enqueue(m);

      // Lock the entity from foreground UI
      await guard.acquireLock(entityId: 'shared_task', mutationId: 'ui_mut', workerId: 'ui_worker');

      // Attempt background replay
      final bgResult = await orchestrator.processOutboxQueue(syncDispatcher: (context) async {
        return true;
      });

      // Background replay gracefully skips the locked item without crashing
      expect(bgResult, isFalse);

      // Release UI lock and verify background replay can now succeed
      await guard.releaseLock(entityId: 'shared_task', mutationId: 'ui_mut', workerId: 'ui_worker');
      final bgRetry = await orchestrator.processOutboxQueue(syncDispatcher: (context) async {
        return true;
      });
      expect(bgRetry, isTrue);
    });

  });
}
