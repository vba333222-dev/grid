import 'package:flutter/material.dart';
import 'package:grid_app/src/core/theme/app_theme.dart';
import 'package:grid_app/src/features/kanban/domain/models/kanban_models.dart';

/// Optimized Gantt row with:
/// - CustomPaint grid (single paint op vs N Container widgets)
/// - Tap handler for task detail
/// - Overdue/complete color mapping
/// - Weekend column shading via painter
class GanttRowWidget extends StatelessWidget {
  const GanttRowWidget({
    super.key,
    required this.task,
    required this.baseDate,
    required this.daysCount,
    this.dayWidth = 48.0,
    this.rowHeight = 44.0,
    this.onTap,
  });

  final Task task;
  final DateTime baseDate;
  final int daysCount;
  final double dayWidth;
  final double rowHeight;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Calculate bar position
    final start = task.startDate ?? DateTime.now();
    final end = task.dueDate ?? start.add(const Duration(days: 1));

    int offsetDays = start.difference(baseDate).inDays;
    int durationDays = end.difference(start).inDays + 1;

    // Bounds clamping
    if (offsetDays < 0) {
      durationDays += offsetDays;
      offsetDays = 0;
    }
    if (offsetDays >= daysCount) durationDays = 0;
    if (offsetDays + durationDays > daysCount) {
      durationDays = daysCount - offsetDays;
    }

    // Color by state
    Color pillColor = theme.colorScheme.primary;
    final colLower = task.columnId.toLowerCase();
    if (colLower.contains('done') || colLower.contains('complete')) {
      pillColor = AppTheme.success;
    } else if (end.isBefore(DateTime.now())) {
      pillColor = AppTheme.appError;
    }

    final totalWidth = daysCount * dayWidth;

    return SizedBox(
      height: rowHeight,
      width: totalWidth,
      child: CustomPaint(
        painter: _GridLinePainter(
          dayWidth: dayWidth,
          daysCount: daysCount,
          baseDate: baseDate,
          lineColor: theme.colorScheme.outlineVariant.withAlpha(40),
          weekendColor: theme.colorScheme.onSurface.withAlpha(6),
          bottomBorderColor: theme.colorScheme.outlineVariant.withAlpha(60),
        ),
        child: durationDays > 0
            ? _GanttPill(
                leftOffset: offsetDays * dayWidth + 3,
                pillWidth: (durationDays > 0 ? durationDays : 1) * dayWidth - 6,
                pillColor: pillColor,
                title: task.title,
                rowHeight: rowHeight,
                theme: theme,
                onTap: onTap,
              )
            : const SizedBox.shrink(),
      ),
    );
  }
}

/// Draws vertical grid lines and weekend shading in a single paint call.
/// Replaces N Container widgets with one CustomPainter — O(1) widget count.
class _GridLinePainter extends CustomPainter {
  _GridLinePainter({
    required this.dayWidth,
    required this.daysCount,
    required this.baseDate,
    required this.lineColor,
    required this.weekendColor,
    required this.bottomBorderColor,
  });

  final double dayWidth;
  final int daysCount;
  final DateTime baseDate;
  final Color lineColor;
  final Color weekendColor;
  final Color bottomBorderColor;

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 0.5;

    final weekendPaint = Paint()..color = weekendColor;

    final borderPaint = Paint()
      ..color = bottomBorderColor
      ..strokeWidth = 0.5;

    for (int i = 0; i < daysCount; i++) {
      final x = i * dayWidth;
      final date = baseDate.add(Duration(days: i));

      // Weekend shading
      if (date.weekday == DateTime.saturday || date.weekday == DateTime.sunday) {
        canvas.drawRect(Rect.fromLTWH(x, 0, dayWidth, size.height), weekendPaint);
      }

      // Vertical grid line
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), linePaint);
    }

    // Bottom border
    canvas.drawLine(
      Offset(0, size.height - 0.5),
      Offset(size.width, size.height - 0.5),
      borderPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _GridLinePainter oldDelegate) {
    return oldDelegate.dayWidth != dayWidth ||
        oldDelegate.daysCount != daysCount ||
        oldDelegate.lineColor != lineColor;
  }
}

/// The actual Gantt bar pill, positioned within the row.
class _GanttPill extends StatelessWidget {
  const _GanttPill({
    required this.leftOffset,
    required this.pillWidth,
    required this.pillColor,
    required this.title,
    required this.rowHeight,
    required this.theme,
    this.onTap,
  });

  final double leftOffset;
  final double pillWidth;
  final Color pillColor;
  final String title;
  final double rowHeight;
  final ThemeData theme;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned(
          left: leftOffset,
          top: 7,
          bottom: 7,
          width: pillWidth,
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              decoration: BoxDecoration(
                color: pillColor,
                borderRadius: BorderRadius.circular(5),
                boxShadow: [
                  BoxShadow(
                    color: pillColor.withAlpha(40),
                    blurRadius: 3,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                title,
                style: TextStyle(
                  color: theme.colorScheme.onPrimary,
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                ),
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
