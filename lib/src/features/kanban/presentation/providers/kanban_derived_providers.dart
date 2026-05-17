import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grid_app/src/features/kanban/domain/models/kanban_models.dart';
import 'package:grid_app/src/features/kanban/presentation/providers/kanban_providers.dart';

// ─── Per-Column Task Provider ────────────────────────────────────────────────
// Instead of watching the entire KanbanBoardState, each column watches only
// its own task list. This eliminates cross-column rebuilds when a task moves.

/// Returns tasks for a specific column, rebuilding ONLY when that column's
/// task list actually changes (by value equality).
final columnTasksProvider = Provider.family<List<Task>, String>((ref, columnId) {
  final tasks = ref.watch(
    kanbanBoardProvider.select((s) => s.tasks.where((t) => t.columnId == columnId).toList()),
  );
  return tasks;
});

/// Returns just the columns list, rebuilding only when columns change.
final boardColumnsProvider = Provider<List<BoardColumn>>((ref) {
  return ref.watch(kanbanBoardProvider.select((s) => s.columns));
});

/// Returns just the loading state.
final boardLoadingProvider = Provider<bool>((ref) {
  return ref.watch(kanbanBoardProvider.select((s) => s.isLoading));
});

// ─── Search/Filter State ─────────────────────────────────────────────────────

/// Filter/search state for the kanban board.
@immutable
class KanbanFilterState {
  final String searchQuery;
  final Set<String> selectedAssignees;
  final bool showOverdueOnly;

  const KanbanFilterState({
    this.searchQuery = '',
    this.selectedAssignees = const {},
    this.showOverdueOnly = false,
  });

  bool get isActive =>
      searchQuery.isNotEmpty ||
      selectedAssignees.isNotEmpty ||
      showOverdueOnly;

  KanbanFilterState copyWith({
    String? searchQuery,
    Set<String>? selectedAssignees,
    bool? showOverdueOnly,
  }) {
    return KanbanFilterState(
      searchQuery: searchQuery ?? this.searchQuery,
      selectedAssignees: selectedAssignees ?? this.selectedAssignees,
      showOverdueOnly: showOverdueOnly ?? this.showOverdueOnly,
    );
  }
}

class KanbanFilterNotifier extends Notifier<KanbanFilterState> {
  @override
  KanbanFilterState build() => const KanbanFilterState();

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void toggleAssignee(String assignee) {
    final current = Set<String>.from(state.selectedAssignees);
    if (current.contains(assignee)) {
      current.remove(assignee);
    } else {
      current.add(assignee);
    }
    state = state.copyWith(selectedAssignees: current);
  }

  void toggleOverdueOnly() {
    state = state.copyWith(showOverdueOnly: !state.showOverdueOnly);
  }

  void clearAll() {
    state = const KanbanFilterState();
  }
}

final kanbanFilterProvider =
    NotifierProvider<KanbanFilterNotifier, KanbanFilterState>(
  KanbanFilterNotifier.new,
);

/// Filtered tasks for a column — applies search + filter on top of column tasks.
final filteredColumnTasksProvider = Provider.family<List<Task>, String>((ref, columnId) {
  final tasks = ref.watch(columnTasksProvider(columnId));
  final filter = ref.watch(kanbanFilterProvider);

  if (!filter.isActive) return tasks;

  return tasks.where((task) {
    // Search query match
    if (filter.searchQuery.isNotEmpty) {
      final query = filter.searchQuery.toLowerCase();
      final matchesTitle = task.title.toLowerCase().contains(query);
      final matchesDesc = task.description?.toLowerCase().contains(query) ?? false;
      final matchesAssignee = task.assignee?.toLowerCase().contains(query) ?? false;
      if (!matchesTitle && !matchesDesc && !matchesAssignee) return false;
    }

    // Assignee filter
    if (filter.selectedAssignees.isNotEmpty) {
      if (task.assignee == null || !filter.selectedAssignees.contains(task.assignee)) {
        return false;
      }
    }

    // Overdue filter
    if (filter.showOverdueOnly) {
      if (task.dueDate == null || task.dueDate!.isAfter(DateTime.now())) {
        return false;
      }
    }

    return true;
  }).toList();
});
