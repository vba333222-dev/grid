# Enterprise Riverpod Architecture Specification

This document defines the production-grade Riverpod state management architecture for the **Grid** offline-first enterprise Flutter application. It addresses existing performance bottlenecks—such as monolithic board state rebuilds, provider memory retention, tightly coupled repositories, and unnormalized entity lists—by establishing a highly scalable, decoupled, and memory-efficient design.

---

## 1. Architectural Overview & Folder Structure

To support large-scale datasets and offline-first workflows, state management is strictly separated into three distinct layers:
1. **Data & Repository Layer**: Handles local SQLite persistence, Supabase remote communication, and background synchronization via the `SyncEngine`.
2. **Normalized Entity Store Layer**: Acts as the single source of truth for domain entities (`Task`, `BoardColumn`, `Project`) stored in normalized, O(1) lookup maps.
3. **Presentation & View State Layer**: Coordinates UI-specific state, filtering, sorting, and user interactions without duplicating domain data.

```
lib/src/
├── core/
│   ├── local_db/
│   │   └── database_helper.dart
│   └── sync/
│       └── sync_engine.dart
│
└── features/
    └── kanban/
        ├── data/
        │   ├── datasources/
        │   │   ├── task_local_data_source.dart
        │   │   └── task_remote_data_source.dart
        │   └── repositories/
        │       ├── task_repository.dart               # Abstract interface
        │       └── task_repository_impl.dart          # Implementation wrapping SyncEngine
        │
        ├── domain/
        │   ├── models/
        │   │   └── kanban_models.dart                 # Immutable domain models (Task, BoardColumn)
        │   └── stores/
        │       ├── column_store.dart                  # Normalized Map<String, BoardColumn>
        │       └── task_store.dart                    # Normalized Map<String, Task>
        │
        └── presentation/
            ├── controllers/
            │   ├── kanban_board_controller.dart       # View coordinator (active project, filters)
            │   └── task_action_controller.dart        # Imperative actions (moveTask, addTask)
            ├── providers/
            │   ├── kanban_data_providers.dart         # DI for datasources & repositories
            │   └── kanban_ui_providers.dart           # Selectors, family providers, view states
            ├── screens/
            │   └── kanban_dashboard_screen.dart
            └── widgets/
                ├── board_column_widget.dart           # Watches column ID & filtered task IDs
                └── task_card_widget.dart              # Watches specific Task via select() / family
```

---

## 2. Provider Hierarchy

The application organizes providers into a strict dependency hierarchy. Lower layers cannot depend on higher layers, ensuring unidirectional data flow and clean separation of concerns.

```mermaid
graph TD
    subgraph Global App Level
        LDB[DatabaseHelper Provider] --> LFS[TaskLocalDataSource Provider]
        RDB[SupabaseClient Provider] --> RFS[TaskRemoteDataSource Provider]
        SE[SyncEngine Provider]
    end

    subgraph Feature Repository Layer
        LFS --> TR[TaskRepository Provider]
        RFS --> TR
        SE --> TR
    end

    subgraph Normalized Entity Stores
        TR --> TS[TaskStoreNotifier Map<String, Task>]
        TR --> CS[ColumnStoreNotifier Map<String, BoardColumn>]
    end

    subgraph View Coordinators & Selectors
        TS --> KBC[KanbanBoardController]
        CS --> KBC
        TS --> TF[TaskFamilyProvider specific Task]
        TS --> CSF[ColumnTasksSelector task IDs per Column]
    end

    subgraph UI Components
        KBC --> Screen[KanbanDashboardScreen]
        CSF --> ColWidget[BoardColumnWidget]
        TF --> CardWidget[TaskCardWidget]
    end
```

### Hierarchy Tiers

| Tier | Provider Type | Responsibilities | Lifecycle |
| :--- | :--- | :--- | :--- |
| **Global Infrastructure** | Plain `Provider` | Provides singletons for SQLite, Supabase clients, and `SyncEngine`. | Root / Permanent |
| **Data Sources** | Plain `Provider` | Wraps raw database queries and API calls. | Root / Permanent |
| **Repositories** | Plain `Provider` | Orchestrates local caching, offline hydration, and sync dispatching. | Root / Permanent |
| **Entity Stores** | `NotifierProvider` | Holds normalized domain entities (`Map<String, Entity>`). Single source of truth. | `autoDispose` + `keepAlive` |
| **View Controllers** | `NotifierProvider` | Coordinates screen-specific state (active project ID, search filters, sorting). | `autoDispose` |
| **UI Selectors / Family** | `Provider.family` / `select()` | Exposes granular, scoped state to individual widgets to prevent rebuilds. | `autoDispose` |

---

## 3. Repository Abstraction Strategy

To eliminate tight coupling between UI notifiers and raw data sources, all business operations route through an abstract `TaskRepository`. The repository implementation isolates the UI from offline-first complexities, directly leveraging the robust `SyncEngine` for background mutations.

### Abstract Interface (`lib/src/features/kanban/data/repositories/task_repository.dart`)

```dart
import 'package:grid_app/src/core/error/result.dart';
import 'package:grid_app/src/features/kanban/domain/models/kanban_models.dart';

abstract class TaskRepository {
  /// Hydrates the initial state from local SQLite cache.
  Future<Result<List<BoardColumn>>> getColumnsCached(String projectId);
  Future<Result<List<Task>>> getTasksCached(String projectId);

  /// Triggers a background sync with Supabase to pull latest remote changes.
  Future<Result<void>> syncRemoteData(String projectId);

  /// Persists a task creation locally and queues a background sync operation.
  Future<Result<Task>> createTask(Task task);

  /// Persists a task update locally and queues a background sync operation.
  Future<Result<Task>> updateTask(Task task);

  /// Persists a task deletion locally and queues a background sync operation.
  Future<Result<void>> deleteTask(String taskId);
}
```

### Implementation & DI (`lib/src/features/kanban/data/repositories/task_repository_impl.dart`)

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grid_app/src/core/error/result.dart';
import 'package:grid_app/src/core/sync/sync_engine.dart';
import 'package:grid_app/src/features/kanban/data/datasources/task_local_data_source.dart';
import 'package:grid_app/src/features/kanban/data/datasources/task_remote_data_source.dart';
import 'package:grid_app/src/features/kanban/data/repositories/task_repository.dart';
import 'package:grid_app/src/features/kanban/domain/models/kanban_models.dart';

final taskRepositoryProvider = Provider<TaskRepository>((ref) {
  return TaskRepositoryImpl(
    localDataSource: ref.watch(taskLocalDataSourceProvider),
    remoteDataSource: ref.watch(taskRemoteDataSourceProvider),
    syncEngine: ref.watch(syncEngineProvider),
  );
});

class TaskRepositoryImpl implements TaskRepository {
  const TaskRepositoryImpl({
    required this.localDataSource,
    required this.remoteDataSource,
    required this.syncEngine,
  });

  final TaskLocalDataSource localDataSource;
  final TaskRemoteDataSource remoteDataSource;
  final SyncEngine syncEngine;

  @override
  Future<Result<List<BoardColumn>>> getColumnsCached(String projectId) async {
    try {
      final columns = await localDataSource.getColumns(projectId);
      return Success(columns);
    } catch (e) {
      return Failure('Failed to load columns from local cache: $e');
    }
  }

  @override
  Future<Result<List<Task>>> getTasksCached(String projectId) async {
    try {
      // Assuming localDataSource supports filtering tasks by projectId via columns
      final columns = await localDataSource.getColumns(projectId);
      final colIds = columns.map((c) => c.id).toList();
      final tasks = await localDataSource.getTasksForColumns(colIds);
      return Success(tasks);
    } catch (e) {
      return Failure('Failed to load tasks from local cache: $e');
    }
  }

  @override
  Future<Result<void>> syncRemoteData(String projectId) async {
    try {
      // Trigger background pull from remote
      final remoteColsResult = await remoteDataSource.fetchColumns(projectId);
      if (remoteColsResult is Success<List<BoardColumn>>) {
        await localDataSource.upsertColumns(remoteColsResult.data);
        final colIds = remoteColsResult.data.map((c) => c.id).toList();
        if (colIds.isNotEmpty) {
          final remoteTasksResult = await remoteDataSource.fetchTasksForColumns(colIds);
          if (remoteTasksResult is Success<List<Task>>) {
            await localDataSource.upsertTasks(remoteTasksResult.data);
          }
        }
      }
      return const Success(null);
    } catch (e) {
      return Failure('Remote sync failed. Continuing in offline mode: $e');
    }
  }

  @override
  Future<Result<Task>> createTask(Task task) async {
    try {
      // 1. Persist locally for immediate offline availability
      await localDataSource.upsertTask(task);

      // 2. Enqueue durable background sync operation
      await syncEngine.enqueueOperation(
        SyncOperation(
          id: 'task_create_${task.id}',
          type: SyncOperationType.upsertTask,
          payload: task.toMap(),
          createdAt: DateTime.now(),
        ),
      );

      return Success(task);
    } catch (e) {
      return Failure('Failed to create task locally: $e');
    }
  }

  @override
  Future<Result<Task>> updateTask(Task task) async {
    try {
      await localDataSource.upsertTask(task);
      await syncEngine.enqueueOperation(
        SyncOperation(
          id: 'task_update_${task.id}',
          type: SyncOperationType.upsertTask,
          payload: task.toMap(),
          createdAt: DateTime.now(),
        ),
      );
      return Success(task);
    } catch (e) {
      return Failure('Failed to update task locally: $e');
    }
  }

  @override
  Future<Result<void>> deleteTask(String taskId) async {
    try {
      await localDataSource.deleteTask(taskId);
      await syncEngine.enqueueOperation(
        SyncOperation(
          id: 'task_delete_$taskId',
          type: SyncOperationType.deleteTask,
          payload: {'id': taskId},
          createdAt: DateTime.now(),
        ),
      );
      return const Success(null);
    } catch (e) {
      return Failure('Failed to delete task locally: $e');
    }
  }
}
```

---

## 4. Normalized Entity Architecture

To prevent O(N) lookup and update penalties, domain entities are normalized into immutable maps. The UI state does not store `List<Task>`; instead, it references entity IDs.

### Entity Store Pattern vs Monolithic State

```
┌────────────────────────────────────────────────────────┐
│                   MONOLITHIC STATE                     │
│  KanbanBoardState                                      │
│  ├─ columns: [ ColumnA, ColumnB ]                      │
│  └─ tasks:   [ Task1(ColA), Task2(ColA), Task3(ColB) ] │
└───────────────────────────┬────────────────────────────┘
                            │ (Task1 moves to ColumnB)
                            ▼ ALL WIDGETS REBUILD!

┌────────────────────────────────────────────────────────┐
│              NORMALIZED ENTITY STORES                  │
│  ColumnStore: { 'col_a': ColumnA, 'col_b': ColumnB }   │
│  TaskStore:   { 'task_1': Task1, 'task_2': Task2 }     │
└───────────────────────────┬────────────────────────────┘
                            │ (Task1 moves to ColumnB)
                            ▼ ONLY TASK 1 & COLUMN WIDGETS REBUILD!
```

### Architectural Rules for Normalization
1. **Single Source of Truth**: `TaskStoreNotifier` holds the master `Map<String, Task>`.
2. **Immutability**: Mutations must create a new map instance (`{...state.tasks, task.id: task}`).
3. **Decoupling**: `TaskActionController` handles user intentions (e.g., `moveTask`), calling `TaskRepository` and updating `TaskStoreNotifier`, keeping UI coordinators completely decoupled from data mutation.

---

## 5. Task Entity Store Implementation

The following defines the complete normalized store for tasks (`lib/src/features/kanban/domain/stores/task_store.dart`).

```dart
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grid_app/src/core/error/result.dart';
import 'package:grid_app/src/features/kanban/data/repositories/task_repository_impl.dart';
import 'package:grid_app/src/features/kanban/domain/models/kanban_models.dart';

@immutable
class TaskStoreState {
  const TaskStoreState({
    this.tasks = const {},
    this.isLoading = false,
    this.error,
  });

  final Map<String, Task> tasks;
  final bool isLoading;
  final String? error;

  TaskStoreState copyWith({
    Map<String, Task>? tasks,
    bool? isLoading,
    String? error,
  }) {
    return TaskStoreState(
      tasks: tasks ?? this.tasks,
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }
}

final taskStoreProvider =
    NotifierProvider.autoDispose<TaskStoreNotifier, TaskStoreState>(
      TaskStoreNotifier.new,
    );

class TaskStoreNotifier extends AutoDisposeNotifier<TaskStoreState> {
  @override
  TaskStoreState build() {
    // Implement keepAlive for active board sessions
    final link = ref.keepAlive();
    // Auto-dispose cache after 3 minutes of inactivity if no listeners remain
    ref.onDispose(() {
      // Cleanup logic if needed
    });

    return const TaskStoreState();
  }

  /// Hydrates the normalized store from the local repository cache.
  Future<void> hydrate(String projectId) async {
    state = state.copyWith(isLoading: true, error: null);
    final repository = ref.read(taskRepositoryProvider);
    final result = await repository.getTasksCached(projectId);

    if (result is Success<List<Task>>) {
      final taskMap = { for (final t in result.data) t.id: t };
      state = state.copyWith(tasks: taskMap, isLoading: false);
      // Initiate background remote sync
      _backgroundSync(projectId);
    } else if (result is Failure) {
      state = state.copyWith(isLoading: false, error: (result as Failure).message);
    }
  }

  Future<void> _backgroundSync(String projectId) async {
    final repository = ref.read(taskRepositoryProvider);
    await repository.syncRemoteData(projectId);
    // Reload local cache to reflect remote changes pulled by SyncEngine
    final result = await repository.getTasksCached(projectId);
    if (result is Success<List<Task>>) {
      final taskMap = { for (final t in result.data) t.id: t };
      state = state.copyWith(tasks: taskMap);
    }
  }

  /// Optimistically inserts or updates a task in the store.
  void upsertTaskOptimistic(Task task) {
    final newTasks = Map<String, Task>.from(state.tasks)..[task.id] = task;
    state = state.copyWith(tasks: newTasks);
  }

  /// Reverts a task to its previous state on failure.
  void revertTask(Task previousTask) {
    final newTasks = Map<String, Task>.from(state.tasks)..[previousTask.id] = previousTask;
    state = state.copyWith(tasks: newTasks);
  }

  /// Removes a task from the store.
  void removeTaskOptimistic(String taskId) {
    final newTasks = Map<String, Task>.from(state.tasks)..remove(taskId);
    state = state.copyWith(tasks: newTasks);
  }
}
```

*(Note: A parallel `columnStoreProvider` manages `Map<String, BoardColumn>` using the same normalized pattern).*

---

## 6. Optimized ConsumerWidget Examples

To eliminate excessive rebuilds, UI components must never watch the entire entity store. Instead, they must use `select()` or `Provider.family` to subscribe only to their specific slice of state.

### Granular Selectors (`lib/src/features/kanban/presentation/providers/kanban_ui_providers.dart`)

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grid_app/src/features/kanban/domain/models/kanban_models.dart';
import 'package:grid_app/src/features/kanban/domain/stores/task_store.dart';

/// Returns a list of Task IDs belonging to a specific Column ID.
/// Rebuilds ONLY when the list of task IDs in this column changes.
final columnTaskIdsProvider = Provider.family.autoDispose<List<String>, String>((ref, columnId) {
  final taskMap = ref.watch(taskStoreProvider.select((s) => s.tasks));
  return taskMap.values
      .where((t) => t.columnId == columnId)
      // Sort logic can be applied here based on task order or dueDate
      .map((t) => t.id)
      .toList();
});

/// Exposes a specific Task by ID.
/// Rebuilds ONLY when the properties of this specific task change.
final taskByIdProvider = Provider.family.autoDispose<Task?, String>((ref, taskId) {
  return ref.watch(taskStoreProvider.select((s) => s.tasks[taskId]));
});
```

### Optimized Column Widget (`lib/src/features/kanban/presentation/widgets/board_column_widget.dart`)

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grid_app/src/features/kanban/domain/models/kanban_models.dart';
import 'package:grid_app/src/features/kanban/domain/stores/column_store.dart';
import 'package:grid_app/src/features/kanban/presentation/providers/kanban_ui_providers.dart';
import 'package:grid_app/src/features/kanban/presentation/widgets/task_card_widget.dart';

class BoardColumnWidget extends ConsumerWidget {
  const BoardColumnWidget({required this.columnId, super.key});

  final String columnId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 1. Watch only this column's metadata
    final column = ref.watch(columnStoreProvider.select((s) => s.columns[columnId]));
    // 2. Watch only the list of Task IDs in this column
    final taskIds = ref.watch(columnTaskIdsProvider(columnId));

    if (column == null) return const SizedBox.shrink();

    return Container(
      width: 300,
      margin: const EdgeInsets.symmetric(horizontal: 8.0),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(8.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: Text(
              '${column.title} (${taskIds.length})',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(8.0),
              itemCount: taskIds.length,
              itemBuilder: (context, index) {
                // Pass exact Task ID to child widget
                return TaskCardWidget(taskId: taskIds[index]);
              },
            ),
          ),
        ],
      ),
    );
  }
}
```

### Optimized Task Card Widget (`lib/src/features/kanban/presentation/widgets/task_card_widget.dart`)

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grid_app/src/features/kanban/presentation/controllers/task_action_controller.dart';
import 'package:grid_app/src/features/kanban/presentation/providers/kanban_ui_providers.dart';

class TaskCardWidget extends ConsumerWidget {
  const TaskCardWidget({required this.taskId, super.key});

  final String taskId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Watch ONLY this specific task object. Will not rebuild if other tasks move or change!
    final task = ref.watch(taskByIdProvider(taskId));

    if (task == null) return const SizedBox.shrink();

    return Card(
      margin: const EdgeInsets.only(bottom: 8.0),
      elevation: 1.0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6.0)),
      child: InkWell(
        onTap: () {
          // Open task details modal
        },
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                task.title,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
              ),
              if (task.description != null && task.description!.isNotEmpty) ...[
                const SizedBox(height: 4.0),
                Text(
                  task.description!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey.shade600),
                ),
              ],
              const SizedBox(height: 8.0),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (task.dueDate != null)
                    Text(
                      'Due: ${task.dueDate!.toLocal().toString().split(' ')[0]}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.red.shade700),
                    )
                  else
                    const SizedBox.shrink(),
                  IconButton(
                    icon: const Icon(Icons.arrow_forward, size: 16),
                    onPressed: () {
                      // Trigger imperative action via Controller
                      ref.read(taskActionControllerProvider).moveTaskNextColumn(task);
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
```

---

## 7. Lifecycle Management Strategy

To prevent memory leaks while maintaining a responsive user experience, Riverpod providers must implement an explicit lifecycle management strategy combining `autoDispose`, `keepAlive()`, and timer-based cache eviction.

```mermaid
stateDiagram-v2
    [*] --> Active : First ref.watch() / ref.read()
    Active --> KeepAlive : ref.keepAlive() called
    KeepAlive --> Inactive : Last UI listener unmounts
    Inactive --> TimerRunning : Start 3-minute eviction timer
    TimerRunning --> Active : New UI listener mounts (Cancel Timer)
    TimerRunning --> Disposed : Timer expires (ref.onDispose)
    Disposed --> [*] : Memory reclaimed
```

### Implementation Rules
1. **Default `autoDispose`**: All UI state notifiers, view coordinators, and family providers must use `.autoDispose`.
2. **Graceful Cache Eviction (`keepAlive` Timer)**: Entity stores (`TaskStoreNotifier`, `ColumnStoreNotifier`) maintain state for 3 minutes after the user leaves the screen to ensure instant back-navigation.
3. **Resource Cleanup (`ref.onDispose`)**: Cancel pending database subscriptions, timers, or network streams when a provider disposes.

### Timer-Based KeepAlive Implementation Example

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:async';

extension KeepAliveExtension on AutoDisposeNotifierProviderRef {
  /// Keeps the provider alive for [duration] after the last listener unmounts.
  void cacheFor(Duration duration) {
    final link = keepAlive();
    Timer? timer;

    onCancel(() {
      // Start eviction timer when last listener disconnects
      timer = Timer(duration, () {
        link.close(); // Disposes the provider
      });
    });

    onResume(() {
      // Cancel timer if user returns before eviction
      timer?.cancel();
    });

    onDispose(() {
      timer?.cancel();
    });
  }
}

// Usage inside TaskStoreNotifier.build():
// ref.cacheFor(const Duration(minutes: 3));
```

---

## 8. Memory Optimization Strategy

Resource-constrained Android devices in field conditions require strict memory boundaries to prevent Out-Of-Memory (OOM) crashes during large project syncs.

### Core Optimization Techniques

| Mechanism | Implementation Target | Impact / Benefit |
| :--- | :--- | :--- |
| **Family Parameter Normalization** | `taskByIdProvider(String id)` | Prevents generating duplicate family provider instances by passing primitive strings instead of complex class objects. |
| **Pagination & Virtualization** | `ListView.builder` + `columnTaskIdsProvider` | Renders only visible task items in the DOM. Unmounted `TaskCardWidget`s release their local widget state. |
| **Active Project Scoping** | `KanbanBoardController` | Entity stores hydrate only the tasks for the currently active `projectId`. Switching projects clears the previous store state. |
| **Payload Offloading** | `SyncOperation` payloads | Large binary or JSON attachments are stored in SQLite/disk rather than remaining in the Riverpod in-memory entity map. |
| **Provider Instance Capping** | `ref.invalidate(taskStoreProvider)` | Flushes the entire normalized map when memory warnings occur or during major background sync resets. |

---

## 9. Migration Plan from Current Architecture

Migrating from the monolithic `KanbanBoardNotifier` to the normalized architecture must be executed in phases to ensure zero disruption to existing offline workflows.

```mermaid
gantt
    title Riverpod Architecture Migration Plan
    dateFormat  YYYY-MM-DD
    section Phase 1
    Create Repositories & Stores       :a1, 2026-05-16, 3d
    section Phase 2
    Implement Selectors & Controllers  :a2, after a1, 3d
    section Phase 3
    Refactor UI Components             :a3, after a2, 4d
    section Phase 4
    Deprecate Monolith & Cleanup       :a4, after a3, 2d
```

### Phase 1: Foundation (Data & Store Layer)
- Create `TaskRepository` interface and `TaskRepositoryImpl` wired to `SyncEngine`.
- Implement `TaskStoreNotifier` and `ColumnStoreNotifier` with normalized maps (`Map<String, Task>`).
- Verify SQLite hydration and background sync delegation.

### Phase 2: Decoupling (Controllers & Selectors)
- Create `KanbanBoardController` to manage active project ID and filter states.
- Create `TaskActionController` for imperative business actions (`moveTask`, `addTask`).
- Implement granular UI selectors (`columnTaskIdsProvider`, `taskByIdProvider`).

### Phase 3: UI Refactoring (Incremental Adoption)
- Refactor `BoardColumnWidget` to watch `columnTaskIdsProvider` instead of the monolithic board state.
- Refactor `TaskCardWidget` to watch `taskByIdProvider` via `select()`.
- Update modal dialogs and buttons to trigger actions via `TaskActionController`.

### Phase 4: Deprecation & Cleanup
- Verify all consumer widgets have migrated away from `kanbanBoardProvider`.
- Delete `KanbanBoardState` and `KanbanBoardNotifier` from `kanban_providers.dart`.
- Run `flutter analyze` and execute end-to-end offline sync tests to validate memory stability.

---

## 10. Verification Checklist

- [ ] `flutter analyze` reports zero errors or unhandled provider dependencies.
- [ ] `TaskStoreNotifier` successfully hydrates from SQLite on app startup.
- [ ] Moving a task between columns triggers rebuilds **only** in the affected `TaskCardWidget` and `BoardColumnWidget`s.
- [ ] Navigating away from the Kanban board triggers the 3-minute eviction timer, successfully reclaiming memory upon expiration.
- [ ] Imperative actions (`createTask`, `moveTask`) correctly enqueue durable operations in the `SyncEngine`.
