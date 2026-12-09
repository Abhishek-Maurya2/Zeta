import 'package:zeta/core/core.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../components/task_context_menu.dart';
import '../../components/task_edit_pane.dart';
import '../../models/task.dart';
import '../../providers/task_provider.dart';
import '../../theme/breakpoints.dart';
import '../../utils/haptics.dart';
import '../../navigation/app_scaffold.dart';
import '../settings/components/settings_section_heading.dart';
import 'components/tasks_dismissible_list.dart';
import 'components/tasks_empty_view.dart';
import 'components/tasks_filter_bar.dart';
import 'components/tasks_search_banner.dart';

/// Main page coordinator for the Tasks feature.
class TasksPage extends StatefulWidget {
  const TasksPage({super.key});

  @override
  State<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<TasksPage> {
  final _fabController = M3EExtendedFabController();
  bool _isCompletedExpanded = false;

  @override
  void dispose() {
    _fabController.dispose();
    super.dispose();
  }

  void _showContextMenu(
    BuildContext context,
    Offset position,
    Task task,
    TaskProvider provider,
  ) {
    TaskContextMenu.show(
      context: context,
      position: position,
      task: task,
      isBin: false,
      onSelect: () => provider.toggleTaskSelection(task.id),
      onToggleComplete: () => provider.toggleTask(task.id),
      onEdit: () => TaskEditPane.show(context, task: task),
      categories: provider.categories,
      onCategorySelected: (categoryId) =>
          provider.setTaskCategory(task.id, categoryId),
      onDelete: () => provider.deleteTask(task.id),
    );
  }

  TasksDismissibleList _buildCompletedList(
    BuildContext context,
    List<Task> completed,
    TaskProvider taskProvider,
    bool embedded,
  ) {
    final displayedCount = taskProvider.completedDisplayedCount;
    final visibleTasks = completed.take(displayedCount).toList();
    final hasMore = completed.length > displayedCount;

    return TasksDismissibleList(
      tasks: visibleTasks,
      provider: taskProvider,
      onContextMenu: _showContextMenu,
      embedded: embedded,
      trailingChild: hasMore
          ? () {
              bool isLoading = false;
              return StatefulBuilder(
                builder: (context, setState) {
                  return Center(
                    child: isLoading
                        ? const Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: M3ELoadingIndicator(
                              variant: M3ELoadingIndicatorVariant.defaultStyle,
                            ),
                          )
                        : Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: M3EIconButton(
                              onPressed: () {
                                setState(() => isLoading = true);
                                Future.delayed(
                                  const Duration(milliseconds: 350),
                                  () {
                                    if (context.mounted) {
                                      taskProvider.loadMoreCompletedTasks();
                                    }
                                  },
                                );
                              },
                              variant: M3EIconButtonVariant.filled,
                              width: M3EIconButtonWidth.wide,
                              icon: const Icon(
                                Icons.expand_more_rounded,
                                size: 25,
                              ),
                              tooltip:
                                  'Load ${completed.length - displayedCount} more',
                            ),
                          ),
                  );
                },
              );
            }()
          : null,
    );
  }

  Widget _buildCompletedAccordion(
    BuildContext context,
    List<Task> completed,
    TaskProvider taskProvider,
    ColorScheme colorScheme,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        M3EButton(
          style: M3EButtonStyle.tonal,
          size: M3EButtonSize.md,
          onPressed: () {
            ZetaHaptics.selection();
            setState(() => _isCompletedExpanded = !_isCompletedExpanded);
          },
          label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
			const Text('Completed', style: const TextStyle(fontSize: 18),),
        	const SizedBox(width: 6),
			Icon(_isCompletedExpanded
                ? Symbols.collapse_all_rounded
                : Symbols.expand_all_rounded,
            	size: 22,
            	weight: 900,
          ),
          ],
          ),

          shape: !_isCompletedExpanded ? M3EButtonShape.round
              : M3EButtonShape.square,
          decoration: M3EButtonDecoration.styleFrom(
            backgroundColor: _isCompletedExpanded
                ? colorScheme.primaryContainer
                : colorScheme.primary,
            foregroundColor: _isCompletedExpanded
                ? colorScheme.onPrimaryContainer
                : colorScheme.onPrimary,
          ),
        ),
        if (_isCompletedExpanded)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: _buildCompletedList(
              context,
              completed,
              taskProvider,
              false,
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final taskProvider = context.watch<TaskProvider>();
    final colorScheme = context.colorScheme;
    final sizeClass = ZetaWindowSizeClass.of(context);
    final isCompact = sizeClass.isCompact;

    final pending = taskProvider.pendingTasks;
    final pendingWithDueDate = pending
        .where((t) => t.dueDate != null && t.dueDate!.trim().isNotEmpty)
        .toList();
    final pendingWithoutDue = pending
        .where((t) => t.dueDate == null || t.dueDate!.trim().isEmpty)
        .toList();
    final List<({String title, String key, List<Task> tasks})> pendingSections;
    if (taskProvider.sortBy == TaskSortOption.dueDate) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final tomorrow = today.add(const Duration(days: 1));

      final overdueTasks = <Task>[];
      final todayTasks = <Task>[];
      final tomorrowTasks = <Task>[];
      final scheduledTasks = <Task>[];

      for (final task in pendingWithDueDate) {
        final parsed = task.parsedDueDate;
        final dueDay = parsed != null
            ? DateTime(parsed.year, parsed.month, parsed.day)
            : null;
        if (dueDay != null && dueDay.isBefore(today)) {
          overdueTasks.add(task);
        } else if (dueDay == today) {
          todayTasks.add(task);
        } else if (dueDay == tomorrow) {
          tomorrowTasks.add(task);
        } else {
          scheduledTasks.add(task);
        }
      }

      pendingSections = [
        if (overdueTasks.isNotEmpty)
          (title: 'Overdue', key: 'all_overdue_tasks_list', tasks: overdueTasks),
        if (todayTasks.isNotEmpty)
          (title: 'Today', key: 'all_today_tasks_list', tasks: todayTasks),
        if (tomorrowTasks.isNotEmpty)
          (title: 'Tomorrow', key: 'all_tomorrow_tasks_list', tasks: tomorrowTasks),
        if (scheduledTasks.isNotEmpty)
          (title: 'Scheduled', key: 'all_due_tasks_list', tasks: scheduledTasks),
        if (pendingWithoutDue.isNotEmpty)
          (title: 'Unscheduled', key: 'all_no_due_tasks_list', tasks: pendingWithoutDue),
      ];
    } else {
      pendingSections = [
        if (pendingWithDueDate.isNotEmpty)
          (title: 'Scheduled', key: 'all_due_tasks_list', tasks: pendingWithDueDate),
        if (pendingWithoutDue.isNotEmpty)
          (title: 'Unscheduled', key: 'all_no_due_tasks_list', tasks: pendingWithoutDue),
      ];
    }
    final completed = taskProvider.completedTasks;
    final filter = taskProvider.filter;
    final isSearching = taskProvider.searchQuery.isNotEmpty;
    final totalCount = pending.length;

    if (taskProvider.isLoading && taskProvider.allTasks.isEmpty) {
      return const Center(
        child: M3ELoadingIndicator(
          variant: M3ELoadingIndicatorVariant.contained,
        ),
      );
    }

    if (taskProvider.loadError != null && taskProvider.allTasks.isEmpty) {
      return const Center(child: Text('Unable to load tasks. Please try again.'));
    }

    final double horizontalMargin = isCompact
        ? ZetaBreakpoints.marginCompact
        : ZetaBreakpoints.marginExpanded;

    final showFab = !isCompact && !taskProvider.isSelectionMode;
    final topBarHeight = ScaffoldAppBarScope.of(context);

    return Stack(
      children: [
        Positioned.fill(
          child: M3EExtendedFabScrollVisibility(
            controller: _fabController,
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: sizeClass.isLarge || sizeClass.isExtraLarge
                      ? 1000
                      : 860,
                ),
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalMargin,
                    topBarHeight + 28,
                    horizontalMargin,
                    28,
                  ),
                  sliver: SliverMainAxisGroup(
                    slivers: [
                      // 1. Page Header (Title, Search Banner, Filter Bar)
                      SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!isCompact)
                              Text(
                                'Tasks',
                                style: context.textTheme.displayMedium?.copyWith(
                                  fontWeight: FontWeight.w400,
                                  letterSpacing: -0.5,
                                  color: colorScheme.onSurface,
                                ),
                              ),
                            if (!isCompact) const SizedBox(height: 18),
                            if (isSearching)
                              TasksSearchBanner(
                                query: taskProvider.searchQuery,
                                foundCount: pending.length + completed.length,
                                onClear: () => taskProvider.clearSearchQuery(),
                              ),
                            TasksFilterBar(
                              filter: filter,
                              totalCount: totalCount,
                              sortBy: taskProvider.sortBy,
                              onFilterChanged: (newFilter) =>
                                  taskProvider.setFilter(newFilter),
                              onSortChanged: (newSort) =>
                                  taskProvider.setSortBy(newSort),
                              onCycleSort: () => taskProvider.cycleSortOption(),
                              taskProvider: taskProvider,
                              isCompact: isCompact,
                            ),
                            const SizedBox(height: 20),
                          ],
                        ),
                      ),

                      // 2. Task List Section
                      if (pending.isEmpty && completed.isEmpty)
                        SliverToBoxAdapter(
                          child: TasksEmptyView(
                            filter: TaskFilter.all,
                            isSearching: isSearching,
                            searchQuery: taskProvider.searchQuery,
                            onClearSearch: () =>
                                taskProvider.clearSearchQuery(),
                            isCategoryFiltered:
                                taskProvider.isCategoryFiltered,
                            selectedCategoryLabel:
                                taskProvider.selectedCategoryLabel,
                            onClearCategoryFilter: () =>
                                taskProvider.clearCategoryFilter(),
                          ),
                        )
                      else ...[
                        for (int i = 0; i < pendingSections.length; i++) ...[
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.only(
                                top: i > 0 ? 24 : 0,
                                bottom: 12,
                              ),
                              child: SettingsSectionHeading(
                                pendingSections[i].title,
                              ),
                            ),
                          ),
                          SliverToBoxAdapter(
                            child: TasksDismissibleList(
                              key: ValueKey(pendingSections[i].key),
                              tasks: pendingSections[i].tasks,
                              provider: taskProvider,
                              onContextMenu: _showContextMenu,
                            ),
                          ),
                        ],
                        if (completed.isNotEmpty)
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.only(
                                top: pending.isNotEmpty ? 24 : 0,
                              ),
                              child: _buildCompletedAccordion(
                                context,
                                completed,
                                taskProvider,
                                colorScheme,
                              ),
                            ),
                          ),
                      ],

                      // Bottom spacing for FAB and bottom navigation
                      const SliverToBoxAdapter(
                        child: SizedBox(height: 100),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
    if (showFab)
      Positioned(
        right: 24,
        bottom: 24,
        child: M3EExtendedFab(
          controller: _fabController,
          appear: true,
          scaleAlignment: AlignmentDirectional.bottomEnd,
          onPressed: () => TaskEditPane.show(
            context,
            initialCategoryId: taskProvider.selectedCategory?.id,
          ),
          icon: const Icon(Icons.add_rounded),
          label: 'Add Task',
          size: M3EExtendedFabSize.small,
          color: M3EFabColor.primary,
        ),
      ),
  ],
);
  }
}
