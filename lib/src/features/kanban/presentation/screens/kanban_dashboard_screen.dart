import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:grid_app/src/features/auth/domain/models/app_auth_state.dart';
import 'package:grid_app/src/features/auth/presentation/providers/auth_provider.dart';
import 'package:grid_app/src/features/kanban/presentation/providers/kanban_providers.dart';
import 'package:grid_app/src/features/kanban/presentation/providers/kanban_derived_providers.dart';
import 'package:grid_app/src/features/kanban/presentation/widgets/board_column_widget.dart';
import 'package:grid_app/src/features/kanban/presentation/widgets/create_task_dialog.dart';
import 'package:grid_app/src/features/video_conference/presentation/providers/conference_providers.dart';
import 'package:grid_app/src/core/constants/app_icons.dart';
import 'package:grid_app/src/core/theme/app_theme.dart';
import 'package:grid_app/src/core/layout/responsive_layout.dart';
import 'package:grid_app/src/shared/widgets/grid_icon.dart';
import 'package:grid_app/src/features/team_management/domain/models/app_user.dart';
import 'package:grid_app/src/features/kanban/presentation/screens/timeline_view_screen.dart';
import 'package:grid_app/src/shared/widgets/skeleton_list_tile.dart';
import 'package:grid_app/src/shared/widgets/live_connection_indicator.dart';
import 'package:grid_app/src/shared/widgets/operational_visibility_widgets.dart';
import 'package:grid_app/src/core/providers/operational_state_provider.dart';

/// Kanban Dashboard screen with:
/// - Pull-to-sync support
/// - Search/filter bar
/// - Scroll position preservation via PageStorageKey
/// - Optimized board rendering with derived providers
/// - Adaptive view toggle (Board / Timeline)
class KanbanDashboardScreen extends ConsumerStatefulWidget {
  const KanbanDashboardScreen({super.key});

  @override
  ConsumerState<KanbanDashboardScreen> createState() =>
      _KanbanDashboardScreenState();
}

class _KanbanDashboardScreenState extends ConsumerState<KanbanDashboardScreen> {
  bool _isTimelineView = false;
  bool _showSearchBar = false;
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);
    final userEmail = switch (authState) {
      Authenticated(:final email) => email ?? '—',
      _ => '—',
    };

    final isLoading = ref.watch(boardLoadingProvider);
    final theme = Theme.of(context);

    // Mock user for RBAC validation context
    const currentUserRole = AppRole.admin;

    // Listen for Sync errors from optimistic UI updates
    ref.listen(kanbanBoardProvider.select((s) => s.error), (prev, next) {
      if (next != null) {
        HapticFeedback.heavyImpact();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(next),
            backgroundColor: theme.colorScheme.error,
            behavior: SnackBarBehavior.floating,
            action: SnackBarAction(
              label: 'Dismiss',
              textColor: theme.colorScheme.onError,
              onPressed: () {},
            ),
          ),
        );
        ref.read(kanbanBoardProvider.notifier).clearError();
      }
    });

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Row(
          children: [
            GridIcon(
              iconPath: AppIcons.projectIdea,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 12),
            const Text('Grid Kanban'),
          ],
        ),
        actions: [
          // ─── Connection Quality + Queue Backlog ─────────────────
          const Padding(
            padding: EdgeInsets.only(right: 4),
            child: LiveConnectionIndicator(),
          ),
          const QueueBacklogChip(),
          const SizedBox(width: 4),

          // ─── Search Toggle ──────────────────────────────────────
          IconButton(
            icon: Icon(
              _showSearchBar ? Icons.search_off : Icons.search,
              size: 20,
            ),
            tooltip: 'Search tasks',
            onPressed: () {
              HapticFeedback.lightImpact();
              setState(() {
                _showSearchBar = !_showSearchBar;
                if (!_showSearchBar) {
                  _searchController.clear();
                  ref.read(kanbanFilterProvider.notifier).clearAll();
                }
              });
            },
          ),

          IconButton(
            icon: const GridIcon(iconPath: AppIcons.microphone),
            tooltip: 'Team Meeting',
            onPressed: () {
              HapticFeedback.lightImpact();
              ref
                  .read(roomNotifierProvider.notifier)
                  .joinRoom('grid-general-room');
              context.pushNamed('video_call');
            },
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (value) {
              switch (value) {
                case 'sign_out':
                  HapticFeedback.lightImpact();
                  ref.read(authNotifierProvider.notifier).signOut();
                case 'delete_project':
                  HapticFeedback.lightImpact();
                case 'filter_overdue':
                  ref.read(kanbanFilterProvider.notifier).toggleOverdueOnly();
              }
            },
            itemBuilder: (context) {
              final filter = ref.read(kanbanFilterProvider);
              return [
                CheckedPopupMenuItem(
                  value: 'filter_overdue',
                  checked: filter.showOverdueOnly,
                  child: const Text('Overdue only'),
                ),
                const PopupMenuDivider(),
                PopupMenuItem(
                  value: 'sign_out',
                  child: Row(
                    children: [
                      Icon(Icons.logout_rounded, size: 18, color: theme.colorScheme.onSurface),
                      const SizedBox(width: 8),
                      Text(userEmail),
                    ],
                  ),
                ),
                if (currentUserRole == AppRole.admin || currentUserRole == AppRole.manager)
                  PopupMenuItem(
                    value: 'delete_project',
                    child: Row(
                      children: [
                        Icon(Icons.delete_outline, size: 18, color: theme.colorScheme.error),
                        const SizedBox(width: 8),
                        Text('Delete Project', style: TextStyle(color: theme.colorScheme.error)),
                      ],
                    ),
                  ),
              ];
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (currentUserRole == AppRole.admin ||
              currentUserRole == AppRole.manager)
            Padding(
              padding: const EdgeInsets.only(bottom: 16.0),
              child: FloatingActionButton.extended(
                heroTag: 'createTask',
                onPressed: () {
                  HapticFeedback.lightImpact();
                  _showCreateTaskDialog(context);
                },
                icon: Icon(Icons.add, color: theme.colorScheme.onSecondary),
                label: const Text('Create New Task'),
                backgroundColor: theme.colorScheme.secondary,
                foregroundColor: theme.colorScheme.onSecondary,
              ),
            ),
          FloatingActionButton.extended(
            heroTag: 'camera',
            onPressed: () {
              HapticFeedback.lightImpact();
              context.pushNamed('camera');
            },
            icon: GridIcon(
              iconPath: AppIcons.camera,
              color: theme.colorScheme.onPrimary,
            ),
            label: const Text('Field Camera'),
            backgroundColor: theme.colorScheme.primary,
            foregroundColor: theme.colorScheme.onPrimary,
            elevation: 2,
          ),
        ],
      ),
      body: isLoading
          ? _buildSkeletonLoading()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ─── Search Bar (collapsible) ──────────────────────
                if (_showSearchBar) _buildSearchBar(theme),

                // ─── View Toggle ───────────────────────────────────
                _buildViewToggle(theme),

                // ─── Board / Timeline Content ──────────────────────
                Expanded(
                  child: _isTimelineView
                      ? TimelineViewScreen(
                          tasks: ref.watch(kanbanBoardProvider).tasks,
                        )
                      : _buildBoard(context, currentUserRole),
                ),
              ],
            ),
    );
  }

  Widget _buildSkeletonLoading() {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: const [
          SkeletonBoardColumn(),
          SkeletonBoardColumn(),
          SkeletonBoardColumn(),
        ],
      ),
    );
  }

  Widget _buildSearchBar(ThemeData theme) {
    return AnimatedContainer(
      duration: AppTheme.animNormal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: TextField(
        controller: _searchController,
        autofocus: true,
        decoration: InputDecoration(
          hintText: 'Search tasks by title, description, or assignee...',
          hintStyle: TextStyle(fontSize: 13, color: theme.colorScheme.onSurfaceVariant),
          prefixIcon: Icon(Icons.search, size: 18, color: theme.colorScheme.onSurfaceVariant),
          suffixIcon: _searchController.text.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.clear, size: 16),
                  onPressed: () {
                    _searchController.clear();
                    ref.read(kanbanFilterProvider.notifier).setSearchQuery('');
                  },
                )
              : null,
          filled: true,
          fillColor: theme.colorScheme.surfaceContainerHighest,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          isDense: true,
        ),
        style: const TextStyle(fontSize: 13),
        onChanged: (value) {
          ref.read(kanbanFilterProvider.notifier).setSearchQuery(value);
        },
      ),
    );
  }

  Widget _buildViewToggle(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
      child: Row(
        children: [
          Expanded(
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment<bool>(
                  value: false,
                  label: Text('Board'),
                  icon: Icon(Icons.dashboard_outlined, size: 18),
                ),
                ButtonSegment<bool>(
                  value: true,
                  label: Text('Timeline'),
                  icon: Icon(Icons.timeline, size: 18),
                ),
              ],
              selected: <bool>{_isTimelineView},
              onSelectionChanged: (Set<bool> newSelection) {
                HapticFeedback.lightImpact();
                setState(() => _isTimelineView = newSelection.first);
              },
              style: ButtonStyle(
                backgroundColor: WidgetStateProperty.resolveWith<Color>(
                  (Set<WidgetState> states) {
                    if (states.contains(WidgetState.selected)) {
                      return theme.colorScheme.primary.withAlpha(25);
                    }
                    return Colors.transparent;
                  },
                ),
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
          // ─── Pull-to-sync button ────────────────────────────────
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.refresh, size: 20),
            tooltip: 'Sync board',
            onPressed: () => _triggerSync(),
            style: IconButton.styleFrom(
              padding: const EdgeInsets.all(8),
              minimumSize: const Size(36, 36),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBoard(BuildContext context, AppRole currentUserRole) {
    final columns = ref.watch(boardColumnsProvider);

    if (columns.isEmpty) {
      return Center(
        child: Text(
          'No columns configured for this project.',
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      );
    }

    return Padding(
      padding: adaptivePadding(context),
      child: ListView.builder(
        // Preserve scroll position across rebuilds
        key: const PageStorageKey<String>('kanban_board_horizontal'),
        scrollDirection: Axis.horizontal,
        itemCount: columns.length,
        // Columns are relatively heavy — use addRepaintBoundaries
        addRepaintBoundaries: true,
        itemBuilder: (context, index) {
          final column = columns[index];
          return BoardColumnWidget(
            key: ValueKey(column.id),
            column: column,
          );
        },
      ),
    );
  }

  void _showCreateTaskDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => const CreateTaskDialog(),
    );
  }

  Future<void> _triggerSync() async {
    HapticFeedback.lightImpact();

    // Refresh operational state
    ref.read(operationalStateProvider.notifier).refresh();

    // Re-initialize the kanban board (triggers remote fetch)
    ref.invalidate(kanbanBoardProvider);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Syncing board...'),
          backgroundColor: Theme.of(context).colorScheme.primary,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }
}
