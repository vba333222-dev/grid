import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:uuid/uuid.dart';

import '../../local_db/database_helper.dart';
import '../../observability/app_logger.dart';
import '../observability/field_validation_instrumentation.dart';
import '../orchestration/mutation_context.dart';
import '../orchestration/sync_engine_outbox.dart';
import '../../../../src/features/field_camera/data/services/location_service.dart';
import 'geolocation_models.dart';

final geolocationServiceProvider = Provider<GeolocationService>((ref) {
  return GeolocationService(
    dbHelper: DatabaseHelper.instance,
    outbox: ref.watch(syncEngineOutboxProvider),
    instrumentation: ref.watch(fieldValidationInstrumentationProvider),
    logger: ref.watch(appLoggerProvider),
    locationService: LocationService(),
  );
});

class GeolocationService {
  final DatabaseHelper _dbHelper;
  final SyncEngineOutbox _outbox;
  final FieldValidationInstrumentationService _instrumentation;
  final AppLogger _logger;
  final LocationService _locationService;

  Timer? _trackingTimer;
  TrackingMode _currentTrackingMode = TrackingMode.active;
  Duration _currentInterval = const Duration(seconds: 30);
  double _lastSpeed = 0.0;
  DateTime? _lastTrackingTime;

  GeolocationService({
    required DatabaseHelper dbHelper,
    required SyncEngineOutbox outbox,
    required FieldValidationInstrumentationService instrumentation,
    required AppLogger logger,
    required LocationService locationService,
  })  : _dbHelper = dbHelper,
        _outbox = outbox,
        _instrumentation = instrumentation,
        _logger = logger,
        _locationService = locationService;

  TrackingMode get currentTrackingMode => _currentTrackingMode;
  Duration get currentInterval => _currentInterval;

  /// Starts durable foreground/background position tracking with adaptive sampling.
  Future<void> startTracking() async {
    _logger.info('GeolocationService: Initializing offline-first position tracking.');
    await recordCurrentPosition(isBackground: false);
    _scheduleNextForegroundSample();
  }

  /// Stops active position tracking.
  void stopTracking() {
    _trackingTimer?.cancel();
    _trackingTimer = null;
    _logger.info('GeolocationService: Stopped active position tracking.');
  }

  void _scheduleNextForegroundSample() {
    _trackingTimer?.cancel();
    _trackingTimer = Timer(_currentInterval, () async {
      await recordCurrentPosition(isBackground: false);
      _scheduleNextForegroundSample();
    });
  }

  /// Records current position, adjusts adaptive sampling, stores durably, and queues sync.
  Future<void> recordCurrentPosition({bool isBackground = false}) async {
    final startTime = DateTime.now();
    final initialBattery = _instrumentation.batteryLevel;

    Position? pos;
    try {
      if (isBackground) {
        // In background, prefer last known or direct geolocator to avoid permission UI blocks
        pos = await Geolocator.getLastKnownPosition();
        pos ??= await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 15),
          ),
        );
      } else {
        pos = await _locationService.getCurrentPosition();
      }
    } catch (e, st) {
      _logger.error('GeolocationService: Failed to acquire GPS position', error: e, stackTrace: st);
    }

    if (pos == null) {
      _logger.warn('GeolocationService: GPS position unavailable. Skipping sampling cycle.');
      return;
    }

    _lastSpeed = pos.speed;

    // 1. Adaptive GPS Sampling Logic (Movement-aware & Battery-aware)
    final oldMode = _currentTrackingMode;
    final oldInterval = _currentInterval;

    if (initialBattery < 0.15 || _instrumentation.batterySaverMode == 'AGGRESSIVE') {
      _currentTrackingMode = TrackingMode.batterySaver;
      _currentInterval = const Duration(minutes: 15);
    } else if (initialBattery < 0.40) {
      _currentTrackingMode = TrackingMode.adaptive;
      _currentInterval = const Duration(minutes: 5);
    } else if (_lastSpeed < 0.5) {
      // Stationary or very slow movement
      _currentTrackingMode = TrackingMode.stationary;
      _currentInterval = const Duration(minutes: 10);
    } else if (_lastSpeed > 5.0) {
      // High speed movement (vehicle)
      _currentTrackingMode = TrackingMode.active;
      _currentInterval = const Duration(seconds: 15);
    } else {
      // Normal walking speed
      _currentTrackingMode = TrackingMode.adaptive;
      _currentInterval = const Duration(seconds: 45);
    }

    if (oldMode != _currentTrackingMode || oldInterval != _currentInterval) {
      await _instrumentation.recordAdaptiveSamplingAdjustment(
        previousMode: oldMode.name,
        newMode: _currentTrackingMode.name,
        reason: 'Battery: ${(initialBattery * 100).toStringAsFixed(1)}%, Speed: ${_lastSpeed.toStringAsFixed(1)}m/s',
        newInterval: _currentInterval,
      );
    }

    // 2. Durable Position Tracking Persistence
    final entryId = const Uuid().v4();
    final entry = GeolocationEntry(
      id: entryId,
      latitude: pos.latitude,
      longitude: pos.longitude,
      altitude: pos.altitude,
      accuracy: pos.accuracy,
      speed: pos.speed,
      heading: pos.heading,
      timestamp: startTime,
      batteryLevel: initialBattery,
      trackingMode: _currentTrackingMode,
    );

    await _dbHelper.insertGeolocationEntry(entry.toDbMap());

    await _instrumentation.recordGeolocationSample(
      latitude: pos.latitude,
      longitude: pos.longitude,
      accuracy: pos.accuracy,
      trackingMode: _currentTrackingMode.name,
      batteryLevel: initialBattery,
    );

    // 3. Replay-safe position synchronization via Outbox
    final mutationId = const Uuid().v4();
    final mutationContext = MutationContext<Map<String, dynamic>>(
      mutationId: mutationId,
      entityId: entryId,
      entityType: 'geolocation_tracking',
      type: MutationType.create,
      payload: entry.toJson(),
      idempotencyKey: 'geo_$entryId',
      createdAt: startTime,
      priority: 70, // High priority for position synchronization
    );

    await _outbox.enqueue(mutationContext);
    await _dbHelper.markGeolocationSynced(entryId, mutationId: mutationId);

    // 4. Battery impact recording
    final currentBattery = _instrumentation.batteryLevel;
    final duration = _lastTrackingTime != null ? startTime.difference(_lastTrackingTime!) : const Duration(seconds: 30);
    _lastTrackingTime = startTime;

    await _instrumentation.recordBatteryImpact(
      initialBattery: initialBattery,
      currentBattery: currentBattery,
      trackingDuration: duration,
      samplesCollected: 1,
    );
  }

  /// Synchronizes pending unsynced geolocation entries.
  Future<void> syncPendingGeolocationEntries() async {
    _logger.info('GeolocationService: Polling for pending unsynced geolocation entries.');
    final unsynced = await _dbHelper.getUnsyncedGeolocations();
    if (unsynced.isEmpty) return;

    for (final map in unsynced) {
      final entry = GeolocationEntry.fromDbMap(map);
      final mutationId = const Uuid().v4();
      final mutationContext = MutationContext<Map<String, dynamic>>(
        mutationId: mutationId,
        entityId: entry.id,
        entityType: 'geolocation_tracking',
        type: MutationType.create,
        payload: entry.toJson(),
        idempotencyKey: 'geo_${entry.id}',
        createdAt: entry.timestamp,
        priority: 70, // High priority for position synchronization
      );

      final syncStart = DateTime.now();
      await _outbox.enqueue(mutationContext);
      await _dbHelper.markGeolocationSynced(entry.id, mutationId: mutationId);

      await _instrumentation.recordGeolocationSyncLatency(
        entryId: entry.id,
        latency: DateTime.now().difference(syncStart),
      );
    }
  }

  /// Retrieves geolocations within a specific time window for map hydration.
  Future<List<GeolocationEntry>> getMapHydrationPoints(DateTime start, DateTime end) async {
    final queryStart = DateTime.now();
    final rows = await _dbHelper.getGeolocationsForMap(
      startTimeMs: start.millisecondsSinceEpoch,
      endTimeMs: end.millisecondsSinceEpoch,
    );

    final results = rows.map((m) => GeolocationEntry.fromDbMap(m)).toList();

    await _instrumentation.recordMapHydrationQuery(
      pointsReturned: results.length,
      queryLatency: DateTime.now().difference(queryStart),
    );

    return results;
  }

  /// Retrieves latest position metadata for attaching to field captured media.
  Future<GeolocationEntry?> getLatestPositionMetadata() async {
    final map = await _dbHelper.getLatestGeolocation();
    if (map == null) return null;
    return GeolocationEntry.fromDbMap(map);
  }

  /// Retrieves closest position metadata to a specific target timestamp.
  Future<GeolocationEntry?> getClosestPositionMetadata(DateTime targetTime, {Duration maxDiff = const Duration(minutes: 5)}) async {
    final map = await _dbHelper.getClosestGeolocation(
      targetTime.millisecondsSinceEpoch,
      maxDiffMs: maxDiff.inMilliseconds,
    );
    if (map == null) return null;
    return GeolocationEntry.fromDbMap(map);
  }
}
