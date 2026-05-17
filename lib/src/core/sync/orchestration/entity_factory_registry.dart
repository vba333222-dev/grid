import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grid_app/src/features/kanban/data/datasources/task_local_data_source.dart';
import 'package:grid_app/src/features/kanban/domain/models/kanban_models.dart';
import 'package:grid_app/src/features/kanban/presentation/providers/kanban_providers.dart';

final entityFactoryRegistryProvider = Provider<EntityFactoryRegistry>((ref) {
  final registry = EntityFactoryRegistryImpl();
  final localDataSource = ref.watch(taskLocalDataSourceProvider);

  registry.registerHandler('task', TaskRollbackHandler(localDataSource));
  registry.registerHandler('column', BoardColumnRollbackHandler(localDataSource));
  registry.registerHandler('project', ProjectRollbackHandler(localDataSource));

  ref.onDispose(() {
    registry.dispose();
  });

  return registry;
});

abstract class EntityRollbackHandler<T> {
  T fromJson(Map<String, dynamic> json);
  Future<void> restoreEntity(T entity);
}

abstract class EntityFactoryRegistry {
  void registerHandler(String entityType, EntityRollbackHandler handler);
  EntityRollbackHandler? getHandler(String entityType);
  void dispose();
}

class EntityFactoryRegistryImpl implements EntityFactoryRegistry {
  final Map<String, EntityRollbackHandler> _handlers = {};

  @override
  void registerHandler(String entityType, EntityRollbackHandler handler) {
    if (_handlers.length >= 1000) {
      final firstKey = _handlers.keys.first;
      _handlers.remove(firstKey);
    }
    _handlers[entityType] = handler;
  }

  @override
  EntityRollbackHandler? getHandler(String entityType) {
    return _handlers[entityType];
  }

  @override
  void dispose() {
    _handlers.clear();
  }
}

class TaskRollbackHandler implements EntityRollbackHandler<Task> {
  final TaskLocalDataSource _localDataSource;
  TaskRollbackHandler(this._localDataSource);

  @override
  Task fromJson(Map<String, dynamic> json) {
    return Task.fromMap(json);
  }

  @override
  Future<void> restoreEntity(Task entity) async {
    await _localDataSource.upsertTask(entity);
  }
}

class BoardColumnRollbackHandler implements EntityRollbackHandler<BoardColumn> {
  final TaskLocalDataSource _localDataSource;
  BoardColumnRollbackHandler(this._localDataSource);

  @override
  BoardColumn fromJson(Map<String, dynamic> json) {
    return BoardColumn.fromMap(json);
  }

  @override
  Future<void> restoreEntity(BoardColumn entity) async {
    await _localDataSource.upsertColumns([entity]);
  }
}

class ProjectRollbackHandler implements EntityRollbackHandler<Project> {
  final TaskLocalDataSource _localDataSource;
  ProjectRollbackHandler(this._localDataSource);

  @override
  Project fromJson(Map<String, dynamic> json) {
    return Project.fromMap(json);
  }

  @override
  Future<void> restoreEntity(Project entity) async {
    await _localDataSource.upsertProject(entity);
  }
}
