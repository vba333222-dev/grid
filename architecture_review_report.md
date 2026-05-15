# GRID — DEEP ENGINE ARCHITECTURE & SYSTEMS REVIEW

**Author:** Senior Software Architect & Mobile Security Auditor  
**Target:** Grid (Modular Offline-First Project Management & Field Monitoring)  
**Objective:** Aggressive inspection of architecture, scalability, performance, maintainability, synchronization, security, and UX risks.

---

## 1. EXECUTIVE SUMMARY

Grid exhibits a functional baseline but contains severe architectural flaws that prevent enterprise-grade production deployment. The system couples UI state with data persistence, lacks concurrency safety in its offline synchronization engine, executes heavy CPU-bound image processing on the main UI thread, exposes critical backend infrastructure via unverified serverless endpoints, and operates without database-level tenant isolation. 

Under real-world field conditions (unstable cellular connectivity, thermal throttling on low-end Android hardware, OS background termination), the current implementation will experience data loss, duplicate sync transmissions, severe UI freezes (ANRs), battery drain, and unauthorized data access. Immediate re-architecture of the state management, SQLite queue concurrency, image processing pipeline, and Supabase security boundaries is mandatory.

---

## 2. ARCHITECTURE SCORE (0-10)
**Score: 3.5 / 10**

**Justification:** 
- **Decoupling Failure:** Riverpod notifiers directly instantiate concrete SQLite and Supabase data sources without interface abstractions.
- **State Monolith:** Kanban state bundles entire boards into single immutable graphs, triggering massive cascading widget rebuilds.
- **Thread Blocking:** Heavy Dart CPU image decoding (`image` package) runs synchronously on the main UI thread.

---

## 3. SCALABILITY SCORE
**Score: 4.0 / 10**

**Justification:**
- **Database Table Scans:** Missing compound indices on PostgreSQL `tasks` table (`column_id`, `assignee`, `project_id`). Queries degrade to sequential table scans at O(N).
- **WebRTC Bandwidth Saturation:** LiveKit client lacks Simulcast, Dynacast, and Adaptive Stream configurations. Subscribing to 10+ raw video feeds on 3G cellular connections causes immediate downlink collapse.
- **Monolithic Payload Sync:** Supabase queue drains sequentially without batching, compression, or resumable chunking.

---

## 4. OFFLINE RELIABILITY SCORE
**Score: 3.0 / 10**

**Justification:**
- **In-Memory Listener Dependency:** `connectivity_plus` drives sync queue. App termination by Android/iOS OOM killer stops synchronization permanently until manual app restart. Lacks WorkManager/BGTaskScheduler integration.
- **Race Conditions:** `syncPending()` lacks mutex locks. Concurrent execution (manual trigger + network state flap) causes duplicate uploads and corrupted SQLite state.
- **LWW Clobbering:** Optimistic UI writes directly to remote tables without CRDTs, vector clocks, or version checking. Concurrent offline edits overwrite each other silently.

---

## 5. SECURITY SCORE
**Score: 2.0 / 10**

**Justification:**
- **Missing RLS on Postgres Tables:** `init_database.sql` creates `projects`, `board_columns`, and `tasks` without enabling Row Level Security (`ALTER TABLE ... ENABLE ROW LEVEL SECURITY`). Any authenticated user can query/modify all enterprise data.
- **Unverified JWT Edge Function:** `livekit_token` deployed with `--no-verify-jwt`. `index.ts` checks for `Authorization` header presence but lacks cryptographic signature validation. Open vector for LiveKit token minting and WebRTC hijacking.
- **Plaintext SQLite Storage:** `DatabaseHelper` stores sensitive enterprise project details and file paths in unencrypted SQLite. Vulnerable to physical extraction on unrooted/rooted devices.

---

## 6. MAINTAINABILITY SCORE
**Score: 4.5 / 10**

**Justification:**
- **Missing Repository Abstractions:** Direct instantiation of `TaskLocalDataSource` and `TaskRemoteDataSource` prevents clean unit testing and mock injection.
- **Domain Coupling:** Kanban UI directly imports WebRTC video call screens for quick meetings, violating modular feature isolation boundaries.
- **Missing Disposal:** Riverpod providers lack `.autoDispose`. Controllers, streams, and large object graphs persist in memory after route navigation.

---

## 7. FLUTTER PERFORMANCE SCORE
**Score: 3.5 / 10**

**Justification:**
- **Main Isolate Jank (ANR):** `WatermarkService` decodes 12MP+ JPEGs and burns text on the main UI thread, causing 500ms–2500ms frame drops.
- **Raster Thread Overload:** `flutter_map` renders waypoints without clustering or tile caching. 500+ markers cause heavy rasterization bottlenecks.
- **Camera Stream Memory Leaks:** `FieldCameraScreen` lacks strict lifecycle binding (`didChangeAppLifecycleState`). Backgrounding the app leaves camera daemon active, causing severe battery drain and thermal throttling.

---

## 8. TOP 20 CRITICAL RISKS

1. **Main Isolate Freeze (Watermarking):** `image` package decodes JPEGs on main thread. [Action: Move to `Isolate.run()`]. [Reason: Prevents ANR crashes].
2. **Duplicate Upload Race Condition:** `syncPending()` lacks execution locks. [Action: Implement mutex/lock state]. [Reason: Prevents duplicate S3/Supabase storage objects].
3. **Unverified WebRTC Tokens:** `livekit_token` Edge Function lacks JWT validation. [Action: Use Supabase JWT verifier]. [Reason: Prevents unauthorized room access].
4. **Postgres RLS Absence:** `tasks` and `projects` tables lack RLS policies. [Action: Add `ENABLE ROW LEVEL SECURITY` and tenant policies]. [Reason: Prevents cross-tenant data leaks].
5. **Headless Sync Failure:** `connectivity_plus` stops on app termination. [Action: Integrate `workmanager` / `BGTaskScheduler`]. [Reason: Ensures durable background sync].
6. **Silent Offline Data Overwrites:** LWW sync clobbers concurrent field edits. [Action: Implement version columns / CRDT vector clocks]. [Reason: Prevents silent data loss].
7. **Plaintext SQLite Extraction:** `DatabaseHelper` uses standard SQLite. [Action: Migrate to `sqflite_sqlcipher`]. [Reason: Protects sensitive enterprise data at rest].
8. **Monolithic Kanban Rebuilds:** `KanbanBoardState` holds entire board graph. [Action: Normalize state to `Map<String, Task>` and use `select()`]. [Reason: Eliminates O(N) widget rebuilds].
9. **Unbounded Video Downlink:** LiveKit client subscribes to raw streams. [Action: Enable Simulcast, Dynacast, and Adaptive Stream]. [(Reason: Prevents cellular bandwidth collapse].
10. **Memory Bloat via Retained Providers:** Missing `.autoDispose` on feature providers. [Action: Add `autoDispose` to notifiers]. [Reason: Prevents OOM crashes on low-end Android].
11. **Missing TURN/STUN Configuration:** LiveKit connects without ICE servers. [Action: Configure Twilio/Xirsys TURN fallback]. [Reason: Ensures WebRTC connection behind strict carrier NATs].
12. **Unindexed Foreign Keys:** `tasks.column_id` lacks indexing. [Action: Add composite indices in Postgres]. [Reason: Prevents database CPU spikes during board queries].
13. **Infinite Retry Loops:** `SyncController` lacks exponential backoff. [Action: Add backoff with jitter]. [Reason: Prevents cellular battery drain during outages].
14. **Large File Upload Timeouts:** `MediaUploadService` does not chunk files. [Action: Implement TUS protocol / resumable chunking]. [Reason: Ensures successful uploads over 2G/3G].
15. **Unbounded Map Marker Rendering:** `flutter_map` renders all markers directly. [Action: Add `flutter_map_marker_cluster`]. [Reason: Eliminates raster thread bottlenecks].
16. **Camera Background Lockup:** Camera stream active during app backgrounding. [Action: Implement `WidgetsBindingObserver` lifecycle hooks]. [Reason: Prevents thermal throttling].
17. **Hardcoded Concrete Dependencies:** Providers instantiate concrete data sources. [Action: Create repository interfaces]. [Reason: Enables unit testing and modular decoupling].
18. **Uncaught Async Exceptions:** Edge Function / Supabase calls lack comprehensive domain mapping. [Action: Wrap all external calls in `Result` monad]. [Reason: Prevents app crashes].
19. **Missing Telemetry & Crashlytics:** Lacks structured logging and fatal error tracking. [Action: Add Sentry/Datadog and `FlutterError.onError` hooks]. [Reason: Enables production debugging].
20. **Feature Domain Leakage:** Kanban directly couples with Video Call screens. [Action: Use event bus or router deep linking]. [Reason: Preserves clean architectural boundaries].

---

## 9. HIDDEN TECHNICAL DEBT

- **Direct Third-Party SDK Coupling:** Codebase directly references `Supabase.instance.client` and `Geolocator.getCurrentPosition` across UI and repository layers. Replacing Supabase or Geolocator requires rewriting business logic across 30+ files.
- **Implicit Schema Assumptions:** SQLite table creation strings in `DatabaseHelper` are manually synchronized with Supabase migration SQL. No single source of truth (ORM/code gen) exists, guaranteeing eventual schema drift and runtime SQL parsing errors.
- **Manual JSON Serialization:** Edge function parsing and custom data mapping rely on manual `data['data']` traversal instead of strict, generated data contracts (`json_annotation` / `freezed`).

---

## 10. OVERENGINEERED AREAS

- **Custom Haptic Feedback Wrappers:** Manual insertion of `HapticFeedback.lightImpact()` across every individual `onTap` in UI screens creates visual clutter and boilerplate. Should be encapsulated within custom branded button primitives (`GridElevatedButton`, `GridListTile`).
- **Complex UI Skeleton Loaders:** Maintaining separate `StatCardSkeleton` and `SkeletonLoader` widget trees duplicates UI layout code. Should use a unified, automated shimmer wrapper over existing widget trees.

---

## 11. UNDERENGINEERED AREAS

- **Background Sync Engine:** Relying on a volatile `connectivity_plus` stream inside a Riverpod notifier represents severe underengineering for an "offline-first" enterprise app. Lacks OS-level job scheduling, persistent retry queues, and execution durability.
- **Data Conflict Resolution:** Last-Write-Wins (LWW) without timestamp validation or server-side merge logic represents an incomplete synchronization engine.
- **Image Pipeline:** Direct Dart-level image decoding without native platform offloading, compression scaling, or EXIF preservation.

---

## 12. IMMEDIATE REFACTOR PRIORITIES

```
[UI / Main Thread] ──(1. Offload Watermark)──> [Isolate / Compute]
[Sync Controller]  ──(2. Add Mutex Lock)─────> [Durable WorkManager Queue]
[Kanban State]     ──(3. Normalize Map)──────> [Entity Store + select()]
[Supabase SQL]     ──(4. Enable RLS)─────────> [Tenant Isolation Policies]
[Edge Function]    ──(5. Verify JWT)─────────> [Supabase Auth Verifier]
```

1. **Isolate Worker for Image Processing:** Move `WatermarkService.applyWatermark` execution to `Isolate.run()`.
2. **Mutex Locks & WorkManager Integration:** Add `isSyncing` mutex lock to `SyncController` and wire queue draining to Android WorkManager / iOS BGTaskScheduler.
3. **State Normalization in Riverpod:** Refactor `KanbanBoardState` from `List<Task>` to `Map<String, Task>` and implement `ref.watch(kanbanBoardProvider.select(...))` in task cards.
4. **PostgreSQL RLS Enforcement:** Execute `ALTER TABLE projects, board_columns, tasks ENABLE ROW LEVEL SECURITY` and apply tenant matching policies.
5. **Edge Function Cryptographic Verification:** Remove `--no-verify-jwt` from deployment script and implement Supabase JWT verification inside `livekit_token/index.ts`.

---

## 13. RECOMMENDED ARCHITECTURE IMPROVEMENTS

### Offline-First Synchronization Architecture
```mermaid
graph TD
    A[UI / Field Camera] -->|Write| B(SQLite Local Queue)
    B --> C{Online?}
    C -->|No| D[Persist in SQLite]
    C -->|Yes| E[Acquire Sync Lock]
    E --> F[WorkManager / BGTask]
    F -->|Batch Upload| G[Supabase Storage / DB]
    G -->|Success| H[Update SQLite Status: Uploaded]
    G -->|Failure| I[Exponential Backoff + Jitter]
    I --> F
```

### Normalized Riverpod State Architecture
```dart
// Clean Entity Store Pattern
class KanbanBoardState {
  final Map<String, Project> projects;
  final Map<String, BoardColumn> columns;
  final Map<String, Task> tasks;
  final List<String> activeColumnIds;
  final bool isLoading;
  final String? error;
}

// Consumer Widget with Precise Filtering
class TaskCardWidget extends ConsumerWidget {
  final String taskId;
  const TaskCardWidget({required this.taskId, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Rebuilds ONLY when this specific task instance changes
    final task = ref.watch(kanbanBoardProvider.select((state) => state.tasks[taskId]));
    if (task == null) return const SizedBox.shrink();
    return _buildCard(task);
  }
}
```

---

## 14. PRODUCTION READINESS CHECKLIST

- [ ] **Security:** PostgreSQL RLS enabled on all business tables.
- [ ] **Security:** Edge Function `livekit_token` enforces JWT validation.
- [ ] **Security:** Local SQLite database encrypted via SQLCipher.
- [ ] **Concurrency:** Mutex lock implemented on SQLite sync drainer.
- [ ] **Durability:** Background sync wired to OS WorkManager/BGTaskScheduler.
- [ ] **Performance:** `WatermarkService` offloaded to Dart Isolate.
- [ ] **Performance:** LiveKit client configured with Simulcast and Dynacast.
- [ ] **Performance:** Map markers wrapped in clustering utility.
- [ ] **Performance:** Riverpod providers scoped with `.autoDispose`.
- [ ] **Database:** Composite indices added to PostgreSQL foreign keys.
- [ ] **Networking:** ICE servers (STUN/TURN) configured for LiveKit.
- [ ] **Networking:** TUS resumable chunking implemented for large media uploads.
- [ ] **Reliability:** Exponential backoff with jitter added to sync retries.
- [ ] **Observability:** Sentry/Datadog SDK integrated for fatal crash tracking.

---

## 15. LONG-TERM SCALABILITY ROADMAP

### Phase 1: Engine Hardening (Months 1–2)
- Execute immediate refactor priorities (Isolates, RLS, Mutex Locks, State Normalization).
- Implement SQLCipher encryption and WorkManager background execution.

### Phase 2: Synchronization & GIS Scaling (Months 3–4)
- Replace LWW sync with Hybrid Logical Clocks (HLC) or CRDT version vectors for deterministic conflict resolution.
- Implement vector tile rendering and local MBTiles caching in `flutter_map` for offline GIS capability.

### Phase 3: Multi-Tenant Enterprise Isolation (Months 5–6)
- Restructure PostgreSQL schema to include explicit `tenant_id` columns across all tables.
- Enforce strict tenant isolation boundaries at the Supabase JWT and RLS level.
- Implement dedicated TURN server clusters for enterprise WebRTC traversal.

---

## 16. SUGGESTED MONITORING / TELEMETRY STACK

- **Crash & ANR Tracking:** Sentry for Flutter (`sentry_flutter`). Hooks directly into `FlutterError.onError`, `PlatformDispatcher.instance.onUncaughtError`, and tracks native ANRs caused by thread blocking.
- **Network & API Observability:** Datadog Flutter SDK (`datadog_flutter_plugin`) for tracing Supabase API latency, Edge Function error rates, and WebRTC connection drops.
- **Local Logging:** `logger` package combined with a custom SQLite log sink to record offline operational failures, sync queue state transitions, and background execution steps for field diagnostic dumps.

---

## 17. SUGGESTED TESTING STRATEGY

- **Unit Testing:** Abstract all concrete data sources (`TaskLocalDataSource`, `TaskRemoteDataSource`) behind abstract repository interfaces (`ITaskRepository`). Use `mockito` or `mocktail` to verify Riverpod notifier state transitions under simulated network failures.
- **SQLite Queue Simulation Testing:** Write integration tests verifying that `SyncController` correctly handles duplicate enqueue commands, respects mutex locks during concurrent drain calls, and increments retry counts on simulated HTTP 500 responses.
- **Automated UI Performance Testing:** Use `flutter_driver` and `integration_test` to run automated benchmark journeys on `MapScreen` (rendering 1000 markers) and `FieldCameraScreen` (capturing and watermarking 10 photos rapidly). Measure frame rasterization times to guarantee 60 FPS compliance (<16ms per frame).

---

## 18. DISASTER SCENARIO SIMULATION

### Scenario A: Cellular Flapping During Heavy Media Sync
**Condition:** Field engineer captures 5 watermarked photos (15MB total) in an area where 3G cellular connection connects and disconnects every 10 seconds.  
**Current Architecture Result:** `connectivity_plus` fires `onConnectivityChanged` repeatedly. `syncPending()` triggers concurrently multiple times. Without mutex locks or resumable chunking, multiple threads read the same SQLite `pending` rows, initiate redundant 15MB uploads, saturate the unstable bandwidth, timeout, and crash the app due to unhandled `SocketException`.  
**Remediated Architecture Result:** `onConnectivityChanged` fires WorkManager job. Job acquires single SQLite mutex lock (`isSyncing = true`). Upload utilizes TUS protocol, uploading 1MB chunks. If connection drops, upload pauses. When connection restores, WorkManager resumes from exact byte offset. Zero duplicate uploads; 100% success rate.

### Scenario B: OS Background Termination During Inspection
**Condition:** Engineer completes a 20-point inspection form with photos, backgrounds the app to check a PDF manual, and OS terminates Grid due to memory pressure.  
**Current Architecture Result:** `connectivity_plus` listener dies. SQLite queue remains in `pending` state indefinitely. Engineer assumes data is synced, returns to office, and closes out project. Data remains stuck on device until engineer manually reopens Grid weeks later.  
**Remediated Architecture Result:** Enqueueing data registers an OS-level WorkManager task. Even with app terminated, Android/iOS wakes up the background sync worker upon network connection, drains the SQLite queue, and pushes confirmation notification to the engineer.

### Scenario C: Malicious WebRTC Token Minting
**Condition:** Disgruntled former employee retains the `livekit_token` Edge Function URL and participant structure.  
**Current Architecture Result:** Attacker sends HTTP POST to Edge Function with arbitrary `Authorization` header. Edge Function (`--no-verify-jwt`) bypasses validation, mints valid LiveKit JWT, allowing attacker to join executive video conferences silently or exhaust enterprise LiveKit bandwidth.  
**Remediated Architecture Result:** Edge Function invokes Supabase Auth verifier. Request rejected with HTTP 401 Unauthorized. Zero attack surface.

---

## 19. FINAL BRUTALLY HONEST VERDICT

Grid is an ambitious application that attempts to solve complex enterprise field operations but currently operates as a fragile proof-of-concept. The architecture conflates UI convenience with systems engineering, resulting in critical vulnerabilities across concurrency safety, thread performance, data security, and offline reliability. 

Shipping the current codebase to production will result in immediate field failures, data corruption, ANR crashes on low-end hardware, and severe security exposure. However, the foundational feature set is well-defined. By executing the **Immediate Refactor Priorities**—specifically decoupling the UI thread, locking the sync queue, normalizing Riverpod state, and securing Supabase endpoints—Grid can be successfully transformed into a resilient, highly scalable, enterprise-grade platform. 

**Do not ship in current state. Execute refactor roadmap immediately.**
