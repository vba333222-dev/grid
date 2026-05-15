import 'package:flutter/material.dart';
import 'package:grid_app/src/features/kanban/domain/models/kanban_models.dart';
import 'package:grid_app/src/features/kanban/presentation/widgets/timeline_header_widget.dart';
import 'package:grid_app/src/features/kanban/presentation/widgets/gantt_row_widget.dart';
import 'package:cached_network_image/cached_network_image.dart';

class TimelineViewScreen extends StatelessWidget {
  const TimelineViewScreen({
    super.key,
    required this.tasks,
  });

  final List<Task> tasks;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    // Configure Scope
    final int daysCount = 30;
    // Assume base date is 3 days ago for visual context scope
    final DateTime baseDate = DateTime.now().subtract(const Duration(days: 3));

    if (tasks.isEmpty) {
      return Center(
        child: Text('No tasks available for timeline mapping.', style: theme.textTheme.bodyLarge),
      );
    }

    return Container(
      color: theme.scaffoldBackgroundColor,
      child: SingleChildScrollView(
        scrollDirection: Axis.vertical,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Left Column (Fixed Width Task List)
            Container(
              width: 140,
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor,
                border: Border(
                  right: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
                boxShadow: [
                  BoxShadow(color: theme.colorScheme.shadow.withAlpha(10), blurRadius: 4, offset: const Offset(2, 0)),
                ],
              ),
              child: Column(
                children: [
                  // Spacer corresponding to Header
                  Container(
                    height: 50,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: theme.colorScheme.outlineVariant)),
                    ),
                    child: Text('Tasks', style: TextStyle(fontWeight: FontWeight.w600, color: theme.colorScheme.primary)),
                  ),
                  // Left Side Identifiers
                  ...tasks.map((task) {
                    return Container(
                      height: 48,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        border: Border(bottom: BorderSide(color: theme.colorScheme.outlineVariant.withAlpha(100))),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 10,
                            backgroundColor: theme.colorScheme.outlineVariant,
                            backgroundImage: task.assignee != null ? const CachedNetworkImageProvider('https://i.pravatar.cc/100') : null,
                            child: task.assignee == null ? Icon(Icons.person, size: 12, color: theme.colorScheme.onSurfaceVariant) : null,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              task.title,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
            
            // Right Timeline Grid Matrix
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const ClampingScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TimelineHeaderWidget(baseDate: baseDate, daysCount: daysCount),
                    ...tasks.map((task) => GanttRowWidget(
                      task: task,
                      baseDate: baseDate,
                      daysCount: daysCount,
                    )),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
