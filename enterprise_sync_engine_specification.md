# Enterprise Offline-First Synchronization Engine Specification

**Project:** Grid  
**Document Version:** 1.0.0  
**Author:** Senior Distributed Systems & Offline-First Architecture Specialist  

---

## 1. Complete Sync Engine Architecture

### 1.1 Architectural Overview
The Grid synchronization engine implements an enterprise-grade **Outbox Pattern** combined with a **Causal Dependency Queue**. To eliminate race conditions between foreground user interactions and background sync processes, the architecture enforces a strict decoupling of business data mutation from network synchronization. 

All local modifications are committed to local business tables within an atomic SQLite transaction that simultaneously enqueues an immutable sync operation into a durable `sync_queue` table. The sync engine operates as an isolated, asynchronous processor governed by a lease-based distributed mutex.

```
+-------------------------------------------------------------------------------+
|                                FOREGROUND APP                                 |
|                                                                               |
|  +----------------+      +-------------------+      +----------------------+  |
|  |   UI Widgets   | ---> |  Repository Layer | ---> | Local Business DB    |  |
|  +----------------+      +-------------------+      +----------------------+  |
|                                    |                           | (Atomic Tx)  |
|                                    v                           v              |
|                          +-------------------+      +----------------------+  |
|                          | Outbox Interceptor| ---> | Durable Sync Queue   |  |
|                          +-------------------+      +----------------------+  |
+-------------------------------------------------------------------------------+
                                                                 |
+----------------------------------------------------------------|--------------+
| BACKGROUND / ASYNC PROCESSOR                                   v              |
|                                                     +----------------------+  |
|  +----------------+      +-------------------+      | Sync Queue Manager   |  |
|  | WorkManager /  | ---> | Headless Dart VM  | ---> +----------------------+  |
|  | BGTaskScheduler|      | Entrypoint        |                 |              |
|  +----------------+      +-------------------+                 v              |
|                                                     +----------------------+  |
|  +----------------+                                 | Lease-Based Mutex    |  |
|  | Remote Backend | <------------------------------ | (sync_lock table)    |  |
|  | (Supabase/REST)|          (HTTPS / TUS)          +----------------------+  |
|  +----------------+                                            |              |
|          ^                                                     v              |
|          | (Upload Chunk)                           +----------------------+  |
|  +----------------+                                 | Resumable Upload Mgr |  |
|  | Storage Bucket | <------------------------------ +----------------------+  |
+-------------------------------------------------------------------------------+
```

### 1.2 Core Architectural Components

1. **`OutboxInterceptor`**: Middleware sitting inside the local repository layer. Whenever a business entity (e.g., Task, Project, Inspection) is created, updated, or deleted, the interceptor serializes the delta and appends it to the `sync_queue` within the same SQLite database transaction.
2. **`SyncQueueManager`**: The orchestration layer responsible for querying pending operations, enforcing causal ordering (parent vs. child dependencies), managing prioritization, and executing payload dispatch.
3. **`SyncMutex`**: A dual-layer locking mechanism utilizing Dart-level memory locks for intra-isolate concurrency and SQLite-backed lease locks (`sync_lock`) for inter-process/headless isolate concurrency.
4. **`SyncWorker`**: Native background task wrappers (Android WorkManager and iOS BGTaskScheduler) executing a headless Dart VM isolate to process the queue when the app is backgrounded or terminated.
5. **`ResumableUploadManager`**: Dedicated subsystem handling large binary payloads (media, field attachments) via chunked uploading protocols, preserving byte offsets locally to survive network drops.
6. **`RetryStateMachine`**: Governor enforcing exponential backoff with full jitter, circuit breaking, and dead-letter queue (DLQ) routing for persistent failures.

---

## 2. SQLite Queue Schema

To guarantee ACID compliance and durable persistence across unexpected device shutdowns, the sync queue is maintained in SQLite.

```sql
-- Enforces mutual exclusion across foreground and background isolates
CREATE TABLE IF NOT EXISTS sync_lock (
    id INTEGER PRIMARY KEY CHECK (id = 1), -- Singleton lock row
    acquired_by TEXT NOT NULL,             -- UUID of the acquiring isolate/worker
    acquired_at INTEGER NOT NULL,          -- Epoch timestamp (milliseconds)
    expires_at INTEGER NOT NULL            -- Epoch timestamp (milliseconds)
);

-- Main durable outbox queue
CREATE TABLE IF NOT EXISTS sync_queue (
    id TEXT PRIMARY KEY,                   -- UUIDv4 sync operation ID
    operation_type TEXT NOT NULL,          -- 'INSERT', 'UPDATE', 'DELETE', 'RPC'
    entity_name TEXT NOT NULL,             -- e.g., 'tasks', 'projects', 'inspections'
    entity_id TEXT NOT NULL,               -- UUID of the business entity
    payload TEXT NOT NULL,                 -- JSON serialized payload or delta
    priority INTEGER NOT NULL,             -- 10 (High/Realtime), 50 (Medium/Normal), 100 (Low/Attachment)
    status TEXT NOT NULL,                  -- 'PENDING', 'IN_FLIGHT', 'FAILED', 'COMPLETED', 'DEAD_LETTER'
    created_at INTEGER NOT NULL,           -- Epoch timestamp
    updated_at INTEGER NOT NULL,           -- Epoch timestamp
    retry_count INTEGER NOT NULL DEFAULT 0,
    next_retry_at INTEGER NOT NULL DEFAULT 0,
    dependency_id TEXT,                    -- UUID of parent sync_queue item that must complete first
    FOREIGN KEY (dependency_id) REFERENCES sync_queue(id) ON DELETE SET NULL
);

CREATE INDEX IF NOT EXISTS idx_sync_queue_poll 
ON sync_queue(status, priority, next_retry_at);

CREATE INDEX IF NOT EXISTS idx_sync_queue_dependency 
ON sync_queue(dependency_id);

-- Tracking table for chunked resumable binary uploads
CREATE TABLE IF NOT EXISTS resumable_uploads (
    upload_id TEXT PRIMARY KEY,            -- UUID matching sync_queue.id for attachments
    local_file_path TEXT NOT NULL,         -- Absolute or relative local storage path
    remote_storage_path TEXT NOT NULL,     -- Destination bucket path
    total_bytes INTEGER NOT NULL,
    uploaded_bytes INTEGER NOT NULL DEFAULT 0,
    upload_url TEXT,                       -- Resumable session URL (TUS or Supabase storage upload URL)
    chunk_size INTEGER NOT NULL DEFAULT 1048576, -- Default 1MB chunks
    status TEXT NOT NULL,                  -- 'INIT', 'UPLOADING', 'PAUSED', 'FAILED', 'COMPLETED'
    updated_at INTEGER NOT NULL
);

-- Audit log for unrecoverable sync failures
CREATE TABLE IF NOT EXISTS sync_dead_letters (
    id TEXT PRIMARY KEY,
    sync_queue_id TEXT NOT NULL,
    entity_name TEXT NOT NULL,
    entity_id TEXT NOT NULL,
    payload TEXT NOT NULL,
    error_code TEXT NOT NULL,              -- e.g., 'HTTP_400', 'CONSTRAINT_VIOLATION', 'CORRUPTED_PAYLOAD'
    error_message TEXT NOT NULL,
    stack_trace TEXT,
    failed_at INTEGER NOT NULL
);
```

---

## 3. Retry State Machine

The `RetryStateMachine` manages the lifecycle of each sync item, preventing server thundering herds through exponential backoff with full jitter, while classifying failures into transient, rate-limiting, and unrecoverable errors.

```
                  +------------------------------------+
                  |              PENDING               |
                  +------------------------------------+
                                    |
                                    v (Acquire Mutex & Execute)
                  +------------------------------------+
                  |             IN_FLIGHT              |
                  +------------------------------------+
                    /                |               \
       (Success)   /                 | (Transient)    \ (Unrecoverable / Max Retries)
                  v                  v                 v
+--------------------+     +--------------------+     +--------------------+
|     COMPLETED      |     |       FAILED       |     |    DEAD_LETTER     |
+--------------------+     +--------------------+     +--------------------+
                           | (Calculate Backoff)|
                           v                    |
                           +--------------------+
                           |      BACKOFF       |
                           +--------------------+
                                    |
                                    v (next_retry_at <= now)
                  +------------------------------------+
                  |              PENDING               |
                  +------------------------------------+
```

### 3.1 Backoff & Jitter Algorithm
To prevent synchronized retries across large mobile fleets from overwhelming the backend, the engine calculates backoff using the **Full Jitter** formula:

$$\text{temp} = \min(\text{MaxBackoff}, \text{Base} \cdot 2^{\text{attempt}})$$

$$\text{Sleep} = \text{random}(0, \text{temp})$$

* **Base**: 2,000 ms (2 seconds)
* **MaxBackoff**: 3,600,000 ms (1 hour)
* **MaxRetries**: 10 attempts (before routing to Dead Letter Queue)

### 3.2 Error Classification Matrix

| HTTP / Error Code | Classification | Action | State Transition |
| :--- | :--- | :--- | :--- |
| **0 / SocketException** | Transient (Network Drop) | Apply exponential backoff + jitter. | `IN_FLIGHT` $\rightarrow$ `FAILED` $\rightarrow$ `BACKOFF` |
| **HTTP 429 / 503** | Rate Limit / Overload | Read `Retry-After` header or apply aggressive backoff. Trip Circuit Breaker for 60s. | `IN_FLIGHT` $\rightarrow$ `FAILED` $\rightarrow$ `BACKOFF` |
| **HTTP 500 / 502 / 504** | Server Error | Apply standard exponential backoff + jitter. | `IN_FLIGHT` $\rightarrow$ `FAILED` $\rightarrow$ `BACKOFF` |
| **HTTP 401 / 403** | Auth Failure | Pause queue. Trigger re-auth workflow. Retain state. | `IN_FLIGHT` $\rightarrow$ `PENDING` (Queue Paused) |
| **HTTP 409 / 412** | Conflict | Trigger conflict resolution strategy (LWW / Server Merge). | `IN_FLIGHT` $\rightarrow$ `RESOLVING_CONFLICT` $\rightarrow$ `PENDING` |
| **HTTP 400 / 422** | Unrecoverable Payload | Move to Dead Letter Queue immediately. Discard from active queue. | `IN_FLIGHT` $\rightarrow$ `DEAD_LETTER` |

---

## 4. Queue Lifecycle Diagram

```mermaid
sequenceDiagram
    autonumber
    actor User
    participant App as Foreground UI / Repo
    participant DB as SQLite (Local & Queue)
    participant Worker as Sync Worker / Headless VM
    participant Mutex as Lease Mutex (sync_lock)
    participant Net as Remote Backend (Supabase)

    User->>App: Update Task Status (Offline/Online)
    activate App
    App->>DB: BEGIN TRANSACTION
    App->>DB: UPDATE local_tasks SET status = 'IN_PROGRESS' WHERE id = 'task_123'
    App->>DB: INSERT INTO sync_queue (id, operation_type, entity_name, entity_id, payload, status, ...)
    App->>DB: COMMIT TRANSACTION
    App-->>User: UI Updates Instantly (Optimistic)
    deactivate App

    Note over Worker: Background Wake / Connectivity Restored / Active Loop
    activate Worker
    Worker->>Mutex: Attempt Acquire Lease (UPDATE sync_lock SET acquired_by = worker_id)
    alt Lease Acquired
        Mutex-->>Worker: Success (Lock Granted for 30s)
        Worker->>DB: SELECT * FROM sync_queue WHERE status IN ('PENDING', 'FAILED') AND next_retry_at <= NOW ORDER BY priority ASC
        DB-->>Worker: Return Pending Sync Operations
        
        loop Process Operations
            Worker->>DB: UPDATE sync_queue SET status = 'IN_FLIGHT' WHERE id = 'sync_1'
            Worker->>Net: POST /rest/v1/tasks (Payload)
            
            alt HTTP 200/201 Success
                Net-->>Worker: Response (200 OK)
                Worker->>DB: UPDATE sync_queue SET status = 'COMPLETED' WHERE id = 'sync_1'
            else HTTP 503 / Network Timeout
                Net-->>Worker: SocketException / 503 Service Unavailable
                Worker->>Worker: Calculate Full Jitter Backoff (e.g., 4,320ms)
                Worker->>DB: UPDATE sync_queue SET status = 'FAILED', retry_count = retry_count + 1, next_retry_at = NOW + 4320 WHERE id = 'sync_1'
            else HTTP 400 Bad Request (Poison Pill)
                Net-->>Worker: Response (400 Bad Request)
                Worker->>DB: BEGIN TRANSACTION
                Worker->>DB: INSERT INTO sync_dead_letters (...)
                Worker->>DB: UPDATE sync_queue SET status = 'DEAD_LETTER' WHERE id = 'sync_1'
                Worker->>DB: COMMIT TRANSACTION
            end
        end
        Worker->>Mutex: Release Lease (UPDATE sync_lock SET expires_at = 0)
    else Lease Locked by Foreground Isolate
        Mutex-->>Worker: Failed (Lease Active)
        Worker->>Worker: Abort Sync Loop (Prevent Corruption & Duplicate Uploads)
    end
    deactivate Worker
```

---

## 5. Mutex Implementation

To resolve race conditions between the foreground Flutter UI isolate and background headless worker isolates (WorkManager/BGTaskScheduler), a robust distributed mutex is required. Using `connectivity_plus` or simple memory flags is insufficient because background workers run in entirely separate Dart VM isolates with isolated memory spaces.

### 5.1 Mutex Architecture
The mutex utilizes an atomic SQLite lease table (`sync_lock`). To ensure a crashing worker does not permanently deadlock the queue, locks are granted with a strict **30-second TTL (Time-To-Live)**. An active worker must issue heartbeat updates to extend its lease.

```dart
// File: lib/src/core/sync/concurrency/sync_mutex.dart
import 'package:uuid/uuid.dart';
import 'package:sqflite/sqflite.dart';
import 'package:flutter/foundation.dart';

class SyncMutex {
  final Database _db;
  final String _workerId;
  final int _leaseDurationMs;
  bool _hasLock = false;

  SyncMutex(this._db, {int leaseDurationMs = 30000}) 
      : _workerId = const Uuid().v4(),
        _leaseDurationMs = leaseDurationMs;

  String get workerId => _workerId;
  bool get hasLock => _hasLock;

  /// Attempts to acquire the distributed synchronization lease.
  /// Returns true if successfully acquired, false if locked by another active isolate.
  Future<bool> acquire() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final expiresAt = now + _leaseDurationMs;

    try {
      return await _db.transaction((txn) async {
        final List<Map<String, dynamic>> locks = await txn.query(
          'sync_lock',
          where: 'id = 1',
        );

        if (locks.isEmpty) {
          // Initialize singleton lock row
          await txn.insert('sync_lock', {
            'id': 1,
            'acquired_by': _workerId,
            'acquired_at': now,
            'expires_at': expiresAt,
          });
          _hasLock = true;
          return true;
        }

        final currentLock = locks.first;
        final currentExpiry = currentLock['expires_at'] as int;
        final currentOwner = currentLock['acquired_by'] as String;

        // If lock is expired OR owned by us, re-acquire / extend lease
        if (now >= currentExpiry || currentOwner == _workerId) {
          final count = await txn.update(
            'sync_lock',
            {
              'acquired_by': _workerId,
              'acquired_at': now,
              'expires_at': expiresAt,
            },
            where: 'id = 1',
          );
          _hasLock = count > 0;
          return _hasLock;
        }

        // Lock is active and held by another isolate
        _hasLock = false;
        return false;
      });
    } catch (e, stack) {
      debugPrint('SyncMutex acquire failed: $e\n$stack');
      _hasLock = false;
      return false;
    }
  }

  /// Heartbeat mechanism to extend lease during long-running sync batches.
  Future<bool> renew() async {
    if (!_hasLock) return false;
    final now = DateTime.now().millisecondsSinceEpoch;
    final expiresAt = now + _leaseDurationMs;

    try {
      final count = await _db.update(
        'sync_lock',
        {
          'expires_at': expiresAt,
        },
        where: 'id = 1 AND acquired_by = ?',
        whereArgs: [_workerId],
      );
      _hasLock = count > 0;
      return _hasLock;
    } catch (e) {
      debugPrint('SyncMutex renew failed: $e');
      _hasLock = false;
      return false;
    }
  }

  /// Releases the distributed lock.
  Future<void> release() async {
    if (!_hasLock) return;
    try {
      await _db.update(
        'sync_lock',
        {
          'expires_at': 0, // Immediately expire
        },
        where: 'id = 1 AND acquired_by = ?',
        whereArgs: [_workerId],
      );
    } catch (e) {
      debugPrint('SyncMutex release failed: $e');
    } finally {
      _hasLock = false;
    }
  }
}
```

---

## 6. Background Worker Implementation

To ensure durable background execution without relying on unstable foreground timers or `connectivity_plus`, the engine utilizes native background schedulers: **Android WorkManager** and **iOS BGTaskScheduler**.

### 6.1 Native Schedulers Overview
* **Android WorkManager**: Configured with `NetworkType.CONNECTED` constraints. Uses `CoroutineWorker` to instantiate a background Flutter isolate.
* **iOS BGTaskScheduler**: Utilizes `BGProcessingTask` (identifier: `com.grid.app.sync.processing`) for heavy sync queues and `BGAppRefreshTask` (identifier: `com.grid.app.sync.refresh`) for periodic lightweight checks.

### 6.2 Headless Dart Entrypoint
Background execution requires a top-level or static function decorated with `@pragma('vm:entry-point')` to allow the native engine to spin up a headless Dart VM isolate.

```dart
// File: lib/src/core/sync/background/sync_worker_entrypoint.dart
import 'package:flutter/widgets.dart';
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
```

---

## 7. Resumable Upload Strategy

Large binary files (e.g., high-resolution site inspection photos, offline PDF reports) represent a significant vulnerability in mobile sync engines. Standard single-request POST uploads fail repeatedly under cellular degradation, causing bandwidth exhaustion and battery drain.

### 7.1 Chunked Upload Architecture
The Grid engine decouples binary attachments from standard JSON delta syncs. Attachments are assigned a priority of `100` (Low) and processed via a chunked upload protocol (compatible with TUS or Supabase Storage Resumable Uploads).

```
+-------------------------------------------------------------------+
|                     RESUMABLE UPLOAD MANAGER                      |
|                                                                   |
| 1. Query resumable_uploads WHERE status IN ('INIT', 'PAUSED')     |
| 2. Verify local file existence & calculate SHA-256 checksum       |
| 3. Request Resumable Session URL (POST /storage/v1/upload/resumable) |
| 4. Slice File into 1MB Chunks (Byte Range: start-end/total)       |
+-------------------------------------------------------------------+
                                  |
            +---------------------+---------------------+
            |                                           |
            v (PUT Chunk 1: 0-1048575)                  v (PUT Chunk 2: 1048576-2097151)
+------------------------+                  +------------------------+
|   Supabase Storage     |                  |   Supabase Storage     |
|   (HTTP 308 Resume)    |                  |   (HTTP 200 OK)        |
+------------------------+                  +------------------------+
            |                                           |
            v (Update SQLite offset)                    v (Mark COMPLETED)
+------------------------+                  +------------------------+
| resumable_uploads      |                  | resumable_uploads      |
| uploaded_bytes=1048576 |                  | status='COMPLETED'     |
+------------------------+                  +------------------------+
```

### 7.2 Resumable Upload Implementation

```dart
// File: lib/src/core/sync/resumable/resumable_upload_manager.dart
import 'package:sqflite/sqflite.dart';
import 'package:flutter/foundation.dart';
import 'dart:io';
import 'dart:math';
import 'package:http/http.dart' as http;

class ResumableUploadManager {
  final Database _db;
  final http.Client _httpClient;
  static const int _defaultChunkSize = 1024 * 1024; // 1MB

  ResumableUploadManager(this._db, this._httpClient);

  Future<bool> processPendingUploads(String supabaseUrl, String authToken) async {
    final List<Map<String, dynamic>> pending = await _db.query(
      'resumable_uploads',
      where: 'status IN (?, ?, ?)',
      whereArgs: ['INIT', 'PAUSED', 'FAILED'],
      orderBy: 'updated_at ASC',
    );

    bool allSuccess = true;

    for (final row in pending) {
      final success = await _uploadFile(row, supabaseUrl, authToken);
      if (!success) allSuccess = false;
    }

    return allSuccess;
  }

  Future<bool> _uploadFile(Map<String, dynamic> uploadRecord, String baseUrl, String token) async {
    final String uploadId = uploadRecord['upload_id'];
    final String localPath = uploadRecord['local_file_path'];
    final String remotePath = uploadRecord['remote_storage_path'];
    final int totalBytes = uploadRecord['total_bytes'];
    int uploadedBytes = uploadRecord['uploaded_bytes'];
    String? uploadUrl = uploadRecord['upload_url'];

    final file = File(localPath);
    if (!await file.exists()) {
      await _markFailed(uploadId, 'FILE_NOT_FOUND');
      return false;
    }

    try {
      await _db.update('resumable_uploads', {'status': 'UPLOADING', 'updated_at': DateTime.now().millisecondsSinceEpoch}, where: 'upload_id = ?', whereArgs: [uploadId]);

      // Step 1: Initialize Resumable Session if no upload_url exists
      if (uploadUrl == null || uploadUrl.isEmpty) {
        final initResponse = await _httpClient.post(
          Uri.parse('$baseUrl/storage/v1/upload/resumable'),
          headers: {
            'Authorization': 'Bearer $token',
            'X-Upsert': 'true',
            'Upload-Length': totalBytes.toString(),
            'Upload-Metadata': 'filename ${Uri.encodeComponent(remotePath)}',
          },
        );

        if (initResponse.statusCode != 200 && initResponse.statusCode != 201) {
          throw HttpException('Failed to init resumable session: ${initResponse.statusCode}');
        }

        uploadUrl = initResponse.headers['location'];
        if (uploadUrl == null) throw const HttpException('Missing location header in resumable init');

        await _db.update('resumable_uploads', {'upload_url': uploadUrl, 'updated_at': DateTime.now().millisecondsSinceEpoch}, where: 'upload_id = ?', whereArgs: [uploadId]);
      }

      // Step 2: Upload Chunks sequentially
      final RandomAccessFile raf = await file.open(mode: FileMode.read);
      await raf.setPosition(uploadedBytes);

      while (uploadedBytes < totalBytes) {
        final int chunkEnd = min(uploadedBytes + _defaultChunkSize, totalBytes);
        final int currentChunkSize = chunkEnd - uploadedBytes;
        final Uint8List chunk = await raf.read(currentChunkSize);

        final chunkResponse = await _httpClient.put(
          Uri.parse(baseUrl + uploadUrl),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/offset+octet-stream',
            'Content-Length': currentChunkSize.toString(),
            'Upload-Offset': uploadedBytes.toString(),
          },
          body: chunk,
        );

        if (chunkResponse.statusCode == 308) {
          // 308 Permanent Redirect indicates chunk accepted, session continuing
          uploadedBytes = int.parse(chunkResponse.headers['upload-offset'] ?? chunkEnd.toString());
          await _db.update('resumable_uploads', {'uploaded_bytes': uploadedBytes, 'updated_at': DateTime.now().millisecondsSinceEpoch}, where: 'upload_id = ?', whereArgs: [uploadId]);
        } else if (chunkResponse.statusCode == 200 || chunkResponse.statusCode == 201) {
          // Upload complete
          uploadedBytes = totalBytes;
          await _db.update('resumable_uploads', {'uploaded_bytes': totalBytes, 'status': 'COMPLETED', 'updated_at': DateTime.now().millisecondsSinceEpoch}, where: 'upload_id = ?', whereArgs: [uploadId]);
          
          // Mark parent sync_queue item as complete
          await _db.update('sync_queue', {'status': 'COMPLETED', 'updated_at': DateTime.now().millisecondsSinceEpoch}, where: 'id = ?', whereArgs: [uploadId]);
          break;
        } else {
          throw HttpException('Unexpected chunk response: ${chunkResponse.statusCode}');
        }
      }

      await raf.close();
      return true;
    } catch (e, stack) {
      debugPrint('Resumable upload failed for $uploadId: $e\n$stack');
      await _db.update('resumable_uploads', {'status': 'PAUSED', 'updated_at': DateTime.now().millisecondsSinceEpoch}, where: 'upload_id = ?', whereArgs: [uploadId]);
      return false;
    }
  }

  Future<void> _markFailed(String uploadId, String reason) async {
    await _db.update(
      'resumable_uploads',
      {'status': 'FAILED', 'updated_at': DateTime.now().millisecondsSinceEpoch},
      where: 'upload_id = ?',
      whereArgs: [uploadId],
    );
  }
}
```

---

## 8. Concurrency Safety Strategy

### 8.1 Causal Ordering & Dependency Graphs
In relational offline-first systems, foreign key constraints on the remote backend will reject child records if their parent records have not yet been synchronized. The Grid sync queue utilizes a `dependency_id` column to enforce strict causal ordering.

* **Example Scenario**: A user creates a new `Project` (ID: `proj_1`) and immediately creates a `Task` (ID: `task_1`) assigned to that project while offline.
* **Queue State**:
  * Row 1: `id`: `sync_1`, `entity`: `projects`, `entity_id`: `proj_1`, `dependency_id`: `null`
  * Row 2: `id`: `sync_2`, `entity`: `tasks`, `entity_id`: `task_1`, `dependency_id`: `sync_1`
* **Execution Rule**: The `SyncQueueManager` excludes any row where `dependency_id` is not null AND the referenced parent row has a status other than `COMPLETED`.

### 8.2 Transactional Outbox Boundaries
To guarantee that local database updates and sync queue insertions never diverge, all repository write operations must be wrapped in atomic SQLite transactions.

```dart
// File: lib/src/core/sync/outbox/outbox_interceptor.dart
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import 'dart:convert';

class OutboxInterceptor {
  final Database _db;

  OutboxInterceptor(this._db);

  /// Executes a business mutation and enqueues the sync operation atomically.
  Future<void> executeMutation({
    required String operationType,
    required String entityName,
    required String entityId,
    required Map<String, dynamic> businessData,
    required Future<void> Function(Transaction txn) localWriteOperation,
    int priority = 50,
    String? dependencyId,
  }) async {
    await _db.transaction((txn) async {
      // 1. Execute local business table modifications
      await localWriteOperation(txn);

      // 2. Enqueue outbox sync operation
      final syncId = const Uuid().v4();
      final now = DateTime.now().millisecondsSinceEpoch;

      await txn.insert('sync_queue', {
        'id': syncId,
        'operation_type': operationType,
        'entity_name': entityName,
        'entity_id': entityId,
        'payload': jsonEncode(businessData),
        'priority': priority,
        'status': 'PENDING',
        'created_at': now,
        'updated_at': now,
        'retry_count': 0,
        'next_retry_at': now,
        'dependency_id': dependencyId,
      });
    });
  }
}
```

---

## 9. Failure Recovery Strategy

### 9.1 App Termination & Crash Recovery
If the app is force-closed by the user or terminated by the OS due to memory pressure while a sync loop is active (`status = 'IN_FLIGHT'`), the queue state must be reconciled on the next initialization.

```
+-------------------------------------------------------------------+
|                     CRASH / TERMINATION WAKE                      |
+-------------------------------------------------------------------+
                                  |
                                  v
+-------------------------------------------------------------------+
| 1. Query sync_lock WHERE expires_at < NOW                         |
| 2. If expired, reset sync_lock table (Release stale mutex)        |
| 3. Query sync_queue WHERE status = 'IN_FLIGHT'                    |
| 4. UPDATE sync_queue SET status = 'PENDING' WHERE status='IN_FLIGHT'|
+-------------------------------------------------------------------+
                                  |
                                  v
+-------------------------------------------------------------------+
| Resume Normal Prioritized Sync Polling                            |
+-------------------------------------------------------------------+
```

### 9.2 Circuit Breaker Pattern
If the remote backend experiences a complete outage (e.g., Supabase API returning 502/503 continuously), the sync engine trips a global circuit breaker, pausing queue processing for 60 seconds to conserve battery and eliminate redundant network calls.

### 9.3 Dead Letter Queue (DLQ) Routing
When a sync item fails 10 consecutive times or encounters an unrecoverable HTTP 400/422 error, it is removed from the active `sync_queue` and moved to `sync_dead_letters`. This prevents poison pills from permanently blocking dependent child operations.

---

## 10. Complete Flutter Implementation

### 10.1 Master Sync Engine Orchestrator

```dart
// File: lib/src/core/sync/sync_engine.dart
import 'package:sqflite/sqflite.dart';
import 'package:flutter/foundation.dart';
import 'dart:convert';
import 'dart:math';
import 'dart:io';
import 'package:http/http.dart' as http;

import 'concurrency/sync_mutex.dart';
import 'resumable/resumable_upload_manager.dart';

class SyncEngine {
  final Database _db;
  final http.Client _httpClient;
  late final SyncMutex _mutex;
  late final ResumableUploadManager _resumableManager;
  
  bool _isCircuitBreakerTripped = false;
  DateTime? _circuitBreakerResetTime;

  // Supabase Configuration (Injected via Environment / Secrets)
  final String _supabaseUrl = const String.fromEnvironment('SUPABASE_URL');
  final String _supabaseAnonKey = const String.fromEnvironment('SUPABASE_ANON_KEY');

  SyncEngine(this._db, {http.Client? httpClient}) 
      : _httpClient = httpClient ?? http.Client() {
    _mutex = SyncMutex(_db);
    _resumableManager = ResumableUploadManager(_db, _httpClient);
  }

  /// Main entrypoint to process the synchronization queue.
  /// Guarantees mutual exclusion and causal dependency ordering.
  Future<bool> processQueue() async {
    // 1. Check Circuit Breaker
    if (_isCircuitBreakerTripped) {
      if (DateTime.now().isBefore(_circuitBreakerResetTime!)) {
        debugPrint('SyncEngine: Circuit breaker active. Aborting sync loop.');
        return false;
      } else {
        _isCircuitBreakerTripped = false; // Reset breaker
      }
    }

    // 2. Acquire Distributed Mutex Lease
    final acquired = await _mutex.acquire();
    if (!acquired) {
      debugPrint('SyncEngine: Mutex lock held by another isolate. Aborting.');
      return false;
    }

    try {
      // 3. Reconcile stale IN_FLIGHT items from past crashes
      await _reconcileStaleInFlightItems();

      // 4. Process Standard JSON Delta Queue
      final bool standardSyncSuccess = await _processStandardQueue();

      // 5. Process Resumable Binary Attachment Queue
      final bool resumableSyncSuccess = await _resumableManager.processPendingUploads(_supabaseUrl, _supabaseAnonKey);

      return standardSyncSuccess && resumableSyncSuccess;
    } catch (e, stack) {
      debugPrint('SyncEngine: Fatal error in processQueue: $e\n$stack');
      return false;
    } finally {
      await _mutex.release();
    }
  }

  Future<void> _reconcileStaleInFlightItems() async {
    await _db.update(
      'sync_queue',
      {'status': 'PENDING', 'updated_at': DateTime.now().millisecondsSinceEpoch},
      where: 'status = ?',
      whereArgs: ['IN_FLIGHT'],
    );
  }

  Future<bool> _processStandardQueue() async {
    bool allSuccess = true;
    int batchCount = 0;

    while (true) {
      // Periodic lease renewal
      if (batchCount > 0 && batchCount % 5 == 0) {
        final renewed = await _mutex.renew();
        if (!renewed) {
          debugPrint('SyncEngine: Failed to renew mutex lease. Halting batch.');
          return false;
        }
      }

      // Query next batch of pending operations adhering to causal dependencies
      final List<Map<String, dynamic>> pending = await _db.rawQuery('''
        SELECT q.* FROM sync_queue q
        LEFT JOIN sync_queue parent ON q.dependency_id = parent.id
        WHERE q.status IN ('PENDING', 'FAILED') 
          AND q.next_retry_at <= ?
          AND (q.dependency_id IS NULL OR parent.status = 'COMPLETED')
        ORDER BY q.priority ASC, q.created_at ASC
        LIMIT 10
      ''', [DateTime.now().millisecondsSinceEpoch]);

      if (pending.isEmpty) break; // Queue fully drained

      for (final row in pending) {
        batchCount++;
        final success = await _dispatchOperation(row);
        if (!success) {
          allSuccess = false;
          if (_isCircuitBreakerTripped) return false; // Early exit on total outage
        }
      }
    }

    return allSuccess;
  }

  Future<bool> _dispatchOperation(Map<String, dynamic> item) async {
    final String id = item['id'];
    final String opType = item['operation_type'];
    final String entity = item['entity_name'];
    final String payloadStr = item['payload'];
    final int retryCount = item['retry_count'];

    try {
      // Mark IN_FLIGHT
      await _db.update('sync_queue', {'status': 'IN_FLIGHT', 'updated_at': DateTime.now().millisecondsSinceEpoch}, where: 'id = ?', whereArgs: [id]);

      final uri = Uri.parse('$_supabaseUrl/rest/v1/$entity');
      final headers = {
        'Authorization': 'Bearer $_supabaseAnonKey',
        'apikey': _supabaseAnonKey,
        'Content-Type': 'application/json',
        'Prefer': 'return=minimal',
      };

      http.Response response;

      switch (opType) {
        case 'INSERT':
          response = await _httpClient.post(uri, headers: headers, body: payloadStr);
          break;
        case 'UPDATE':
          final Map<String, dynamic> payload = jsonDecode(payloadStr);
          final String entityId = item['entity_id'];
          final updateUri = Uri.parse('$_supabaseUrl/rest/v1/$entity?id=eq.$entityId');
          response = await _httpClient.patch(updateUri, headers: headers, body: payloadStr);
          break;
        case 'DELETE':
          final String entityId = item['entity_id'];
          final deleteUri = Uri.parse('$_supabaseUrl/rest/v1/$entity?id=eq.$entityId');
          response = await _httpClient.delete(deleteUri, headers: headers);
          break;
        default:
          throw ArgumentError('Unsupported operation_type: $opType');
      }

      // Handle Response Codes
      if (response.statusCode >= 200 && response.statusCode < 300) {
        await _db.update('sync_queue', {'status': 'COMPLETED', 'updated_at': DateTime.now().millisecondsSinceEpoch}, where: 'id = ?', whereArgs: [id]);
        return true;
      } else if (response.statusCode == 429 || response.statusCode == 503) {
        _tripCircuitBreaker();
        await _handleFailure(item, 'HTTP_${response.statusCode}', response.body);
        return false;
      } else if (response.statusCode == 400 || response.statusCode == 422) {
        // Unrecoverable Poison Pill
        await _deadLetterItem(item, 'HTTP_${response.statusCode}', response.body);
        return false;
      } else {
        await _handleFailure(item, 'HTTP_${response.statusCode}', response.body);
        return false;
      }
    } on SocketException catch (e) {
      await _handleFailure(item, 'NETWORK_ERROR', e.toString());
      return false;
    } catch (e, stack) {
      await _handleFailure(item, 'UNEXPECTED_ERROR', '$e\n$stack');
      return false;
    }
  }

  void _tripCircuitBreaker() {
    _isCircuitBreakerTripped = true;
    _circuitBreakerResetTime = DateTime.now().add(const Duration(seconds: 60));
    debugPrint('SyncEngine: Circuit breaker tripped. Pausing queue for 60s.');
  }

  Future<void> _handleFailure(Map<String, dynamic> item, String errorCode, String errorMessage) async {
    final String id = item['id'];
    final int currentRetries = item['retry_count'];

    if (currentRetries >= 10) {
      await _deadLetterItem(item, 'MAX_RETRIES_EXCEEDED', errorMessage);
      return;
    }

    // Calculate Full Jitter Backoff
    final int baseBackoff = 2000; // 2 seconds
    final int maxBackoff = 3600000; // 1 hour
    final num calculatedBackoff = min(maxBackoff, baseBackoff * pow(2, currentRetries));
    final int jitteredSleep = Random().nextInt(calculatedBackoff.toInt() + 1);
    final int nextRetryAt = DateTime.now().millisecondsSinceEpoch + jitteredSleep;

    await _db.update(
      'sync_queue',
      {
        'status': 'FAILED',
        'retry_count': currentRetries + 1,
        'next_retry_at': nextRetryAt,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [id],
    );

    debugPrint('SyncEngine: Item $id failed ($errorCode). Backoff scheduled in ${jitteredSleep}ms.');
  }

  Future<void> _deadLetterItem(Map<String, dynamic> item, String errorCode, String errorMessage) async {
    final String id = item['id'];
    final now = DateTime.now().millisecondsSinceEpoch;

    await _db.transaction((txn) async {
      await txn.insert('sync_dead_letters', {
        'id': const Uuid().v4(),
        'sync_queue_id': id,
        'entity_name': item['entity_name'],
        'entity_id': item['entity_id'],
        'payload': item['payload'],
        'error_code': errorCode,
        'error_message': errorMessage,
        'failed_at': now,
      });

      await txn.update(
        'sync_queue', 
        {'status': 'DEAD_LETTER', 'updated_at': now}, 
        where: 'id = ?', 
        whereArgs: [id],
      );
    });

    debugPrint('SyncEngine: Poison pill $id moved to Dead Letter Queue.');
  }
}
```

---

## 11. Verification & Production Hardening Checklist

### 11.1 Verification Plan
1. **Concurrency Stress Test**: Instantiate two independent Dart isolates simultaneously invoking `SyncEngine.processQueue()`. Verify via SQLite logs that `SyncMutex` successfully grants lease to Isolate A while rejecting Isolate B, preventing duplicate network dispatches.
2. **Causal Dependency Verification**: Enqueue a parent `Project` (status: `PENDING`) and a child `Task` referencing the parent's `dependency_id`. Simulate a network failure on the parent. Verify the child remains `PENDING` and is not dispatched until the parent completes.
3. **Resumable Upload Interruption**: Initiate a 10MB binary attachment upload. Terminate network connectivity at 5MB. Restore connectivity and verify `ResumableUploadManager` resumes PUT requests starting exactly at the 5MB byte offset.

### 11.2 Production Hardening Checklist
- [ ] **WAL Mode Enablement**: Ensure SQLite is initialized with `PRAGMA journal_mode=WAL;` to allow simultaneous readers (UI widgets) and writers (Sync Worker).
- [ ] **Background Task Constraints**: Verify Android WorkManager constraints explicitly require `NetworkType.CONNECTED` to avoid waking the radio when offline.
- [ ] **Battery Optimization Exemption**: Prompt enterprise field users to exempt the Grid app from aggressive OS battery optimization (Doze mode) for reliable background task scheduling.
- [ ] **Dead Letter Alarming**: Wire `sync_dead_letters` table insertions to the Sentry observability layer (`AppLogger`) to alert engineering immediately when poison pills occur in production.
