import 'package:flutter/material.dart';
import 'package:grid_app/src/core/theme/app_theme.dart';
import 'package:grid_app/src/shared/widgets/empty_state_widget.dart';

/// Skeleton loading placeholder for list items.
///
/// Provides consistent loading state across all list views
/// (tasks, expenses, activity, team directory).
class SkeletonListTile extends StatelessWidget {
  const SkeletonListTile({super.key, this.hasLeadingCircle = true});

  final bool hasLeadingCircle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.space16,
        vertical: AppTheme.space12,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.outlineVariant.withAlpha(80),
          ),
        ),
      ),
      child: Row(
        children: [
          if (hasLeadingCircle) ...[
            const SkeletonLoader(width: 40, height: 40, borderRadius: 20),
            const SizedBox(width: AppTheme.space12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SkeletonLoader(width: 160, height: 14),
                const SizedBox(height: AppTheme.space8),
                const SkeletonLoader(width: 100, height: 10),
              ],
            ),
          ),
          const SizedBox(width: AppTheme.space12),
          const SkeletonLoader(width: 48, height: 20, borderRadius: 10),
        ],
      ),
    );
  }
}

/// Skeleton loading placeholder for kanban board columns.
class SkeletonBoardColumn extends StatelessWidget {
  const SkeletonBoardColumn({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      width: 300,
      margin: const EdgeInsets.only(right: AppTheme.space16),
      padding: const EdgeInsets.all(AppTheme.space12),
      decoration: BoxDecoration(
        color: theme.brightness == Brightness.light
            ? AppTheme.lightTertiary
            : AppTheme.darkSurfaceVariant,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SkeletonLoader(width: 100, height: 16),
          const SizedBox(height: AppTheme.space16),
          ...List.generate(
            3,
            (_) => Padding(
              padding: const EdgeInsets.only(bottom: AppTheme.space12),
              child: Container(
                height: 80,
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.all(AppTheme.space12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SkeletonLoader(width: 140, height: 14),
                    const Spacer(),
                    const SkeletonLoader(width: 80, height: 10),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
