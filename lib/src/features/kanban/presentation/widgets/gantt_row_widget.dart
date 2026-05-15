import 'package:flutter/material.dart';
import 'package:grid_app/src/core/theme/app_theme.dart';
import 'package:grid_app/src/features/kanban/domain/models/kanban_models.dart';

class GanttRowWidget extends StatelessWidget {
  const GanttRowWidget({
    super.key,
    required this.task,
    required this.baseDate,
    required this.daysCount,
    this.dayWidth = 60.0,
    this.rowHeight = 48.0,
  });

  final Task task;
  final DateTime baseDate;
  final int daysCount;
  final double dayWidth;
  final double rowHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    // Default logical fallbacks 
    final start = task.startDate ?? DateTime.now();
    final end = task.dueDate ?? start.add(const Duration(days: 1));

    // Calculate position
    int offsetDays = start.difference(baseDate).inDays;
    int durationDays = end.difference(start).inDays + 1;

    // Bounds checking
    if (offsetDays < 0) {
      durationDays += offsetDays; // Decrease width
      offsetDays = 0;
    }
    if (offsetDays >= daysCount) {
      // Exceeds rendering bounds completely
      durationDays = 0;
    }
    if (offsetDays + durationDays > daysCount) {
      durationDays = daysCount - offsetDays;
    }
    
    // Determine bounds values
    final double leftOffset = offsetDays * dayWidth;
    final double pillWidth = (durationDays > 0 ? durationDays : 1) * dayWidth; // Enforce minimum 1 day width securely
    
    // Determine Color state mapping (Completed/Overdue logically parsed)
    Color pillColor = theme.colorScheme.primary; // Standard Normal Navy
    if (task.columnId.toLowerCase().contains('done') || task.columnId.toLowerCase().contains('complete')) {
      pillColor = AppTheme.success; // Completed task
    } else if (end.isBefore(DateTime.now()) && !task.columnId.toLowerCase().contains('done')) {
      pillColor = AppTheme.appError; // Overdue
    }

    return Container(
      height: rowHeight,
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outlineVariant.withAlpha(100)),
        ),
      ),
      child: Stack(
        children: [
          // Background tracking grid
          Row(
            children: List.generate(daysCount, (index) {
              return Container(
                width: dayWidth,
                decoration: BoxDecoration(
                  border: Border(
                    right: BorderSide(color: theme.colorScheme.outlineVariant.withAlpha(50)),
                  ),
                ),
              );
            }),
          ),
          
          // Native Rendered Gantt Pill
          if (durationDays > 0)
            Positioned(
              left: leftOffset + 4,
              top: 8,
              bottom: 8,
              width: pillWidth - 8,
              child: Container(
                decoration: BoxDecoration(
                  color: pillColor,
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: [
                    BoxShadow(
                      color: pillColor.withAlpha(50),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  task.title,
                  style: TextStyle(
                    color: theme.colorScheme.onPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
