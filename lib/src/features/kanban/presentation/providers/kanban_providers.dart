import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:grid_app/src/core/error/result.dart';
import 'package:grid_app/src/features/kanban/data/datasources/task_local_data_source.dart';
import 'package:grid_app/src/features/kanban/data/datasources/task_remote_data_source.dart';
import 'package:grid_app/src/features/kanban/domain/models/kanban_models.dart';

// ─── Service Providers ────────────────────────────────────────

final taskLocalDataSourceProvider = Provider<TaskLocalDataSource>((ref) {
  return TaskLocalDataSource();
});

final taskRemoteDataSourceProvider = Provider<TaskRemoteDataSource>((ref) {
  return TaskRemoteDataSource();
});

// ─── Kanban Board State ───────────────────────────────────────

class KanbanBoardState {
  const KanbanBoardState({
    this.isLoading = true,
    this.columns = const [],
    this.tasks = const [],
    this.error,
  });

  final bool isLoading;
  final List<BoardColumn> columns;
  final List<Task> tasks;
  final String? error;

  KanbanBoardState copyWith({
    bool? isLoading,
    List<BoardColumn>? columns,
    List<Task>? tasks,
    String? error,
  }) {
    return KanbanBoardState(
      isLoading: isLoading ?? this.isLoading,
      columns: columns ?? this.columns,
      tasks: tasks ?? this.tasks,
      error: error,
    );
  }
}

// ─── Kanban Board Notifier ────────────────────────────────────

final kanbanBoardProvider =
    NotifierProvider<KanbanBoardNotifier, KanbanBoardState>(
      KanbanBoardNotifier.new,
    );

class KanbanBoardNotifier extends Notifier<KanbanBoardState> {
  static const String _defaultProjectId = 'proj_default';

  @override
  KanbanBoardState build() {
    _initBoard();
    return const KanbanBoardState();
  }

  Future<void> _initBoard() async {
    final localDb = ref.read(taskLocalDataSourceProvider);
    final remoteDb = ref.read(taskRemoteDataSourceProvider);

    // 1. Initial quick load from local SQLite
    var columns = await localDb.getColumns(_defaultProjectId);
    var tasks = await localDb.getTasks();

    state = state.copyWith(
      isLoading: true, // we wait for remote sync
      columns: columns,
      tasks: tasks,
    );

    // 2. Fetch from Remote DB (Supabase) and sync
    try {
      final remoteColumnsResult = await remoteDb.fetchColumns(
        _defaultProjectId,
      );
      if (remoteColumnsResult is Success<List<BoardColumn>>) {
        final remoteCols = remoteColumnsResult.data;
        if (remoteCols.isNotEmpty) {
          await localDb.upsertColumns(remoteCols);
          columns = remoteCols;
        }
      }

      final colIds = columns.map((e) => e.id).toList();
      if (colIds.isNotEmpty) {
        final remoteTasksResult = await remoteDb.fetchTasksForColumns(colIds);
        if (remoteTasksResult is Success<List<Task>>) {
          final remoteTasks = remoteTasksResult.data;
          if (remoteTasks.isNotEmpty) {
            await localDb.upsertTasks(remoteTasks);
            tasks = remoteTasks;
          }
        }
      }

      state = state.copyWith(isLoading: false, columns: columns, tasks: tasks);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: 'Offline mode: Unable to sync with remote Supabase servers.',
      );
    }
  }

  /// Optimistically update task column inside state, update SQLite, and dispatch sync.
  Future<void> moveTask(String taskId, String newColumnId) async {
    final taskIndex = state.tasks.indexWhere((t) => t.id == taskId);
    if (taskIndex < 0) return;

    final oldTask = state.tasks[taskIndex];
    if (oldTask.columnId == newColumnId) return; // No change

    // 1. Optimistic UI update
    final newTask = oldTask.copyWith(columnId: newColumnId);
    final newTasks = List<Task>.from(state.tasks);
    newTasks[taskIndex] = newTask;

    state = state.copyWith(tasks: newTasks);

    // 2. Local Database sync
    try {
      final localDb = ref.read(taskLocalDataSourceProvider);
      await localDb.upsertTask(newTask);

      // 3. Remote Data sync (Fire and forget, or handle failure)
      _syncTaskToRemote(newTask, oldTask);
    } catch (e) {
      // DB error
      _rollbackTask(oldTask, 'Failed to save to device DB.');
    }
  }

  Future<void> _syncTaskToRemote(Task currentTask, Task previousTask) async {
    final remoteDb = ref.read(taskRemoteDataSourceProvider);
    final result = await remoteDb.upsertTask(currentTask);

    // On failure, rollback State & Local.
    if (result is Failure) {
      _rollbackTask(
        previousTask,
        'Sync failed: \${(result as Failure).message}. Reverted.',
      );
    }
  }

  void _rollbackTask(Task previousTask, String reason) {
    // Revert state
    final taskIndex = state.tasks.indexWhere((t) => t.id == previousTask.id);
    if (taskIndex >= 0) {
      final newTasks = List<Task>.from(state.tasks);
      newTasks[taskIndex] = previousTask;
      state = state.copyWith(tasks: newTasks, error: reason);
    }

    // Attempt to revert local DB
    ref.read(taskLocalDataSourceProvider).upsertTask(previousTask);
  }

  void clearError() {
    state = state.copyWith(error: null);
  }

  Future<void> addTask({
    required String title,
    String? description,
    required String columnId,
    String? assignee,
    DateTime? dueDate,
  }) async {
    final newTask = Task(
      id: const Uuid().v4(),
      title: title,
      description: description,
      columnId: columnId,
      assignee: assignee,
      dueDate: dueDate,
    );

    final newTasks = [...state.tasks, newTask];
    state = state.copyWith(tasks: newTasks);

    try {
      final localDb = ref.read(taskLocalDataSourceProvider);
      await localDb.upsertTask(newTask);

      final remoteDb = ref.read(taskRemoteDataSourceProvider);
      final result = await remoteDb.upsertTask(newTask);

      if (result is Failure) {
        state = state.copyWith(
          tasks: state.tasks.where((t) => t.id != newTask.id).toList(),
          error:
              'Failed to sync task to remote: ${(result as dynamic).message}',
        );
      }
    } catch (e) {
      state = state.copyWith(
        tasks: state.tasks.where((t) => t.id != newTask.id).toList(),
        error: 'Failed to save task locally.',
      );
    }
  }
}
