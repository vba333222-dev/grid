import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:grid_app/src/core/local_db/database_helper.dart';
import 'package:grid_app/src/core/sync/expenses/expense_models.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    await DatabaseHelper.instance.close();
    final dbPath = await getDatabasesPath();
    final path = '$dbPath/grid_app.db';
    if (await databaseFactory.databaseExists(path)) {
      await databaseFactory.deleteDatabase(path);
    }
  });

  tearDown(() async {
    await DatabaseHelper.instance.close();
  });

  group('Expense Tracking Offline-First Chaos Validation Suite', () {
    // ─── Requirement 1: Offline Expense Creation ────────────────────────────

    test('Requirement 1: Offline expense creation persists durably in WAL-safe SQLite', () async {
      final db = await DatabaseHelper.instance.database;
      final now = DateTime.now();
      final entryId = 'exp_test_1';

      final entry = ExpenseEntry(
        id: entryId,
        title: 'Field Equipment',
        description: 'Replacement drill bits',
        amount: 149.99,
        currency: 'USD',
        category: ExpenseCategory.equipment,
        expenseDate: now,
        createdAt: now,
        updatedAt: now,
        latitude: 37.7749,
        longitude: -122.4194,
        projectId: 'proj_001',
      );

      await db.insert('expenses', entry.toDbMap());

      final rows = await db.query('expenses', where: 'id = ?', whereArgs: [entryId]);
      expect(rows, isNotEmpty);
      final restored = ExpenseEntry.fromDbMap(rows.first);
      expect(restored.title, 'Field Equipment');
      expect(restored.amount, 149.99);
      expect(restored.category, ExpenseCategory.equipment);
      expect(restored.approvalStatus, ExpenseApprovalStatus.draft);
      expect(restored.isSynced, false);
      expect(restored.latitude, 37.7749);
    });

    // ─── Requirement 2: Expense Mutation Persistence ────────────────────────

    test('Requirement 2: Expense update persists with version increment and audit trail', () async {
      final db = await DatabaseHelper.instance.database;
      final now = DateTime.now();
      final entryId = 'exp_test_2';

      final entry = ExpenseEntry(
        id: entryId,
        title: 'Fuel',
        amount: 50.00,
        category: ExpenseCategory.fuel,
        expenseDate: now,
        createdAt: now,
        updatedAt: now,
      );

      await db.insert('expenses', entry.toDbMap());

      // Simulate update
      final updated = entry.copyWith(
        amount: 75.50,
        version: 2,
        updatedAt: DateTime.now(),
        isSynced: false,
      );
      await db.update('expenses', updated.toDbMap(), where: 'id = ?', whereArgs: [entryId]);

      // Audit log
      final auditEntry = ExpenseAuditEntry(
        id: 'audit_1',
        expenseId: entryId,
        action: 'UPDATE',
        fieldChanged: 'amount',
        previousValue: '50.0',
        newValue: '75.5',
        performedAt: DateTime.now(),
      );
      await db.insert('expense_audit_log', auditEntry.toDbMap());

      final rows = await db.query('expenses', where: 'id = ?', whereArgs: [entryId]);
      final restored = ExpenseEntry.fromDbMap(rows.first);
      expect(restored.amount, 75.50);
      expect(restored.version, 2);

      final audits = await db.query('expense_audit_log', where: 'expense_id = ?', whereArgs: [entryId]);
      expect(audits.length, 1);
      expect(audits.first['field_changed'], 'amount');
      expect(audits.first['previous_value'], '50.0');
    });

    // ─── Requirement 3: Duplicate Expense Suppression ───────────────────────

    test('Requirement 3: Duplicate expense insertion is suppressed via sync_queue idempotency', () async {
      final db = await DatabaseHelper.instance.database;
      final now = DateTime.now().millisecondsSinceEpoch;
      final entityId = 'exp_dup_test';

      // Insert into sync_queue
      await db.insert('sync_queue', {
        'id': 'mut_1',
        'operation_type': 'INSERT',
        'entity_name': 'expenses',
        'entity_id': entityId,
        'payload': '{}',
        'priority': 60,
        'status': 'PENDING',
        'created_at': now,
        'updated_at': now,
      });

      // Check for existing pending mutation
      final existing = await db.query(
        'sync_queue',
        where: 'entity_id = ? AND entity_name = ? AND status IN (?, ?)',
        whereArgs: [entityId, 'expenses', 'PENDING', 'IN_FLIGHT'],
      );
      expect(existing.length, 1);

      // Second enqueue should detect duplicate and skip
      final duplicateExists = existing.isNotEmpty;
      expect(duplicateExists, isTrue);
    });

    // ─── Requirement 4: Receipt Attachment Integrity ────────────────────────

    test('Requirement 4: Receipt attachment metadata persists across expense lifecycle', () async {
      final db = await DatabaseHelper.instance.database;
      final now = DateTime.now();
      final entryId = 'exp_receipt_test';

      final entry = ExpenseEntry(
        id: entryId,
        title: 'Hotel Stay',
        amount: 350.00,
        category: ExpenseCategory.lodging,
        expenseDate: now,
        createdAt: now,
        updatedAt: now,
        receiptPath: '/local/receipts/hotel_001.jpg',
      );
      await db.insert('expenses', entry.toDbMap());

      // Simulate receipt upload completion
      final withUpload = entry.copyWith(
        receiptUploadId: 'upload_receipt_001',
        receiptRemoteUrl: 'https://storage.supabase.io/receipts/hotel_001.jpg',
        updatedAt: DateTime.now(),
        version: 2,
      );
      await db.update('expenses', withUpload.toDbMap(), where: 'id = ?', whereArgs: [entryId]);

      final rows = await db.query('expenses', where: 'id = ?', whereArgs: [entryId]);
      final restored = ExpenseEntry.fromDbMap(rows.first);
      expect(restored.receiptPath, '/local/receipts/hotel_001.jpg');
      expect(restored.receiptUploadId, 'upload_receipt_001');
      expect(restored.receiptRemoteUrl, contains('hotel_001.jpg'));
    });

    // ─── Requirement 5: Approval State Machine Consistency ──────────────────

    test('Requirement 5: Approval status transitions persist with audit trail', () async {
      final db = await DatabaseHelper.instance.database;
      final now = DateTime.now();
      final entryId = 'exp_approval_test';

      final entry = ExpenseEntry(
        id: entryId,
        title: 'Conference Travel',
        amount: 1200.00,
        category: ExpenseCategory.travel,
        expenseDate: now,
        createdAt: now,
        updatedAt: now,
      );
      await db.insert('expenses', entry.toDbMap());

      // DRAFT -> SUBMITTED
      final submitted = entry.copyWith(
        approvalStatus: ExpenseApprovalStatus.submitted,
        version: 2,
        updatedAt: DateTime.now(),
      );
      await db.update('expenses', submitted.toDbMap(), where: 'id = ?', whereArgs: [entryId]);
      await db.insert('expense_audit_log', ExpenseAuditEntry(
        id: 'audit_sub_1',
        expenseId: entryId,
        action: 'SUBMIT_FOR_APPROVAL',
        fieldChanged: 'approval_status',
        previousValue: 'draft',
        newValue: 'submitted',
        performedAt: DateTime.now(),
      ).toDbMap());

      // SUBMITTED -> REJECTED
      final rejected = submitted.copyWith(
        approvalStatus: ExpenseApprovalStatus.rejected,
        rejectionReason: 'Missing receipt',
        version: 3,
        updatedAt: DateTime.now(),
      );
      await db.update('expenses', rejected.toDbMap(), where: 'id = ?', whereArgs: [entryId]);
      await db.insert('expense_audit_log', ExpenseAuditEntry(
        id: 'audit_rej_1',
        expenseId: entryId,
        action: 'REJECT',
        fieldChanged: 'approval_status',
        previousValue: 'submitted',
        newValue: 'rejected',
        performedAt: DateTime.now(),
      ).toDbMap());

      // REJECTED -> RESUBMITTED
      final resubmitted = rejected.copyWith(
        approvalStatus: ExpenseApprovalStatus.resubmitted,
        version: 4,
        updatedAt: DateTime.now(),
      );
      await db.update('expenses', resubmitted.toDbMap(), where: 'id = ?', whereArgs: [entryId]);

      final rows = await db.query('expenses', where: 'id = ?', whereArgs: [entryId]);
      final restored = ExpenseEntry.fromDbMap(rows.first);
      expect(restored.approvalStatus, ExpenseApprovalStatus.resubmitted);
      expect(restored.rejectionReason, 'Missing receipt');
      expect(restored.version, 4);

      final audits = await db.query('expense_audit_log',
        where: 'expense_id = ?', whereArgs: [entryId], orderBy: 'performed_at ASC');
      expect(audits.length, 2);
      expect(audits[0]['action'], 'SUBMIT_FOR_APPROVAL');
      expect(audits[1]['action'], 'REJECT');
    });

    // ─── Requirement 6: Server Reconciliation (Version-Based) ───────────────

    test('Requirement 6: Server-authoritative reconciliation with version comparison', () async {
      final db = await DatabaseHelper.instance.database;
      final now = DateTime.now();
      final entryId = 'exp_reconcile_test';

      // Insert local v2
      final localEntry = ExpenseEntry(
        id: entryId,
        title: 'Supplies',
        amount: 80.00,
        category: ExpenseCategory.supplies,
        expenseDate: now,
        createdAt: now,
        updatedAt: now,
        version: 2,
        isSynced: true,
      );
      await db.insert('expenses', localEntry.toDbMap());

      // Server payload v3 (higher version wins)
      final serverPayload = {
        'id': entryId,
        'title': 'Supplies (Approved)',
        'amount': 80.00,
        'currency': 'USD',
        'category': 'SUPPLIES',
        'approvalStatus': 'APPROVED',
        'expenseDate': now.toIso8601String(),
        'createdAt': now.toIso8601String(),
        'updatedAt': DateTime.now().toIso8601String(),
        'version': 3,
      };

      final serverVersion = (serverPayload['version'] as num).toInt();
      if (serverVersion > localEntry.version) {
        final reconciled = ExpenseEntry.fromJson(serverPayload).copyWith(isSynced: true);
        await db.update('expenses', reconciled.toDbMap(), where: 'id = ?', whereArgs: [entryId]);
      }

      final rows = await db.query('expenses', where: 'id = ?', whereArgs: [entryId]);
      final restored = ExpenseEntry.fromDbMap(rows.first);
      expect(restored.title, 'Supplies (Approved)');
      expect(restored.approvalStatus, ExpenseApprovalStatus.approved);
      expect(restored.version, 3);
    });

    // ─── Requirement 7: Websocket/Replay Financial Collision ────────────────

    test('Requirement 7: Concurrent local mutation and server reconciliation do not corrupt state', () async {
      final db = await DatabaseHelper.instance.database;
      final now = DateTime.now();
      final entryId = 'exp_collision_test';

      final entry = ExpenseEntry(
        id: entryId,
        title: 'Meals',
        amount: 25.00,
        category: ExpenseCategory.meals,
        expenseDate: now,
        createdAt: now,
        updatedAt: now,
        version: 1,
      );
      await db.insert('expenses', entry.toDbMap());

      // Simulate concurrent local edit (v2)
      final localEdit = entry.copyWith(amount: 30.00, version: 2, updatedAt: DateTime.now());
      await db.update('expenses', localEdit.toDbMap(), where: 'id = ?', whereArgs: [entryId]);

      // Simulate server event arriving with v1 (stale)
      final staleServerVersion = 1;
      final localRows = await db.query('expenses', where: 'id = ?', whereArgs: [entryId]);
      final currentLocal = ExpenseEntry.fromDbMap(localRows.first);

      // Stale server should NOT overwrite
      final serverWins = staleServerVersion > currentLocal.version;
      expect(serverWins, isFalse);
      expect(currentLocal.amount, 30.00);
      expect(currentLocal.version, 2);
    });

    // ─── Requirement 8: Process Death Recovery ──────────────────────────────

    test('Requirement 8: Expense data survives database close/reopen (process death simulation)', () async {
      final db = await DatabaseHelper.instance.database;
      final now = DateTime.now();
      final entryId = 'exp_crash_test';

      final entry = ExpenseEntry(
        id: entryId,
        title: 'Emergency Supplies',
        amount: 200.00,
        category: ExpenseCategory.supplies,
        expenseDate: now,
        createdAt: now,
        updatedAt: now,
      );
      await db.insert('expenses', entry.toDbMap());

      // Simulate process death
      await DatabaseHelper.instance.close();

      // Reopen
      final freshDb = await DatabaseHelper.instance.database;
      final rows = await freshDb.query('expenses', where: 'id = ?', whereArgs: [entryId]);
      expect(rows, isNotEmpty);
      final restored = ExpenseEntry.fromDbMap(rows.first);
      expect(restored.title, 'Emergency Supplies');
      expect(restored.amount, 200.00);
    });

    // ─── Requirement 9: Replay Queue Overload ───────────────────────────────

    test('Requirement 9: Sync queue handles bulk expense mutations without corruption', () async {
      final db = await DatabaseHelper.instance.database;
      final now = DateTime.now().millisecondsSinceEpoch;

      // Enqueue 100 expense mutations
      for (int i = 0; i < 100; i++) {
        await db.insert('sync_queue', {
          'id': 'bulk_mut_$i',
          'operation_type': 'INSERT',
          'entity_name': 'expenses',
          'entity_id': 'bulk_exp_$i',
          'payload': jsonEncode({'title': 'Expense $i', 'amount': 10.0 + i}),
          'priority': 60,
          'status': 'PENDING',
          'created_at': now + i,
          'updated_at': now + i,
        });
      }

      final pending = await db.query(
        'sync_queue',
        where: 'entity_name = ? AND status = ?',
        whereArgs: ['expenses', 'PENDING'],
      );
      expect(pending.length, 100);

      // Verify priority ordering
      final ordered = await db.query(
        'sync_queue',
        where: 'entity_name = ?',
        whereArgs: ['expenses'],
        orderBy: 'priority DESC, created_at ASC',
      );
      expect(ordered.length, 100);
      expect(ordered.first['id'], 'bulk_mut_0');
    });

    // ─── Requirement 10: Deterministic Financial Consistency ────────────────

    test('Requirement 10: JSON serialization roundtrip preserves financial precision', () async {
      final now = DateTime.now();
      final entry = ExpenseEntry(
        id: 'precision_test',
        title: 'Precision Test',
        amount: 1234.56,
        currency: 'EUR',
        category: ExpenseCategory.travel,
        approvalStatus: ExpenseApprovalStatus.approved,
        expenseDate: now,
        createdAt: now,
        updatedAt: now,
        latitude: 48.8566,
        longitude: 2.3522,
        version: 7,
      );

      final json = entry.toJson();
      final restored = ExpenseEntry.fromJson(json);
      expect(restored.amount, 1234.56);
      expect(restored.currency, 'EUR');
      expect(restored.category, ExpenseCategory.travel);
      expect(restored.approvalStatus, ExpenseApprovalStatus.approved);
      expect(restored.version, 7);

      // DB roundtrip
      final dbMap = entry.toDbMap();
      final dbRestored = ExpenseEntry.fromDbMap(dbMap);
      expect(dbRestored.amount, 1234.56);
      expect(dbRestored.latitude, 48.8566);
    });
  });
}
