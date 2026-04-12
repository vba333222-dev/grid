import 'package:grid_app/src/core/local_db/database_helper.dart';
import 'package:grid_app/src/features/kanban/domain/models/kanban_models.dart';
import 'package:sqflite/sqflite.dart';

/// Handles offline-first reading and writing of tasks to SQLite.
class TaskLocalDataSource {
  TaskLocalDataSource({DatabaseHelper? dbHelper})
      : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  final DatabaseHelper _dbHelper;

  /// Fetch a project by id.
  Future<Project?> getProject(String projectId) async {
    final db = await _dbHelper.database;
    final results = await db.query(
      'projects',
      where: 'id = ?',
      whereArgs: [projectId],
    );
    if (results.isEmpty) return null;
    return Project.fromMap(results.first);
  }

  /// Insert or replace a project.
  Future<void> upsertProject(Project project) async {
    final db = await _dbHelper.database;
    await db.insert(
      'projects',
      project.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Fetch all columns for a project, sorted by `sort_order`.
  Future<List<BoardColumn>> getColumns(String projectId) async {
    final db = await _dbHelper.database;
    final results = await db.query(
      'board_columns',
      where: 'project_id = ?',
      whereArgs: [projectId],
      orderBy: 'sort_order ASC',
    );
    return results.map((e) => BoardColumn.fromMap(e)).toList();
  }

  /// Insert or replace columns.
  Future<void> upsertColumns(List<BoardColumn> columns) async {
    final db = await _dbHelper.database;
    final batch = db.batch();
    for (final col in columns) {
      batch.insert(
        'board_columns',
        col.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  /// Fetch all tasks globally or optionally filter by `columnId`.
  Future<List<Task>> getTasks({String? columnId}) async {
    final db = await _dbHelper.database;
    final results = await db.query(
      'tasks',
      where: columnId != null ? 'column_id = ?' : null,
      whereArgs: columnId != null ? [columnId] : null,
    );
    return results.map((e) => Task.fromMap(e)).toList();
  }

  /// Insert or update a single task (used for optimistic updates).
  Future<void> upsertTask(Task task) async {
    final db = await _dbHelper.database;
    await db.insert(
      'tasks',
      task.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Insert or replace multiple tasks.
  Future<void> upsertTasks(List<Task> tasks) async {
    final db = await _dbHelper.database;
    final batch = db.batch();
    for (final task in tasks) {
      batch.insert(
        'tasks',
        task.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }
}
