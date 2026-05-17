import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:path/path.dart';

import 'package:grid_app/src/core/local_db/database_helper.dart';
import 'package:grid_app/src/core/observability/app_logger.dart';
import 'package:grid_app/src/core/sync/observability/field_validation_instrumentation.dart';

class FakeAppLogger implements AppLogger {
  @override
  void debug(String message, {Map<String, dynamic>? tags}) {}
  @override
  void info(String message, {Map<String, dynamic>? tags}) {}
  @override
  void warn(String message, {Map<String, dynamic>? tags, Object? error, StackTrace? stackTrace}) {}
  @override
  void error(String message, {required Object error, StackTrace? stackTrace, Map<String, dynamic>? tags}) {}
  @override
  void critical(String message, {required Object error, StackTrace? stackTrace, Map<String, dynamic>? tags}) {}
  @override
  void logSyncEvent(String syncId, String operation, String status, {Map<String, dynamic>? metadata}) {}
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

  group('Field Beta Operations & Release Validation Hardening Suite', () {
    test('Requirement 1: Persistent Circuit Breaker tripping & resetting via SQLite DB', () async {
      final dbHelper = DatabaseHelper.instance;
      final logger = FakeAppLogger();
      final service = FieldValidationInstrumentationService(dbHelper, logger);

      expect(service.isCircuitBreakerTripped, isFalse);

      // Simulate crash escalation threshold to trip circuit breaker
      for (int i = 0; i < 25; i++) {
        await service.recordFatalCrash('TEST_CONTEXT', 'Simulated Error $i', StackTrace.empty);
      }

      final summary = service.generateCrashEscalationSummary();
      expect(summary.recommendedAction, 'TRIP_CIRCUIT_BREAKER');
      expect(service.isCircuitBreakerTripped, isTrue);

      // Allow microtask for DB insertion to complete
      await Future.delayed(const Duration(milliseconds: 100));

      final db = await dbHelper.database;
      final cbRes = await db.query('sync_circuit_breaker', where: 'id = ?', whereArgs: [1]);
      expect(cbRes, isNotEmpty);
      expect(cbRes.first['is_tripped'], 1);

      // Now reset degradation state
      service.resetDegradationState();
      expect(service.isCircuitBreakerTripped, isFalse);

      await Future.delayed(const Duration(milliseconds: 100));
      final cbResReset = await db.query('sync_circuit_breaker', where: 'id = ?', whereArgs: [1]);
      expect(cbResReset, isNotEmpty);
      expect(cbResReset.first['is_tripped'], 0);
    });

    test('Requirement 2: Flight Recorder mode immediate flushing & tagging during system degradation', () async {
      final dbHelper = DatabaseHelper.instance;
      final logger = FakeAppLogger();
      final service = FieldValidationInstrumentationService(dbHelper, logger);

      expect(service.isFlightRecorderActive, isFalse);
      service.enableFlightRecorderMode(reason: 'TEST_OVERRIDE');
      expect(service.isFlightRecorderActive, isTrue);

      // Record telemetry in flight recorder mode
      await service.recordRuntimeStress('CPU_SPIKE', 'Simulated 100% CPU usage');
      
      // Allow microtask to complete (immediate insert in flight recorder mode)
      await Future.delayed(const Duration(milliseconds: 100));

      final db = await dbHelper.database;
      final telemetryRes = await db.query('sync_replay_telemetry');
      expect(telemetryRes, isNotEmpty);
      
      final details = telemetryRes.last['details'] as String;
      expect(details, contains('[FLIGHT_RECORDER]'));

      service.disableFlightRecorderMode();
      expect(service.isFlightRecorderActive, isFalse);
    });

    test('Requirement 3: OEM Android behavior tracking & battery optimization state recording', () async {
      final dbHelper = DatabaseHelper.instance;
      final logger = FakeAppLogger();
      final service = FieldValidationInstrumentationService(dbHelper, logger);

      service.recordOemClassification(oemName: 'Samsung_OneUI', osVersion: 'Android 14', isAggressiveBatteryOem: true);
      service.recordBatteryOptimizationState(isIgnoringBatteryOptimizations: false, batterySaverMode: 'AGGRESSIVE', batteryLevel: 0.18);

      expect(service.oemName, 'Samsung_OneUI');
      expect(service.osVersion, 'Android 14');
      expect(service.isAggressiveBatteryOem, isTrue);
      expect(service.isIgnoringBatteryOptimizations, isFalse);
      expect(service.batterySaverMode, 'AGGRESSIVE');
      expect(service.batteryLevel, 0.18);

      final diag = service.generateReleaseRuntimeDiagnostics();
      expect(diag.batterySaverMode, 'AGGRESSIVE');
    });

    test('Requirement 4: Simulation Tooling & Verification Harness Methods', () async {
      final dbHelper = DatabaseHelper.instance;
      final logger = FakeAppLogger();
      final service = FieldValidationInstrumentationService(dbHelper, logger);

      // Run simulation methods
      service.simulateProlongedFieldUsage(hours: 8, mutations: 1000, realtimeEvents: 5000);
      service.simulateOemBatteryRestriction();
      service.simulateReleaseReplayDegradation();
      service.simulateWebsocketInstability();
      service.simulateLowMemoryReleaseRuntime();
      service.simulateOfflineToOnlineRecovery();

      // Verify all harness verification methods return valid results
      expect(service.verifyTelemetryIntegrity(), isTrue);
      expect(service.verifyAnomalyScoringCorrectness(), isTrue);
      expect(service.verifyReleaseStabilityInstrumentation(), isTrue);
      expect(service.verifyFieldSessionTraceContinuity(), isTrue);

      final snapshot = service.getOperationalSyncHealthSnapshot();
      expect(snapshot.websocketStability.reconnectAttempts, greaterThan(0));
      expect(snapshot.offlineRecovery.mutationsQueued, greaterThan(0));
    });
  });
}
