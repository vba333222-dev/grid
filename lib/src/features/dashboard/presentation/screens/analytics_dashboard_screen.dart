import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grid_app/src/core/theme/app_theme.dart';
import 'package:grid_app/src/core/layout/responsive_layout.dart';
import 'package:grid_app/src/features/dashboard/presentation/widgets/stat_card_widget.dart';
import 'package:grid_app/src/features/dashboard/presentation/widgets/velocity_chart_widget.dart';
import 'package:grid_app/src/core/constants/app_icons.dart';
import 'package:grid_app/src/shared/widgets/grid_icon.dart';
import 'package:grid_app/src/shared/widgets/live_connection_indicator.dart';
import 'package:grid_app/src/shared/widgets/operational_visibility_widgets.dart';

/// Executive dashboard with responsive grid layout:
/// - Phone portrait: 2-column stat grid
/// - Phone landscape: 3-column stat grid
/// - Tablet: 3-column stat grid, chart beside activity
/// - Desktop: 4-column stat grid, split layout
class AnalyticsDashboardScreen extends ConsumerWidget {
  const AnalyticsDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final columns = adaptiveGridColumns(context);
    final padding = adaptivePadding(context);
    final isWide = Breakpoints.isTabletOrLarger(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Row(
          children: [
            GridIcon(
              iconPath: AppIcons.analytics,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 12),
            Text(
              'Executive Dashboard',
              style: TextStyle(
                fontSize: adaptiveFontSize(context, base: 18),
              ),
            ),
          ],
        ),
        actions: const [
          LiveConnectionIndicator(showLabel: true),
          SizedBox(width: 8),
          QueueBacklogChip(),
          SizedBox(width: 16),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          HapticFeedback.lightImpact();
          await Future.delayed(const Duration(seconds: 1));
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ─── Stat Cards Grid (responsive columns) ──────────
              GridView.count(
                crossAxisCount: columns,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: responsiveValue<double>(context,
                    phone: 12, tablet: 16),
                crossAxisSpacing: responsiveValue<double>(context,
                    phone: 12, tablet: 16),
                childAspectRatio: responsiveValue<double>(context,
                    phone: 1.4, tablet: 1.6, desktop: 1.8),
                children: [
                  StatCardWidget(
                    title: 'Active Projects',
                    value: '12',
                    icon: GridIcon(
                      iconPath: AppIcons.projectIdea,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  StatCardWidget(
                    title: 'Tasks Completed',
                    value: '148',
                    icon: GridIcon(
                      iconPath: AppIcons.task,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const StatCardWidget(
                    title: 'Pending Reports',
                    value: '5',
                    icon: GridIcon(
                      iconPath: AppIcons.folder,
                      color: AppTheme.warning,
                    ),
                  ),
                  const StatCardWidget(
                    title: 'Alerts',
                    value: '2',
                    icon: GridIcon(
                      iconPath: AppIcons.notification,
                      color: AppTheme.appError,
                    ),
                  ),
                ],
              ),

              SizedBox(height: responsiveValue<double>(context,
                  phone: 24, tablet: 32)),

              // ─── Chart + Activity (split on tablet) ────────────
              if (isWide)
                // Tablet/Desktop: side-by-side
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Expanded(
                        flex: 3,
                        child: VelocityChartWidget(),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        flex: 2,
                        child: _ActivitySection(theme: theme),
                      ),
                    ],
                  ),
                )
              else ...[
                // Phone: stacked
                const VelocityChartWidget(),
                const SizedBox(height: 32),
                _ActivitySection(theme: theme),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Activity Section ────────────────────────────────────────────────────────

class _ActivitySection extends StatelessWidget {
  const _ActivitySection({required this.theme});
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Recent Activity',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: theme.colorScheme.onSurface,
            fontSize: adaptiveFontSize(context, base: 16),
          ),
        ),
        const SizedBox(height: 16),
        _ActivityItem(
          title: 'Field Report Uploaded',
          time: '2 hours ago',
          icon: AppIcons.camera,
          theme: theme,
        ),
        _ActivityItem(
          title: 'Task "Foundation Pour" moved to Review',
          time: '4 hours ago',
          icon: AppIcons.task,
          theme: theme,
        ),
        _ActivityItem(
          title: 'New Project "Skyline Tower" created',
          time: '1 day ago',
          icon: AppIcons.projectIdea,
          theme: theme,
        ),
      ],
    );
  }
}

class _ActivityItem extends StatelessWidget {
  const _ActivityItem({
    required this.title,
    required this.time,
    required this.icon,
    required this.theme,
  });

  final String title;
  final String time;
  final String icon;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: EdgeInsets.all(responsiveValue<double>(context,
          phone: 14, tablet: 16)),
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
            child: GridIcon(
              iconPath: icon,
              color: theme.colorScheme.primary,
              size: 20,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    color: theme.colorScheme.onSurface,
                    fontSize: adaptiveFontSize(context, base: 14),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  time,
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
