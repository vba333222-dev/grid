import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grid_app/src/core/theme/app_theme.dart';
import 'package:grid_app/src/features/kanban/domain/models/kanban_models.dart';
import 'package:grid_app/src/features/kanban/presentation/providers/kanban_providers.dart';
import 'task_card_widget.dart';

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
    final theme = Theme.of(context);

    return Container(
      width: 300,
      margin: const EdgeInsets.only(right: 16),
      decoration: BoxDecoration(
        color: theme.brightness == Brightness.light
            ? AppTheme.lightTertiary
            : AppTheme.darkSurfaceVariant,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  column.title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${tasks.length}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: DragTarget<Task>(
              onWillAcceptWithDetails: (details) {
                return details.data.columnId != column.id;
              },
              onAcceptWithDetails: (details) {
                HapticFeedback.mediumImpact();
                final task = details.data;
                ref
                    .read(kanbanBoardProvider.notifier)
                    .moveTask(task.id, column.id);
              },
              builder: (context, candidateData, rejectedData) {
                final isHovered = candidateData.isNotEmpty;
                return Container(
                  color: isHovered
                      ? theme.colorScheme.primary.withAlpha(30)
                      : Colors.transparent,
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 16),
                  child: tasks.isEmpty
                      ? _buildEmptyState(theme)
                      : ListView.builder(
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

  Widget _buildEmptyState(ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.inbox_outlined,
              size: 40,
              color: theme.colorScheme.onSurfaceVariant.withAlpha(100),
            ),
            const SizedBox(height: 8),
            Text(
              'No tasks',
              style: TextStyle(
                fontSize: 12,
                color: theme.colorScheme.onSurfaceVariant.withAlpha(150),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Drop tasks here',
              style: TextStyle(
                fontSize: 10,
                color: theme.colorScheme.onSurfaceVariant.withAlpha(100),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
