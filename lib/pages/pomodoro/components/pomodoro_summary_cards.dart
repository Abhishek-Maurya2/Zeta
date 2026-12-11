import 'package:zeta/core/core.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../../../models/pomodoro.dart';
import 'pomodoro_chart_canvas.dart';

/// Row of 3 summary cards: Total Focus, Sessions Done, and Active Days.
/// Uses [M3EShapeContainer] for expressive shape iconography.
/// Filters data based on the selected [ChartRange] and [offset].
class PomodoroSummaryCards extends StatelessWidget {
  final List<PomodoroSessionLog> sessionLog;
  final ChartRange range;
  final int offset;

  const PomodoroSummaryCards({
    super.key,
    required this.sessionLog,
    required this.range,
    required this.offset,
  });

  static String formatDuration(int minutes) {
    if (minutes <= 0) return '0m';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (h > 0 && m > 0) return '${h}h ${m}m';
    if (h > 0) return '${h}h';
    return '${m}m';
  }

  static String toLocalDateStr(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Returns the filtered list of focus sessions for the selected period.
  List<PomodoroSessionLog> _filteredFocusSessions() {
    final now = DateTime.now();
    final focusSessions =
        sessionLog.where((e) => e.mode == PomodoroMode.focus);

    switch (range) {
      case ChartRange.day:
        final target = now.add(Duration(days: offset));
        final ds = toLocalDateStr(target);
        return focusSessions.where((e) {
          final d = DateTime.fromMillisecondsSinceEpoch(e.completedAt);
          return toLocalDateStr(d) == ds;
        }).toList();

      case ChartRange.week:
        if (offset == 0) {
          // Rolling 7 days ending today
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
          return focusSessions
              .where(
                (e) => e.completedAt >= startMs && e.completedAt <= endMs,
              )
              .toList();
        } else {
          // Previous calendar week (Sun-Sat)
          final startOfWeek = now
              .subtract(Duration(days: now.weekday % 7))
              .add(Duration(days: offset * 7));
          final endOfWeek = startOfWeek.add(const Duration(days: 6));
          final startMs = DateTime(
            startOfWeek.year,
            startOfWeek.month,
            startOfWeek.day,
          ).millisecondsSinceEpoch;
          final endMs = DateTime(
            endOfWeek.year,
            endOfWeek.month,
            endOfWeek.day,
            23,
            59,
            59,
          ).millisecondsSinceEpoch;
          return focusSessions
              .where(
                (e) => e.completedAt >= startMs && e.completedAt <= endMs,
              )
              .toList();
        }

      case ChartRange.month:
        if (offset == 0) {
          // Rolling 31 days ending today
          final targetEndDay = DateTime(now.year, now.month, now.day);
          final startMs = DateTime(
            targetEndDay.year,
            targetEndDay.month,
            targetEndDay.day,
          ).subtract(const Duration(days: 30)).millisecondsSinceEpoch;
          final endMs = DateTime(
            targetEndDay.year,
            targetEndDay.month,
            targetEndDay.day,
            23,
            59,
            59,
          ).millisecondsSinceEpoch;
          return focusSessions
              .where(
                (e) => e.completedAt >= startMs && e.completedAt <= endMs,
              )
              .toList();
        } else {
          // Previous calendar month
          final target = DateTime(now.year, now.month + offset, 1);
          return focusSessions.where((e) {
            final d = DateTime.fromMillisecondsSinceEpoch(e.completedAt);
            return d.year == target.year && d.month == target.month;
          }).toList();
        }

      case ChartRange.threeMonths:
        if (offset == 0) {
          final targetEndDay = DateTime(now.year, now.month, now.day);
          final startMs = DateTime(
            targetEndDay.year,
            targetEndDay.month,
            targetEndDay.day,
          ).subtract(const Duration(days: 90)).millisecondsSinceEpoch;
          final endMs = DateTime(
            targetEndDay.year,
            targetEndDay.month,
            targetEndDay.day,
            23,
            59,
            59,
          ).millisecondsSinceEpoch;
          return focusSessions
              .where(
                (e) => e.completedAt >= startMs && e.completedAt <= endMs,
              )
              .toList();
        } else {
          final endMonth = DateTime(now.year, now.month + offset * 3, 1);
          final lastDay = DateTime(endMonth.year, endMonth.month + 1, 0);
          final startMonth = DateTime(endMonth.year, endMonth.month - 2, 1);
          final startMs = startMonth.millisecondsSinceEpoch;
          final endMs = DateTime(
            lastDay.year,
            lastDay.month,
            lastDay.day,
            23,
            59,
            59,
          ).millisecondsSinceEpoch;
          return focusSessions
              .where(
                (e) => e.completedAt >= startMs && e.completedAt <= endMs,
              )
              .toList();
        }

      case ChartRange.year:
        if (offset == 0) {
          // Rolling 12 months ending at current month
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
          return focusSessions.where((e) {
            final d = DateTime.fromMillisecondsSinceEpoch(e.completedAt);
            return !d.isBefore(startMonth) && !d.isAfter(endMonth);
          }).toList();
        } else {
          // Previous calendar year
          final targetYear = now.year + offset;
          return focusSessions.where((e) {
            final d = DateTime.fromMillisecondsSinceEpoch(e.completedAt);
            return d.year == targetYear;
          }).toList();
        }
    }
  }

  static String _monthName(int month) {
    const months = [
      '',
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return month >= 1 && month <= 12 ? months[month] : '';
  }

  String _periodLabel() {
    final now = DateTime.now();
    final todayStr = toLocalDateStr(now);
    final yesterdayStr = toLocalDateStr(now.subtract(const Duration(days: 1)));

    switch (range) {
      case ChartRange.day:
        final target = now.add(Duration(days: offset));
        final ds = toLocalDateStr(target);
        if (ds == todayStr) return 'Today';
        if (ds == yesterdayStr) return 'Yesterday';
        return '${target.day} ${_monthName(target.month)}';

      case ChartRange.week:
        if (offset == 0) return 'This week';
        if (offset == -1) return 'Last week';
        final startOfWeek = now
            .subtract(Duration(days: now.weekday % 7))
            .add(Duration(days: offset * 7));
        final endOfWeek = startOfWeek.add(const Duration(days: 6));
        return '${startOfWeek.day} ${_monthName(startOfWeek.month)} - ${endOfWeek.day} ${_monthName(endOfWeek.month)}';

      case ChartRange.month:
        if (offset == 0) return 'Last 31 days';
        final target = DateTime(now.year, now.month + offset, 1);
        return '${_monthName(target.month)} ${target.year}';

      case ChartRange.threeMonths:
        if (offset == 0) return 'Last 3 months';
        final endMonth = DateTime(now.year, now.month + offset * 3, 1);
        final startMonth = DateTime(endMonth.year, endMonth.month - 2, 1);
        return '${_monthName(startMonth.month)}–${_monthName(endMonth.month)} ${endMonth.year}';

      case ChartRange.year:
        if (offset == 0) return 'This year';
        return '${now.year + offset}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;

    final filteredSessions = _filteredFocusSessions();
    final totalFocusMinutes = filteredSessions.fold<int>(
      0,
      (sum, e) => sum + e.minutes,
    );
    final totalSessionsCount = filteredSessions.length;

    // Contextual label and value for the third card
    final String activeDaysLabel;
    final String activeDaysValue;
    if (range == ChartRange.day) {
      activeDaysLabel = 'Hours Active';
      final hoursSet = <int>{};
      for (final e in filteredSessions) {
        final d = DateTime.fromMillisecondsSinceEpoch(e.completedAt);
        hoursSet.add(d.hour);
      }
      activeDaysValue = '${hoursSet.length}h';
    } else {
      activeDaysLabel = 'Active Days';
      final daysSet = <String>{};
      for (final e in filteredSessions) {
        daysSet.add(
          toLocalDateStr(DateTime.fromMillisecondsSinceEpoch(e.completedAt)),
        );
      }
      activeDaysValue = '${daysSet.length} days';
    }

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    // Range-aware average for the first card (replaces redundant Total Focus)
    final String avgLabel;
    final int avgMinutes;
    switch (range) {
      case ChartRange.day:
        avgLabel = 'Avg / session';
        avgMinutes = totalSessionsCount > 0
            ? (totalFocusMinutes / totalSessionsCount).round()
            : 0;
      case ChartRange.week:
        avgLabel = 'Daily avg';
        avgMinutes = (totalFocusMinutes / 7).round();
      case ChartRange.month:
        avgLabel = 'Daily avg';
        final now = DateTime.now();
        final daysInMonth = offset == 0
            ? 31
            : DateTime(now.year, now.month + offset + 1, 0).day;
        avgMinutes = daysInMonth > 0
            ? (totalFocusMinutes / daysInMonth).round()
            : 0;
      case ChartRange.threeMonths:
        avgLabel = 'Daily avg';
        final now = DateTime.now();
        final int daysCount;
        if (offset == 0) {
          daysCount = 91;
        } else {
          final endMonth = DateTime(now.year, now.month + offset * 3, 1);
          final lastDay = DateTime(endMonth.year, endMonth.month + 1, 0);
          final startMonth = DateTime(endMonth.year, endMonth.month - 2, 1);
          daysCount = lastDay.difference(startMonth).inDays + 1;
        }
        avgMinutes = daysCount > 0
            ? (totalFocusMinutes / daysCount).round()
            : 0;
      case ChartRange.year:
        avgLabel = 'Monthly avg';
        final now = DateTime.now();
        final monthsCount = offset == 0 ? now.month : 12;
        avgMinutes = monthsCount > 0
            ? (totalFocusMinutes / monthsCount).round()
            : 0;
    }

    final totalFocusCard = _buildSummaryCard(
      context: context,
      backgroundColor: colorScheme.primaryContainer,
      foregroundColor: colorScheme.onPrimaryContainer,
      shapeKind: M3EShapeKind.cookie4Sided,
      icon: Icons.timer_rounded,
      value: formatDuration(avgMinutes),
      label: avgLabel,
    );

    final sessionsDoneCard = _buildSummaryCard(
      context: context,
      backgroundColor: colorScheme.surfaceContainerLowest,
      foregroundColor: colorScheme.onSurface,
      shapeKind: M3EShapeKind.clover8Leaf,
      icon: Icons.checklist_rounded,
      value: '$totalSessionsCount',
      label: 'Sessions Done',
    );

    final activeDaysCard = _buildSummaryCard(
      context: context,
      backgroundColor: colorScheme.secondaryContainer,
      foregroundColor: colorScheme.onSecondaryContainer,
      shapeKind: M3EShapeKind.gem,
      icon: Icons.calendar_today_rounded,
      value: activeDaysValue,
      label: activeDaysLabel,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Period label
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            _periodLabel(),
            style: textTheme.titleSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            final isNarrow = constraints.maxWidth < 360 || textScale > 1.2;
            if (!isNarrow) {
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: totalFocusCard),
                    const SizedBox(width: 10),
                    Expanded(child: sessionsDoneCard),
                    const SizedBox(width: 10),
                    Expanded(child: activeDaysCard),
                  ],
                ),
              );
            }

            if (constraints.maxWidth >= 240 && textScale <= 1.6) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: totalFocusCard),
                        const SizedBox(width: 10),
                        Expanded(child: sessionsDoneCard),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  activeDaysCard,
                ],
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                totalFocusCard,
                const SizedBox(height: 10),
                sessionsDoneCard,
                const SizedBox(height: 10),
                activeDaysCard,
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildSummaryCard({
    required BuildContext context,
    required Color backgroundColor,
    required Color foregroundColor,
    required M3EShapeKind shapeKind,
    required IconData icon,
    required String value,
    required String label,
  }) {
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.12),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          M3EShapeContainer(
            kind: shapeKind,
            width: 45,
            height: 45,
            color: foregroundColor,
            child: Center(
              child: Icon(
                icon,
                size: 25,
                color: backgroundColor,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: foregroundColor,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: textTheme.labelLarge?.copyWith(
              color: foregroundColor,
            ),
          ),
        ],
      ),
    );
  }
}
