import 'dart:math' as math;

import 'package:zeta/core/core.dart';
import 'package:material_ui/material_ui.dart';

import '../../../models/pomodoro.dart';
import 'pomodoro_chart_canvas.dart';
import 'pomodoro_formatters.dart';

/// Hero stat widget displaying large total focus time, label, and detailed period breakdown chips.
class PomodoroHeroStat extends StatelessWidget {
  final ChartRange range;
  final int offset;
  final List<PomodoroSessionLog> sessionLog;

  const PomodoroHeroStat({
    super.key,
    required this.range,
    required this.offset,
    required this.sessionLog,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;
    final now = DateTime.now();
    final todayStr = toLocalDateStr(now);

    int minutesToDisplay = 0;
    String subtitle = 'focus today';

    int? peakDayMinutes;

    if (range == ChartRange.day) {
      final target = now.add(Duration(days: offset));
      final ds = toLocalDateStr(target);
      final entries = sessionLog.where(
        (e) =>
            toLocalDateStr(
                  DateTime.fromMillisecondsSinceEpoch(e.completedAt),
                ) ==
                ds &&
            e.mode == PomodoroMode.focus,
      );
      minutesToDisplay = entries.fold<int>(0, (sum, e) => sum + e.minutes);
      subtitle = ds == todayStr ? 'focus today' : 'focus recorded';
    } else if (range == ChartRange.week) {
      if (offset == 0) {
        final targetEndDay = DateTime(now.year, now.month, now.day);
        final startMs = DateTime(
          targetEndDay.year,
          targetEndDay.month,
          targetEndDay.day,
        ).subtract(const Duration(days: 6)).millisecondsSinceEpoch;
        final endMs = DateTime(
          targetEndDay.year,
          targetEndDay.month,
          targetEndDay.day,
          23,
          59,
          59,
        ).millisecondsSinceEpoch;

        final entries = sessionLog.where(
          (e) =>
              e.mode == PomodoroMode.focus &&
              e.completedAt >= startMs &&
              e.completedAt <= endMs,
        );
        final totalPeriodMinutes = entries.fold<int>(0, (sum, e) => sum + e.minutes);
        minutesToDisplay = (totalPeriodMinutes / 7).round();
        subtitle = '/ day';

        int maxDayMins = 0;
        for (int i = 0; i < 7; i++) {
          final d = targetEndDay.subtract(Duration(days: 6 - i));
          final ds = toLocalDateStr(d);
          final dayMins = sessionLog
              .where(
                (e) =>
                    toLocalDateStr(
                          DateTime.fromMillisecondsSinceEpoch(e.completedAt),
                        ) ==
                        ds &&
                    e.mode == PomodoroMode.focus,
              )
              .fold<int>(0, (s, e) => s + e.minutes);
          maxDayMins = math.max(maxDayMins, dayMins);
        }
        peakDayMinutes = maxDayMins;
      } else {
        final startOfWeek = now
            .subtract(Duration(days: now.weekday % 7))
            .add(Duration(days: offset * 7));
        final endOfWeek = startOfWeek.add(const Duration(days: 6));
        final entries = sessionLog.where((e) {
          final d = DateTime.fromMillisecondsSinceEpoch(e.completedAt);
          return !d.isBefore(
                DateTime(startOfWeek.year, startOfWeek.month, startOfWeek.day),
              ) &&
              !d.isAfter(
                DateTime(
                  endOfWeek.year,
                  endOfWeek.month,
                  endOfWeek.day,
                  23,
                  59,
                  59,
                ),
              ) &&
              e.mode == PomodoroMode.focus;
        });
        final totalPeriodMinutes = entries.fold<int>(0, (sum, e) => sum + e.minutes);
        minutesToDisplay = (totalPeriodMinutes / 7).round();
        subtitle = '/ day';

        int maxDayMins = 0;
        for (int i = 0; i < 7; i++) {
          final d = DateTime(
            startOfWeek.year,
            startOfWeek.month,
            startOfWeek.day + i,
          );
          final ds = toLocalDateStr(d);
          final dayMins = sessionLog
              .where(
                (e) =>
                    toLocalDateStr(
                          DateTime.fromMillisecondsSinceEpoch(e.completedAt),
                        ) ==
                        ds &&
                    e.mode == PomodoroMode.focus,
              )
              .fold<int>(0, (s, e) => s + e.minutes);
          maxDayMins = math.max(maxDayMins, dayMins);
        }
        peakDayMinutes = maxDayMins;
      }
    } else if (range == ChartRange.month) {
      if (offset == 0) {
        final targetEndDay = DateTime(now.year, now.month, now.day);
        final startMs = DateTime(
          targetEndDay.year,
          targetEndDay.month,
          targetEndDay.day,
        ).subtract(const Duration(days: 27)).millisecondsSinceEpoch;
        final endMs = DateTime(
          targetEndDay.year,
          targetEndDay.month,
          targetEndDay.day,
          23,
          59,
          59,
        ).millisecondsSinceEpoch;

        final entries = sessionLog.where(
          (e) =>
              e.mode == PomodoroMode.focus &&
              e.completedAt >= startMs &&
              e.completedAt <= endMs,
        );
        final totalPeriodMinutes = entries.fold<int>(0, (sum, e) => sum + e.minutes);
        minutesToDisplay = (totalPeriodMinutes / 28).round();
        subtitle = '/ day';
      } else {
        final target = DateTime(now.year, now.month + offset, 1);
        final lastDay = DateTime(target.year, target.month + 1, 0).day;
        final entries = sessionLog.where((e) {
          final d = DateTime.fromMillisecondsSinceEpoch(e.completedAt);
          return d.year == target.year &&
              d.month == target.month &&
              e.mode == PomodoroMode.focus;
        });
        final totalPeriodMinutes = entries.fold<int>(0, (sum, e) => sum + e.minutes);
        minutesToDisplay = (totalPeriodMinutes / lastDay).round();
        subtitle = '/ day';
      }
    } else if (range == ChartRange.year) {
      if (offset == 0) {
        final targetEndMonth = DateTime(now.year, now.month, 1);
        final startMonth = DateTime(
          targetEndMonth.year,
          targetEndMonth.month - 11,
          1,
        );
        final endMonth = DateTime(
          targetEndMonth.year,
          targetEndMonth.month + 1,
          0,
          23,
          59,
          59,
        );

        final entries = sessionLog.where((e) {
          if (e.mode != PomodoroMode.focus) return false;
          final d = DateTime.fromMillisecondsSinceEpoch(e.completedAt);
          return !d.isBefore(startMonth) && !d.isAfter(endMonth);
        });
        final totalPeriodMinutes = entries.fold<int>(0, (sum, e) => sum + e.minutes);
        minutesToDisplay = (totalPeriodMinutes / 365).round();
        subtitle = '/ day';
      } else {
        final targetYear = now.year + offset;
        final entries = sessionLog.where((e) {
          final d = DateTime.fromMillisecondsSinceEpoch(e.completedAt);
          return d.year == targetYear && e.mode == PomodoroMode.focus;
        });
        final totalPeriodMinutes = entries.fold<int>(0, (sum, e) => sum + e.minutes);
        final daysCount =
            (DateTime(
              targetYear,
              12,
              31,
            ).difference(DateTime(targetYear, 1, 1)).inDays +
            1);
        minutesToDisplay = (totalPeriodMinutes / daysCount).round();
        subtitle = '/ day';
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              formatDuration(minutesToDisplay),
              style: textTheme.displaySmall?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -1.0,
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              subtitle,
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        if (peakDayMinutes != null && peakDayMinutes > 0) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 8,
            children: [
              _StatChip(
                icon: Icons.bolt_rounded,
                label: 'Peak',
                value: formatDuration(peakDayMinutes),
                backgroundColor: colorScheme.tertiary,
                textColor: colorScheme.onTertiary,
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _StatChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color backgroundColor;
  final Color textColor;

  const _StatChip({
    required this.icon,
    required this.label,
    required this.value,
    required this.backgroundColor,
    required this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: textColor),
          const SizedBox(width: 5),
          Text(
            '$label: ',
            style: textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w500,
              color: textColor.withValues(alpha: 0.8),
            ),
          ),
          Text(
            value,
            style: textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }
}
