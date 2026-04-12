import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:grid_app/src/features/auth/domain/models/app_auth_state.dart';
import 'package:grid_app/src/features/auth/presentation/providers/auth_provider.dart';
import 'package:grid_app/src/features/kanban/presentation/providers/kanban_providers.dart';
import 'package:grid_app/src/features/kanban/presentation/widgets/board_column_widget.dart';
import 'package:grid_app/src/features/video_conference/presentation/providers/conference_providers.dart';
import 'package:grid_app/src/core/constants/app_icons.dart';
import 'package:grid_app/src/shared/widgets/grid_icon.dart';

/// Kanban Dashboard screen representing a project board.
class KanbanDashboardScreen extends ConsumerWidget {
  const KanbanDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authNotifierProvider);
    final userEmail = switch (authState) {
      Authenticated(:final email) => email ?? '—',
      _ => '—',
    };

    final kanbanState = ref.watch(kanbanBoardProvider);
    final theme = Theme.of(context);

    // Listen for Sync errors from optimistic UI updates
    ref.listen(kanbanBoardProvider.select((s) => s.error), (prev, next) {
      if (next != null) {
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
            GridIcon(iconPath: AppIcons.projectIdea, color: theme.colorScheme.primary),
            const SizedBox(width: 12),
            const Text('Grid Kanban'),
          ],
        ),
        actions: [
          IconButton(
            icon: const GridIcon(iconPath: AppIcons.microphone),
            tooltip: 'Team Meeting',
            onPressed: () {
              ref.read(roomNotifierProvider.notifier).joinRoom('grid-general-room');
              context.pushNamed('video_call');
            },
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: Text(
                userEmail,
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.logout_rounded),
            tooltip: 'Sign Out',
            onPressed: () => ref.read(authNotifierProvider.notifier).signOut(),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.pushNamed('camera'),
        icon: const GridIcon(iconPath: AppIcons.camera, color: Colors.white),
        label: const Text('Field Camera'),
        backgroundColor: theme.colorScheme.primary,
        foregroundColor: Colors.white,
        elevation: 2,
      ),
      body: kanbanState.isLoading
          ? const Center(child: CircularProgressIndicator())
          : _buildBoard(context, kanbanState),
    );
  }

  Widget _buildBoard(BuildContext context, KanbanBoardState state) {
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
          final columnTasks = state.tasks.where((t) => t.columnId == column.id).toList();

          return BoardColumnWidget(
            column: column,
            tasks: columnTasks,
          );
        },
      ),
    );
  }

}
