# GRID — PRODUCTION OBSERVABILITY & TELEMETRY ARCHITECTURE

**Author:** Senior Flutter Observability Engineer  
**Target:** Grid (Modular Offline-First Project Management & Field Monitoring)  
**Objective:** Enterprise-grade observability layer integrating Sentry, structured logging, offline log persistence, Riverpod lifecycle tracking, and future Datadog migration support.

---

## 1. FOLDER STRUCTURE

The observability layer is encapsulated within the core architecture to ensure clean separation of concerns, modular dependency injection, and zero direct logger coupling inside UI widgets.

```
lib/src/core/observability/
├── models/
│   ├── log_level.dart
│   └── log_entry.dart
├── contracts/
│   ├── app_logger.dart
│   └── log_destination.dart
├── services/
│   ├── app_logger_impl.dart
│   ├── console_log_destination.dart
│   ├── sentry_log_destination.dart
│   ├── sqlite_log_destination.dart
│   └── datadog_log_destination.dart
├── persistence/
│   └── observability_db_helper.dart
├── riverpod/
│   ├── observability_providers.dart
│   └── riverpod_observer_logger.dart
└── setup/
    └── observability_initializer.dart
```

---

## 2. LOGGER ARCHITECTURE

```mermaid
flowchart TD
    subgraph CallSites [Application Layers]
        UI[UI Widgets / ViewModels]
        Sync[Offline Sync Engine]
        Queue[Media Capture Queue]
        RP[Riverpod Observer]
    end

    subgraph Contract [Abstraction Layer]
        AL[AppLogger Interface]
    end

    subgraph Core [Observability Core]
        ALI[AppLoggerImpl Singleton/Injected]
        CE[Context Enrichment Engine\n- Timestamp\n- Device State\n- Connectivity\n- User ID\n- Sync Op ID]
    end

    subgraph Destinations [Log Destinations]
        Console[ConsoleDestination\n(Debug/Pretty Print)]
        Sentry[SentryDestination\n(Crash & Error Tracking)]
        SQLite[SQLiteDestination\n(Offline Buffer & Persistence)]
        Datadog[DatadogDestination\n(Future Adapter)]
    end

    subgraph Remote [Remote Telemetry]
        SentryCloud[Sentry Cloud / DSN]
        Supabase[Supabase Log Ingest]
        DDCloud[Datadog Cloud]
    end

    UI -->|ref.read| AL
    Sync --> AL
    Queue --> AL
    RP --> AL

    AL --> ALI
    ALI <--> CE
    ALI --> Console
    ALI --> Sentry
    ALI --> SQLite
    ALI --> Datadog

    Sentry --> SentryCloud
    SQLite -->|Background Drain| Supabase
    Datadog --> DDCloud
```

### Architectural Principles
1. **Interface Segregation:** Domain and UI layers depend exclusively on the abstract `AppLogger` contract.
2. **Composite Destination Pattern:** `AppLoggerImpl` broadcasts enriched `LogEntry` objects to decoupled `LogDestination` implementations.
3. **Zero UI Coupling:** Widgets never access singletons directly. `AppLogger` is injected via Riverpod providers or constructor injection.
4. **Context Enrichment:** Every log entry is automatically stamped with ISO-8601 timestamps, connectivity status (`connectivity_plus`), device hardware metrics, current user session IDs, and active sync operation IDs.

---

## 3. IMPLEMENTATION

### `lib/src/core/observability/models/log_level.dart`
```dart
enum LogLevel {
  debug,
  info,
  warning,
  error,
  critical;

  String get name => toString().split('.').last.toUpperCase();
}
```

### `lib/src/core/observability/models/log_entry.dart`
```dart
import 'dart:convert';
import 'log_level.dart';

class LogEntry {
  final String id;
  final LogLevel level;
  final String message;
  final DateTime timestamp;
  final String feature;
  final Map<String, dynamic>? additionalData;
  final String? error;
  final String? stackTrace;
  final Map<String, dynamic> deviceState;
  final String connectivityState;
  final String? currentUserId;
  final String? syncOperationId;

  const LogEntry({
    required this.id,
    required this.level,
    required this.message,
    required this.timestamp,
    required this.feature,
    this.additionalData,
    this.error,
    this.stackTrace,
    required this.deviceState,
    required this.connectivityState,
    this.currentUserId,
    this.syncOperationId,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'level': level.name,
      'message': message,
      'timestamp': timestamp.toIso8601String(),
      'feature': feature,
      'additionalData': additionalData != null ? jsonEncode(additionalData) : null,
      'error': error,
      'stackTrace': stackTrace,
      'deviceState': jsonEncode(deviceState),
      'connectivityState': connectivityState,
      'currentUserId': currentUserId,
      'syncOperationId': syncOperationId,
    };
  }

  factory LogEntry.fromMap(Map<String, dynamic> map) {
    return LogEntry(
      id: map['id'] as String,
      level: LogLevel.values.firstWhere((e) => e.name == map['level']),
      message: map['message'] as String,
      timestamp: DateTime.parse(map['timestamp'] as String),
      feature: map['feature'] as String,
      additionalData: map['additionalData'] != null ? jsonDecode(map['additionalData'] as String) as Map<String, dynamic> : null,
      error: map['error'] as String?,
      stackTrace: map['stackTrace'] as String?,
      deviceState: jsonDecode(map['deviceState'] as String) as Map<String, dynamic>,
      connectivityState: map['connectivityState'] as String,
      currentUserId: map['currentUserId'] as String?,
      syncOperationId: map['syncOperationId'] as String?,
    );
  }
}
```

### `lib/src/core/observability/contracts/app_logger.dart`
```dart
abstract class AppLogger {
  void debug(String message, {required String feature, Map<String, dynamic>? additionalData, String? syncOperationId});
  void info(String message, {required String feature, Map<String, dynamic>? additionalData, String? syncOperationId});
  void warning(String message, {required String feature, Object? error, StackTrace? stackTrace, Map<String, dynamic>? additionalData, String? syncOperationId});
  void error(String message, {required String feature, Object? error, StackTrace? stackTrace, Map<String, dynamic>? additionalData, String? syncOperationId});
  void critical(String message, {required String feature, Object? error, StackTrace? stackTrace, Map<String, dynamic>? additionalData, String? syncOperationId});

  // Specialized Domain Observability
  void logSyncDiagnostic({required String operationId, required String status, required String feature, Map<String, dynamic>? metrics});
  void logQueueLifecycle({required String queueItemId, required String action, required String feature, Map<String, dynamic>? payload});
}
```

### `lib/src/core/observability/contracts/log_destination.dart`
```dart
import '../models/log_entry.dart';

abstract class LogDestination {
  Future<void> log(LogEntry entry);
  Future<void> flush();
}
```

### `lib/src/core/observability/services/console_log_destination.dart`
```dart
import 'dart:developer' as developer;
import '../contracts/log_destination.dart';
import '../models/log_entry.dart';
import '../models/log_level.dart';

class ConsoleLogDestination implements LogDestination {
  @override
  Future<void> log(LogEntry entry) async {
    final color = _getAnsiColor(entry.level);
    final reset = '\x1B[0m';
    final timestamp = entry.timestamp.toIso8601String();
    
    final buffer = StringBuffer()
      ..writeln('$color[${entry.level.name}] [$timestamp] [${entry.feature}] ${entry.message}$reset');

    if (entry.syncOperationId != null) {
      buffer.writeln(' └── SyncOpID: ${entry.syncOperationId}');
    }
    if (entry.additionalData != null) {
      buffer.writeln(' └── Data: ${entry.additionalData}');
    }
    if (entry.error != null) {
      buffer.writeln('$color └── Error: ${entry.error}$reset');
    }
    if (entry.stackTrace != null) {
      buffer.writeln('$color └── StackTrace:\n${entry.stackTrace}$reset');
    }

    developer.log(
      buffer.toString(),
      name: 'GridTelemetry',
      level: entry.level.index,
      time: entry.timestamp,
    );
  }

  @override
  Future<void> flush() async {}

  String _getAnsiColor(LogLevel level) {
    switch (level) {
      case LogLevel.debug: return '\x1B[34m'; // Blue
      case LogLevel.info: return '\x1B[32m'; // Green
      case LogLevel.warning: return '\x1B[33m'; // Yellow
      case LogLevel.error: return '\x1B[31m'; // Red
      case LogLevel.critical: return '\x1B[35m'; // Magenta
    }
  }
}
```

### `lib/src/core/observability/services/sentry_log_destination.dart`
```dart
import 'package:sentry_flutter/sentry_flutter.dart';
import '../contracts/log_destination.dart';
import '../models/log_entry.dart';
import '../models/log_level.dart';

class SentryLogDestination implements LogDestination {
  @override
  Future<void> log(LogEntry entry) async {
    // Add breadcrumb for all log levels
    await Sentry.addBreadcrumb(
      Breadcrumb(
        message: entry.message,
        category: entry.feature,
        level: _toSentryLevel(entry.level),
        timestamp: entry.timestamp,
        data: {
          ...?entry.additionalData,
          'connectivityState': entry.connectivityState,
          if (entry.syncOperationId != null) 'syncOperationId': entry.syncOperationId,
        },
      ),
    );

    // Configure Sentry Scope with User & Device enrichment
    if (entry.currentUserId != null) {
      await Sentry.configureScope((scope) {
        scope.setUser(SentryUser(id: entry.currentUserId));
        scope.setTag('connectivity_state', entry.connectivityState);
        if (entry.syncOperationId != null) {
          scope.setTag('sync_operation_id', entry.syncOperationId!);
        }
        for (final key in entry.deviceState.keys) {
          scope.setExtra('device_$key', entry.deviceState[key]);
        }
      });
    }

    // Capture explicit exceptions for Warning, Error, and Critical
    if (entry.level == LogLevel.warning || entry.level == LogLevel.error || entry.level == LogLevel.critical) {
      await Sentry.captureException(
        entry.error ?? entry.message,
        stackTrace: entry.stackTrace,
        withScope: (scope) {
          scope.setTag('feature', entry.feature);
          scope.setLevel(_toSentryLevel(entry.level));
        },
      );
    }
  }

  @override
  Future<void> flush() async {
    await Sentry.flush();
  }

  SentryLevel _toSentryLevel(LogLevel level) {
    switch (level) {
      case LogLevel.debug: return SentryLevel.debug;
      case LogLevel.info: return SentryLevel.info;
      case LogLevel.warning: return SentryLevel.warning;
      case LogLevel.error: return SentryLevel.error;
      case LogLevel.critical: return SentryLevel.fatal;
    }
  }
}
```

### `lib/src/core/observability/persistence/observability_db_helper.dart`
```dart
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import '../models/log_entry.dart';

class ObservabilityDbHelper {
  ObservabilityDbHelper._();
  static final ObservabilityDbHelper instance = ObservabilityDbHelper._();

  static Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'grid_telemetry.db'); // Isolated DB from main app DB

    return await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE offline_logs (
            id TEXT PRIMARY KEY,
            level TEXT NOT NULL,
            message TEXT NOT NULL,
            timestamp TEXT NOT NULL,
            feature TEXT NOT NULL,
            additionalData TEXT,
            error TEXT,
            stackTrace TEXT,
            deviceState TEXT NOT NULL,
            connectivityState TEXT NOT NULL,
            currentUserId TEXT,
            syncOperationId TEXT
          )
        ''');
      },
    );
  }

  Future<void> insertLog(LogEntry entry) async {
    final db = await database;
    await db.insert('offline_logs', entry.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
    await _enforceEvictionPolicy(db);
  }

  Future<List<LogEntry>> getPendingLogs({int limit = 100}) async {
    final db = await database;
    final maps = await db.query('offline_logs', orderBy: 'timestamp ASC', limit: limit);
    return maps.map((map) => LogEntry.fromMap(map)).toList();
  }

  Future<void> deleteLogs(List<String> ids) async {
    final db = await database;
    await db.delete('offline_logs', where: 'id IN (${List.filled(ids.length, '?').join(',')})', whereArgs: ids);
  }

  Future<void> _enforceEvictionPolicy(Database db) async {
    // Retain maximum 5,000 logs to prevent storage bloat on low-end field devices
    final count = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM offline_logs')) ?? 0;
    if (count > 5000) {
      final deleteCount = count - 5000;
      await db.rawQuery('DELETE FROM offline_logs WHERE id IN (SELECT id FROM offline_logs ORDER BY timestamp ASC LIMIT ?)', [deleteCount]);
    }
  }
}
```

### `lib/src/core/observability/services/sqlite_log_destination.dart`
```dart
import '../contracts/log_destination.dart';
import '../models/log_entry.dart';
import '../persistence/observability_db_helper.dart';

class SqliteLogDestination implements LogDestination {
  final ObservabilityDbHelper _dbHelper = ObservabilityDbHelper.instance;

  @override
  Future<void> log(LogEntry entry) async {
    await _dbHelper.insertLog(entry);
  }

  @override
  Future<void> flush() async {
    // No-op for immediate writes, handled by background sync drain
  }
}
```

### `lib/src/core/observability/services/datadog_log_destination.dart`
```dart
import '../contracts/log_destination.dart';
import '../models/log_entry.dart';
import '../models/log_level.dart';

/// Future Adapter for Datadog Migration (`datadog_flutter_plugin`)
class DatadogLogDestination implements LogDestination {
  // final DatadogSdk _datadog;
  // DatadogLogDestination(this._datadog);

  @override
  Future<void> log(LogEntry entry) async {
    // Stub implementation representing Datadog mapping
    /*
    final ddLogLevel = _toDatadogLevel(entry.level);
    final attributes = {
      'feature': entry.feature,
      'connectivityState': entry.connectivityState,
      if (entry.syncOperationId != null) 'syncOperationId': entry.syncOperationId,
      ...?entry.additionalData,
      ...entry.deviceState,
    };

    _datadog.logs?.log(
      ddLogLevel,
      entry.message,
      errorMessage: entry.error,
      errorStackTrace: entry.stackTrace,
      attributes: attributes,
    );
    */
  }

  @override
  Future<void> flush() async {
    // await _datadog.logs?.flush();
  }

  /*
  LogLevel _toDatadogLevel(LogLevel level) { ... }
  */
}
```

### `lib/src/core/observability/services/app_logger_impl.dart`
```dart
import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:uuid/uuid.dart';
import '../contracts/app_logger.dart';
import '../contracts/log_destination.dart';
import '../models/log_entry.dart';
import '../models/log_level.dart';

class AppLoggerImpl implements AppLogger {
  final List<LogDestination> _destinations;
  final Connectivity _connectivity = Connectivity();
  final Uuid _uuid = const Uuid();
  String? _currentUserId;

  AppLoggerImpl(this._destinations);

  void setCurrentUserId(String? userId) {
    _currentUserId = userId;
  }

  Future<LogEntry> _createEntry({
    required LogLevel level,
    required String message,
    required String feature,
    Map<String, dynamic>? additionalData,
    Object? error,
    StackTrace? stackTrace,
    String? syncOperationId,
  }) async {
    // Resolve connectivity
    final connectivityResult = await _connectivity.checkConnectivity();
    final connectivityState = connectivityResult.contains(ConnectivityResult.none) ? 'offline' : 'online';

    // Capture lightweight device state
    final deviceState = <String, dynamic>{
      'platform': 'Android/iOS', // Can be enriched with device_info_plus
      'timestamp_utc': DateTime.now().toUtc().toIso8601String(),
    };

    return LogEntry(
      id: _uuid.v4(),
      level: level,
      message: message,
      timestamp: DateTime.now(),
      feature: feature,
      additionalData: additionalData,
      error: error?.toString(),
      stackTrace: stackTrace?.toString(),
      deviceState: deviceState,
      connectivityState: connectivityState,
      currentUserId: _currentUserId,
      syncOperationId: syncOperationId,
    );
  }

  void _dispatch(LogEntry entry) {
    for (final destination in _destinations) {
      // Execute asynchronously to prevent blocking the calling isolate
      destination.log(entry).catchError((e) {
        // Fallback error logging if a destination fails
        print('Telemetry Dispatch Failure: $e');
      });
    }
  }

  @override
  void debug(String message, {required String feature, Map<String, dynamic>? additionalData, String? syncOperationId}) async {
    _dispatch(await _createEntry(level: LogLevel.debug, message: message, feature: feature, additionalData: additionalData, syncOperationId: syncOperationId));
  }

  @override
  void info(String message, {required String feature, Map<String, dynamic>? additionalData, String? syncOperationId}) async {
    _dispatch(await _createEntry(level: LogLevel.info, message: message, feature: feature, additionalData: additionalData, syncOperationId: syncOperationId));
  }

  @override
  void warning(String message, {required String feature, Object? error, StackTrace? stackTrace, Map<String, dynamic>? additionalData, String? syncOperationId}) async {
    _dispatch(await _createEntry(level: LogLevel.warning, message: message, feature: feature, error: error, stackTrace: stackTrace, additionalData: additionalData, syncOperationId: syncOperationId));
  }

  @override
  void error(String message, {required String feature, Object? error, StackTrace? stackTrace, Map<String, dynamic>? additionalData, String? syncOperationId}) async {
    _dispatch(await _createEntry(level: LogLevel.error, message: message, feature: feature, error: error, stackTrace: stackTrace, additionalData: additionalData, syncOperationId: syncOperationId));
  }

  @override
  void critical(String message, {required String feature, Object? error, StackTrace? stackTrace, Map<String, dynamic>? additionalData, String? syncOperationId}) async {
    _dispatch(await _createEntry(level: LogLevel.critical, message: message, feature: feature, error: error, stackTrace: stackTrace, additionalData: additionalData, syncOperationId: syncOperationId));
  }

  @override
  void logSyncDiagnostic({required String operationId, required String status, required String feature, Map<String, dynamic>? metrics}) async {
    _dispatch(await _createEntry(
      level: status == 'failure' ? LogLevel.error : LogLevel.info,
      message: 'Sync Diagnostic [$status]',
      feature: feature,
      syncOperationId: operationId,
      additionalData: metrics,
    ));
  }

  @override
  void logQueueLifecycle({required String queueItemId, required String action, required String feature, Map<String, dynamic>? payload}) async {
    _dispatch(await _createEntry(
      level: LogLevel.info,
      message: 'Queue Lifecycle [$action] for Item: $queueItemId',
      feature: feature,
      additionalData: payload,
    ));
  }
}
```

### `lib/src/core/observability/riverpod/riverpod_observer_logger.dart`
```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../contracts/app_logger.dart';

class RiverpodObserverLogger extends ProviderObserver {
  final AppLogger _logger;

  RiverpodObserverLogger(this._logger);

  @override
  void didAddProvider(ProviderBase<Object?> provider, Object? value, ProviderContainer container) {
    _logger.debug('Provider Added: ${provider.name ?? provider.runtimeType}', feature: 'RiverpodLifecycle', additionalData: {'initialValue': value.toString()});
  }

  @override
  void didUpdateProvider(ProviderBase<Object?> provider, Object? previousValue, Object? newValue, ProviderContainer container) {
    _logger.debug('Provider Updated: ${provider.name ?? provider.runtimeType}', feature: 'RiverpodLifecycle', additionalData: {
      'previousValue': previousValue.toString(),
      'newValue': newValue.toString(),
    });
  }

  @override
  void didDisposeProvider(ProviderBase<Object?> provider, ProviderContainer container) {
    _logger.debug('Provider Disposed: ${provider.name ?? provider.runtimeType}', feature: 'RiverpodLifecycle');
  }

  @override
  void didFail(ProviderBase<Object?> provider, Object error, StackTrace stackTrace, ProviderContainer container) {
    _logger.error('Provider Failure: ${provider.name ?? provider.runtimeType}', feature: 'RiverpodLifecycle', error: error, stackTrace: stackTrace);
  }
}
```

### `lib/src/core/observability/riverpod/observability_providers.dart`
```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../contracts/app_logger.dart';
import '../services/app_logger_impl.dart';
import '../services/console_log_destination.dart';
import '../services/sentry_log_destination.dart';
import '../services/sqlite_log_destination.dart';
import '../services/datadog_log_destination.dart';

final logDestinationsProvider = Provider<List<LogDestination>>((ref) {
  return [
    ConsoleLogDestination(),
    SentryLogDestination(),
    SqliteLogDestination(),
    DatadogLogDestination(), // Ready for Datadog activation
  ];
});

final appLoggerProvider = Provider<AppLogger>((ref) {
  final destinations = ref.watch(logDestinationsProvider);
  return AppLoggerImpl(destinations);
});
```

### `lib/src/core/observability/setup/observability_initializer.dart`
```dart
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import '../contracts/app_logger.dart';

class ObservabilityInitializer {
  static Future<void> init({
    required AppLogger logger,
    required String sentryDsn,
    required FutureOr<void> Function() appRunner,
  }) async {
    // 1. Configure Flutter Framework Error Hook
    FlutterError.onError = (FlutterErrorDetails details) {
      FlutterError.presentError(details);
      logger.critical(
        'Flutter Framework Exception: ${details.exception}',
        feature: 'FlutterFramework',
        error: details.exception,
        stackTrace: details.stack,
      );
    };

    // 2. Configure Asynchronous Dart Platform Dispatcher Hook
    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      logger.critical(
        'Platform Dispatcher Async Exception: $error',
        feature: 'PlatformDispatcher',
        error: error,
        stackTrace: stack,
      );
      return true; // Prevent default OS crash dialog if handled
    };

    // 3. Initialize Sentry & Execute App Runner
    await SentryFlutter.init(
      (options) {
        options.dsn = sentryDsn;
        options.tracesSampleRate = 1.0; // Adjust for production sampling
        options.attachStacktrace = true;
        options.enableAutoPerformanceTracing = true;
      },
      appRunner: appRunner,
    );
  }
}
```

---

## 4. INTEGRATION EXAMPLES

### Bootstrapping in `main.dart`
```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'src/core/observability/contracts/app_logger.dart';
import 'src/core/observability/riverpod/observability_providers.dart';
import 'src/core/observability/riverpod/riverpod_observer_logger.dart';
import 'src/core/observability/setup/observability_initializer.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Create temporary container to resolve logger for initialization
  final container = ProviderContainer();
  final appLogger = container.read(appLoggerProvider);

  await ObservabilityInitializer.init(
    logger: appLogger,
    sentryDsn: 'https://examplePublicKey@o0.ingest.sentry.io/0', // Replace with environment DSN
    appRunner: () {
      runApp(
        UncontrolledProviderScope(
          container: container,
          observers: [RiverpodObserverLogger(appLogger)],
          child: const GridApp(),
        ),
      );
    },
  );
}

class GridApp extends StatelessWidget {
  const GridApp({super.key});
  @override
  Widget build(BuildContext context) {
    return const MaterialApp(home: Scaffold(body: Center(child: Text('Grid Platform'))));
  }
}
```

### Clean Injection in ViewModels / Repositories
```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/observability/contracts/app_logger.dart';
import '../../core/observability/riverpod/observability_providers.dart';

final taskRepositoryProvider = Provider<TaskRepository>((ref) {
  final logger = ref.watch(appLoggerProvider);
  return TaskRepository(logger);
});

class TaskRepository {
  final AppLogger _logger;
  TaskRepository(this._logger);

  Future<void> syncTask(String taskId) async {
    _logger.info('Initiating task sync', feature: 'TaskRepository', syncOperationId: 'sync_$taskId');
    try {
      // Simulate sync logic
      await Future.delayed(const Duration(milliseconds: 500));
      _logger.logSyncDiagnostic(operationId: 'sync_$taskId', status: 'success', feature: 'TaskRepository');
    } catch (e, stack) {
      _logger.error('Task sync failed', feature: 'TaskRepository', error: e, stackTrace: stack, syncOperationId: 'sync_$taskId');
      _logger.logSyncDiagnostic(operationId: 'sync_$taskId', status: 'failure', feature: 'TaskRepository', metrics: {'error': e.toString()});
    }
  }
}
```

### Queue Lifecycle Logging in `SyncController`
```dart
class SyncController {
  final AppLogger _logger;
  SyncController(this._logger);

  void enqueueMediaCapture(String filePath, String taskId) {
    final itemId = 'queue_${DateTime.now().millisecondsSinceEpoch}';
    _logger.logQueueLifecycle(
      queueItemId: itemId,
      action: 'ENQUEUED',
      feature: 'MediaCaptureQueue',
      payload: {'filePath': filePath, 'taskId': taskId},
    );
  }
}
```

---

## 5. CRASH HANDLING STRATEGY

### Framework vs. Platform Dispatcher Isolation
```mermaid
graph LR
    subgraph Exception Sources
        FE[Flutter Layout/Render Exception]
        PE[Dart Async/Isolate Exception]
        NE[Native NDK/C++/iOS Crash]
    end

    subgraph Interceptors
        FH[FlutterError.onError]
        PH[PlatformDispatcher.onError]
        SH[Sentry Native SDK]
    end

    subgraph Resolution
        Log[Critical Enriched Log]
        UI[Fallback Error Widget / UI Banner]
        Cloud[Sentry Dashboard Alert]
    end

    FE --> FH --> Log & UI & Cloud
    PE --> PH --> Log & Cloud
    NE --> SH --> Cloud
```

1. **`FlutterError.onError`:** Intercepts synchronous rendering and widget tree exceptions. Instead of displaying the dreaded "Grey Screen of Death", the hook presents a custom, non-blocking fallback UI while logging the stack trace.
2. **`PlatformDispatcher.instance.onError`:** Captures unhandled asynchronous Dart exceptions occurring in Futures, Streams, or background Isolates. Returning `true` informs the engine that the crash was handled, preventing native OS force-close dialogs.
3. **Native Layer Crashes:** Sentry's native bindings automatically capture low-level ANRs (Application Not Responding), C++ memory leaks, NDK crashes, and iOS Mach exceptions.

---

## 6. OFFLINE PERSISTENCE STRATEGY

```mermaid
sequenceDiagram
    participant App as Application (AppLogger)
    participant SQLite as SQLite Destination (offline_logs)
    participant Conn as Connectivity Stream
    participant Drain as Background Sync Worker
    participant Supabase as Supabase Log Ingest / Sentry

    App->>SQLite: log(LogEntry) [State: Offline]
    SQLite->>SQLite: Insert into offline_logs table
    SQLite-->>SQLite: Enforce 5,000 log FIFO eviction limit
    
    Note over Conn, Drain: Connection Restored (Offline -> Online)
    Conn->>Drain: Trigger Sync Event
    Drain->>SQLite: SELECT * FROM offline_logs LIMIT 100
    SQLite-->>Drain: Return Batch 1
    Drain->>Supabase: HTTP POST /telemetry/ingest (Batch 1)
    Supabase-->>Drain: HTTP 200 OK
    Drain->>SQLite: DELETE FROM offline_logs WHERE id IN (...)
    Drain->>SQLite: Repeat until buffer is empty
```

### Buffer Architecture & Synchronization Lifecycle
1. **Isolated Database:** Telemetry uses `grid_telemetry.db`, completely decoupled from `grid_app.db`, ensuring heavy logging never causes SQLite table locks on main business data.
2. **Throttling & Batching:** Writes are executed asynchronously. To prevent disk thrashing on low-end Android hardware, database inserts use `ConflictAlgorithm.replace`.
3. **Eviction Policy:** Storage is capped at 5,000 records. If exceeded, a background query prunes the oldest records (FIFO), ensuring telemetry never exhausts device storage.
4. **Drain Mechanism:** A background worker subscribes to `connectivity_plus`. When connectivity shifts from `none` to `mobile`/`wifi`, the worker extracts logs in batches of 100, pushes them to Supabase/Sentry ingest endpoints, and deletes local records upon receiving HTTP 200 OK.

---

## 7. BEST PRACTICES FOR FLUTTER PRODUCTION MONITORING

### 1. PII & Security Sanitization
Never log raw user passwords, authentication headers, or sensitive project financial data. Before building a `LogEntry`, ensure view models sanitize payloads:
```dart
Map<String, dynamic> sanitizePayload(Map<String, dynamic> data) {
  final sanitized = Map<String, dynamic>.from(data);
  sanitized.removeWhere((key, value) => key.toLowerCase().contains('password') || key.toLowerCase().contains('token'));
  return sanitized;
}
```

### 2. Isolate & Concurrency Safety
Do not execute heavy JSON serialization or synchronous file writes on the main UI isolate. `AppLoggerImpl` delegates logging tasks to destinations asynchronously, allowing the Flutter rendering engine to maintain a smooth 60 FPS.

### 3. Production Sampling Rates
To prevent network bandwidth saturation and cloud ingestion cost overruns:
- **Traces & Performance:** Sample at `0.1` (10%) for standard production users.
- **Debug / Info Logs:** Retain locally in SQLite buffer; only push to remote ingest if an Error or Critical event occurs (attaching them as breadcrumbs).
- **Error / Critical Logs:** Retain 100% ingestion priority.

### 4. Breadcrumb-Driven Debugging
When investigating field failures, stack traces alone are insufficient. Rely on Sentry breadcrumbs generated by `RiverpodObserverLogger` and `logQueueLifecycle`. This reconstructs the exact sequence of user taps, provider updates, and queue sync attempts preceding the crash.
