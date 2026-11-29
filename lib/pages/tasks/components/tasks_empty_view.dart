import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';
import '../../../providers/task_provider.dart';
import 'package:material_ui/material_ui.dart';

import '../../../components/zeta_empty_state.dart';

/// Renders contextual empty states for different task filter and search states.
class TasksEmptyView extends StatelessWidget {
  final TaskFilter filter;
  final bool isSearching;
  final String searchQuery;
  final VoidCallback onClearSearch;
  final bool isCategoryFiltered;
  final String? selectedCategoryLabel;
  final VoidCallback? onClearCategoryFilter;

  const TasksEmptyView({
    super.key,
    required this.filter,
    required this.isSearching,
    required this.searchQuery,
    required this.onClearSearch,
    this.isCategoryFiltered = false,
    this.selectedCategoryLabel,
    this.onClearCategoryFilter,
  });

  @override
  Widget build(BuildContext context) {
    if (isCategoryFiltered && !isSearching) {
      final label = selectedCategoryLabel ?? 'this category';
      return ZetaEmptyState.tasks(
        shapeKind: M3EShapeKind.cookie6Sided,
        icon: Symbols.label_rounded,
        title: filter == TaskFilter.pending
            ? 'No pending tasks in $label'
            : 'No tasks in $label',
        subtitle:
            'Assign tasks to $label or clear the category filter to see all tasks.',
        actionLabel: 'Clear category filter',
        actionIcon: Symbols.filter_alt_off_rounded,
        onAction: onClearCategoryFilter,
      );
    }

    if (filter == TaskFilter.completed) {
      if (isSearching) {
        return ZetaEmptyState.search(
          query: searchQuery,
          subtitle: 'No completed tasks match "$searchQuery".',
          onClearSearch: onClearSearch,
        );
      }
      return ZetaEmptyState.tasks(
        shapeKind: M3EShapeKind.cookie9Sided,
        icon: Icons.check_circle_outline_rounded,
        title: 'No completed tasks yet',
        subtitle: 'Tasks marked as completed will appear here.',
      );
    }

    if (filter == TaskFilter.pending) {
      if (isSearching) {
        return ZetaEmptyState.search(
          query: searchQuery,
          subtitle: 'No pending tasks match "$searchQuery".',
          onClearSearch: onClearSearch,
        );
      }
      return ZetaEmptyState.tasks(
        shapeKind: M3EShapeKind.clover4Leaf,
        icon: Icons.celebration_rounded,
        title: 'No pending tasks',
        subtitle: 'You have completed all pending tasks!',
      );
    }

    // Default: All tasks
    if (isSearching) {
      return ZetaEmptyState.search(
        query: searchQuery,
        subtitle: 'No tasks match "$searchQuery". Try a different keyword.',
        onClearSearch: onClearSearch,
      );
    }

    return ZetaEmptyState.tasks(
      shapeKind: M3EShapeKind.cookie4Sided,
      icon: Icons.assignment_outlined,
      title: 'No tasks yet',
      subtitle: 'Get started by creating your first task or note.',
    );
  }
}
