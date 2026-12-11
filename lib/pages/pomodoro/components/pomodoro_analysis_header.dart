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
/// - Connected 5-pill range selector `[D, W, M, 3M, Y]` (shows short labels
///   when unselected and full label when selected)
/// - Animated period title (`Today`, `Dec 5–11`, `Nov 11–Dec 11`, `Sep–Dec`, `This year`)
/// - Narrow-medium `M3EButtonGroup` navigation controls (`<`, `>`, reset)
class PomodoroAnalysisHeader extends StatelessWidget {
  final ChartRange range;
  final int offset;
  final ValueChanged<ChartRange> onRangeChanged;
  final ValueChanged<int> onOffsetChanged;
  final bool isSplitPane;

  const PomodoroAnalysisHeader({
    super.key,
    required this.range,
    required this.offset,
    required this.onRangeChanged,
    required this.onOffsetChanged,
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

  Widget _buildRangeButtonGroup(
    ColorScheme colorScheme,
    Color unselectedBg,
    bool isCompact,
  ) {
    return M3EButtonGroup(
      type: M3EButtonGroupType.connected,
      size: M3EButtonSize.custom(height: 40),
      overflow: M3EButtonGroupOverflow.scroll,
      neighborSquish: true,
      expandedRatio: 1.25,
      haptic: M3EHapticFeedback.medium,
      selectedIndex: range.index,
      onSelectedIndexChanged: (idx) {
        if (idx != null && idx != range.index) {
          onRangeChanged(ChartRange.values[idx]);
        }
      },
      actions: ChartRange.values.map((r) {
        final isSelected = range == r;
        return M3EButtonGroupAction(
          label: Text(isSelected ? r.fullLabel : r.shortLabel),
          decoration: M3EButtonDecoration(
            backgroundColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.selected)) {
                return colorScheme.primary;
              }
              return unselectedBg;
            }),
            foregroundColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.selected)) {
                return colorScheme.onPrimary;
              }
              return isCompact
                  ? colorScheme.onTertiaryContainer
                  : colorScheme.onSurfaceVariant;
            }),
          ),
        );
      }).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;
    final now = DateTime.now();
    final sizeClass = ZetaWindowSizeClass.of(context);
    final isCompact = sizeClass.isMedium || sizeClass.isCompact;

    final unselectedBg = isCompact
        ? colorScheme.tertiaryContainer.withValues(alpha: 0.5)
        : colorScheme.surfaceContainerLowest.withValues(alpha: 0.5);
    final periodTitle = formatPeriodTitle(range, offset, now);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ─── Connected 5-Segment Pill Selector [D W M 3M Y] ──────────────
        if (isSplitPane)
          Center(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: _buildRangeButtonGroup(colorScheme, unselectedBg, isCompact),
            ),
          )
        else
          SizedBox(
            width: double.infinity,
            child: _buildRangeButtonGroup(colorScheme, unselectedBg, isCompact),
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
                  minWidth: 42,
                  icon: const Icon(
                    Icons.chevron_left_rounded,
                    size: 25,
                  ),
                ),
                M3EButtonGroupAction(
                  decoration: M3EButtonDecoration.styleFrom(
                    backgroundColor: unselectedBg,
                    foregroundColor: offset < 0
                        ? colorScheme.onSurface
                        : colorScheme.onSurface.withValues(alpha: 0.34),
                  ),
                  minWidth: 42,
                  icon: const Icon(
                    Icons.chevron_right_rounded,
                    size: 25,
                  ),
                ),
                M3EButtonGroupAction(
                  decoration: M3EButtonDecoration.styleFrom(
                    backgroundColor: unselectedBg,
                    foregroundColor: offset != 0
                        ? colorScheme.onSurface
                        : colorScheme.onSurface.withValues(alpha: 0.34),
                  ),
                  minWidth: 42,
                  icon: const Icon(
                    Icons.history_rounded,
                    size: 23,
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
