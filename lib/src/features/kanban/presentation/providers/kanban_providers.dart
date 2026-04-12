import 'package:flutter_riverpod/flutter_riverpod.dart';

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

final kanbanBoardProvider = NotifierProvider<KanbanBoardNotifier, KanbanBoardState>(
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
    
    // Attempt to load from SQLite.
    var p = await localDb.getProject(_defaultProjectId);

    if (p == null) {
      // Seed dummy data if exactly nothing exists for 'proj_default'.
      await _seedDummyData(localDb);
    }

    final columns = await localDb.getColumns(_defaultProjectId);
    final tasks = await localDb.getTasks();

    state = state.copyWith(
      isLoading: false,
      columns: columns,
      tasks: tasks,
    );

    // TODO: In a production setting, this is where we'd fetch from remote and sync down.
    // _syncFromRemote(columns.map((e) => e.id).toList());
  }

  Future<void> _seedDummyData(TaskLocalDataSource localDb) async {
    await localDb.upsertProject(const Project(id: _defaultProjectId, title: 'Grid Core Project'));

    final cols = [
      const BoardColumn(id: 'col_1', title: 'To Do', order: 0, projectId: _defaultProjectId),
      const BoardColumn(id: 'col_2', title: 'In Progress', order: 1, projectId: _defaultProjectId),
      const BoardColumn(id: 'col_3', title: 'Review', order: 2, projectId: _defaultProjectId),
      const BoardColumn(id: 'col_4', title: 'Done', order: 3, projectId: _defaultProjectId),
    ];
    await localDb.upsertColumns(cols);

    final tasks = [
      const Task(id: 'task_1', title: 'Setup Site Foundation', columnId: 'col_1', description: 'Clear the land and setup boundary walls.'),
      const Task(id: 'task_2', title: 'Inspect Safety Gear', columnId: 'col_2', assignee: 'John Doe', attachmentCount: 2),
      const Task(id: 'task_3', title: 'Structural Audit', columnId: 'col_4', assignee: 'Jane Smith', attachmentCount: 1),
    ];
    await localDb.upsertTasks(tasks);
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
      _rollbackTask(previousTask, 'Sync failed: \${(result as Failure).message}. Reverted.');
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
}
