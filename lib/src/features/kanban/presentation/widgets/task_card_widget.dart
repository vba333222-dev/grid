import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:grid_app/src/features/kanban/domain/models/kanban_models.dart';
import 'package:grid_app/src/core/constants/app_icons.dart';
import 'package:grid_app/src/shared/widgets/grid_icon.dart';

/// Represents a single task in the Kanban board.
class TaskCardWidget extends StatelessWidget {
  const TaskCardWidget({
    super.key,
    required this.task,
  });

  final Task task;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    final cardContent = Container(
      width: 280, // Fixed width for Kanban cards
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: theme.shadowColor,
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
        border: Border.all(color: theme.colorScheme.outlineVariant, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            task.title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurface,
            ),
          ),
          if (task.description != null && task.description!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              task.description!,
              style: TextStyle(
                fontSize: 12,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Field Report Button
              OutlinedButton.icon(
                onPressed: () {
                  HapticFeedback.lightImpact();
                  // Route to camera, passing taskId as query param or state
                  // Since camera route was registered without params initially, 
                  // we might pass it via extra object.
                  context.push('/camera', extra: task.id);
                },
                icon: const GridIcon(iconPath: AppIcons.camera, size: 14),
                label: const Text('Add Field Report', style: TextStyle(fontSize: 11)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.colorScheme.primary,
                  side: BorderSide(color: theme.colorScheme.primary.withAlpha(128)),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                  minimumSize: const Size(0, 32),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
              // Attachment count / Assignee badge
              if (task.attachmentCount > 0)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GridIcon(iconPath: AppIcons.folder, size: 14, color: theme.colorScheme.onSurfaceVariant),
                    const SizedBox(width: 4),
                    Text(
                      '${task.attachmentCount}',
                      style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );

    return Draggable<Task>(
      data: task,
      onDragStarted: () => HapticFeedback.lightImpact(),
      feedback: Transform.rotate(
        angle: 0.05,
        child: Opacity(
          opacity: 0.8,
          child: Material(
            color: Colors.transparent,
            child: cardContent,
          ),
        ),
      ),
      childWhenDragging: Opacity(
        opacity: 0.3,
        child: cardContent,
      ),
      child: cardContent,
    );
  }
}
