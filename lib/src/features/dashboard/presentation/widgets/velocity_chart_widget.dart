import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';

class VelocityChartWidget extends StatelessWidget {
  const VelocityChartWidget({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      height: 250,
      padding: const EdgeInsets.all(16).copyWith(top: 24), // Extra top padding for title
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.colorScheme.outlineVariant, width: 1),
        boxShadow: [
          BoxShadow(
            color: theme.shadowColor,
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tasks Completed (Last 7 Days)',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 24),
          Expanded(
            child: BarChart(
              BarChartData(
                alignment: BarChartAlignment.spaceAround,
                maxY: 20,
                barTouchData: BarTouchData(enabled: false), // Static layout for executive simplicity
                titlesData: FlTitlesData(
                  show: true,
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (value, meta) {
                        final style = TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                          fontSize: 12,
                        );
                        Widget text;
                        switch (value.toInt()) {
                          case 0: text = Text('Mon', style: style); break;
                          case 1: text = Text('Tue', style: style); break;
                          case 2: text = Text('Wed', style: style); break;
                          case 3: text = Text('Thu', style: style); break;
                          case 4: text = Text('Fri', style: style); break;
                          case 5: text = Text('Sat', style: style); break;
                          case 6: text = Text('Sun', style: style); break;
                          default: text = Text('', style: style); break;
                        }
                        return SideTitleWidget(
                          meta: meta,
                          space: 4,
                          child: text,
                        );
                      },
                    ),
                  ),
                  leftTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false), // Hide Y-Axis labels for clean brutalism
                  ),
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                ),
                gridData: FlGridData(
                  show: true,
                  checkToShowHorizontalLine: (value) => value % 5 == 0,
                  getDrawingHorizontalLine: (value) => FlLine(
                    color: theme.colorScheme.outlineVariant.withAlpha(128),
                    strokeWidth: 1,
                  ),
                  drawVerticalLine: false,
                ),
                borderData: FlBorderData(show: false),
                barGroups: [
                  _makeGroupData(0, 5, theme.colorScheme.primary),
                  _makeGroupData(1, 12, theme.colorScheme.primary),
                  _makeGroupData(2, 8, theme.colorScheme.primary),
                  _makeGroupData(3, 16, theme.colorScheme.primary),
                  _makeGroupData(4, 10, theme.colorScheme.primary),
                  _makeGroupData(5, 4, theme.colorScheme.primary),
                  _makeGroupData(6, 2, theme.colorScheme.primary),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  BarChartGroupData _makeGroupData(int x, double y, Color color) {
    return BarChartGroupData(
      x: x,
      barRods: [
        BarChartRodData(
          toY: y,
          color: color,
          width: 22,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
        ),
      ],
    );
  }
}
