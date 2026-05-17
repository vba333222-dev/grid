import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';
import '../../local_db/database_helper.dart';

final idempotencyRegistryProvider = Provider<IdempotencyRegistry>((ref) {
  final registry = IdempotencyRegistryImpl();
  ref.onDispose(() {
    registry.dispose();
  });
  return registry;
});

abstract class IdempotencyRegistry {
  String generateKey(String entityId, String action, String payloadPredicate);
  Future<bool> isDuplicate(String idempotencyKey);
  Future<void> recordSuccessfulExecution(String idempotencyKey);
  Future<void> pruneRegistry(Duration retentionPeriod);
  void dispose();
}

class IdempotencyRegistryImpl implements IdempotencyRegistry {
  final Uuid _uuid = const Uuid();
  Timer? _cleanupTimer;

  IdempotencyRegistryImpl() {
    _cleanupTimer = Timer.periodic(const Duration(minutes: 15), (_) {
      pruneRegistry(const Duration(hours: 24));
    });
  }

  @override
  String generateKey(String entityId, String action, String payloadPredicate) {
    final rawString = '$entityId:$action:$payloadPredicate';
    final bytes = utf8.encode(rawString);
    final digest = sha256.convert(bytes);
    return _uuid.v5(Namespace.dns.value, digest.toString());
  }

  @override
  Future<bool> isDuplicate(String idempotencyKey) async {
    final db = await DatabaseHelper.instance.database;
    final result = await db.query(
      'sync_idempotency_registry',
      columns: ['idempotency_key'],
      where: 'idempotency_key = ?',
      whereArgs: [idempotencyKey],
      limit: 1,
    );
    return result.isNotEmpty;
  }

  @override
  Future<void> recordSuccessfulExecution(String idempotencyKey) async {
    final db = await DatabaseHelper.instance.database;
    await db.insert(
      'sync_idempotency_registry',
      {
        'idempotency_key': idempotencyKey,
        'executed_at': DateTime.now().toUtc().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> pruneRegistry(Duration retentionPeriod) async {
    final db = await DatabaseHelper.instance.database;
    final cutoff = DateTime.now().toUtc().subtract(retentionPeriod).millisecondsSinceEpoch;
    await db.delete(
      'sync_idempotency_registry',
      where: 'executed_at < ?',
      whereArgs: [cutoff],
    );
  }

  @override
  void dispose() {
    _cleanupTimer?.cancel();
  }
}
