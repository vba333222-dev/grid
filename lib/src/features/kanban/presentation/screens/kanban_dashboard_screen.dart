import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:grid_app/src/features/auth/domain/models/app_auth_state.dart';
import 'package:grid_app/src/features/auth/presentation/providers/auth_provider.dart';
import 'package:grid_app/src/features/kanban/presentation/providers/kanban_providers.dart';
import 'package:grid_app/src/features/kanban/presentation/widgets/board_column_widget.dart';
import 'package:grid_app/src/features/kanban/presentation/widgets/create_task_dialog.dart';
import 'package:grid_app/src/features/video_conference/presentation/providers/conference_providers.dart';
import 'package:grid_app/src/core/constants/app_icons.dart';
import 'package:grid_app/src/shared/widgets/grid_icon.dart';
import 'package:grid_app/src/features/team_management/domain/models/app_user.dart';
import 'package:grid_app/src/features/kanban/presentation/screens/timeline_view_screen.dart';

/// Kanban Dashboard screen representing a project board.
class KanbanDashboardScreen extends ConsumerStatefulWidget {
  const KanbanDashboardScreen({super.key});

  @override
  ConsumerState<KanbanDashboardScreen> createState() =>
      _KanbanDashboardScreenState();
}

class _KanbanDashboardScreenState extends ConsumerState<KanbanDashboardScreen> {
  bool _isTimelineView = false;

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);
    final userEmail = switch (authState) {
      Authenticated(:final email) => email ?? '—',
      _ => '—',
    };

    final kanbanState = ref.watch(kanbanBoardProvider);
    final theme = Theme.of(context);

    // Mock user for RBAC validation context (Assuming Admin is viewing)
    const currentUserRole = AppRole.admin;

    // Listen for Sync errors from optimistic UI updates
    ref.listen(kanbanBoardProvider.select((s) => s.error), (prev, next) {
      if (next != null) {
        HapticFeedback.heavyImpact();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(next),
            backgroundColor: theme.colorScheme.error,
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
          if (currentUserRole == AppRole.admin ||
              currentUserRole == AppRole.manager)
            IconButton(
              icon: Icon(Icons.delete_outline, color: theme.colorScheme.error),
              tooltip: 'Delete Project',
              onPressed: () {
                HapticFeedback.lightImpact();
              }, // Action locked to Admin/Manager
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
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: Text(userEmail, style: theme.textTheme.bodyMedium),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.logout_rounded),
            tooltip: 'Sign Out',
            onPressed: () {
              HapticFeedback.lightImpact();
              ref.read(authNotifierProvider.notifier).signOut();
            },
          ),
          const SizedBox(width: 8),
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
      body: kanbanState.isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16.0,
                    vertical: 8.0,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment<bool>(
                              value: false,
                              label: Text('Board View'),
                              icon: Icon(Icons.dashboard_outlined),
                            ),
                            ButtonSegment<bool>(
                              value: true,
                              label: Text('Timeline Gantt'),
                              icon: Icon(Icons.timeline),
                            ),
                          ],
                          selected: <bool>{_isTimelineView},
                          onSelectionChanged: (Set<bool> newSelection) {
                            HapticFeedback.lightImpact();
                            setState(() {
                              _isTimelineView = newSelection.first;
                            });
                          },
                          style: ButtonStyle(
                            backgroundColor:
                                WidgetStateProperty.resolveWith<Color>((
                                  Set<WidgetState> states,
                                ) {
                                  if (states.contains(WidgetState.selected)) {
                                    return theme.colorScheme.primary.withAlpha(
                                      25,
                                    );
                                  }
                                  return Colors.transparent;
                                }),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _isTimelineView
                      ? TimelineViewScreen(tasks: kanbanState.tasks)
                      : _buildBoard(context, kanbanState, currentUserRole),
                ),
              ],
            ),
    );
  }

  Widget _buildBoard(
    BuildContext context,
    KanbanBoardState state,
    AppRole currentUserRole,
  ) {
    if (state.columns.isEmpty) {
      return Center(
        child: Text(
          'No columns configured for this project.',
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: state.columns.length,
        itemBuilder: (context, index) {
          final column = state.columns[index];
          // Filter tasks belonging exactly to this column
          var columnTasks = state.tasks
              .where((t) => t.columnId == column.id)
              .toList();

          // Enforce FieldWorker assignment scoping logically
          if (currentUserRole == AppRole.fieldWorker) {
            // Example hook: columnTasks = columnTasks.where((t) => t.assigneeId == currentUserId).toList();
          }

          return BoardColumnWidget(column: column, tasks: columnTasks);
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
}
