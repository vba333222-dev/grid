import 'package:flutter/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:workmanager/workmanager.dart';
import '../sync_engine.dart';
import '../../local_db/database_helper.dart';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    debugPrint('Native Background Worker triggered: $taskName');
    
    try {
      WidgetsFlutterBinding.ensureInitialized();
      
      // Initialize durable database connection
      final db = await DatabaseHelper.instance.database;
      
      // Instantiate standalone SyncEngine for this isolate
      final syncEngine = SyncEngine(db);
      
      // Execute sync loop
      final success = await syncEngine.processQueue();
      
      return success ? Future.value(true) : Future.value(false);
    } catch (e, stack) {
      debugPrint('Background Worker execution failed: $e\n$stack');
      return Future.value(false); // Signals WorkManager to apply native backoff
    }
  });
}

/// Helper managing background synchronization task scheduling via native WorkManager.
class BackgroundSyncManager {
  static const String _syncTaskName = 'com.grid.app.sync.worker';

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
      existingWorkPolicy: ExistingWorkPolicy.keep,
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
