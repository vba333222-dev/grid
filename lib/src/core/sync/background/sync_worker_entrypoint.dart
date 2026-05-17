import 'package:flutter/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workmanager/workmanager.dart';
import '../sync_engine.dart';
import '../observability/field_validation_instrumentation.dart';
import '../geolocation/geolocation_service.dart';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    debugPrint('Native Background Worker triggered: $taskName');
    
    // 1. Isolate-safe dependency injection & ProviderContainer lifecycle synchronization
    final container = ProviderContainer();
    SyncEngine? syncEngine;
    try {
      WidgetsFlutterBinding.ensureInitialized();
      
      if (taskName == BackgroundSyncManager.pruneTaskName) {
        final fieldInstrumentation = container.read(fieldValidationInstrumentationProvider);
        await fieldInstrumentation.pruneTelemetry();
        debugPrint('SyncWorker: Periodic telemetry pruning completed successfully.');
        return Future.value(true);
      }

      if (taskName == BackgroundSyncManager.geolocationTaskName) {
        final geolocationService = container.read(geolocationServiceProvider);
        await geolocationService.recordCurrentPosition(isBackground: true);
        await geolocationService.syncPendingGeolocationEntries();
        debugPrint('SyncWorker: Periodic geolocation tracking completed successfully.');
        return Future.value(true);
      }

      // 2. Isolate-safe SQLite access & Resolve SyncEngine via ProviderContainer
      final engine = await container.read(syncEngineProvider.future);
      syncEngine = engine;
      
      // 3. Background replay ownership safety & Replay wake consistency
      // Start background lease polling to establish single replay ownership in this isolate
      final pollingStarted = await engine.startBackgroundLeasePolling();
      if (!pollingStarted) {
        debugPrint('SyncWorker: Failed to acquire replay ownership lease. Another worker may be active.');
        return Future.value(false);
      }

      // 4. Execute sync loop with process death recovery & replay persistence across isolate restarts
      final success = await engine.processQueue();
      
      return success ? Future.value(true) : Future.value(false);
    } catch (e, stack) {
      debugPrint('Background Worker execution failed: $e\n$stack');
      return Future.value(false); // Signals WorkManager to apply native backoff
    } finally {
      // Gracefully stop lease polling and explicitly await release of distributed mutex locks
      // before disposing ProviderContainer and letting the isolate terminate.
      if (syncEngine != null) {
        try {
          await syncEngine.stopBackgroundLeasePolling();
        } catch (e) {
          debugPrint('SyncWorker: Error during stopBackgroundLeasePolling: $e');
        }
      }
      // Ensure ProviderContainer is cleanly disposed to terminate any isolate-level pruning timers
      container.dispose();
    }
  });
}

/// Helper managing background synchronization task scheduling via native WorkManager.
class BackgroundSyncManager {
  static const String _syncTaskName = 'com.grid.app.sync.worker';
  static const String pruneTaskName = 'com.grid.app.telemetry.prune';
  static const String geolocationTaskName = 'com.grid.app.geolocation.worker';

  static Future<void> initialize() async {
    await Workmanager().initialize(
      callbackDispatcher,
      isInDebugMode: kDebugMode,
    );
  }

  static Future<void> registerPeriodicSync() async {
    await Workmanager().registerPeriodicTask(
      _syncTaskName,
      _syncTaskName,
      frequency: const Duration(minutes: 15),
      constraints: Constraints(
        networkType: NetworkType.connected,
        requiresBatteryNotLow: true,
      ),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  }

  static Future<void> registerPeriodicTelemetryPruning() async {
    await Workmanager().registerPeriodicTask(
      pruneTaskName,
      pruneTaskName,
      frequency: const Duration(hours: 24),
      constraints: Constraints(
        networkType: NetworkType.connected,
        requiresBatteryNotLow: true,
      ),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  }

  static Future<void> registerPeriodicGeolocationTracking() async {
    await Workmanager().registerPeriodicTask(
      geolocationTaskName,
      geolocationTaskName,
      frequency: const Duration(minutes: 15),
      constraints: Constraints(
        networkType: NetworkType.notRequired,
        requiresBatteryNotLow: false, // Battery-aware logic handles throttling internally
      ),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  }

  static Future<void> scheduleImmediateSync() async {
    await Workmanager().registerOneOffTask(
      '${_syncTaskName}_oneoff_${DateTime.now().millisecondsSinceEpoch}',
      _syncTaskName,
      constraints: Constraints(
        networkType: NetworkType.connected,
      ),
      existingWorkPolicy: ExistingWorkPolicy.replace,
    );
  }
}
