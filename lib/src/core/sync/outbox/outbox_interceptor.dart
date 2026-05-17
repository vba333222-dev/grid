import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import 'dart:convert';
import '../orchestration/mutation_context.dart';

/// Middleware intercepting local repository mutations to ensure atomic
/// transactional boundaries between business table modifications and sync queue enqueueing.
class OutboxInterceptor {
  final Database _db;

  OutboxInterceptor(this._db);

  /// Executes a business mutation and enqueues the sync operation atomically.
  Future<void> executeMutation({
    required MutationType operationType,
    required String entityName,
    required String entityId,
    required Map<String, dynamic> businessData,
    required Future<void> Function(Transaction txn) localWriteOperation,
    int priority = 50,
    String? dependencyId,
  }) async {
    await _db.transaction((txn) async {
      // 1. Execute local business table modifications
      await localWriteOperation(txn);

      // 2. Enqueue outbox sync operation
      final syncId = const Uuid().v4();
      final now = DateTime.now().millisecondsSinceEpoch;

      await txn.insert('sync_queue', {
        'id': syncId,
        'operation_type': MutationTypeConverter.toSerialized(operationType),
        'entity_name': entityName,
        'entity_id': entityId,
        'payload': jsonEncode(businessData),
        'priority': priority,
        'status': 'PENDING',
        'created_at': now,
        'updated_at': now,
        'retry_count': 0,
        'next_retry_at': now,
        'dependency_id': dependencyId,
      });
    });
  }
}

