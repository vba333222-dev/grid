import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../local_db/database_helper.dart';
import '../../observability/app_logger.dart';
import '../orchestration/mutation_context.dart';
import '../orchestration/sync_engine_outbox.dart';
import 'expense_models.dart';

final expenseServiceProvider = Provider<ExpenseService>((ref) {
  return ExpenseService(
    dbHelper: DatabaseHelper.instance,
    outbox: ref.watch(syncEngineOutboxProvider),
    logger: ref.watch(appLoggerProvider),
  );
});

/// Offline-first expense tracking service with durable mutation persistence,
/// replay-safe synchronization, duplicate suppression, and audit-safe history.
class ExpenseService {
  final DatabaseHelper _dbHelper;
  final SyncEngineOutbox _outbox;
  final AppLogger _logger;

  static const int _expenseSyncPriority = 60;
  static const int _approvalSyncPriority = 80;

  ExpenseService({
    required DatabaseHelper dbHelper,
    required SyncEngineOutbox outbox,
    required AppLogger logger,
  })  : _dbHelper = dbHelper,
        _outbox = outbox,
        _logger = logger;

  // ─── Durable Offline Expense Creation ─────────────────────────────────────

  /// Creates an expense entry with WAL-safe persistence, audit logging,
  /// and replay-safe outbox enqueue. Returns the created ExpenseEntry.
  Future<ExpenseEntry> createExpense({
    required String title,
    String? description,
    required double amount,
    String currency = 'USD',
    required ExpenseCategory category,
    required DateTime expenseDate,
    String? receiptPath,
    double? latitude,
    double? longitude,
    String? projectId,
    String? taskId,
  }) async {
    final now = DateTime.now();
    final entryId = const Uuid().v4();

    // Mutation integrity validation
    if (amount <= 0) {
      throw ArgumentError('ExpenseService: Amount must be positive, got $amount');
    }
    if (title.trim().isEmpty) {
      throw ArgumentError('ExpenseService: Title cannot be empty');
    }

    final entry = ExpenseEntry(
      id: entryId,
      title: title.trim(),
      description: description?.trim(),
      amount: amount,
      currency: currency,
      category: category,
      approvalStatus: ExpenseApprovalStatus.draft,
      expenseDate: expenseDate,
      createdAt: now,
      updatedAt: now,
      receiptPath: receiptPath,
      latitude: latitude,
      longitude: longitude,
      projectId: projectId,
      taskId: taskId,
    );

    final db = await _dbHelper.database;

    // WAL-safe transactional persistence + audit log
    await db.transaction((txn) async {
      await txn.insert('expenses', entry.toDbMap());
      await txn.insert('expense_audit_log', ExpenseAuditEntry(
        id: const Uuid().v4(),
        expenseId: entryId,
        action: 'CREATE',
        newValue: jsonEncode(entry.toJson()),
        performedAt: now,
      ).toDbMap());
    });

    // Replay-safe outbox enqueue
    final mutationId = const Uuid().v4();
    await _outbox.enqueue(MutationContext<Map<String, dynamic>>(
      mutationId: mutationId,
      entityId: entryId,
      entityType: 'expenses',
      type: MutationType.create,
      payload: entry.toJson(),
      idempotencyKey: 'expense_create_$entryId',
      createdAt: now,
      priority: _expenseSyncPriority,
    ));

    _logger.info('ExpenseService: Created expense $entryId (\$$amount $currency)');
    return entry;
  }

  // ─── Offline Expense Editing ──────────────────────────────────────────────

  /// Updates an expense with optimistic local mutation, audit trail, and outbox sync.
  Future<ExpenseEntry> updateExpense({
    required String expenseId,
    String? title,
    String? description,
    double? amount,
    String? currency,
    ExpenseCategory? category,
    DateTime? expenseDate,
    String? receiptPath,
    String? receiptRemoteUrl,
    String? receiptUploadId,
  }) async {
    final db = await _dbHelper.database;
    final now = DateTime.now();

    final rows = await db.query('expenses', where: 'id = ?', whereArgs: [expenseId]);
    if (rows.isEmpty) {
      throw StateError('ExpenseService: Expense $expenseId not found');
    }
    final previous = ExpenseEntry.fromDbMap(rows.first);

    if (amount != null && amount <= 0) {
      throw ArgumentError('ExpenseService: Amount must be positive, got $amount');
    }

    final updated = previous.copyWith(
      title: title,
      description: description,
      amount: amount,
      currency: currency,
      category: category,
      expenseDate: expenseDate,
      receiptPath: receiptPath,
      receiptRemoteUrl: receiptRemoteUrl,
      receiptUploadId: receiptUploadId,
      updatedAt: now,
      isSynced: false,
      version: previous.version + 1,
    );

    await db.transaction((txn) async {
      await txn.update('expenses', updated.toDbMap(), where: 'id = ?', whereArgs: [expenseId]);

      // Audit trail for each changed field
      final changes = <String, List<String?>>{};
      if (title != null && title != previous.title) changes['title'] = [previous.title, title];
      if (amount != null && amount != previous.amount) changes['amount'] = [previous.amount.toString(), amount.toString()];
      if (category != null && category != previous.category) changes['category'] = [previous.category.name, category.name];

      for (final entry in changes.entries) {
        await txn.insert('expense_audit_log', ExpenseAuditEntry(
          id: const Uuid().v4(),
          expenseId: expenseId,
          action: 'UPDATE',
          fieldChanged: entry.key,
          previousValue: entry.value[0],
          newValue: entry.value[1],
          performedAt: now,
        ).toDbMap());
      }
    });

    // Outbox enqueue with previous state for rollback
    final mutationId = const Uuid().v4();
    await _outbox.enqueue(MutationContext<Map<String, dynamic>>(
      mutationId: mutationId,
      entityId: expenseId,
      entityType: 'expenses',
      type: MutationType.update,
      payload: updated.toJson(),
      previousState: previous.toJson(),
      idempotencyKey: 'expense_update_${expenseId}_v${updated.version}',
      createdAt: now,
      priority: _expenseSyncPriority,
    ));

    _logger.info('ExpenseService: Updated expense $expenseId to v${updated.version}');
    return updated;
  }

  // ─── Approval State Reconciliation ────────────────────────────────────────

  /// Submits an expense for approval with high-priority sync.
  Future<ExpenseEntry> submitForApproval(String expenseId) async {
    return _transitionApprovalStatus(
      expenseId,
      ExpenseApprovalStatus.submitted,
      'SUBMIT_FOR_APPROVAL',
    );
  }

  /// Approves an expense (server-authoritative reconciliation).
  Future<ExpenseEntry> approveExpense(String expenseId) async {
    return _transitionApprovalStatus(
      expenseId,
      ExpenseApprovalStatus.approved,
      'APPROVE',
    );
  }

  /// Rejects an expense with reason.
  Future<ExpenseEntry> rejectExpense(String expenseId, String reason) async {
    final db = await _dbHelper.database;
    final now = DateTime.now();

    final rows = await db.query('expenses', where: 'id = ?', whereArgs: [expenseId]);
    if (rows.isEmpty) throw StateError('ExpenseService: Expense $expenseId not found');
    final previous = ExpenseEntry.fromDbMap(rows.first);

    final updated = previous.copyWith(
      approvalStatus: ExpenseApprovalStatus.rejected,
      rejectionReason: reason,
      updatedAt: now,
      isSynced: false,
      version: previous.version + 1,
    );

    await db.transaction((txn) async {
      await txn.update('expenses', updated.toDbMap(), where: 'id = ?', whereArgs: [expenseId]);
      await txn.insert('expense_audit_log', ExpenseAuditEntry(
        id: const Uuid().v4(),
        expenseId: expenseId,
        action: 'REJECT',
        fieldChanged: 'approval_status',
        previousValue: previous.approvalStatus.name,
        newValue: 'rejected',
        performedAt: now,
      ).toDbMap());
    });

    final mutationId = const Uuid().v4();
    await _outbox.enqueue(MutationContext<Map<String, dynamic>>(
      mutationId: mutationId,
      entityId: expenseId,
      entityType: 'expenses',
      type: MutationType.update,
      payload: updated.toJson(),
      previousState: previous.toJson(),
      idempotencyKey: 'expense_reject_${expenseId}_v${updated.version}',
      createdAt: now,
      priority: _approvalSyncPriority,
    ));

    _logger.info('ExpenseService: Rejected expense $expenseId: $reason');
    return updated;
  }

  Future<ExpenseEntry> _transitionApprovalStatus(
    String expenseId,
    ExpenseApprovalStatus newStatus,
    String auditAction,
  ) async {
    final db = await _dbHelper.database;
    final now = DateTime.now();

    final rows = await db.query('expenses', where: 'id = ?', whereArgs: [expenseId]);
    if (rows.isEmpty) throw StateError('ExpenseService: Expense $expenseId not found');
    final previous = ExpenseEntry.fromDbMap(rows.first);

    final updated = previous.copyWith(
      approvalStatus: newStatus,
      updatedAt: now,
      isSynced: false,
      version: previous.version + 1,
    );

    await db.transaction((txn) async {
      await txn.update('expenses', updated.toDbMap(), where: 'id = ?', whereArgs: [expenseId]);
      await txn.insert('expense_audit_log', ExpenseAuditEntry(
        id: const Uuid().v4(),
        expenseId: expenseId,
        action: auditAction,
        fieldChanged: 'approval_status',
        previousValue: previous.approvalStatus.name,
        newValue: newStatus.name,
        performedAt: now,
      ).toDbMap());
    });

    final mutationId = const Uuid().v4();
    await _outbox.enqueue(MutationContext<Map<String, dynamic>>(
      mutationId: mutationId,
      entityId: expenseId,
      entityType: 'expenses',
      type: MutationType.update,
      payload: updated.toJson(),
      previousState: previous.toJson(),
      idempotencyKey: 'expense_${auditAction.toLowerCase()}_${expenseId}_v${updated.version}',
      createdAt: now,
      priority: _approvalSyncPriority,
    ));

    _logger.info('ExpenseService: $auditAction expense $expenseId');
    return updated;
  }

  // ─── Replay-Safe Financial Synchronization ────────────────────────────────

  /// Synchronizes unsynced expenses to the outbox for replay dispatch.
  Future<int> syncPendingExpenses() async {
    _logger.info('ExpenseService: Polling for pending unsynced expenses.');
    final db = await _dbHelper.database;
    final unsynced = await db.query(
      'expenses',
      where: 'is_synced = ?',
      whereArgs: [0],
      orderBy: 'updated_at ASC',
      limit: 50,
    );

    if (unsynced.isEmpty) return 0;

    int synced = 0;
    for (final map in unsynced) {
      final entry = ExpenseEntry.fromDbMap(map);

      // Duplicate suppression: check if already enqueued
      final existing = await db.query(
        'sync_queue',
        where: 'entity_id = ? AND entity_name = ? AND status IN (?, ?)',
        whereArgs: [entry.id, 'expenses', 'PENDING', 'IN_FLIGHT'],
      );
      if (existing.isNotEmpty) continue;

      final mutationId = const Uuid().v4();
      await _outbox.enqueue(MutationContext<Map<String, dynamic>>(
        mutationId: mutationId,
        entityId: entry.id,
        entityType: 'expenses',
        type: MutationType.update,
        payload: entry.toJson(),
        idempotencyKey: 'expense_sync_${entry.id}_v${entry.version}',
        createdAt: entry.updatedAt,
        priority: _expenseSyncPriority,
      ));

      await db.update(
        'expenses',
        {'is_synced': 1, 'sync_mutation_id': mutationId},
        where: 'id = ?',
        whereArgs: [entry.id],
      );
      synced++;
    }

    _logger.info('ExpenseService: Synced $synced pending expenses.');
    return synced;
  }

  // ─── Realtime Financial Reconciliation ────────────────────────────────────

  /// Reconciles a server-authoritative expense state against local state.
  /// Uses version comparison to resolve conflicts (last-writer-wins with version).
  Future<bool> reconcileFromServer(Map<String, dynamic> serverPayload) async {
    final db = await _dbHelper.database;
    final serverId = serverPayload['id'] as String;
    final serverVersion = (serverPayload['version'] as num?)?.toInt() ?? 1;
    final now = DateTime.now();

    final localRows = await db.query('expenses', where: 'id = ?', whereArgs: [serverId]);

    if (localRows.isEmpty) {
      // Server-only entry: insert locally
      final entry = ExpenseEntry.fromJson(serverPayload).copyWith(
        isSynced: true,
        updatedAt: now,
      );
      await db.insert('expenses', entry.toDbMap());
      _logger.info('ExpenseService: Reconciled new server expense $serverId');
      return true;
    }

    final local = ExpenseEntry.fromDbMap(localRows.first);

    if (serverVersion > local.version) {
      // Server wins
      final reconciled = ExpenseEntry.fromJson(serverPayload).copyWith(
        isSynced: true,
        updatedAt: now,
      );
      await db.transaction((txn) async {
        await txn.update('expenses', reconciled.toDbMap(), where: 'id = ?', whereArgs: [serverId]);
        await txn.insert('expense_audit_log', ExpenseAuditEntry(
          id: const Uuid().v4(),
          expenseId: serverId,
          action: 'RECONCILE_SERVER_WINS',
          fieldChanged: 'version',
          previousValue: local.version.toString(),
          newValue: serverVersion.toString(),
          performedAt: now,
          performedBy: 'server',
        ).toDbMap());
      });
      _logger.info('ExpenseService: Server wins reconciliation for $serverId (v$serverVersion > v${local.version})');
      return true;
    }

    _logger.info('ExpenseService: Local version current for $serverId (v${local.version} >= v$serverVersion)');
    return false;
  }

  // ─── Stale Expense Cleanup ────────────────────────────────────────────────

  /// Cleans up synced expenses older than the retention period.
  Future<int> cleanupStaleExpenses({Duration retention = const Duration(days: 90)}) async {
    final db = await _dbHelper.database;
    final cutoff = DateTime.now().subtract(retention).millisecondsSinceEpoch;
    final count = await db.delete(
      'expense_audit_log',
      where: 'performed_at < ? AND expense_id IN (SELECT id FROM expenses WHERE is_synced = 1 AND updated_at < ?)',
      whereArgs: [cutoff, cutoff],
    );
    _logger.info('ExpenseService: Cleaned $count stale audit entries.');
    return count;
  }

  // ─── Query Operations ────────────────────────────────────────────────────

  /// Retrieves all expenses, optionally filtered by project.
  Future<List<ExpenseEntry>> getExpenses({String? projectId, int limit = 100}) async {
    final db = await _dbHelper.database;
    final rows = await db.query(
      'expenses',
      where: projectId != null ? 'project_id = ?' : null,
      whereArgs: projectId != null ? [projectId] : null,
      orderBy: 'expense_date DESC',
      limit: limit,
    );
    return rows.map((m) => ExpenseEntry.fromDbMap(m)).toList();
  }

  /// Retrieves a single expense by ID.
  Future<ExpenseEntry?> getExpense(String expenseId) async {
    final db = await _dbHelper.database;
    final rows = await db.query('expenses', where: 'id = ?', whereArgs: [expenseId]);
    if (rows.isEmpty) return null;
    return ExpenseEntry.fromDbMap(rows.first);
  }

  /// Retrieves the full audit history for an expense.
  Future<List<ExpenseAuditEntry>> getAuditHistory(String expenseId) async {
    final db = await _dbHelper.database;
    final rows = await db.query(
      'expense_audit_log',
      where: 'expense_id = ?',
      whereArgs: [expenseId],
      orderBy: 'performed_at ASC',
    );
    return rows.map((m) => ExpenseAuditEntry.fromDbMap(m)).toList();
  }

  /// Retrieves expenses by approval status.
  Future<List<ExpenseEntry>> getExpensesByApprovalStatus(ExpenseApprovalStatus status) async {
    final db = await _dbHelper.database;
    final rows = await db.query(
      'expenses',
      where: 'approval_status = ?',
      whereArgs: [status.name.toUpperCase()],
      orderBy: 'updated_at DESC',
    );
    return rows.map((m) => ExpenseEntry.fromDbMap(m)).toList();
  }
}
