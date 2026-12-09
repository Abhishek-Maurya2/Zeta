import 'package:provider/provider.dart';
import 'package:zeta/core/core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../models/task.dart';
import '../models/task_category.dart';
import '../providers/task_provider.dart';
import '../theme/breakpoints.dart';
import '../theme/motion_tokens.dart';
import '../utils/haptics.dart';
import 'attachment_chip.dart';
import 'm3e_interactive_surface.dart';
import 'standard_chips.dart';
import 'task_subtasks_list.dart';

/// A modular, reusable task card item used across both the Tasks Page
/// and the Bin Page (via [isDeleted: true]).
class TaskCardItem extends StatefulWidget {
  final Task task;
  final bool isExpanded;
  final bool isDeleted;
  final bool isSelected;
  final bool isSelectionMode;
  final VoidCallback? onToggle;
  final VoidCallback? onToggleExpand;
  final void Function(String subtaskId)? onToggleSubtask;
  final VoidCallback? onTap;
  final void Function(Offset globalPosition)? onContextMenu;
  final VoidCallback? onDelete;
  final VoidCallback? onRestore;
  final VoidCallback? onPermanentDelete;
  final Widget? leading;
  final Widget? trailing;
  final List<Widget>? extraChips;
  final bool? moveChipsToTrailing;
  final int? titleMaxLines;
  final TaskCategory? category;
  final VoidCallback? onCategoryTap;

  const TaskCardItem({
    super.key,
    required this.task,
    this.isExpanded = false,
    this.isDeleted = false,
    this.isSelected = false,
    this.isSelectionMode = false,
    this.onToggle,
    this.onToggleExpand,
    this.onToggleSubtask,
    this.onTap,
    this.onContextMenu,
    this.onDelete,
    this.onRestore,
    this.onPermanentDelete,
    this.leading,
    this.trailing,
    this.extraChips,
    this.moveChipsToTrailing,
    this.titleMaxLines,
    this.category,
    this.onCategoryTap,
  });

  @override
  State<TaskCardItem> createState() => _TaskCardItemState();
}

class _TaskCardItemState extends State<TaskCardItem> {
  bool _isChipsHovered = false;

  void _onChipsHover(bool isHovered) {
    if (_isChipsHovered != isHovered) {
      setState(() {
        _isChipsHovered = isHovered;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final task = widget.task;
    final isExpanded = widget.isExpanded;
    final isDeleted = widget.isDeleted;
    final isSelected = widget.isSelected;
    final onToggleExpand = widget.onToggleExpand;
    final onToggleSubtask = widget.onToggleSubtask;
    final onTap = widget.onTap;
    final onContextMenu = widget.onContextMenu;
    final leading = widget.leading;
    final trailing = widget.trailing;
    final extraChips = widget.extraChips;
    final moveChipsToTrailing = widget.moveChipsToTrailing;

    final subtasks = task.subtasks;
    final hasSubtasks = subtasks.isNotEmpty;
    final isCompletedOrDeleted = isDeleted || task.completed;
    final displayDescription = task.description;
    TaskProvider? maybeProvider;
    if (widget.category == null && task.categoryId != null) {
      try {
        maybeProvider = context.read<TaskProvider>();
      } on ProviderNotFoundException {
        maybeProvider = null;
      }
    }
    final resolvedCategory =
        widget.category ?? maybeProvider?.categoryFor(task);

    final sizeClass = ZetaWindowSizeClass.of(context);
    final isCompact = sizeClass.isCompact;
    final isCompactOrMedium = sizeClass.isCompact || sizeClass.isMedium;
    final isLargeScreen = !isCompactOrMedium;
    final shouldTrailingChips =
        (moveChipsToTrailing ?? (trailing == null && !isDeleted)) &&
        isLargeScreen;
    final effectiveTitleMaxLines =
        widget.titleMaxLines ?? (shouldTrailingChips ? 1 : null);

    final chips = <Widget>[
      if (isDeleted && task.deletedAt != null)
        TaskDeletedDateChip(timestamp: task.deletedAt),
      if (hasSubtasks && isDeleted)
        TaskSubtasksBadge(
          subtasks: subtasks,
          isExpanded: isExpanded,
          onToggleExpand: null,
        ),
      if (task.dueDate != null)
        TaskDueDateChip(
          task: task,
          isCompleted: isCompletedOrDeleted,
        ),
      if (resolvedCategory != null)
        TaskCategoryChip(
          category: resolvedCategory,
          isCompleted: isCompletedOrDeleted,
          onTap: isDeleted
              ? null
              : (widget.onCategoryTap ??
                    (maybeProvider != null
                        ? () {
                            ZetaHaptics.selection();
                            maybeProvider!.setCategoryFilter(
                              resolvedCategory.id,
                            );
                          }
                        : null)),
        ),
      if (task.attachments.isNotEmpty)
        TaskAttachmentsChipGroup(
          attachments: task.attachments,
          maxTitleLength: 20,
        ),
      ...?extraChips,
    ];

    Widget? effectiveTrailing;
    final showSubtasksButton = hasSubtasks && !isDeleted;
    final showChipsWithTitle =
        !shouldTrailingChips && chips.isNotEmpty && showSubtasksButton;
    if (shouldTrailingChips &&
        (chips.isNotEmpty || showSubtasksButton || trailing != null)) {
      effectiveTrailing = MouseRegion(
        onEnter: (_) => _onChipsHover(true),
        onExit: (_) => _onChipsHover(false),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            for (int i = 0; i < chips.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              chips[i],
            ],
            if (trailing != null || isDeleted) ...[
              const SizedBox(width: 8),
              trailing ?? _buildBinTrailing(context),
            ],
            if (showSubtasksButton) ...[
              if (chips.isNotEmpty || trailing != null)
                const SizedBox(width: 8),
              _buildSubtasksToggleButton(context),
            ],
          ],
        ),
      );
    } else if (showSubtasksButton || trailing != null || isDeleted) {
      if (showSubtasksButton && trailing != null) {
        effectiveTrailing = MouseRegion(
          onEnter: (_) => _onChipsHover(true),
          onExit: (_) => _onChipsHover(false),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              trailing,
              const SizedBox(width: 8),
              _buildSubtasksToggleButton(context),
            ],
          ),
        );
      } else if (showSubtasksButton) {
        effectiveTrailing = MouseRegion(
          onEnter: (_) => _onChipsHover(true),
          onExit: (_) => _onChipsHover(false),
          child: _buildSubtasksToggleButton(context),
        );
      } else {
        effectiveTrailing = trailing ?? _buildBinTrailing(context);
      }
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onSecondaryTapDown: (details) =>
          onContextMenu?.call(details.globalPosition),
      onLongPressStart: (details) =>
          onContextMenu?.call(details.globalPosition),
      child: M3EInteractiveSurface(
        onTap: _isChipsHovered ? null : onTap,
        onLongPress: null,
        keepInteractiveWrapper: onTap != null,
        trackHover: !_isChipsHovered,
        focusable: !_isChipsHovered,
        pressedScale: _isChipsHovered ? 1.0 : 0.985,
        borderRadius: BorderRadius.circular(isSelected ? 50.0 : 16),
        hoveredBorderRadius: BorderRadius.circular(isSelected ? 50.0 : 16),
        stateLayerColor: isSelected
            ? colorScheme.onSecondaryContainer
            : colorScheme.onSurface,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ─── Header: Leading, Title/Description, Trailing ────────────
              Row(
                crossAxisAlignment: (shouldTrailingChips &&
                        (displayDescription == null ||
                            displayDescription.isEmpty))
                    ? CrossAxisAlignment.center
                    : CrossAxisAlignment.start,
                children: [
                  // Leading: Checkbox or Delete Icon
                  leading ?? _buildLeading(context),

                  const SizedBox(width: 12),

                  // Content: Title and Description
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          task.title,
                          maxLines: effectiveTitleMaxLines,
                          overflow: effectiveTitleMaxLines != null
                              ? TextOverflow.ellipsis
                              : null,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w600,
                            color: isSelected
                                ? colorScheme.onSecondaryContainer
                                : (isCompletedOrDeleted
                                      ? colorScheme.onSurfaceVariant.withValues(
                                          alpha: isDeleted ? 0.75 : 0.7,
                                        )
                                      : colorScheme.onSurface),
                            decoration: isCompletedOrDeleted
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                        if (displayDescription != null &&
                            displayDescription.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            displayDescription,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              color: isSelected
                                  ? colorScheme.onSecondaryContainer.withValues(
                                      alpha: 0.8,
                                    )
                                  : colorScheme.onSurfaceVariant.withValues(
                                      alpha: isDeleted ? 0.6 : 0.8,
                                    ),
                              decoration: isCompletedOrDeleted
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                        ],
                        if (showChipsWithTitle) ...[
                          const SizedBox(height: 6),
                          MouseRegion(
                            onEnter: (_) => _onChipsHover(true),
                            onExit: (_) => _onChipsHover(false),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: chips,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  // Trailing: Actions / Trailing Chips
                  if (effectiveTrailing != null) ...[
                    const SizedBox(width: 12),
                    effectiveTrailing,
                  ],
                ],
              ),

              // ─── Chips: Aligned with Title & Description ─────────────────
              if (!shouldTrailingChips &&
                  chips.isNotEmpty &&
                  !showChipsWithTitle) ...[
                const SizedBox(height: 15),
                Padding(
                  padding: const EdgeInsets.only(left: 34),
                  child: SizedBox(
                    width: double.infinity,
                    child: MouseRegion(
                      onEnter: (_) => _onChipsHover(true),
                      onExit: (_) => _onChipsHover(false),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: chips,
                      ),
                    ),
                  ),
                ),
              ],

              // ─── Subtasks List: Collapsible with M3 Expressive Motion Tokens ──
              if (hasSubtasks)
                _ExpressiveCollapsibleList(
                  isExpanded: isExpanded,
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: 10,
                      left: isCompact ? 0 : 34,
                      right: isCompact ? 0 : 34,
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      child: TaskSubtasksList(
                        subtasks: subtasks,
                        onToggleSubtask: isDeleted ? null : onToggleSubtask,
                        isReadOnly: isDeleted,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSubtasksToggleButton(BuildContext context) {
    final colorScheme = context.colorScheme;
    final subtasks = widget.task.subtasks;
    final completedCount = subtasks
        .where((subtask) => subtask.completed)
        .length;
    final isExpanded = widget.isExpanded;

    return M3EButton(
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
  '$completedCount/${subtasks.length}',
  style: const TextStyle(fontSize: 16),
),

          const SizedBox(width: 6),
          Icon(
            isExpanded
                ? Symbols.collapse_all_rounded
                : Symbols.expand_all_rounded,
            size: 17,
            fontWeight: FontWeight.w900,
          ),
        ],
      ),
      style: M3EButtonStyle.tonal,
      size: M3EButtonSize.sm,
      shape: isExpanded ? M3EButtonShape.square : M3EButtonShape.round,
      decoration: M3EButtonDecoration.styleFrom(
        backgroundColor: colorScheme.primaryContainer,
        foregroundColor: colorScheme.onPrimaryContainer,
      ),
      onPressed: widget.onToggleExpand,
      enableFeedback: true,
    );
  }

  Widget _buildLeading(BuildContext context) {
    final colorScheme = context.colorScheme;
    final isDeleted = widget.isDeleted;
    final isSelectionMode = widget.isSelectionMode;
    final isSelected = widget.isSelected;
    final task = widget.task;
    final onToggle = widget.onToggle;

    if (isDeleted) {
      return Padding(
        padding: const EdgeInsets.only(top: 0),
        child: Icon(
          Icons.delete_outline_rounded,
          size: 22,
          color: colorScheme.outline,
        ),
      );
    }

    if (isSelectionMode) {
      return Padding(
        padding: const EdgeInsets.only(top: 0),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: isSelected
              ? Icon(
                  Icons.check_circle_rounded,
                  key: const ValueKey('selected'),
                  size: 22,
                  color: colorScheme.primary,
                )
              : Icon(
                  Icons.radio_button_unchecked_rounded,
                  key: const ValueKey('unselected'),
                  size: 22,
                  color: colorScheme.outline,
                ),
        ),
      );
    }

    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onToggle != null
          ? () {
              ZetaHaptics.light();
              onToggle();
            }
          : null,
      child: Padding(
        padding: const EdgeInsets.all(0),
        child: task.completed
            ? const Icon(
                Icons.check_rounded,
                size: 22,
                color: Color(0xFF10B981),
              )
            : Icon(
                Icons.radio_button_unchecked_rounded,
                size: 22,
                color: colorScheme.onSurfaceVariant,
              ),
      ),
    );
  }

  Widget _buildBinTrailing(BuildContext context) {
    final colorScheme = context.colorScheme;
    final onRestore = widget.onRestore;
    final onPermanentDelete = widget.onPermanentDelete;

    final actions = <M3EButtonGroupAction>[];
    final callbacks = <VoidCallback>[];

    if (onRestore != null) {
      actions.add(
        M3EButtonGroupAction(
          icon: Icon(
            Icons.restore_from_trash_rounded,
            size: 18,
            color: colorScheme.primary,
          ),
          tooltip: 'Restore Task',
          decoration: M3EButtonDecoration.styleFrom(
            foregroundColor: colorScheme.primary,
          ),
        ),
      );
      callbacks.add(onRestore);
    }

    if (onPermanentDelete != null) {
      actions.add(
        M3EButtonGroupAction(
          icon: Icon(
            Icons.delete_forever_rounded,
            size: 18,
            color: colorScheme.error,
          ),
          tooltip: 'Delete permanently',
          decoration: M3EButtonDecoration.styleFrom(
            foregroundColor: colorScheme.error,
          ),
        ),
      );
      callbacks.add(onPermanentDelete);
    }

    if (actions.isEmpty) return const SizedBox.shrink();

    return M3EButtonGroup(
      type: M3EButtonGroupType.connected,
      style: M3EButtonStyle.tonal,
      size: M3EButtonSize.xs,
      shape: M3EButtonShape.round,
      selectedIndex: null,
      onSelectedIndexChanged: (int? index) {
        if (index != null && index >= 0 && index < callbacks.length) {
          ZetaHaptics.light();
          callbacks[index]();
        }
      },
      actions: actions,
    );
  }
}

/// Expressive alias for [TaskCardItem] following Flutter component naming best practices.
typedef TaskCard = TaskCardItem;

/// An expressive collapsible wrapper using Material 3 motion tokens
/// ([M3MotionDuration.medium2], [M3MotionEasing.emphasizedDecelerate], and [M3MotionEasing.emphasizedAccelerate])
/// to smoothly animate subtask list expansion and collapse.
class _ExpressiveCollapsibleList extends StatefulWidget {
  final bool isExpanded;
  final Widget child;

  const _ExpressiveCollapsibleList({
    required this.isExpanded,
    required this.child,
  });

  @override
  State<_ExpressiveCollapsibleList> createState() =>
      _ExpressiveCollapsibleListState();
}

class _ExpressiveCollapsibleListState extends State<_ExpressiveCollapsibleList>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _heightFactor;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: M3MotionDuration.medium2,
      vsync: this,
      value: widget.isExpanded ? 1.0 : 0.0,
    );

    _heightFactor = CurvedAnimation(
      parent: _controller,
      curve: M3MotionEasing.emphasizedDecelerate,
      reverseCurve: M3MotionEasing.emphasizedAccelerate.flipped,
    );

    _opacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.2, 1.0, curve: Curves.easeInOut),
      reverseCurve: const Interval(0.0, 0.8, curve: Curves.easeInOut),
    );
  }

  @override
  void didUpdateWidget(covariant _ExpressiveCollapsibleList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isExpanded != oldWidget.isExpanded) {
      if (widget.isExpanded) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        if (_controller.isDismissed && !widget.isExpanded) {
          return const SizedBox.shrink();
        }
        return SizeTransition(
          sizeFactor: _heightFactor,
          alignment: Alignment.topCenter,
          child: FadeTransition(opacity: _opacity, child: child),
        );
      },
      child: widget.child,
    );
  }
}
