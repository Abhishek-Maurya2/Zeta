import 'dart:math' as math;

import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zeta/core/core.dart';

import '../../../theme/breakpoints.dart';
import '../../../theme/motion_tokens.dart';
import '../../../utils/haptics.dart';
import 'pomodoro_chart_canvas.dart';
import 'pomodoro_formatters.dart';

/// Google Health-inspired top header for the Pomodoro analysis pane:
/// - Equal-width connected 5-pill range selector `[D, W, M, 3M, Y]` with
///   smooth M3E corner morphing
/// - Animated period title (`Today`, `Dec 5–11`, `Nov 11–Dec 11`, `Sep–Dec`, `This year`)
/// - Circular navigation controls (`<`, `>`, reset to current)
class PomodoroAnalysisHeader extends StatelessWidget {
  final ChartRange range;
  final int offset;
  final ValueChanged<ChartRange> onRangeChanged;
  final ValueChanged<int> onOffsetChanged;
  final VoidCallback? onOpenGoalSheet;
  final bool isSplitPane;

  const PomodoroAnalysisHeader({
    super.key,
    required this.range,
    required this.offset,
    required this.onRangeChanged,
    required this.onOffsetChanged,
    this.onOpenGoalSheet,
    this.isSplitPane = false,
  });

  static String formatPeriodTitle(
    ChartRange range,
    int offset,
    DateTime now,
  ) {
    const dayNames = ['', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final todayStr = toLocalDateStr(now);
    final yesterdayStr = toLocalDateStr(now.subtract(const Duration(days: 1)));

    switch (range) {
      case ChartRange.day:
        final target = now.add(Duration(days: offset));
        final ds = toLocalDateStr(target);
        if (ds == todayStr) return 'Today';
        if (ds == yesterdayStr) return 'Yesterday';
        return '${dayNames[target.weekday]}, ${monthName(target.month)} ${target.day}';

      case ChartRange.week:
        final DateTime start;
        final DateTime end;
        if (offset == 0) {
          end = DateTime(now.year, now.month, now.day);
          start = end.subtract(const Duration(days: 6));
        } else {
          start = now
              .subtract(Duration(days: now.weekday % 7))
              .add(Duration(days: offset * 7));
          end = start.add(const Duration(days: 6));
        }
        return _formatDateSpan(start, end);

      case ChartRange.month:
        if (offset == 0) {
          final end = DateTime(now.year, now.month, now.day);
          final start = end.subtract(const Duration(days: 30));
          return _formatDateSpan(start, end);
        }
        final target = DateTime(now.year, now.month + offset, 1);
        return target.year == now.year
            ? PomodoroChartCanvas.fullMonthName(target.month)
            : '${monthName(target.month)} ${target.year}';

      case ChartRange.threeMonths:
        if (offset == 0) {
          final end = DateTime(now.year, now.month, now.day);
          final start = end.subtract(const Duration(days: 90));
          return start.month == end.month
              ? monthName(end.month)
              : '${monthName(start.month)}–${monthName(end.month)}';
        }
        final endMonth = DateTime(now.year, now.month + offset * 3, 1);
        final startMonth = DateTime(endMonth.year, endMonth.month - 2, 1);
        final yearSuffix = endMonth.year != now.year ? ' ${endMonth.year}' : '';
        return '${monthName(startMonth.month)}–${monthName(endMonth.month)}$yearSuffix';

      case ChartRange.year:
        final targetYear = now.year + offset;
        return offset == 0 ? 'This year' : '$targetYear';
    }
  }

  static String _formatDateSpan(DateTime start, DateTime end) {
    if (start.month == end.month) {
      return '${monthName(start.month)} ${start.day}–${end.day}';
    }
    return '${monthName(start.month)} ${start.day}–${monthName(end.month)} ${end.day}';
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;
    final now = DateTime.now();
    final sizeClass = ZetaWindowSizeClass.of(context);
    final isCompact = sizeClass.isMedium || sizeClass.isCompact;

    final unselectedBg = isSplitPane
        ? colorScheme.surfaceContainerLowest.withValues(alpha: 0.55)
        : (isCompact
              ? colorScheme.secondaryContainer.withValues(alpha: 0.48)
              : colorScheme.surfaceContainerLowest);
    final periodTitle = formatPeriodTitle(range, offset, now);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ─── Connected 5-Segment Pill Selector [D W M 3M Y] ──────────────
        Row(
          children: List.generate(ChartRange.values.length, (i) {
            final r = ChartRange.values[i];
            final isSelected = range == r;
            final isFirst = i == 0;
            final isLast = i == ChartRange.values.length - 1;

            final borderRadius = isSelected
                ? BorderRadius.circular(22)
                : BorderRadius.horizontal(
                    left: Radius.circular(isFirst ? 22 : 8),
                    right: Radius.circular(isLast ? 22 : 8),
                  );

            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: isLast ? 0 : 4),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: borderRadius,
                    onTap: () {
                      if (!isSelected) {
                        ZetaHaptics.selection();
                        onRangeChanged(r);
                      }
                    },
                    child: AnimatedContainer(
                      duration: M3MotionDuration.medium1,
                      curve: M3MotionEasing.emphasized,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isSelected ? colorScheme.primary : unselectedBg,
                        borderRadius: borderRadius,
                      ),
                      child: AnimatedDefaultTextStyle(
                        duration: M3MotionDuration.short4,
                        style: (textTheme.labelLarge ?? const TextStyle())
                            .copyWith(
                              fontFamily: 'GoogleSansFlex',
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: isSelected
                                  ? colorScheme.onPrimary
                                  : colorScheme.onSurfaceVariant,
                            ),
                        child: Text(r.shortLabel),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
        ),

        const SizedBox(height: 20),

        // ─── Period Title & Navigation Controls ────────────────────────────
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: AnimatedSwitcher(
                duration: M3MotionDuration.medium1,
                switchInCurve: M3MotionEasing.emphasizedDecelerate,
                switchOutCurve: M3MotionEasing.emphasizedAccelerate,
                layoutBuilder: (currentChild, previousChildren) => Stack(
                  alignment: Alignment.centerLeft,
                  children: [...previousChildren, ?currentChild],
                ),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: child,
                ),
                child: Text(
                  periodTitle,
                  key: ValueKey('${range.name}_$offset'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleLarge?.copyWith(
                    fontFamily: 'GoogleSansFlex',
                    fontWeight: FontWeight.w500,
                    letterSpacing: -0.3,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            M3EButtonGroup(
              type: M3EButtonGroupType.standard,
              size: M3EButtonSize.md,
              spacing: 3,
              expandedRatio: 0.35,
              selectedIndex: null,
              onSelectedIndexChanged: (idx) {
                if (idx == 0) {
                  ZetaHaptics.light();
                  onOffsetChanged(offset - 1);
                } else if (idx == 1 && offset < 0) {
                  ZetaHaptics.light();
                  onOffsetChanged(math.min(0, offset + 1));
                } else if (idx == 2 && offset != 0) {
                  ZetaHaptics.light();
                  onOffsetChanged(0);
                }
              },
              actions: [
                M3EButtonGroupAction(
                  decoration: M3EButtonDecoration.styleFrom(
                    backgroundColor: unselectedBg,
                    foregroundColor: colorScheme.onSurface,
                  ),
                  minWidth: 36,
                  icon: const Icon(
                    Icons.chevron_left_rounded,
                    size: 22,
                  ),
                ),
                M3EButtonGroupAction(
                  decoration: M3EButtonDecoration.styleFrom(
                    backgroundColor: unselectedBg,
                    foregroundColor: offset < 0
                        ? colorScheme.onSurface
                        : colorScheme.onSurface.withValues(alpha: 0.34),
                  ),
                  minWidth: 36,
                  icon: const Icon(
                    Icons.chevron_right_rounded,
                    size: 22,
                  ),
                ),
                M3EButtonGroupAction(
                  decoration: M3EButtonDecoration.styleFrom(
                    backgroundColor: unselectedBg,
                    foregroundColor: offset != 0
                        ? colorScheme.onSurface
                        : colorScheme.onSurface.withValues(alpha: 0.34),
                  ),
                  minWidth: 36,
                  icon: const Icon(
                    Icons.history_rounded,
                    size: 19,
                  ),
                ),
              ],
            ),
            if (onOpenGoalSheet != null) ...[
              const SizedBox(width: 6),
              _NavCircleButton(
                icon: Icons.tune_rounded,
                iconSize: 19,
                tooltip: 'Set daily focus goal',
                backgroundColor: colorScheme.primaryContainer.withValues(
                  alpha: 0.72,
                ),
                iconColor: colorScheme.onPrimaryContainer,
                onPressed: () {
                  ZetaHaptics.light();
                  onOpenGoalSheet!();
                },
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _NavCircleButton extends StatelessWidget {
  final IconData icon;
  final double iconSize;
  final String tooltip;
  final Color backgroundColor;
  final Color iconColor;
  final VoidCallback? onPressed;

  const _NavCircleButton({
    required this.icon,
    this.iconSize = 22,
    required this.tooltip,
    required this.backgroundColor,
    required this.iconColor,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: backgroundColor,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Center(
              child: Icon(
                icon,
                size: iconSize,
                color: iconColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
