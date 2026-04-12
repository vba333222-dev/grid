import 'package:flutter/foundation.dart';

/// Represents a Project in the system.
@immutable
class Project {
  const Project({
    required this.id,
    required this.title,
  });

  final String id;
  final String title;

  Project copyWith({
    String? id,
    String? title,
  }) {
    return Project(
      id: id ?? this.id,
      title: title ?? this.title,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
    };
  }

  factory Project.fromMap(Map<String, dynamic> map) {
    return Project(
      id: map['id'] as String,
      title: map['title'] as String,
    );
  }
}

/// Represents a column in the Kanban board.
@immutable
class BoardColumn {
  const BoardColumn({
    required this.id,
    required this.title,
    required this.order,
    required this.projectId,
  });

  final String id;
  final String title;
  final int order;
  final String projectId;

  BoardColumn copyWith({
    String? id,
    String? title,
    int? order,
    String? projectId,
  }) {
    return BoardColumn(
      id: id ?? this.id,
      title: title ?? this.title,
      order: order ?? this.order,
      projectId: projectId ?? this.projectId,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'sort_order': order,
      'project_id': projectId,
    };
  }

  factory BoardColumn.fromMap(Map<String, dynamic> map) {
    return BoardColumn(
      id: map['id'] as String,
      title: map['title'] as String,
      order: map['sort_order'] as int? ?? map['order'] as int? ?? 0,
      projectId: map['project_id'] as String? ?? map['projectId'] as String? ?? '',
    );
  }
}

/// Represents a task in a Kanban column.
@immutable
class Task {
  const Task({
    required this.id,
    required this.title,
    this.description,
    required this.columnId,
    this.assignee,
    this.attachmentCount = 0,
    this.startDate,
    this.dueDate,
  });

  final String id;
  final String title;
  final String? description;
  final String columnId;
  final String? assignee;
  final int attachmentCount;
  final DateTime? startDate;
  final DateTime? dueDate;

  Task copyWith({
    String? id,
    String? title,
    String? description,
    String? columnId,
    String? assignee,
    int? attachmentCount,
    DateTime? startDate,
    DateTime? dueDate,
  }) {
    return Task(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      columnId: columnId ?? this.columnId,
      assignee: assignee ?? this.assignee,
      attachmentCount: attachmentCount ?? this.attachmentCount,
      startDate: startDate ?? this.startDate,
      dueDate: dueDate ?? this.dueDate,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'column_id': columnId,
      'assignee': assignee,
      'attachment_count': attachmentCount,
      if (startDate != null) 'start_date': startDate!.toIso8601String(),
      if (dueDate != null) 'due_date': dueDate!.toIso8601String(),
    };
  }

  factory Task.fromMap(Map<String, dynamic> map) {
    return Task(
      id: map['id'] as String,
      title: map['title'] as String,
      description: map['description'] as String?,
      columnId: map['column_id'] as String? ?? map['columnId'] as String? ?? '',
      assignee: map['assignee'] as String?,
      attachmentCount: map['attachment_count'] as int? ?? map['attachmentCount'] as int? ?? 0,
      startDate: map['start_date'] != null ? DateTime.tryParse(map['start_date'] as String) : null,
      dueDate: map['due_date'] != null ? DateTime.tryParse(map['due_date'] as String) : null,
    );
  }

  @override
  bool operator ==(covariant Task other) {
    if (identical(this, other)) return true;
  
    return 
      other.id == id &&
      other.title == title &&
      other.description == description &&
      other.columnId == columnId &&
      other.assignee == assignee &&
      other.attachmentCount == attachmentCount &&
      other.startDate == startDate &&
      other.dueDate == dueDate;
  }

  @override
  int get hashCode {
    return id.hashCode ^
      title.hashCode ^
      description.hashCode ^
      columnId.hashCode ^
      assignee.hashCode ^
      attachmentCount.hashCode ^
      startDate.hashCode ^
      dueDate.hashCode;
  }
}

/// Represents a comment on a Kanban task.
@immutable
class TaskComment {
  const TaskComment({
    required this.id,
    required this.taskId,
    required this.userId,
    required this.content,
    required this.createdAt,
    required this.userName,
    required this.userAvatar,
  });

  final String id;
  final String taskId;
  final String userId;
  final String content;
  final DateTime createdAt;
  final String userName;
  final String userAvatar;

  TaskComment copyWith({
    String? id,
    String? taskId,
    String? userId,
    String? content,
    DateTime? createdAt,
    String? userName,
    String? userAvatar,
  }) {
    return TaskComment(
      id: id ?? this.id,
      taskId: taskId ?? this.taskId,
      userId: userId ?? this.userId,
      content: content ?? this.content,
      createdAt: createdAt ?? this.createdAt,
      userName: userName ?? this.userName,
      userAvatar: userAvatar ?? this.userAvatar,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'task_id': taskId,
      'user_id': userId,
      'content': content,
      'created_at': createdAt.toIso8601String(),
      'user_name': userName,
      'user_avatar': userAvatar,
    };
  }

  factory TaskComment.fromMap(Map<String, dynamic> map) {
    return TaskComment(
      id: map['id'] as String,
      taskId: map['task_id'] as String,
      userId: map['user_id'] as String? ?? '00000000-0000-0000-0000-000000000000',
      content: map['content'] as String,
      createdAt: DateTime.parse(map['created_at'] as String),
      userName: map['user_name'] as String,
      userAvatar: map['user_avatar'] as String,
    );
  }

  @override
  bool operator ==(covariant TaskComment other) {
    if (identical(this, other)) return true;
  
    return 
      other.id == id &&
      other.taskId == taskId &&
      other.userId == userId &&
      other.content == content &&
      other.createdAt == createdAt &&
      other.userName == userName &&
      other.userAvatar == userAvatar;
  }

  @override
  int get hashCode {
    return id.hashCode ^
      taskId.hashCode ^
      userId.hashCode ^
      content.hashCode ^
      createdAt.hashCode ^
      userName.hashCode ^
      userAvatar.hashCode;
  }
}
