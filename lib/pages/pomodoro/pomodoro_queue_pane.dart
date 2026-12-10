import 'package:zeta/core/core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:material_3_expressive/material_3_expressive.dart';

import '../../models/pomodoro.dart';
import '../../providers/pomodoro_provider.dart';
import '../../components/zeta_empty_state.dart';
import 'components/pomodoro_settings_sheet.dart';
import 'components/pomodoro_queue_item_tile.dart';

class PomodoroQueuePane extends StatelessWidget {
  final bool isSplitPane;
  final double topInset;

  const PomodoroQueuePane({
    super.key,
    this.isSplitPane = false,
    this.topInset = 0.0,
  });

  @override
  Widget build(BuildContext context) {
    final queue = context.select<PomodoroProvider, List<PomodoroSessionItem>>((p) => p.queue);
    final activeIndex = context.select<PomodoroProvider, int>((p) => p.activeQueueIndex);
    final settings = context.select<PomodoroProvider, PomodoroSettings>((p) => p.settings);
    final isRunning = context.select<PomodoroProvider, bool>((p) => p.isRunning);
    final provider = context.read<PomodoroProvider>();

    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;

    return SingleChildScrollView(
      padding: EdgeInsets.only(
        left: isSplitPane ? 20 : 16,
        right: isSplitPane ? 20 : 16,
        top: 16 + topInset,
        bottom: 80,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ─── Header: "Up next" & Configure Cycle Button ───────────
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  'Up next',
                  style: textTheme.headlineSmall?.copyWith(
                    fontFamily: 'GoogleSansFlex',
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                    color: colorScheme.onSurface,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              M3EIconButton(
                icon: const Icon(Icons.tune_rounded),
                tooltip: 'Cycle settings',
                variant: M3EIconButtonVariant.filled,
                width: M3EIconButtonWidth.wide,
                onPressed: () => PomodoroSettingsSheet.show(context),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // ─── Sub-header: Session Count & Skip Breaks Switch ───────
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  queue.isEmpty
                      ? 'No sessions'
                      : 'Session ${activeIndex + 1} of ${queue.length}',
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  provider.updateSettings(
                    settings.copyWith(skipBreaks: !settings.skipBreaks),
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Skip breaks',
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(width: 8),
                      M3ESwitch(
                        value: settings.skipBreaks,
                        selectedIcon: const Icon(Icons.check_rounded),
                        unselectedIcon: const Icon(Icons.close_rounded),
                        onChanged: (val) {
                          provider.updateSettings(
                            settings.copyWith(skipBreaks: val),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // ─── Queue List using M3ESegmentedColumn & PomodoroQueueItemTile ──
          if (queue.isEmpty)
            ZetaEmptyState.pomodoro(
              title: 'No sessions in cycle',
              subtitle:
                  'Start a new pomodoro session to populate the focus cycle.',
              size: ZetaEmptyStateSize.compact,
            )
          else
            M3EList(
              itemCount: queue.length,
              gap: 3,
              colorBuilder: (idx) {
                return idx == activeIndex
                    ? colorScheme.tertiary
                    : colorScheme.surfaceContainerLowest.withValues(alpha: 0.7);
              },
              borderRadiusBuilder: (idx, position) {
                if (idx == activeIndex) {
                  return BorderRadius.circular(100);
                }
                return calculateCardRadius(
                  position: position,
                  outerRadius: M3EListCardListTheme.defaultOuterRadius,
                  innerRadius: M3EListCardListTheme.defaultInnerRadius,
                );
              },
              onTap: (idx) {
                if (idx != activeIndex) {
                  provider.jumpToSession(idx);
                }
              },
              itemBuilder: (context, idx) {
                final item = queue[idx];
                final isActive = idx == activeIndex;

                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: PomodoroQueueItemTile(
                    item: item,
                    isActive: isActive,
                    isPast: idx < activeIndex,
                    isRunning: isRunning,
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
