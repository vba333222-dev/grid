import 'package:flutter/material.dart';

class TimelineHeaderWidget extends StatelessWidget {
  const TimelineHeaderWidget({
    super.key,
    required this.baseDate,
    required this.daysCount,
    this.dayWidth = 60.0,
  });

  final DateTime baseDate;
  final int daysCount;
  final double dayWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Container(
      height: 50,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Row(
        children: List.generate(daysCount, (index) {
          final currentDate = baseDate.add(Duration(days: index));
          final isWeekend = currentDate.weekday == DateTime.saturday || currentDate.weekday == DateTime.sunday;
          final isToday = currentDate.year == DateTime.now().year && 
                          currentDate.month == DateTime.now().month && 
                          currentDate.day == DateTime.now().day;
          
          return Container(
            width: dayWidth,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isToday ? theme.colorScheme.primary.withAlpha(20) : (isWeekend ? Colors.black.withAlpha(5) : Colors.transparent),
              border: Border(
                right: BorderSide(color: theme.colorScheme.outlineVariant.withAlpha(100)),
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  _getWeekdayInitial(currentDate.weekday),
                  style: TextStyle(
                    fontSize: 10,
                    color: isToday ? theme.colorScheme.primary : (isWeekend ? Colors.black38 : Colors.black54),
                    fontWeight: isToday ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
                Text(
                  '${currentDate.day}',
                  style: TextStyle(
                    fontSize: 14,
                    color: isToday ? theme.colorScheme.primary : Colors.black87,
                    fontWeight: isToday ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }

  String _getWeekdayInitial(int weekday) {
    switch (weekday) {
      case 1: return 'M';
      case 2: return 'T';
      case 3: return 'W';
      case 4: return 'T';
      case 5: return 'F';
      case 6: return 'S';
      case 7: return 'S';
      default: return '';
    }
  }
}
