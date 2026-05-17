import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:grid_app/src/core/local_db/database_helper.dart';
import 'package:grid_app/src/core/sync/sync_engine.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    await DatabaseHelper.instance.close();
    final dbPath = await getDatabasesPath();
    final path = '$dbPath/grid_app_dispose_test.db';
    if (await databaseFactory.databaseExists(path)) {
      await databaseFactory.deleteDatabase(path);
    }
  });

  tearDown(() async {
    await DatabaseHelper.instance.close();
  });

  group('SyncEngine Dispose & Mutex Release Verification Suite', () {
    test('Requirement 1: SyncEngine.dispose() asynchronously releases distributed mutex lock', () async {
      final db = await DatabaseHelper.instance.database;
      final syncEngine = SyncEngine(db);

      // Start lease polling to acquire the lock
      final started = await syncEngine.startBackgroundLeasePolling(intervalMs: 5000);
      expect(started, isTrue);

      // Verify lock is held in SQLite
      final List<Map<String, dynamic>> locksBefore = await db.query('sync_lock', where: 'id = 1');
      expect(locksBefore, isNotEmpty);
      expect(locksBefore.first['acquired_by'], equals(syncEngine.mutex.workerId));
      expect(locksBefore.first['expires_at'], greaterThan(0));

      // Trigger synchronous dispose()
      syncEngine.dispose();

      // Allow microtask / async mutex release query to complete
      await Future.delayed(const Duration(milliseconds: 200));

      // Verify lock is released in SQLite (expires_at set to 0)
      final List<Map<String, dynamic>> locksAfter = await db.query('sync_lock', where: 'id = 1');
      expect(locksAfter, isNotEmpty);
      expect(locksAfter.first['expires_at'], equals(0));
    });

    test('Requirement 2: stopBackgroundLeasePolling() gracefully awaits mutex release', () async {
      final db = await DatabaseHelper.instance.database;
      final syncEngine = SyncEngine(db);

      // Start lease polling to acquire the lock
      final started = await syncEngine.startBackgroundLeasePolling(intervalMs: 5000);
      expect(started, isTrue);

      // Verify lock is held in SQLite
      final List<Map<String, dynamic>> locksBefore = await db.query('sync_lock', where: 'id = 1');
      expect(locksBefore, isNotEmpty);
      expect(locksBefore.first['acquired_by'], equals(syncEngine.mutex.workerId));
      expect(locksBefore.first['expires_at'], greaterThan(0));

      // Trigger graceful stopBackgroundLeasePolling()
      await syncEngine.stopBackgroundLeasePolling();

      // Verify lock is released in SQLite (expires_at set to 0) immediately
      final List<Map<String, dynamic>> locksAfter = await db.query('sync_lock', where: 'id = 1');
      expect(locksAfter, isNotEmpty);
      expect(locksAfter.first['expires_at'], equals(0));
    });
  });
}
