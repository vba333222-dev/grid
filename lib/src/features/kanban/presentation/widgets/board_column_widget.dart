import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grid_app/src/features/kanban/domain/models/kanban_models.dart';
import 'package:grid_app/src/features/kanban/presentation/providers/kanban_providers.dart';
import 'task_card_widget.dart';

/// Represents a single vertical column in the Kanban board.
class BoardColumnWidget extends ConsumerWidget {
  const BoardColumnWidget({
    super.key,
    required this.column,
    required this.tasks,
  });

  final BoardColumn column;
  final List<Task> tasks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      width: 300,
      margin: const EdgeInsets.only(right: 16),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9), // Slight slate gray for column background
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Column Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  column.title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '\${tasks.length}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.black54,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Drag Target Area
          Expanded(
            child: DragTarget<Task>(
              onWillAcceptWithDetails: (details) {
                // Return true if dragging over a different column
                return details.data.columnId != column.id;
              },
              onAcceptWithDetails: (details) {
                final task = details.data;
                ref.read(kanbanBoardProvider.notifier).moveTask(task.id, column.id);
              },
              builder: (context, candidateData, rejectedData) {
                final isHovered = candidateData.isNotEmpty;
                return Container(
                  color: isHovered ? Colors.white.withAlpha(128) : Colors.transparent,
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 16),
                  child: ListView.builder(
                    padding: const EdgeInsets.only(top: 8),
                    itemCount: tasks.length,
                    itemBuilder: (context, index) {
                      return TaskCardWidget(task: tasks[index]);
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
