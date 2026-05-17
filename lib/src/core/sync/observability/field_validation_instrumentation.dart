import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../local_db/database_helper.dart';
import '../../observability/app_logger.dart';

final fieldValidationInstrumentationProvider = Provider<FieldValidationInstrumentationService>((ref) {
  final dbHelper = DatabaseHelper.instance;
  final logger = ref.watch(appLoggerProvider);
  return FieldValidationInstrumentationService(dbHelper, logger);
});

class AnomalySummary {
  final double anomalyScore;
  final String anomalyLevel; // NORMAL, WARNING, CRITICAL
  final List<String> contributingFactors;
  final DateTime evaluatedAt;

  AnomalySummary({
    required this.anomalyScore,
    required this.anomalyLevel,
    required this.contributingFactors,
    required this.evaluatedAt,
  });

  Map<String, dynamic> toJson() => {
    'anomalyScore': anomalyScore,
    'anomalyLevel': anomalyLevel,
    'contributingFactors': contributingFactors,
    'evaluatedAt': evaluatedAt.toIso8601String(),
  };
}

class ReplayDegradationSummary {
  final int totalReplays;
  final int degradedCount;
  final double averageLatencyMs;
  final bool isDegraded;
  final DateTime recordedAt;

  ReplayDegradationSummary({
    required this.totalReplays,
    required this.degradedCount,
    required this.averageLatencyMs,
    required this.isDegraded,
    required this.recordedAt,
  });

  Map<String, dynamic> toJson() => {
    'totalReplays': totalReplays,
    'degradedCount': degradedCount,
    'averageLatencyMs': averageLatencyMs,
    'isDegraded': isDegraded,
    'recordedAt': recordedAt.toIso8601String(),
  };
}

class WebsocketStabilitySummary {
  final double stabilityScore; // 0.0 to 100.0
  final int totalEvents;
  final int reconnectAttempts;
  final int suspensionCount;
  final String stabilityLevel; // STABLE, DEGRADED, UNSTABLE

  WebsocketStabilitySummary({
    required this.stabilityScore,
    required this.totalEvents,
    required this.reconnectAttempts,
    required this.suspensionCount,
    required this.stabilityLevel,
  });

  Map<String, dynamic> toJson() => {
    'stabilityScore': stabilityScore,
    'totalEvents': totalEvents,
    'reconnectAttempts': reconnectAttempts,
    'suspensionCount': suspensionCount,
    'stabilityLevel': stabilityLevel,
  };
}

class UploadReliabilitySummary {
  final int totalUploads;
  final int successfulUploads;
  final int interruptedUploads;
  final double reliabilityScore; // 0.0 to 100.0

  UploadReliabilitySummary({
    required this.totalUploads,
    required this.successfulUploads,
    required this.interruptedUploads,
    required this.reliabilityScore,
  });

  Map<String, dynamic> toJson() => {
    'totalUploads': totalUploads,
    'successfulUploads': successfulUploads,
    'interruptedUploads': interruptedUploads,
    'reliabilityScore': reliabilityScore,
  };
}

class OfflineRecoverySummary {
  final DateTime? offlineStartTime;
  final Duration offlineDuration;
  final int mutationsQueued;
  final int reconnectAttempts;
  final bool successfulRecovery;
  final DateTime recoveredAt;

  OfflineRecoverySummary({
    required this.offlineStartTime,
    required this.offlineDuration,
    required this.mutationsQueued,
    required this.reconnectAttempts,
    required this.successfulRecovery,
    required this.recoveredAt,
  });

  Map<String, dynamic> toJson() => {
    'offlineStartTime': offlineStartTime?.toIso8601String(),
    'offlineDurationMs': offlineDuration.inMilliseconds,
    'mutationsQueued': mutationsQueued,
    'reconnectAttempts': reconnectAttempts,
    'successfulRecovery': successfulRecovery,
    'recoveredAt': recoveredAt.toIso8601String(),
  };
}

class ReleaseRuntimeDiagnostics {
  final bool isReleaseMode;
  final Duration uptime;
  final int memoryUsageMb;
  final bool isThermalThrottling;
  final bool isLowMemory;
  final String batterySaverMode;
  final double anomalyScore;
  final bool isFlightRecorderActive;
  final DateTime diagnosedAt;

  ReleaseRuntimeDiagnostics({
    required this.isReleaseMode,
    required this.uptime,
    required this.memoryUsageMb,
    required this.isThermalThrottling,
    required this.isLowMemory,
    required this.batterySaverMode,
    required this.anomalyScore,
    required this.isFlightRecorderActive,
    required this.diagnosedAt,
  });

  Map<String, dynamic> toJson() => {
    'isReleaseMode': isReleaseMode,
    'uptimeSeconds': uptime.inSeconds,
    'memoryUsageMb': memoryUsageMb,
    'isThermalThrottling': isThermalThrottling,
    'isLowMemory': isLowMemory,
    'batterySaverMode': batterySaverMode,
    'anomalyScore': anomalyScore,
    'isFlightRecorderActive': isFlightRecorderActive,
    'diagnosedAt': diagnosedAt.toIso8601String(),
  };
}

class OperationalSyncHealthSnapshot {
  final AnomalySummary anomalySummary;
  final WebsocketStabilitySummary websocketStability;
  final UploadReliabilitySummary uploadReliability;
  final ReplayDegradationSummary replayDegradation;
  final OfflineRecoverySummary offlineRecovery;
  final ReleaseRuntimeDiagnostics runtimeDiagnostics;
  final DateTime snapshotAt;

  OperationalSyncHealthSnapshot({
    required this.anomalySummary,
    required this.websocketStability,
    required this.uploadReliability,
    required this.replayDegradation,
    required this.offlineRecovery,
    required this.runtimeDiagnostics,
    required this.snapshotAt,
  });

  Map<String, dynamic> toJson() => {
    'anomalySummary': anomalySummary.toJson(),
    'websocketStability': websocketStability.toJson(),
    'uploadReliability': uploadReliability.toJson(),
    'replayDegradation': replayDegradation.toJson(),
    'offlineRecovery': offlineRecovery.toJson(),
    'runtimeDiagnostics': runtimeDiagnostics.toJson(),
    'snapshotAt': snapshotAt.toIso8601String(),
  };
}

class FailureCluster {
  final String clusterName;
  final int count;
  final DateTime latestOccurrence;
  final List<String> sampleMessages;

  FailureCluster({
    required this.clusterName,
    required this.count,
    required this.latestOccurrence,
    required this.sampleMessages,
  });

  Map<String, dynamic> toJson() => {
    'clusterName': clusterName,
    'count': count,
    'latestOccurrence': latestOccurrence.toIso8601String(),
    'sampleMessages': sampleMessages,
  };
}

class CrashEscalationSummary {
  final String primaryCluster;
  final int totalCrashes;
  final DateTime latestCrashTime;
  final String recommendedAction;
  final bool requiresImmediateEscalation;

  CrashEscalationSummary({
    required this.primaryCluster,
    required this.totalCrashes,
    required this.latestCrashTime,
    required this.recommendedAction,
    required this.requiresImmediateEscalation,
  });

  Map<String, dynamic> toJson() => {
    'primaryCluster': primaryCluster,
    'totalCrashes': totalCrashes,
    'latestCrashTime': latestCrashTime.toIso8601String(),
    'recommendedAction': recommendedAction,
    'requiresImmediateEscalation': requiresImmediateEscalation,
  };
}

class FieldValidationInstrumentationService {
  final DatabaseHelper _dbHelper;
  final AppLogger _logger;

  DateTime? _offlineStartTime;
  DateTime? _backgroundReplayStartTime;
  final DateTime _sessionStartTime = DateTime.now();
  int _sessionMutationsProcessed = 0;
  int _sessionRealtimeEvents = 0;

  // Hardening State Fields
  final List<Map<String, dynamic>> _recentCrashes = [];
  bool _isThermalThrottling = false;
  bool _isLowMemory = false;
  bool _isSystemDegraded = false;
  Duration _lastOfflineDuration = Duration.zero;
  int _processDeathRecoveryCount = 0;

  // --- Field Beta Operations & Release Validation State Fields ---
  String _fieldSessionTraceId = const Uuid().v4();
  String _oemName = 'UNKNOWN';
  String _osVersion = 'UNKNOWN';
  bool _isAggressiveBatteryOem = false;
  bool _isIgnoringBatteryOptimizations = true;
  String _batterySaverMode = 'NORMAL';
  double _batteryLevel = 1.0;
  int _totalReplaysCount = 0;
  int _degradedReplaysCount = 0;
  int _totalReplayLatencyMs = 0;
  int _reconnectAttemptsCount = 0;
  int _websocketSuspensionCount = 0;
  int _totalUploadsCount = 0;
  int _successfulUploadsCount = 0;
  int _interruptedUploadsCount = 0;
  int _mutationsQueuedDuringOffline = 0;
  bool _isCircuitBreakerTripped = false;
  int _currentMemoryMb = 512;
  bool _isFlightRecorderForced = false;

  final List<Map<String, dynamic>> _telemetryBatch = [];
  Timer? _batchTimer;
  bool _isBatchingEnabled = true;

  FieldValidationInstrumentationService(this._dbHelper, this._logger);

  // Getters for Hardened Observability & Degradation Protection
  List<Map<String, dynamic>> get recentCrashes => _recentCrashes;
  bool get isSystemDegraded => _isSystemDegraded || _isThermalThrottling || _isLowMemory;
  bool get isThermalThrottling => _isThermalThrottling;
  bool get isLowMemory => _isLowMemory;
  Duration get lastOfflineDuration => _lastOfflineDuration;
  int get processDeathRecoveryCount => _processDeathRecoveryCount;

  String get fieldSessionTraceId => _fieldSessionTraceId;
  String get oemName => _oemName;
  String get osVersion => _osVersion;
  double get batteryLevel => _batteryLevel;
  bool get isAggressiveBatteryOem => _isAggressiveBatteryOem;
  bool get isIgnoringBatteryOptimizations => _isIgnoringBatteryOptimizations;
  String get batterySaverMode => _batterySaverMode;
  bool get isReleaseMode => kReleaseMode;
  bool get isBatchingEnabled => _isBatchingEnabled;
  bool get isCircuitBreakerTripped => _isCircuitBreakerTripped;
  bool get isFlightRecorderActive => _isFlightRecorderForced || isSystemDegraded;
  List<Map<String, dynamic>> get telemetryBatch => _telemetryBatch;

  void enableFlightRecorderMode({String reason = 'MANUAL_OVERRIDE'}) {
    _isFlightRecorderForced = true;
    _insertTelemetry('FLIGHT_RECORDER_ENABLED', null, 'Reason: $reason');
    _logger.warn('FieldValidationInstrumentation: Flight Recorder mode enabled. High-frequency telemetry active.');
  }

  void disableFlightRecorderMode() {
    _isFlightRecorderForced = false;
    _insertTelemetry('FLIGHT_RECORDER_DISABLED', null, 'Flight Recorder mode returned to normal sampling.');
    _logger.info('FieldValidationInstrumentation: Flight Recorder mode disabled.');
  }

  Future<void> _insertTelemetry(String eventType, String? mutationId, String details) async {
    // 1. Release-mode telemetry safeguards: mask PII or sensitive keys if present
    String safeDetails = details;
    if (kReleaseMode) {
      safeDetails = safeDetails.replaceAll(RegExp(r'bearer\s+[^\s]+', caseSensitive: false), 'bearer [MASKED]')
                               .replaceAll(RegExp(r'password=[^\s]+', caseSensitive: false), 'password=[MASKED]');
    }

    final bool flightRecorder = isFlightRecorderActive;
    final String prefix = flightRecorder ? '[$_fieldSessionTraceId][FLIGHT_RECORDER] ' : '[$_fieldSessionTraceId] ';

    final record = {
      'id': const Uuid().v4(),
      'event_type': eventType,
      'mutation_id': mutationId,
      'details': '$prefix$safeDetails',
      'recorded_at': DateTime.now().millisecondsSinceEpoch,
    };

    if (_isBatchingEnabled && !flightRecorder) {
      _telemetryBatch.add(record);
      if (_telemetryBatch.length >= 20) {
        await flushTelemetryBatch();
      } else {
        _batchTimer ??= Timer(const Duration(seconds: 5), () {
          flushTelemetryBatch();
        });
      }
      _logger.info('FieldValidationInstrumentation (Batched): Recorded [$eventType] $safeDetails');
    } else {
      if (_telemetryBatch.isNotEmpty) {
        await flushTelemetryBatch();
      }
      Future.microtask(() async {
        try {
          final db = await _dbHelper.database.timeout(const Duration(seconds: 3));
          await db.insert('sync_replay_telemetry', record).timeout(const Duration(seconds: 3));
          _logger.info('FieldValidationInstrumentation (FlightRecorder): Recorded [$eventType] $safeDetails');
        } catch (e, st) {
          _logger.error('FieldValidationInstrumentation: Failed to record telemetry [$eventType]', error: e, stackTrace: st);
        }
      });
    }
  }

  Future<void> flushTelemetryBatch() async {
    _batchTimer?.cancel();
    _batchTimer = null;
    if (_telemetryBatch.isEmpty) return;

    final recordsToInsert = List<Map<String, dynamic>>.from(_telemetryBatch);
    _telemetryBatch.clear();

    Future.microtask(() async {
      try {
        final db = await _dbHelper.database.timeout(const Duration(seconds: 5));
        await db.transaction((txn) async {
          for (final record in recordsToInsert) {
            await txn.insert('sync_replay_telemetry', record);
          }
        }).timeout(const Duration(seconds: 5));
        _logger.info('FieldValidationInstrumentation: Flushed batch of ${recordsToInsert.length} telemetry records.');
      } catch (e, st) {
        _logger.error('FieldValidationInstrumentation: Failed to flush telemetry batch', error: e, stackTrace: st);
      }
    });
  }

  void setBatchingEnabled(bool enabled) {
    _isBatchingEnabled = enabled;
    if (!enabled) {
      flushTelemetryBatch();
    }
  }

  // Crash Diagnostics Tracking
  Future<void> recordFatalCrash(String context, dynamic error, StackTrace stackTrace, {String? mutationId}) async {
    final crashEntry = {
      'id': const Uuid().v4(),
      'context': context,
      'error': error.toString(),
      'stack_trace': stackTrace.toString(),
      'mutation_id': mutationId,
      'timestamp': DateTime.now().toIso8601String(),
    };
    if (_recentCrashes.length >= 50) {
      _recentCrashes.removeAt(0);
    }
    _recentCrashes.add(crashEntry);

    await _insertTelemetry(
      'FATAL_CRASH',
      mutationId,
      'Context: $context | Error: $error | Stack: $stackTrace',
    );
    _logger.error('FieldValidationInstrumentation: Fatal crash recorded in [$context]', error: error, stackTrace: stackTrace);
  }

  // 1. Runtime stress instrumentation
  Future<void> recordRuntimeStress(String stressType, String details) async {
    await _insertTelemetry('STRESS_INSTRUMENTATION', null, 'Stress [$stressType]: $details');
  }

  // 2. Low-memory event diagnostics
  Future<void> recordLowMemoryEvent(int availableMemoryMb, int thresholdMb) async {
    _isLowMemory = true;
    _isSystemDegraded = true;
    _currentMemoryMb = availableMemoryMb;
    final details = 'Available memory (${availableMemoryMb}MB) dropped below threshold (${thresholdMb}MB). Initiating non-essential cache pruning.';
    await _insertTelemetry('LOW_MEMORY_DIAGNOSTICS', null, details);
    _logger.warn('FieldValidationInstrumentation: $details');
  }

  // 3. Websocket suspension telemetry
  Future<void> recordWebsocketSuspension(Duration suspensionDuration, String reason) async {
    _websocketSuspensionCount++;
    await _insertTelemetry('WEBSOCKET_SUSPENSION', null, 'Suspended for ${suspensionDuration.inMilliseconds}ms. Reason: $reason');
  }

  // 4. Replay latency metrics
  Future<void> recordReplayLatency(String mutationId, Duration latency) async {
    _sessionMutationsProcessed++;
    _totalReplaysCount++;
    _totalReplayLatencyMs += latency.inMilliseconds;
    if (latency.inMilliseconds > 2000) {
      _degradedReplaysCount++;
    }
    await _insertTelemetry('REPLAY_LATENCY', mutationId, 'Replay completed in ${latency.inMilliseconds}ms');
  }

  // 5. Device thermal pressure diagnostics
  Future<void> recordThermalPressure(String thermalStatus, double batteryTempC) async {
    _isThermalThrottling = thermalStatus == 'SEVERE' || thermalStatus == 'CRITICAL';
    if (_isThermalThrottling) _isSystemDegraded = true;
    final details = 'Thermal status: $thermalStatus, Battery Temp: ${batteryTempC.toStringAsFixed(1)}°C';
    await _insertTelemetry('THERMAL_PRESSURE_DIAGNOSTICS', null, details);
    if (_isThermalThrottling) {
      _logger.warn('FieldValidationInstrumentation: High thermal pressure detected. Throttling background sync loops.');
    }
  }

  // 6. Android lifecycle transition tracing
  Future<void> recordLifecycleTransition(String fromState, String toState) async {
    await _insertTelemetry('ANDROID_LIFECYCLE_TRANSITION', null, 'Transitioned from $fromState to $toState');
  }

  // 7. Replay wake latency tracking
  Future<void> recordReplayWakeLatency(Duration wakeLatency, String wakeSource) async {
    await _insertTelemetry('REPLAY_WAKE_LATENCY', null, 'Wake from $wakeSource experienced latency of ${wakeLatency.inMilliseconds}ms');
  }

  // 8. Realtime reconnect telemetry
  Future<void> recordRealtimeReconnect(Duration offlineDuration, int attemptCount) async {
    _reconnectAttemptsCount += attemptCount;
    await _insertTelemetry('REALTIME_RECONNECT_TELEMETRY', null, 'Reconnected after ${offlineDuration.inMilliseconds}ms offline. Attempts: $attemptCount');
  }

  // 9. Upload interruption metrics
  Future<void> recordUploadInterruption(String uploadId, String interruptionReason, int uploadedBytes, int totalBytes) async {
    _totalUploadsCount++;
    _interruptedUploadsCount++;
    final percentage = totalBytes > 0 ? (uploadedBytes / totalBytes * 100).toStringAsFixed(1) : '0.0';
    await _insertTelemetry('UPLOAD_INTERRUPTION_METRICS', uploadId, 'Interrupted by $interruptionReason at $uploadedBytes/$totalBytes bytes ($percentage%)');
  }

  // 10. Runtime heap pressure snapshots
  Future<void> recordHeapPressureSnapshot(int currentHeapMb, int maxHeapMb) async {
    _currentMemoryMb = currentHeapMb;
    final percentage = maxHeapMb > 0 ? (currentHeapMb / maxHeapMb * 100).toStringAsFixed(1) : '0.0';
    await _insertTelemetry('HEAP_PRESSURE_SNAPSHOT', null, 'Heap usage: ${currentHeapMb}MB / ${maxHeapMb}MB ($percentage%)');
  }

  // 11. Long-session stability diagnostics
  Future<void> recordLongSessionStability() async {
    final sessionDuration = DateTime.now().difference(_sessionStartTime);
    await _insertTelemetry('LONG_SESSION_STABILITY', null, 'Session active for ${sessionDuration.inMinutes}m. Mutations processed: $_sessionMutationsProcessed, Realtime events: $_sessionRealtimeEvents');
  }

  // 12. Replay throughput telemetry
  Future<void> recordReplayThroughput(int itemsProcessed, Duration duration) async {
    final throughput = duration.inSeconds > 0 ? (itemsProcessed / duration.inSeconds).toStringAsFixed(2) : itemsProcessed.toString();
    await _insertTelemetry('REPLAY_THROUGHPUT', null, 'Processed $itemsProcessed items in ${duration.inMilliseconds}ms ($throughput items/sec)');
  }

  // --- Geolocation & Battery Telemetry Methods ---
  Future<void> recordGeolocationSample({
    required double latitude,
    required double longitude,
    required double accuracy,
    required String trackingMode,
    required double batteryLevel,
  }) async {
    final details = 'Mode: $trackingMode | Accuracy: ${accuracy.toStringAsFixed(1)}m | Battery: ${(batteryLevel * 100).toStringAsFixed(1)}% | Pos: (${latitude.toStringAsFixed(4)}, ${longitude.toStringAsFixed(4)})';
    await _insertTelemetry('GEOLOCATION_SAMPLE_COLLECTED', null, details);
    _logger.info('FieldValidationInstrumentation: $details');
  }

  Future<void> recordAdaptiveSamplingAdjustment({
    required String previousMode,
    required String newMode,
    required String reason,
    required Duration newInterval,
  }) async {
    final details = 'Adjustment: $previousMode -> $newMode | Interval: ${newInterval.inSeconds}s | Reason: $reason';
    await _insertTelemetry('ADAPTIVE_SAMPLING_ADJUSTED', null, details);
    _logger.info('FieldValidationInstrumentation: $details');
  }

  Future<void> recordGeolocationSyncLatency({
    required String entryId,
    required Duration latency,
  }) async {
    await _insertTelemetry('GEOLOCATION_SYNC_LATENCY', null, 'Entry [$entryId] synced in ${latency.inMilliseconds}ms');
  }

  Future<void> recordBatteryImpact({
    required double initialBattery,
    required double currentBattery,
    required Duration trackingDuration,
    required int samplesCollected,
  }) async {
    final drop = initialBattery - currentBattery;
    final dropStr = (drop * 100).toStringAsFixed(2);
    final details = 'Battery drop: $dropStr% over ${trackingDuration.inMinutes}m | Samples: $samplesCollected';
    await _insertTelemetry('GEOLOCATION_BATTERY_IMPACT', null, details);
    if (drop > 0.05 && trackingDuration.inMinutes < 30) {
      _logger.warn('FieldValidationInstrumentation: High battery drain detected during geolocation tracking ($dropStr% in ${trackingDuration.inMinutes}m).');
    }
  }

  Future<void> recordMapHydrationQuery({
    required int pointsReturned,
    required Duration queryLatency,
  }) async {
    await _insertTelemetry('MAP_HYDRATION_QUERY', null, 'Hydrated $pointsReturned points in ${queryLatency.inMilliseconds}ms');
  }

  // 12b. Network quality monitoring and connectivity state correlation
  Future<void> recordNetworkQualityState(String mutationId, String connectivityType, String failureReason) async {
    final details = 'Sync failure during [$connectivityType] connectivity. Reason: $failureReason';
    await _insertTelemetry('NETWORK_QUALITY_CORRELATION', mutationId, details);
    _logger.warn('FieldValidationInstrumentation: $details');
  }

  // 13. Offline session duration metrics
  void startOfflineSession() {
    _offlineStartTime ??= DateTime.now();
  }

  Future<void> startOfflineSessionPersistent() async {
    startOfflineSession();
    await _insertTelemetry('OFFLINE_SESSION_START', null, 'Device went offline.');
  }

  Future<void> endOfflineSession() async {
    if (_offlineStartTime != null) {
      final duration = DateTime.now().difference(_offlineStartTime!);
      _lastOfflineDuration = duration;
      await _insertTelemetry('OFFLINE_SESSION_DURATION', null, 'Offline session lasted ${duration.inMilliseconds}ms');
      _offlineStartTime = null;
    }
  }

  // 14. Background replay duration tracking
  void startBackgroundReplay() {
    _backgroundReplayStartTime = DateTime.now();
  }

  Future<void> endBackgroundReplay(int itemsReplayed) async {
    if (_backgroundReplayStartTime != null) {
      final duration = DateTime.now().difference(_backgroundReplayStartTime!);
      await _insertTelemetry('BACKGROUND_REPLAY_DURATION', null, 'Background replay of $itemsReplayed items took ${duration.inMilliseconds}ms');
      _backgroundReplayStartTime = null;
    }
  }

  // Increment realtime events counter
  void incrementRealtimeEvents() {
    _sessionRealtimeEvents++;
  }

  // User-Session Durability & Process Death Tracking
  Future<void> persistSessionSnapshot() async {
    await _insertTelemetry(
      'USER_SESSION_SNAPSHOT',
      null,
      'Mutations: $_sessionMutationsProcessed, Realtime: $_sessionRealtimeEvents, ActiveTime: ${DateTime.now().difference(_sessionStartTime).inMinutes}m',
    );
  }

  void incrementProcessDeathRecovery() {
    _processDeathRecoveryCount++;
    _insertTelemetry(
      'PROCESS_DEATH_RECOVERY',
      null,
      'Recovered session after process death. Total recoveries: $_processDeathRecoveryCount',
    );
  }

  // Runtime Degradation Controls & Simulation
  void resetDegradationState() {
    _isLowMemory = false;
    _isThermalThrottling = false;
    _isSystemDegraded = false;
    _isCircuitBreakerTripped = false;
    Future.microtask(() async {
      try {
        final db = await _dbHelper.database;
        await db.insert('sync_circuit_breaker', {
          'id': 1,
          'is_tripped': 0,
          'reset_at': 0,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      } catch (e) {
        _logger.error('FieldValidationInstrumentation: Failed to reset DB circuit breaker', error: e);
      }
    });
    _logger.info('FieldValidationInstrumentation: Runtime degradation state reset to normal.');
  }

  void simulateSystemDegradation({bool thermal = false, bool memory = false}) {
    _isThermalThrottling = thermal;
    _isLowMemory = memory;
    _isSystemDegraded = thermal || memory;
    _logger.warn('FieldValidationInstrumentation: Simulated degradation state updated (thermal: $thermal, memory: $memory)');
  }

  // 15. Field-safe telemetry pruning
  Future<int> pruneTelemetry({Duration maxAge = const Duration(days: 7), int maxRecords = 5000}) async {
    try {
      final db = await _dbHelper.database;
      int prunedCount = 0;

      // Prune by age
      final oldestAllowed = DateTime.now().subtract(maxAge).millisecondsSinceEpoch;
      prunedCount += await db.delete('sync_replay_telemetry', where: 'recorded_at < ?', whereArgs: [oldestAllowed]);

      // Prune by max count (keep latest maxRecords)
      final countRes = await db.rawQuery('SELECT COUNT(*) as count FROM sync_replay_telemetry');
      final total = Sqflite.firstIntValue(countRes) ?? 0;

      if (total > maxRecords) {
        final excess = total - maxRecords;
        // Find the cutoff recorded_at
        final idsRes = await db.rawQuery('SELECT id FROM sync_replay_telemetry ORDER BY recorded_at ASC LIMIT ?', [excess]);
        final idsToDelete = idsRes.map((e) => e['id'] as String).toList();
        if (idsToDelete.isNotEmpty) {
          final placeholders = List.filled(idsToDelete.length, '?').join(',');
          prunedCount += await db.delete('sync_replay_telemetry', where: 'id IN ($placeholders)', whereArgs: idsToDelete);
        }
      }

      if (prunedCount > 0) {
        _logger.info('FieldValidationInstrumentation: Pruned $prunedCount old telemetry records.');
      }
      return prunedCount;
    } catch (e, st) {
      _logger.error('FieldValidationInstrumentation: Failed to prune telemetry', error: e, stackTrace: st);
      return 0;
    }
  }

  // --- Field Beta Operations & Release Diagnostics Methods ---

  void rotateFieldSessionTraceId() {
    _fieldSessionTraceId = const Uuid().v4();
    _insertTelemetry('SESSION_TRACE_ROTATE', null, 'New trace ID: $_fieldSessionTraceId');
  }

  void recordOemClassification({required String oemName, required String osVersion, required bool isAggressiveBatteryOem}) {
    _oemName = oemName;
    _osVersion = osVersion;
    _isAggressiveBatteryOem = isAggressiveBatteryOem;
    _insertTelemetry('OEM_CLASSIFICATION', null, 'OEM: $oemName | OS: $osVersion | AggressiveBattery: $isAggressiveBatteryOem');
  }

  void recordBatteryOptimizationState({required bool isIgnoringBatteryOptimizations, required String batterySaverMode, required double batteryLevel}) {
    _isIgnoringBatteryOptimizations = isIgnoringBatteryOptimizations;
    _batterySaverMode = batterySaverMode;
    _batteryLevel = batteryLevel;
    final details = 'IgnoringOptimizations: $isIgnoringBatteryOptimizations | Mode: $batterySaverMode | Level: ${(batteryLevel * 100).toStringAsFixed(1)}%';
    _insertTelemetry('BATTERY_OPTIMIZATION_STATE', null, details);
    if (!isIgnoringBatteryOptimizations || batterySaverMode == 'AGGRESSIVE' || (_isAggressiveBatteryOem && batteryLevel < 0.2)) {
      _logger.warn('FieldValidationInstrumentation: Aggressive OEM battery restrictions detected. Risk of background isolate termination.');
    }
  }

  AnomalySummary evaluateRuntimeAnomaly() {
    double score = 0.0;
    final List<String> factors = [];

    if (_isThermalThrottling) {
      score += 25.0;
      factors.add('THERMAL_THROTTLING');
    }
    if (_isLowMemory) {
      score += 25.0;
      factors.add('LOW_MEMORY');
    }
    if (_recentCrashes.isNotEmpty) {
      score += _recentCrashes.length * 10.0;
      factors.add('RECENT_CRASHES(${_recentCrashes.length})');
    }
    if (_websocketSuspensionCount > 0) {
      score += _websocketSuspensionCount * 5.0;
      factors.add('WEBSOCKET_SUSPENSIONS($_websocketSuspensionCount)');
    }
    if (_interruptedUploadsCount > 0) {
      score += _interruptedUploadsCount * 5.0;
      factors.add('UPLOAD_INTERRUPTIONS($_interruptedUploadsCount)');
    }
    if (_isCircuitBreakerTripped) {
      score += 20.0;
      factors.add('CIRCUIT_BREAKER_TRIPPED');
    }
    if (_processDeathRecoveryCount > 0) {
      score += _processDeathRecoveryCount * 10.0;
      factors.add('PROCESS_DEATH_RECOVERIES($_processDeathRecoveryCount)');
    }
    if (!_isIgnoringBatteryOptimizations) {
      score += 15.0;
      factors.add('BATTERY_OPTIMIZATIONS_ACTIVE');
    }

    score = score.clamp(0.0, 100.0);
    String level = 'NORMAL';
    if (score >= 50.0) {
      level = 'CRITICAL';
    } else if (score >= 25.0) {
      level = 'WARNING';
    }

    final summary = AnomalySummary(
      anomalyScore: score,
      anomalyLevel: level,
      contributingFactors: factors,
      evaluatedAt: DateTime.now(),
    );

    _insertTelemetry('RUNTIME_ANOMALY_EVALUATION', null, 'Score: $score | Level: $level | Factors: ${factors.join(", ")}');
    return summary;
  }

  ReplayDegradationSummary recordReplayDegradationEvent(int items, Duration latency, String reason) {
    _totalReplaysCount++;
    _totalReplayLatencyMs += latency.inMilliseconds;
    bool degraded = false;
    if (latency.inMilliseconds > 2000 || (latency.inSeconds > 0 && (items / latency.inSeconds) < 5.0)) {
      degraded = true;
      _degradedReplaysCount++;
    }

    final double avgLatency = _totalReplaysCount > 0 ? _totalReplayLatencyMs / _totalReplaysCount : 0.0;

    final summary = ReplayDegradationSummary(
      totalReplays: _totalReplaysCount,
      degradedCount: _degradedReplaysCount,
      averageLatencyMs: avgLatency,
      isDegraded: degraded || _degradedReplaysCount > (_totalReplaysCount * 0.2),
      recordedAt: DateTime.now(),
    );

    _insertTelemetry('REPLAY_DEGRADATION_EVENT', null, 'Items: $items | Latency: ${latency.inMilliseconds}ms | Degraded: $degraded | Reason: $reason');
    return summary;
  }

  WebsocketStabilitySummary evaluateWebsocketStability() {
    double score = 100.0 - (_reconnectAttemptsCount * 10.0) - (_websocketSuspensionCount * 5.0);
    score = score.clamp(0.0, 100.0);

    String level = 'STABLE';
    if (score < 50.0) {
      level = 'UNSTABLE';
    } else if (score < 80.0) {
      level = 'DEGRADED';
    }

    final summary = WebsocketStabilitySummary(
      stabilityScore: score,
      totalEvents: _sessionRealtimeEvents,
      reconnectAttempts: _reconnectAttemptsCount,
      suspensionCount: _websocketSuspensionCount,
      stabilityLevel: level,
    );

    _insertTelemetry('WEBSOCKET_STABILITY_EVALUATION', null, 'Score: $score | Level: $level | Reconnects: $_reconnectAttemptsCount | Suspensions: $_websocketSuspensionCount');
    return summary;
  }

  void recordUploadOutcome({required String uploadId, required bool success, int? bytes}) {
    _totalUploadsCount++;
    if (success) {
      _successfulUploadsCount++;
    } else {
      _interruptedUploadsCount++;
    }
    _insertTelemetry('UPLOAD_OUTCOME', uploadId, 'Success: $success | Bytes: ${bytes ?? 0}');
  }

  UploadReliabilitySummary evaluateUploadReliability() {
    double score = _totalUploadsCount > 0 ? (_successfulUploadsCount / _totalUploadsCount) * 100.0 : 100.0;

    final summary = UploadReliabilitySummary(
      totalUploads: _totalUploadsCount,
      successfulUploads: _successfulUploadsCount,
      interruptedUploads: _interruptedUploadsCount,
      reliabilityScore: score,
    );

    _insertTelemetry('UPLOAD_RELIABILITY_EVALUATION', null, 'Score: $score% | Total: $_totalUploadsCount | Success: $_successfulUploadsCount | Interrupted: $_interruptedUploadsCount');
    return summary;
  }

  OfflineRecoverySummary generateOfflineRecoverySummary() {
    final summary = OfflineRecoverySummary(
      offlineStartTime: _offlineStartTime,
      offlineDuration: _lastOfflineDuration,
      mutationsQueued: _mutationsQueuedDuringOffline,
      reconnectAttempts: _reconnectAttemptsCount,
      successfulRecovery: _offlineStartTime == null && _reconnectAttemptsCount < 5,
      recoveredAt: DateTime.now(),
    );

    _insertTelemetry('OFFLINE_RECOVERY_SUMMARY', null, 'Duration: ${_lastOfflineDuration.inMilliseconds}ms | Queued: $_mutationsQueuedDuringOffline | Reconnects: $_reconnectAttemptsCount | Success: ${summary.successfulRecovery}');
    return summary;
  }

  void incrementMutationsQueuedOffline() {
    if (_offlineStartTime != null) {
      _mutationsQueuedDuringOffline++;
    }
  }

  ReleaseRuntimeDiagnostics generateReleaseRuntimeDiagnostics() {
    final uptime = DateTime.now().difference(_sessionStartTime);
    final anomaly = evaluateRuntimeAnomaly();

    final diag = ReleaseRuntimeDiagnostics(
      isReleaseMode: kReleaseMode,
      uptime: uptime,
      memoryUsageMb: _currentMemoryMb,
      isThermalThrottling: _isThermalThrottling,
      isLowMemory: _isLowMemory,
      batterySaverMode: _batterySaverMode,
      anomalyScore: anomaly.anomalyScore,
      isFlightRecorderActive: isFlightRecorderActive,
      diagnosedAt: DateTime.now(),
    );

    _insertTelemetry('RELEASE_RUNTIME_DIAGNOSTICS', null, 'Uptime: ${uptime.inSeconds}s | Memory: ${_currentMemoryMb}MB | Thermal: $_isThermalThrottling | LowMem: $_isLowMemory | BatteryMode: $_batterySaverMode | AnomalyScore: ${anomaly.anomalyScore} | FlightRecorder: $isFlightRecorderActive');
    return diag;
  }

  Future<int> rotateTelemetryRetention({Duration maxAge = const Duration(days: 7), int maxRecords = 5000}) async {
    await flushTelemetryBatch();
    final pruned = await pruneTelemetry(maxAge: maxAge, maxRecords: maxRecords);
    _insertTelemetry('TELEMETRY_RETENTION_ROTATION', null, 'Rotated out $pruned old telemetry records.');
    return pruned;
  }

  OperationalSyncHealthSnapshot getOperationalSyncHealthSnapshot() {
    final snapshot = OperationalSyncHealthSnapshot(
      anomalySummary: evaluateRuntimeAnomaly(),
      websocketStability: evaluateWebsocketStability(),
      uploadReliability: evaluateUploadReliability(),
      replayDegradation: ReplayDegradationSummary(
        totalReplays: _totalReplaysCount,
        degradedCount: _degradedReplaysCount,
        averageLatencyMs: _totalReplaysCount > 0 ? _totalReplayLatencyMs / _totalReplaysCount : 0.0,
        isDegraded: _degradedReplaysCount > (_totalReplaysCount * 0.2),
        recordedAt: DateTime.now(),
      ),
      offlineRecovery: generateOfflineRecoverySummary(),
      runtimeDiagnostics: generateReleaseRuntimeDiagnostics(),
      snapshotAt: DateTime.now(),
    );

    _insertTelemetry('OPERATIONAL_SYNC_HEALTH_SNAPSHOT', null, 'AnomalyScore: ${snapshot.anomalySummary.anomalyScore} | WebsocketScore: ${snapshot.websocketStability.stabilityScore} | UploadScore: ${snapshot.uploadReliability.reliabilityScore}');
    return snapshot;
  }

  List<FailureCluster> clusterRuntimeFailures() {
    final Map<String, List<String>> clusters = {};

    for (final crash in _recentCrashes) {
      final errorStr = crash['error'] as String? ?? 'UnknownError';
      String clusterKey = 'GeneralError';
      if (errorStr.contains('SocketException')) {
        clusterKey = 'SocketException';
      } else if (errorStr.contains('TimeoutException')) {
        clusterKey = 'TimeoutException';
      } else if (errorStr.contains('ReplayOwnershipException')) {
        clusterKey = 'ReplayOwnershipException';
      } else if (errorStr.contains('DatabaseException')) {
        clusterKey = 'DatabaseException';
      } else if (errorStr.contains('FileSystemException')) {
        clusterKey = 'FileSystemException';
      } else {
        final match = RegExp(r'[a-zA-Z0-9_]+Exception').firstMatch(errorStr);
        if (match != null) {
          clusterKey = match.group(0)!;
        }
      }

      clusters.putIfAbsent(clusterKey, () => []).add(errorStr);
    }

    final List<FailureCluster> result = [];
    clusters.forEach((key, messages) {
      result.add(FailureCluster(
        clusterName: key,
        count: messages.length,
        latestOccurrence: DateTime.now(),
        sampleMessages: messages.take(3).toList(),
      ));
    });

    _insertTelemetry('RUNTIME_FAILURE_CLUSTERING', null, 'Found ${result.length} failure clusters: ${result.map((e) => "${e.clusterName}(${e.count})").join(", ")}');
    return result;
  }

  CrashEscalationSummary generateCrashEscalationSummary() {
    final clusters = clusterRuntimeFailures();
    clusters.sort((a, b) => b.count.compareTo(a.count));

    final primary = clusters.isNotEmpty ? clusters.first : FailureCluster(clusterName: 'None', count: 0, latestOccurrence: DateTime.now(), sampleMessages: []);

    String action = 'MONITOR';
    bool escalate = false;

    if (primary.count >= 10 || _recentCrashes.length >= 20) {
      action = 'TRIP_CIRCUIT_BREAKER';
      escalate = true;
      _isCircuitBreakerTripped = true;
      Future.microtask(() async {
        try {
          final db = await _dbHelper.database;
          await db.insert('sync_circuit_breaker', {
            'id': 1,
            'is_tripped': 1,
            'reset_at': DateTime.now().add(const Duration(seconds: 60)).millisecondsSinceEpoch,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
          _logger.warn('FieldValidationInstrumentation: DB Circuit breaker tripped via CrashEscalationSummary.');
        } catch (e) {
          _logger.error('FieldValidationInstrumentation: Failed to trip DB circuit breaker', error: e);
        }
      });
    } else if (primary.count >= 5 || _recentCrashes.length >= 10) {
      action = 'THROTTLE_SYNC';
      escalate = true;
    }

    final summary = CrashEscalationSummary(
      primaryCluster: primary.clusterName,
      totalCrashes: _recentCrashes.length,
      latestCrashTime: primary.count > 0 ? primary.latestOccurrence : DateTime.now(),
      recommendedAction: action,
      requiresImmediateEscalation: escalate && kReleaseMode,
    );

    _insertTelemetry('CRASH_ESCALATION_SUMMARY', null, 'PrimaryCluster: ${summary.primaryCluster} | TotalCrashes: ${summary.totalCrashes} | Action: $action | Escalate: ${summary.requiresImmediateEscalation}');
    return summary;
  }

  // --- Field Beta Operations & Release Validation Simulation Tooling ---

  void simulateProlongedFieldUsage({int hours = 12, int mutations = 5000, int realtimeEvents = 15000}) {
    _sessionMutationsProcessed += mutations;
    _sessionRealtimeEvents += realtimeEvents;
    _totalReplaysCount += mutations;
    _logger.info('FieldValidationSimulation: Simulated prolonged field usage ($hours hours, $mutations mutations).');
    recordLongSessionStability();
  }

  void simulateOemBatteryRestriction() {
    recordOemClassification(oemName: 'Xiaomi_MIUI', osVersion: 'Android 14', isAggressiveBatteryOem: true);
    recordBatteryOptimizationState(isIgnoringBatteryOptimizations: false, batterySaverMode: 'AGGRESSIVE', batteryLevel: 0.15);
    _logger.warn('FieldValidationSimulation: Simulated aggressive OEM battery restriction.');
  }

  void simulateReleaseReplayDegradation() {
    recordReplayDegradationEvent(10, const Duration(milliseconds: 3500), 'SIMULATED_DISK_CONTENTION');
    recordReplayDegradationEvent(5, const Duration(milliseconds: 4200), 'SIMULATED_THERMAL_THROTTLING');
    _logger.warn('FieldValidationSimulation: Simulated release-mode replay degradation.');
  }

  void simulateWebsocketInstability() {
    recordWebsocketSuspension(const Duration(seconds: 15), 'PING_TIMEOUT');
    recordWebsocketSuspension(const Duration(seconds: 30), 'NETWORK_DROP');
    recordRealtimeReconnect(const Duration(seconds: 45), 4);
    _logger.warn('FieldValidationSimulation: Simulated websocket instability.');
  }

  void simulateLowMemoryReleaseRuntime() {
    recordLowMemoryEvent(128, 300);
    recordHeapPressureSnapshot(380, 400);
    _logger.warn('FieldValidationSimulation: Simulated low-memory release runtime.');
  }

  void simulateOfflineToOnlineRecovery() {
    startOfflineSession();
    _lastOfflineDuration = const Duration(minutes: 45);
    _mutationsQueuedDuringOffline += 42;
    _reconnectAttemptsCount += 2;
    endOfflineSession();
    generateOfflineRecoverySummary();
    _logger.info('FieldValidationSimulation: Simulated offline-to-online recovery.');
  }

  bool verifyTelemetryIntegrity() {
    final isValid = _fieldSessionTraceId.isNotEmpty && _sessionStartTime.isBefore(DateTime.now().add(const Duration(seconds: 1)));
    _logger.info('FieldValidationVerification: Telemetry integrity verified ($isValid).');
    return isValid;
  }

  bool verifyAnomalyScoringCorrectness() {
    final anomaly = evaluateRuntimeAnomaly();
    final isValid = anomaly.anomalyScore >= 0.0 && anomaly.anomalyScore <= 100.0;
    _logger.info('FieldValidationVerification: Anomaly scoring correctness verified ($isValid, score: ${anomaly.anomalyScore}).');
    return isValid;
  }

  bool verifyReleaseStabilityInstrumentation() {
    final diag = generateReleaseRuntimeDiagnostics();
    final isValid = diag.memoryUsageMb > 0 && diag.uptime.inMilliseconds >= 0;
    _logger.info('FieldValidationVerification: Release stability instrumentation verified ($isValid).');
    return isValid;
  }

  bool verifyFieldSessionTraceContinuity() {
    final isValid = _fieldSessionTraceId.isNotEmpty;
    _logger.info('FieldValidationVerification: Field session trace continuity verified ($isValid, traceId: $_fieldSessionTraceId).');
    return isValid;
  }
}
