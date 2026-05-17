import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grid_app/src/core/theme/app_theme.dart';
import 'package:grid_app/src/core/layout/responsive_layout.dart';
import 'package:grid_app/src/features/kanban/domain/models/kanban_models.dart';
import 'package:grid_app/src/features/kanban/presentation/providers/kanban_providers.dart';
import 'package:grid_app/src/features/kanban/presentation/providers/kanban_derived_providers.dart';
import 'task_card_widget.dart';

/// Optimized board column with:
/// - Derived provider watch (only rebuilds when THIS column's tasks change)
/// - AutomaticKeepAliveClientMixin for scroll position preservation
/// - RepaintBoundary per column to isolate raster work
/// - Key-based task rendering for efficient list diffs
class BoardColumnWidget extends ConsumerStatefulWidget {
  const BoardColumnWidget({
    super.key,
    required this.column,
  });

  final BoardColumn column;

  @override
  ConsumerState<BoardColumnWidget> createState() => _BoardColumnWidgetState();
}

class _BoardColumnWidgetState extends ConsumerState<BoardColumnWidget>
    with AutomaticKeepAliveClientMixin {

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context); // Required by AutomaticKeepAliveClientMixin

    // ─── Isolated watch: only this column's filtered tasks ─────
    final tasks = ref.watch(filteredColumnTasksProvider(widget.column.id));
    final filter = ref.watch(kanbanFilterProvider);
    final allTaskCount = ref.watch(columnTasksProvider(widget.column.id)).length;
    final theme = Theme.of(context);

    return RepaintBoundary(
      child: Container(
        width: responsiveValue<double>(context,
            phone: 300, tablet: 340, desktop: 380),
        margin: EdgeInsets.only(
            right: responsiveValue<double>(context,
                phone: 12, tablet: 16)),
        decoration: BoxDecoration(
          color: theme.brightness == Brightness.light
              ? AppTheme.lightTertiary
              : AppTheme.darkSurfaceVariant,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ─── Column Header ────────────────────────────────────
            _ColumnHeader(
              title: widget.column.title,
              taskCount: tasks.length,
              totalCount: allTaskCount,
              isFiltered: filter.isActive,
              theme: theme,
            ),

            // ─── DragTarget + Task List ───────────────────────────
            Expanded(
              child: DragTarget<Task>(
                onWillAcceptWithDetails: (details) {
                  return details.data.columnId != widget.column.id;
                },
                onAcceptWithDetails: (details) {
                  HapticFeedback.mediumImpact();
                  final task = details.data;
                  ref
                      .read(kanbanBoardProvider.notifier)
                      .moveTask(task.id, widget.column.id);
                },
                builder: (context, candidateData, rejectedData) {
                  final isHovered = candidateData.isNotEmpty;
                  return AnimatedContainer(
                    duration: AppTheme.animFast,
                    decoration: BoxDecoration(
                      color: isHovered
                          ? theme.colorScheme.primary.withAlpha(25)
                          : Colors.transparent,
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(8),
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                    child: tasks.isEmpty
                        ? _buildEmptyState(theme, isHovered)
                        : ListView.builder(
                            // PageStorageKey preserves scroll position
                            // across tab switches and parent rebuilds
                            key: PageStorageKey<String>(
                              'column_${widget.column.id}',
                            ),
                            padding: const EdgeInsets.only(top: 8),
                            itemCount: tasks.length,
                            // Clip to content for smoother scroll
                            clipBehavior: Clip.none,
                            itemBuilder: (context, index) {
                              final task = tasks[index];
                              return TaskCardWidget(
                                key: ValueKey(task.id),
                                task: task,
                              );
                            },
                          ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(ThemeData theme, bool isHovered) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isHovered ? Icons.add_circle_outline : Icons.inbox_outlined,
              size: 36,
              color: isHovered
                  ? theme.colorScheme.primary.withAlpha(120)
                  : theme.colorScheme.onSurfaceVariant.withAlpha(80),
            ),
            const SizedBox(height: 8),
            Text(
              isHovered ? 'Drop here' : 'No tasks',
              style: TextStyle(
                fontSize: 12,
                fontWeight: isHovered ? FontWeight.w600 : FontWeight.w400,
                color: isHovered
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant.withAlpha(130),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Column header with task count and filter badge.
class _ColumnHeader extends StatelessWidget {
  const _ColumnHeader({
    required this.title,
    required this.taskCount,
    required this.totalCount,
    required this.isFiltered,
    required this.theme,
  });

  final String title;
  final int taskCount;
  final int totalCount;
  final bool isFiltered;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              isFiltered ? '$taskCount/$totalCount' : '$taskCount',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: isFiltered
                    ? AppTheme.syncPending
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
