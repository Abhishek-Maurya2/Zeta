import 'package:zeta/core/core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../../components/category_picker_dialog.dart';
import '../../../providers/task_provider.dart';
import '../../../utils/haptics.dart';
import 'settings_section_heading.dart';

class TasksSection extends StatelessWidget {
  final void Function(String message)? onToast;

  const TasksSection({super.key, this.onToast});

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ─── Swipe Behavior ──────────────────────────────────────────────────
            const SettingsSectionHeading('Swipe Behavior'),
            const SizedBox(height: 12),
            Consumer<TaskProvider>(
              builder: (context, taskProvider, _) {
                return M3EList(
                  color: colorScheme.surfaceContainerLowest,
                  itemCount: 1,
                  onTap: (_) {
                    final val = !taskProvider.swapSwipeActions;
                    taskProvider.setSwapSwipeActions(val);
                    onToast?.call(
                      val
                          ? 'Swipe actions reversed'
                          : 'Swipe actions restored to default',
                    );
                  },
                  itemBuilder: (context, index) {
                    return M3EListItem(
                      leading: Icon(
                        Icons.swipe_rounded,
                        size: 24,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      headline: 'Reverse Swipe Actions',
                      supportingText:
                          'Swap the left and right swipe directions for tasks',
                      trailing: M3ESwitch(
                        value: taskProvider.swapSwipeActions,
                        selectedIcon: const Icon(Icons.check_rounded),
                        unselectedIcon: const Icon(Icons.close_rounded),
                        onChanged: (val) {
                          taskProvider.setSwapSwipeActions(val);
                          onToast?.call(
                            val
                                ? 'Swipe actions reversed'
                                : 'Swipe actions restored to default',
                          );
                        },
                      ),
                    );
                  },
                );
              },
            ),

            const SizedBox(height: 32),

            // ─── Sorting Preferences ───────────────────────────────────────────
            const SettingsSectionHeading('Sorting Preferences'),
            const SizedBox(height: 12),
            Consumer<TaskProvider>(
              builder: (context, taskProvider, _) {
                return M3EList(
                  color: colorScheme.surfaceContainerLowest,
                  itemCount: 2,
                  gap: 3,
                  onTap: (index) {
                    if (index == 0) {
                      taskProvider.setCompletedSortBy(
                        CompletedTaskSortOption.newestFirst,
                      );
                      onToast?.call('Completed tasks sorted newest first');
                    } else {
                      taskProvider.setCompletedSortBy(
                        CompletedTaskSortOption.oldestFirst,
                      );
                      onToast?.call('Completed tasks sorted oldest first');
                    }
                  },
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      final isSelected =
                          taskProvider.completedSortBy ==
                          CompletedTaskSortOption.newestFirst;
                      return M3EListItem(
                        leading: Icon(
                          isSelected
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_off_rounded,
                          color: isSelected
                              ? colorScheme.primary
                              : colorScheme.onSurfaceVariant,
                        ),
                        headline: 'Newest First',
                        supportingText:
                            'Recently completed tasks appear at the top',
                        onTap: () {
                          taskProvider.setCompletedSortBy(
                            CompletedTaskSortOption.newestFirst,
                          );
                          onToast?.call('Completed tasks sorted newest first');
                        },
                      );
                    } else {
                      final isSelected =
                          taskProvider.completedSortBy ==
                          CompletedTaskSortOption.oldestFirst;
                      return M3EListItem(
                        leading: Icon(
                          isSelected
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_off_rounded,
                          color: isSelected
                              ? colorScheme.primary
                              : colorScheme.onSurfaceVariant,
                        ),
                        headline: 'Oldest First',
                        supportingText:
                            'Previously completed tasks appear at the top',
                        onTap: () {
                          taskProvider.setCompletedSortBy(
                            CompletedTaskSortOption.oldestFirst,
                          );
                          onToast?.call('Completed tasks sorted oldest first');
                        },
                      );
                    }
                  },
                );
              },
            ),

            const SizedBox(height: 32),

            // ─── Categories ────────────────────────────────────────────────────
            Consumer<TaskProvider>(
              builder: (context, taskProvider, _) {
                final categories = taskProvider.categories;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const SettingsSectionHeading('Categories'),
                        M3EButton.icon(
                          style: M3EButtonStyle.tonal,
                          size: M3EButtonSize.sm,
                          icon: const Icon(Symbols.add_rounded, size: 18),
                          label: const Text('New'),
                          onPressed: () {
                            ZetaHaptics.light();
                            showCategoryEditorDialog(
                              context,
                              taskProvider: taskProvider,
                            );
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (categories.isEmpty)
                      M3EList(
                        color: colorScheme.surfaceContainerLowest,
                        itemCount: 1,
                        onTap: (_) {
                          ZetaHaptics.light();
                          showCategoryEditorDialog(
                            context,
                            taskProvider: taskProvider,
                          );
                        },
                        itemBuilder: (context, index) {
                          return M3EListItem(
                            leading: Icon(
                              Symbols.label_rounded,
                              size: 24,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            headline: 'No categories yet',
                            supportingText:
                                'Tap to create your first task category',
                            trailing: Icon(
                              Symbols.add_rounded,
                              color: colorScheme.primary,
                            ),
                          );
                        },
                      )
                    else
                      M3EList(
                        color: colorScheme.surfaceContainerLowest,
                        itemCount: categories.length,
                        gap: 3,
                        onTap: (index) {
                          ZetaHaptics.light();
                          showCategoryEditorDialog(
                            context,
                            existingCategory: categories[index],
                            taskProvider: taskProvider,
                          );
                        },
                        itemBuilder: (context, index) {
                          final category = categories[index];
                          final count = taskProvider.countForCategoryFilter(
                            category.id,
                          );
                          return M3EListItem(
                            leading: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: category.color.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                category.icon,
                                size: 20,
                                fill: 1,
                                color: category.color,
                              ),
                            ),
                            headline: category.name,
                            supportingText:
                                '$count ${count == 1 ? 'task' : 'tasks'}',
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                M3EIconButton(
                                  icon: const Icon(
                                    Symbols.edit_rounded,
                                    size: 18,
                                  ),
                                  tooltip: 'Edit category',
                                  size: M3EIconButtonSize.xs,
                                  variant: M3EIconButtonVariant.standard,
                                  onPressed: () {
                                    ZetaHaptics.light();
                                    showCategoryEditorDialog(
                                      context,
                                      existingCategory: category,
                                      taskProvider: taskProvider,
                                    );
                                  },
                                ),
                                M3EIconButton(
                                  icon: Icon(
                                    Symbols.delete_outline_rounded,
                                    size: 18,
                                    color: colorScheme.error,
                                  ),
                                  tooltip: 'Delete category',
                                  size: M3EIconButtonSize.xs,
                                  variant: M3EIconButtonVariant.standard,
                                  onPressed: () async {
                                    ZetaHaptics.medium();
                                    await taskProvider.deleteCategory(
                                      category.id,
                                    );
                                    onToast?.call(
                                      'Deleted category "${category.name}"',
                                    );
                                  },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
