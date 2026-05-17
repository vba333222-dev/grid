import 'package:flutter/material.dart';


/// Timeline header with:
/// - Month row for context
/// - Day cells with weekend/today highlighting
/// - Adaptive to zoom-controlled dayWidth
class TimelineHeaderWidget extends StatelessWidget {
  const TimelineHeaderWidget({
    super.key,
    required this.baseDate,
    required this.daysCount,
    this.dayWidth = 48.0,
  });

  final DateTime baseDate;
  final int daysCount;
  final double dayWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    return Container(
      height: 46,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(bottom: BorderSide(color: theme.colorScheme.outlineVariant)),
      ),
      child: Column(
        children: [
          // ─── Month Row ──────────────────────────────────────────
          SizedBox(
            height: 18,
            child: Row(
              children: _buildMonthSegments(theme),
            ),
          ),
          // ─── Day Row ────────────────────────────────────────────
          SizedBox(
            height: 28,
            child: Row(
              children: List.generate(daysCount, (index) {
                final date = baseDate.add(Duration(days: index));
                final isWeekend = date.weekday == DateTime.saturday ||
                    date.weekday == DateTime.sunday;
                final isToday = date.year == today.year &&
                    date.month == today.month &&
                    date.day == today.day;

                return SizedBox(
                  width: dayWidth,
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isToday
                          ? theme.colorScheme.primary.withAlpha(20)
                          : isWeekend
                              ? theme.colorScheme.onSurface.withAlpha(10)
                              : Colors.transparent,
                      border: Border(
                        right: BorderSide(
                          color: theme.colorScheme.outlineVariant.withAlpha(60),
                        ),
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // Show weekday initial only if dayWidth allows
                        if (dayWidth >= 30)
                          Text(
                            _weekdayInitial(date.weekday),
                            style: TextStyle(
                              fontSize: 8,
                              color: isToday
                                  ? theme.colorScheme.primary
                                  : isWeekend
                                      ? theme.colorScheme.onSurfaceVariant.withAlpha(100)
                                      : theme.colorScheme.onSurfaceVariant,
                              fontWeight: isToday ? FontWeight.bold : FontWeight.normal,
                            ),
                          ),
                        Text(
                          '${date.day}',
                          style: TextStyle(
                            fontSize: dayWidth >= 40 ? 12 : 9,
                            color: isToday
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurface,
                            fontWeight: isToday ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }

  /// Builds month label segments spanning across their respective day ranges.
  List<Widget> _buildMonthSegments(ThemeData theme) {
    final segments = <Widget>[];
    int i = 0;
    while (i < daysCount) {
      final date = baseDate.add(Duration(days: i));
      final month = date.month;
      final year = date.year;

      // Count how many consecutive days share this month
      int span = 0;
      while (i + span < daysCount) {
        final d = baseDate.add(Duration(days: i + span));
        if (d.month != month || d.year != year) break;
        span++;
      }

      segments.add(
        Container(
          width: span * dayWidth,
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.only(left: 6),
          decoration: BoxDecoration(
            border: Border(
              right: BorderSide(color: theme.colorScheme.outlineVariant.withAlpha(60)),
            ),
          ),
          child: Text(
            _monthName(month),
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.primary,
              letterSpacing: 0.5,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
      i += span;
    }
    return segments;
  }

  static String _weekdayInitial(int weekday) {
    const initials = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return initials[weekday - 1];
  }

  static String _monthName(int month) {
    const names = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return names[month - 1];
  }
}
