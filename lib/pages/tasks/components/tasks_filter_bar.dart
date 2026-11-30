import 'package:material_symbols_icons/symbols.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zeta/core/core.dart';

import '../../../components/category_picker_dialog.dart';
import '../../../components/glass_m3e_menu.dart';
import '../../../components/glass_surface.dart';
import '../../../models/task_category.dart';
import '../../../providers/task_provider.dart';
import '../../../theme/motion_tokens.dart';
import '../../../utils/haptics.dart';

/// Responsive filter button group (with Space-style category dropdown) and sort split button.
class TasksFilterBar extends StatelessWidget {
  final TaskFilter filter;
  final int totalCount;
  final TaskSortOption sortBy;
  final ValueChanged<TaskFilter> onFilterChanged;
  final ValueChanged<TaskSortOption> onSortChanged;
  final VoidCallback onCycleSort;
  final TaskProvider taskProvider;
  final bool isCompact;

  const TasksFilterBar({
    super.key,
    required this.filter,
    required this.totalCount,
    required this.sortBy,
    required this.onFilterChanged,
    required this.onSortChanged,
    required this.onCycleSort,
    required this.taskProvider,
    required this.isCompact,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;

    final filterCluster = _TasksFilterButtonGroup(
      totalCount: totalCount,
      onFilterChanged: onFilterChanged,
      taskProvider: taskProvider,
      isCompact: isCompact,
    );

    final sortButton = _TasksSortSplitButton(
      sortBy: sortBy,
      taskProvider: taskProvider,
      colorScheme: colorScheme,
      onSortChanged: onSortChanged,
      onCycleSort: onCycleSort,
    );

    if (isCompact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(child: filterCluster),
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [sortButton]),
        ],
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(child: filterCluster),
        const SizedBox(width: 12),
        sortButton,
      ],
    );
  }
}

class _TasksFilterButtonGroup extends StatefulWidget {
  const _TasksFilterButtonGroup({
    required this.totalCount,
    required this.onFilterChanged,
    required this.taskProvider,
    required this.isCompact,
  });

  final int totalCount;
  final ValueChanged<TaskFilter> onFilterChanged;
  final TaskProvider taskProvider;
  final bool isCompact;

  @override
  State<_TasksFilterButtonGroup> createState() =>
      _TasksFilterButtonGroupState();
}

class _TasksFilterButtonGroupState extends State<_TasksFilterButtonGroup>
    with SingleTickerProviderStateMixin {
  final OverlayPortalController _portalController = OverlayPortalController();
  final LayerLink _layerLink = LayerLink();
  final Object _tapRegionGroupId = Object();
  final TextEditingController _searchController = TextEditingController();

  late final AnimationController _animController;
  late final Animation<double> _fadeAnimation;
  late final Animation<double> _scaleAnimation;

  bool _isOpen = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: M3MotionDuration.short4,
      reverseDuration: M3MotionDuration.short3,
    );
    _fadeAnimation = CurvedAnimation(
      parent: _animController,
      curve: M3MotionEasing.emphasizedDecelerate,
      reverseCurve: M3MotionEasing.emphasizedAccelerate,
    );
    _scaleAnimation = Tween<double>(begin: 0.94, end: 1.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve: M3MotionEasing.emphasizedDecelerate,
        reverseCurve: M3MotionEasing.emphasizedAccelerate,
      ),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    _animController.dispose();
    super.dispose();
  }

  void _open() {
    if (_isOpen) return;
    setState(() {
      _isOpen = true;
      _query = '';
      _searchController.clear();
    });
    _portalController.show();
    _animController.forward();
  }

  void _close() {
    if (!_isOpen) return;
    setState(() => _isOpen = false);
    _animController.reverse().then((_) {
      if (mounted && !_isOpen) {
        _portalController.hide();
      }
    });
  }

  void _toggle() {
    if (_isOpen) {
      _close();
    } else {
      _open();
    }
  }

  Future<void> _openCreateCategoryDialog() async {
    _close();
    final created = await showCategoryEditorDialog(
      context,
      taskProvider: widget.taskProvider,
    );
    if (created != null && mounted) {
      widget.taskProvider.setCategoryFilter(created.id);
    }
  }

  Future<void> _openEditCategoryDialog(TaskCategory category) async {
    _close();
    await showCategoryEditorDialog(
      context,
      existingCategory: category,
      taskProvider: widget.taskProvider,
    );
  }

  Widget _buildPanel(BuildContext context) {
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;
    final provider = widget.taskProvider;
    final categories = provider.categories;
    final currentFilter = provider.selectedCategoryFilter;
    final q = _query.trim().toLowerCase();

    final matchingCategories = q.isEmpty
        ? categories
        : categories.where((c) => c.name.toLowerCase().contains(q)).toList();

    final items = <_CategoryDropdownEntry>[
      for (final category in matchingCategories)
        _CategoryDropdownEntry(
          id: category.id,
          label: category.name,
          icon: category.icon,
          iconColor: category.color,
          count: provider.countForCategoryFilter(category.id),
          isSelected: currentFilter == category.id,
          onEdit: () => _openEditCategoryDialog(category),
          onTap: () {
            if (currentFilter == category.id) {
              provider.clearCategoryFilter();
            } else {
              provider.setCategoryFilter(category.id);
            }
            _close();
          },
        ),
    ];

    final targetAnchor = widget.isCompact
        ? Alignment.bottomCenter
        : Alignment.bottomLeft;
    final followerAnchor = widget.isCompact
        ? Alignment.topCenter
        : Alignment.topLeft;

    return Align(
      alignment: Alignment.topLeft,
      child: CompositedTransformFollower(
        link: _layerLink,
        showWhenUnlinked: false,
        targetAnchor: targetAnchor,
        followerAnchor: followerAnchor,
        offset: const Offset(0, 8),
        child: TapRegion(
          groupId: _tapRegionGroupId,
          onTapOutside: (_) => _close(),
          child: FadeTransition(
            opacity: _fadeAnimation,
            child: ScaleTransition(
              scale: _scaleAnimation,
              alignment: followerAnchor,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: 265,
                  maxWidth: 300,
                  maxHeight: 380,
                ),
                child: GlassSurface(
                  borderRadius: BorderRadius.circular(24),
                  blurSigma: 8,
                  color: colorScheme.tertiaryContainer.withValues(alpha: 0.5),
                  border: Border.all(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.1),
                    width: 1,
                  ),
                  material: true,
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Search bar (matching Space Canvas dropdown)
                        Container(
                          decoration: BoxDecoration(
                            color: colorScheme.surface.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(25),
                          ),
                          child: TextField(
                            controller: _searchController,
                            onChanged: (val) => setState(() => _query = val),
                            style: textTheme.bodyMedium?.copyWith(
                              color: colorScheme.onSurface,
                            ),
                            decoration: InputDecoration(
                              hintText: 'Search categories...',
                              hintStyle: textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                              prefixIcon: Icon(
                                Symbols.search_rounded,
                                size: 18,
                                color: colorScheme.onSurfaceVariant,
                              ),
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 12,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),

                        if (items.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Text(
                              'No categories found',
                              style: textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onTertiaryContainer,
                              ),
                            ),
                          )
                        else
                          Flexible(
                            child: SingleChildScrollView(
                              child: M3EList(
                                itemCount: items.length,
                                gap: 3,
                                outerRadius: 16,
                                innerRadius: 6,
                                colorBuilder: (index) {
                                  return items[index].isSelected
                                      ? colorScheme.primaryContainer.withValues(
                                          alpha: 0.8,
                                        )
                                      : colorScheme.surface.withValues(
                                          alpha: 0.5,
                                        );
                                },
                                onTap: (index) {
                                  ZetaHaptics.selection();
                                  items[index].onTap();
                                },
                                itemBuilder: (context, index) {
                                  final item = items[index];
                                  return M3EListItem(
                                    leading: Icon(
                                      item.icon,
                                      size: 20,
                                      fill: 1.0,
                                      color: item.iconColor ??
                                          (item.isSelected
                                              ? colorScheme.onPrimaryContainer
                                              : colorScheme.onSurfaceVariant),
                                    ),
                                    headline: item.label,
                                    trailing: M3EButtonGroup(
                                      type: M3EButtonGroupType.connected,
                                      style: M3EButtonStyle.tonal,
                                      size: M3EButtonSize.xs,
                                      shape: M3EButtonShape.round,
                                      selectedIndex: null,
                                      onSelectedIndexChanged: (int? btnIndex) {
                                        if (btnIndex == 0) {
                                          ZetaHaptics.selection();
                                          item.onTap();
                                        } else if (btnIndex == 1) {
                                          ZetaHaptics.light();
                                          item.onEdit();
                                        }
                                      },
                                      actions: [
                                        M3EButtonGroupAction(
                                          minWidth: 28,
                                          label: Text(
                                            '${item.count}',
                                            style: textTheme.labelMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                  color: item.isSelected
                                                      ? colorScheme
                                                            .onPrimaryContainer
                                                      : colorScheme
                                                            .onSurfaceVariant,
                                                ),
                                          ),
                                          tooltip: '${item.count} tasks',
                                          decoration:
                                              M3EButtonDecoration.styleFrom(
                                                backgroundColor: item.isSelected
                                                    ? colorScheme.primary
                                                          .withValues(
                                                            alpha: 0.16,
                                                          )
                                                    : colorScheme
                                                          .surfaceContainerHighest
                                                          .withValues(
                                                            alpha: 0.7,
                                                          ),
                                                foregroundColor: item.isSelected
                                                    ? colorScheme
                                                          .onPrimaryContainer
                                                    : colorScheme
                                                          .onSurfaceVariant,
                                              ),
                                        ),
                                        M3EButtonGroupAction(
                                          minWidth: 28,
                                          icon: Icon(
                                            Symbols.edit_rounded,
                                            size: 16,
                                            color: item.isSelected
                                                ? colorScheme.onPrimaryContainer
                                                : colorScheme.primary,
                                          ),
                                          tooltip: 'Edit ${item.label}',
                                          decoration:
                                              M3EButtonDecoration.styleFrom(
                                                backgroundColor: item.isSelected
                                                    ? colorScheme.primary
                                                          .withValues(
                                                            alpha: 0.16,
                                                          )
                                                    : colorScheme
                                                          .surfaceContainerHighest
                                                          .withValues(
                                                            alpha: 0.7,
                                                          ),
                                                foregroundColor: item.isSelected
                                                    ? colorScheme
                                                          .onPrimaryContainer
                                                    : colorScheme.primary,
                                              ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        const SizedBox(height: 8),
                        M3EList(
                          itemCount: 1,
                          outerRadius: 16,
                          innerRadius: 6,
                          color: colorScheme.surface.withValues(alpha: 0.55),
                          onTap: (_) {
                            ZetaHaptics.light();
                            _openCreateCategoryDialog();
                          },
                          itemBuilder: (context, index) {
                            return M3EListItem(
                              leading: Icon(
                                Symbols.add_rounded,
                                size: 20,
                                color: colorScheme.primary,
                              ),
                              headline: 'New Category',
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final provider = widget.taskProvider;
    final selectedCategory = provider.selectedCategory;
    final isCategoryActive = provider.isCategoryFiltered;

    final currentSelectedIndices = <int>{
      if (!isCategoryActive) 0,
      if (isCategoryActive || _isOpen) 1,
    };

    return OverlayPortal(
      controller: _portalController,
      overlayChildBuilder: _buildPanel,
      child: CompositedTransformTarget(
        link: _layerLink,
        child: TapRegion(
          groupId: _tapRegionGroupId,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: M3EButtonGroup(
              type: M3EButtonGroupType.connected,
              size: M3EButtonSize.sm,
              style: M3EButtonStyle.filled,
              multiSelect: true,
              decoration: M3EButtonDecoration(
                backgroundColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return colorScheme.primary;
                  }
                  return colorScheme.tertiaryContainer;
                }),
                foregroundColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return colorScheme.onPrimary;
                  }
                  return colorScheme.onTertiaryContainer;
                }),
              ),
              selectedIndices: currentSelectedIndices,
              onSelectedIndicesChanged: (nextIndices) {
                final added = nextIndices.difference(currentSelectedIndices);
                final removed = currentSelectedIndices.difference(nextIndices);
                final tappedIndex = added.isNotEmpty
                    ? added.first
                    : (removed.isNotEmpty ? removed.first : null);
                if (tappedIndex == null) return;

                ZetaHaptics.selection();
                if (tappedIndex == 0) {
                  _close();
                  provider.clearCategoryFilter();
                  widget.onFilterChanged(TaskFilter.all);
                } else if (tappedIndex == 1) {
                  _toggle();
                }
              },
              actions: [
                M3EButtonGroupAction(label: Text('All (${widget.totalCount})')),
                M3EButtonGroupAction(
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (selectedCategory != null) ...[
                        Icon(selectedCategory.icon, size: 15),
                        const SizedBox(width: 5),
                      ],
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 110),
                        child: Text(
                          provider.selectedCategoryLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 2),
                      AnimatedRotation(
                        turns: _isOpen ? 0.5 : 0.0,
                        duration: M3MotionDuration.short4,
                        curve: M3MotionEasing.emphasizedDecelerate,
                        child: const Icon(Icons.expand_more_rounded, size: 18),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CategoryDropdownEntry {
  final String? id;
  final String label;
  final IconData icon;
  final Color? iconColor;
  final int count;
  final bool isSelected;
  final VoidCallback onEdit;
  final VoidCallback onTap;

  const _CategoryDropdownEntry({
    required this.id,
    required this.label,
    required this.icon,
    this.iconColor,
    required this.count,
    required this.isSelected,
    required this.onEdit,
    required this.onTap,
  });
}

class _TasksSortSplitButton extends StatefulWidget {
  const _TasksSortSplitButton({
    required this.sortBy,
    required this.taskProvider,
    required this.colorScheme,
    required this.onSortChanged,
    required this.onCycleSort,
  });

  final TaskSortOption sortBy;
  final TaskProvider taskProvider;
  final ColorScheme colorScheme;
  final ValueChanged<TaskSortOption> onSortChanged;
  final VoidCallback onCycleSort;

  @override
  State<_TasksSortSplitButton> createState() => _TasksSortSplitButtonState();
}

class _TasksSortSplitButtonState extends State<_TasksSortSplitButton> {
  int _buttonGeneration = 0;

  @override
  Widget build(BuildContext context) {
    return Builder(
      builder: (buttonContext) {
        return M3ESplitButton<TaskSortOption>(
          key: ValueKey(_buttonGeneration),
          size: M3EButtonSize.sm,
          style: M3EButtonStyle.filled,
          items: const [],
          leadingIcon: widget.taskProvider.getSortIcon(widget.sortBy),
          label: widget.taskProvider.getSortLabel(widget.sortBy),
          selectedValue: widget.sortBy,
          onPressed: () {
            ZetaHaptics.light();
            widget.onCycleSort();
          },
          decoration: M3ESplitButtonDecoration(
            popupDecoration: M3ESplitButtonPopupDecoration(
              backgroundColor: widget.colorScheme.secondaryContainer.withValues(
                alpha: 0,
              ),
              elevation: 0,
            ),
          ),
          menuBuilder: (_) {
            WidgetsBinding.instance.addPostFrameCallback((_) async {
              final renderBox = buttonContext.findRenderObject() as RenderBox?;
              final anchor = renderBox != null
                  ? (renderBox.localToGlobal(Offset.zero) & renderBox.size)
                  : Rect.zero;
              final isCreationSort =
                  widget.sortBy == TaskSortOption.creationDesc ||
                  widget.sortBy == TaskSortOption.creationAsc;
              final isAlphaSort =
                  widget.sortBy == TaskSortOption.az ||
                  widget.sortBy == TaskSortOption.za;

              final selected = await showGlassM3EMenu<TaskSortOption>(
                context: buttonContext,
                anchor: anchor,
                position: M3EMenuAnchorPosition.bottomEnd,
                colorStyle: M3EMenuColorStyle.vibrant,
                selectedValue: widget.sortBy,
                preferredWidth: 210,
                blurSigma: 8.0,
                children: [
                  M3EMenuSelectable(
                    value: TaskSortOption.dueDate,
                    label: widget.taskProvider.getSortLabel(TaskSortOption.dueDate),
                    leading: const Icon(Symbols.event_rounded, size: 20, fill: 1.0),
                    selected: widget.sortBy == TaskSortOption.dueDate,
                    onPressed: () {
                      ZetaHaptics.selection();
                      widget.onSortChanged(TaskSortOption.dueDate);
                    },
                  ),
                  const M3EMenuDivider(),
                  M3EMenuSubmenu(
                    label: 'Date Created',
                    leading: const Icon(Symbols.schedule_rounded, size: 20, fill: 1.0),
                    badge: isCreationSort
                        ? Text(
                            widget.taskProvider.getSortLabel(widget.sortBy),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: widget.colorScheme.secondary,
                            ),
                          )
                        : null,
                    children: [
                      M3EMenuSelectable(
                        value: TaskSortOption.creationDesc,
                        label: widget.taskProvider.getSortLabel(TaskSortOption.creationDesc),
                        leading: const Icon(Symbols.schedule_rounded, size: 20, fill: 1.0),
                        selected: widget.sortBy == TaskSortOption.creationDesc,
                        onPressed: () {
                          ZetaHaptics.selection();
                          widget.onSortChanged(TaskSortOption.creationDesc);
                        },
                      ),
                      M3EMenuSelectable(
                        value: TaskSortOption.creationAsc,
                        label: widget.taskProvider.getSortLabel(TaskSortOption.creationAsc),
                        leading: const Icon(Symbols.history_rounded, size: 20, fill: 1.0),
                        selected: widget.sortBy == TaskSortOption.creationAsc,
                        onPressed: () {
                          ZetaHaptics.selection();
                          widget.onSortChanged(TaskSortOption.creationAsc);
                        },
                      ),
                    ],
                  ),
                  M3EMenuSubmenu(
                    label: 'Alphabetical',
                    leading: const Icon(Symbols.sort_by_alpha_rounded, size: 20, fill: 1.0),
                    badge: isAlphaSort
                        ? Text(
                            widget.taskProvider.getSortLabel(widget.sortBy),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: widget.colorScheme.secondary,
                            ),
                          )
                        : null,
                    children: [
                      M3EMenuSelectable(
                        value: TaskSortOption.az,
                        label: widget.taskProvider.getSortLabel(TaskSortOption.az),
                        leading: const Icon(Symbols.arrow_downward_rounded, size: 20, fill: 1.0),
                        selected: widget.sortBy == TaskSortOption.az,
                        onPressed: () {
                          ZetaHaptics.selection();
                          widget.onSortChanged(TaskSortOption.az);
                        },
                      ),
                      M3EMenuSelectable(
                        value: TaskSortOption.za,
                        label: widget.taskProvider.getSortLabel(TaskSortOption.za),
                        leading: const Icon(Symbols.arrow_upward_rounded, size: 20, fill: 1.0),
                        selected: widget.sortBy == TaskSortOption.za,
                        onPressed: () {
                          ZetaHaptics.selection();
                          widget.onSortChanged(TaskSortOption.za);
                        },
                      ),
                    ],
                  ),
                ],
              );
              if (selected != null) {
                widget.onSortChanged(selected);
              }
              if (mounted) {
                setState(() => _buttonGeneration++);
              }
            });
            return const [];
          },
        );
      },
    );
  }
}
