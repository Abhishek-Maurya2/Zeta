import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zeta/core/core.dart';

import '../../models/mindmap_node.dart';
import '../../providers/space_provider.dart';
import '../../../../utils/haptics.dart';
import '../../../../components/glass_alert_dialog.dart';
import '../../../../components/glass_m3e_menu.dart';

/// Context menu and modal confirmation dialogs for MindMap nodes.
class MindMapNodeMenu {
  MindMapNodeMenu._();

  static Future<void> showContextMenu({
    required BuildContext context,
    required Offset globalPosition,
    required MindMapNode node,
    required bool hasChildren,
    required int childCount,
    required SpaceProvider provider,
  }) async {
    provider.selectNode(node.id);
    final isRoot = node.isRoot;
    final isCollapsed = node.isCollapsed;
    final hasCheckbox = node.style.hasCheckbox;

    final value = await showGlassM3EMenu<String>(
      context: context,
      anchor: Rect.fromLTWH(globalPosition.dx, globalPosition.dy, 1, 1),
      position: M3EMenuAnchorPosition.bottomStart,
      colorStyle: M3EMenuColorStyle.vibrant,
      preferredWidth: 268,
      blurSigma: 8.0,
      themeOverride: const M3EMenuTheme(elevation: 0),
      children: [
        GlassMenuActionRow(
          actions: [
            GlassMenuActionItem(
              iconData: Symbols.add_rounded,
              label: 'Child',
              tooltip: 'Add Subtopic (Tab)',
              onTap: () => provider.addChildNode(parentId: node.id),
            ),
            GlassMenuActionItem(
              iconData: Symbols.playlist_add_rounded,
              label: 'Sibling',
              tooltip: 'Add Sibling (Enter)',
              enabled: !isRoot,
              onTap: () => provider.addSiblingNode(siblingOfId: node.id),
            ),
            GlassMenuActionItem(
              iconData: hasCheckbox
                  ? Symbols.check_box_outline_blank_rounded
                  : Symbols.check_box_rounded,
              label: 'Checkbox',
              tooltip: hasCheckbox ? 'Remove Checkbox' : 'Add Checkbox',
              selected: hasCheckbox,
              onTap: () => provider.toggleNodeCheckbox(node.id),
            ),
            GlassMenuActionItem(
              iconData: Symbols.replay_rounded,
              label: 'Revision',
              tooltip: node.style.revisionEnabled
                  ? 'Disable Revision Mode'
                  : 'Enable Revision Mode',
              selected: node.style.revisionEnabled,
              onTap: () => provider.toggleRevisionMode(node.id),
            ),
          ],
        ),
        const M3EMenuDivider(),
        const M3EMenuEntry(
          value: 'edit',
          label: 'Edit',
          trailingText: 'F2',
          leading: Icon(Symbols.edit_rounded, size: 20, fill: 1.0),
        ),
        M3EMenuEntry(
          value: 'toggle_collapse',
          label: isCollapsed ? 'Expand Branch' : 'Collapse Branch',
          leading: Icon(
            isCollapsed ? Symbols.unfold_more_rounded : Symbols.unfold_less_rounded,
            size: 20,
            fill: 1.0,
          ),
          enabled: hasChildren,
        ),
        M3EMenuSubmenu(
          label: 'Revision',
          leading: Icon(
            Symbols.replay_rounded,
            size: 20,
            fill: 1.0,
            color: node.style.revisionEnabled
                ? context.colorScheme.primary
                : null,
          ),
          badge: node.style.revisionEnabled
              ? Text(
                  '${node.style.revisionCount}/${node.style.revisionTarget}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: context.colorScheme.secondary,
                  ),
                )
              : null,
          children: [
            M3EMenuWidget(
              semanticLabel: 'Revision controls',
              child: _NodeRevisionMenuSection(
                initialNode: node,
                provider: provider,
              ),
            ),
          ],
        ),
        if (!isRoot) ...[
          const M3EMenuDivider(),
          const M3EMenuEntry(
            value: 'delete',
            label: 'Delete',
            trailingText: 'Del',
            leading: Icon(Symbols.delete_rounded, size: 20, fill: 1.0),
            isDestructive: true,
          ),
        ],
      ],
    );

    if (value == null || !context.mounted) return;

    if (value == 'edit') {
      provider.startEditingNode(node.id);
    } else if (value == 'toggle_collapse') {
      provider.toggleNodeCollapsed(node.id);
    } else if (value == 'delete') {
      await handleDeleteNode(
        context: context,
        node: node,
        hasChildren: hasChildren,
        childCount: childCount,
        provider: provider,
      );
    }
  }

  static Future<void> handleDeleteNode({
    required BuildContext context,
    required MindMapNode node,
    required bool hasChildren,
    required int childCount,
    required SpaceProvider provider,
  }) async {
    if (node.isRoot) return;

    if (hasChildren) {
      final shouldDelete = await showGlassDialog<bool>(
        context: context,
        builder: (ctx) => GlassAlertDialog(
          title: const Text('Delete Node & Subtopics?'),
          content: Text(
            'Deleting "${node.content.isEmpty ? 'this topic' : node.content}" will also delete all of its $childCount subtopic(s). This can be undone with Ctrl+Z.',
          ),
          actions: [
            GlassButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            GlassButton(
              isDestructive: true,
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Delete'),
            ),
          ],
        ),
      );

      if (shouldDelete != true || !context.mounted) return;
    }

    ZetaHaptics.medium();
    provider.deleteNode(node.id);
  }
}

class _NodeRevisionMenuSection extends StatelessWidget {
  final MindMapNode initialNode;
  final SpaceProvider provider;

  const _NodeRevisionMenuSection({
    required this.initialNode,
    required this.provider,
  });

  MindMapNode _resolveLiveNode() {
    final activeNodes = provider.activeMindMap?.nodes;
    if (activeNodes == null) return initialNode;
    for (final n in activeNodes) {
      if (n.id == initialNode.id) return n;
    }
    return initialNode;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;
    final successColors = context.theme.successColors;

    return ListenableBuilder(
      listenable: provider,
      builder: (context, _) {
        final liveNode = _resolveLiveNode();
        final style = liveNode.style;
        final revisionEnabled = style.revisionEnabled;
        final count = style.revisionCount;
        final target = style.revisionTarget;
        final isGoalMet = style.isRevisionGoalMet;

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 1. Enable / Disable Revision Mode toggle row
              Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  hoverColor: colorScheme.onSurface.withValues(alpha: 0.08),
                  onTap: () {
                    ZetaHaptics.selection();
                    provider.toggleRevisionMode(liveNode.id);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Symbols.replay_rounded,
                          size: 20,
                          fill: 1.0,
                          color: revisionEnabled
                              ? colorScheme.primary
                              : colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Revision Mode',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodyMedium?.copyWith(
                              color: colorScheme.onSurface,
                              fontWeight: revisionEnabled
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: revisionEnabled
                                ? colorScheme.primary.withValues(alpha: 0.16)
                                : colorScheme.onSurface.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            revisionEnabled ? 'On' : 'Off',
                            style: textTheme.labelSmall?.copyWith(
                              color: revisionEnabled
                                  ? colorScheme.primary
                                  : colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 2),

              // 2. Revision count increase / decrease stepper
              _RevisionStepperRow(
                label: 'Revisions',
                valueText: '$count/$target',
                highlightBg: isGoalMet ? successColors.successContainer : null,
                highlightBorder: isGoalMet
                    ? successColors.success.withValues(alpha: 0.45)
                    : null,
                highlightFg:
                    isGoalMet ? successColors.onSuccessContainer : null,
                canDecrease: count > 0,
                canIncrease: true,
                decreaseTooltip: 'Decrease revision count',
                increaseTooltip: 'Increase revision count',
                onDecrease: () {
                  ZetaHaptics.light();
                  provider.decrementRevisionCount(liveNode.id);
                },
                onIncrease: () {
                  ZetaHaptics.light();
                  provider.incrementRevisionCount(liveNode.id);
                },
              ),

              // 3. Target goal stepper when revision mode is active
              if (revisionEnabled)
                _RevisionStepperRow(
                  label: 'Goal',
                  valueText: '$target',
                  canDecrease: target > 1,
                  canIncrease: target < 99,
                  decreaseTooltip: 'Decrease target goal',
                  increaseTooltip: 'Increase target goal',
                  onDecrease: () {
                    ZetaHaptics.light();
                    provider.setRevisionTarget(liveNode.id, target - 1);
                  },
                  onIncrease: () {
                    ZetaHaptics.light();
                    provider.setRevisionTarget(liveNode.id, target + 1);
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}

class _RevisionStepperRow extends StatelessWidget {
  final String label;
  final String valueText;
  final Color? highlightBg;
  final Color? highlightBorder;
  final Color? highlightFg;
  final bool canDecrease;
  final bool canIncrease;
  final String decreaseTooltip;
  final String increaseTooltip;
  final VoidCallback onDecrease;
  final VoidCallback onIncrease;

  const _RevisionStepperRow({
    required this.label,
    required this.valueText,
    this.highlightBg,
    this.highlightBorder,
    this.highlightFg,
    required this.canDecrease,
    required this.canIncrease,
    required this.decreaseTooltip,
    required this.increaseTooltip,
    required this.onDecrease,
    required this.onIncrease,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 8),
          _MenuStepperButton(
            icon: Symbols.remove_rounded,
            tooltip: decreaseTooltip,
            enabled: canDecrease,
            onTap: onDecrease,
          ),
          const SizedBox(width: 4),
          Container(
            constraints: const BoxConstraints(minWidth: 44),
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            decoration: BoxDecoration(
              color: highlightBg ?? colorScheme.surface.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color:
                    highlightBorder ??
                    colorScheme.outlineVariant.withValues(alpha: 0.35),
                width: 1,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              valueText,
              style: textTheme.labelMedium?.copyWith(
                fontFamily: 'GoogleSansFlex',
                fontWeight: FontWeight.w700,
                color: highlightFg ?? colorScheme.onSurface,
              ),
            ),
          ),
          const SizedBox(width: 4),
          _MenuStepperButton(
            icon: Symbols.add_rounded,
            tooltip: increaseTooltip,
            enabled: canIncrease,
            onTap: onIncrease,
          ),
        ],
      ),
    );
  }
}

class _MenuStepperButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTap;

  const _MenuStepperButton({
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: enabled ? onTap : null,
          child: Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: enabled
                  ? colorScheme.onSurface.withValues(alpha: 0.08)
                  : colorScheme.onSurface.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Icon(
              icon,
              size: 15,
              color: enabled
                  ? colorScheme.onSurface
                  : colorScheme.onSurface.withValues(alpha: 0.35),
            ),
          ),
        ),
      ),
    );
  }
}
