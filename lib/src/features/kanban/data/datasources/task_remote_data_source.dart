import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:grid_app/src/core/error/failures.dart';
import 'package:grid_app/src/core/error/result.dart';
import 'package:grid_app/src/features/kanban/domain/models/kanban_models.dart';

/// Interacts with Supabase to sync Kanban data.
class TaskRemoteDataSource {
  TaskRemoteDataSource({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  /// Fetch columns for a project.
  Future<Result<List<BoardColumn>>> fetchColumns(String projectId) async {
    try {
      final response = await _client
          .from('board_columns')
          .select()
          .eq('project_id', projectId)
          .order('sort_order', ascending: true);

      final columns = response.map<BoardColumn>((e) => BoardColumn.fromMap(e)).toList();
      return Success(columns);
    } on PostgrestException catch (e) {
      return Failure(ServerFailure(message: e.message));
    } catch (e, st) {
      return Failure(UnexpectedFailure(message: e.toString(), stackTrace: st));
    }
  }

  /// Fetch tasks for a project.
  /// Assuming board_columns references projects, we could join or just fetch all tasks.
  /// For simplicity, if we pass a list of column IDs or just fetch from `tasks` table.
  Future<Result<List<Task>>> fetchTasksForColumns(List<String> columnIds) async {
    if (columnIds.isEmpty) return const Success([]);
    try {
      final response = await _client
          .from('tasks')
          .select()
          .inFilter('column_id', columnIds);

      final tasks = response.map<Task>((e) => Task.fromMap(e)).toList();
      return Success(tasks);
    } on PostgrestException catch (e) {
      return Failure(ServerFailure(message: e.message));
    } catch (e, st) {
      return Failure(UnexpectedFailure(message: e.toString(), stackTrace: st));
    }
  }

  /// Upsert a single task (e.g. moving Drag & Drop)
  Future<Result<void>> upsertTask(Task task) async {
    try {
      await _client.from('tasks').upsert(task.toMap());
      return const Success(null);
    } on PostgrestException catch (e) {
      return Failure(ServerFailure(message: e.message));
    } catch (e, st) {
      return Failure(UnexpectedFailure(message: e.toString(), stackTrace: st));
    }
  }
}
