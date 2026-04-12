import 'package:flutter/material.dart';
import 'package:grid_app/src/features/dashboard/presentation/widgets/stat_card_widget.dart';
import 'package:grid_app/src/features/dashboard/presentation/widgets/velocity_chart_widget.dart';
import 'package:grid_app/src/core/constants/app_icons.dart';
import 'package:grid_app/src/shared/widgets/grid_icon.dart';

class AnalyticsDashboardScreen extends StatelessWidget {
  const AnalyticsDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Row(
          children: [
            GridIcon(iconPath: AppIcons.analytics, color: theme.colorScheme.primary),
            const SizedBox(width: 12),
            const Text('Executive Dashboard'),
          ],
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Section: KPI Grid
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 16,
              crossAxisSpacing: 16,
              childAspectRatio: 1.5,
              children: const [
                StatCardWidget(
                  title: 'Active Projects',
                  value: '12',
                  icon: GridIcon(iconPath: AppIcons.projectIdea, color: Colors.black54),
                ),
                StatCardWidget(
                  title: 'Tasks Completed',
                  value: '148',
                  icon: GridIcon(iconPath: AppIcons.task, color: Colors.black54),
                ),
                StatCardWidget(
                  title: 'Pending Reports',
                  value: '5',
                  icon: GridIcon(iconPath: AppIcons.folder, color: Colors.orange),
                ),
                StatCardWidget(
                  title: 'Alerts',
                  value: '2',
                  icon: GridIcon(iconPath: AppIcons.notification, color: Colors.red),
                ),
              ],
            ),
            const SizedBox(height: 32),
            
            // Middle Section: Velocity Chart
            const VelocityChartWidget(),
            
            const SizedBox(height: 32),

            // Bottom Section: Recent Activity
            Text(
              'Recent Activity',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 16),
            _buildActivityItem(context, 'Field Report Uploaded', '2 hours ago', AppIcons.camera),
            _buildActivityItem(context, 'Task "Foundation Pour" moved to Review', '4 hours ago', AppIcons.task),
            _buildActivityItem(context, 'New Project "Skyline Tower" created', '1 day ago', AppIcons.projectIdea),
          ],
        ),
      ),
    );
  }

  Widget _buildActivityItem(BuildContext context, String title, String time, String icon) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.colorScheme.outlineVariant, width: 1),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withAlpha(25),
              shape: BoxShape.circle,
            ),
            child: GridIcon(iconPath: icon, color: theme.colorScheme.primary, size: 20),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w500, color: Colors.black87)),
                const SizedBox(height: 4),
                Text(time, style: const TextStyle(fontSize: 12, color: Colors.black54)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
