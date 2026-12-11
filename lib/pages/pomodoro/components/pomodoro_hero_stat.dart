import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:zeta/core/core.dart';

import '../../../models/pomodoro.dart';
import '../../../theme/motion_tokens.dart';
import 'pomodoro_chart_canvas.dart';
import 'pomodoro_formatters.dart';

/// Google Health-inspired hero metric section:
/// - Day view: total focus + `"of <goal> goal"`, motivational distance copy,
///   and an animated M3E gapped circular goal ring on the right.
/// - W / M / 3M / Y views: daily average + `"per day (avg)"` and a concise
///   goal-days-hit + total-focus summary line.
class PomodoroHeroStat extends StatelessWidget {
  final ChartRange range;
  final int offset;
  final List<PomodoroSessionLog> sessionLog;
  final int dailyGoalMinutes;

  const PomodoroHeroStat({
    super.key,
    required this.range,
    required this.offset,
    required this.sessionLog,
    this.dailyGoalMinutes = 60,
  });

  static ({DateTime start, DateTime end, int dayCount}) _periodBounds(
    ChartRange range,
    int offset,
    DateTime now,
  ) {
    final today = DateTime(now.year, now.month, now.day);

    switch (range) {
      case ChartRange.day:
        final target = today.add(Duration(days: offset));
        return (
          start: target,
          end: DateTime(target.year, target.month, target.day, 23, 59, 59),
          dayCount: 1,
        );

      case ChartRange.week:
        if (offset == 0) {
          final start = today.subtract(const Duration(days: 6));
          return (
            start: start,
            end: DateTime(today.year, today.month, today.day, 23, 59, 59),
            dayCount: 7,
          );
        }
        final startOfWeek = today
            .subtract(Duration(days: today.weekday % 7))
            .add(Duration(days: offset * 7));
        final endOfWeek = startOfWeek.add(const Duration(days: 6));
        return (
          start: startOfWeek,
          end: DateTime(
            endOfWeek.year,
            endOfWeek.month,
            endOfWeek.day,
            23,
            59,
            59,
          ),
          dayCount: 7,
        );

      case ChartRange.month:
        if (offset == 0) {
          final start = today.subtract(const Duration(days: 30));
          return (
            start: start,
            end: DateTime(today.year, today.month, today.day, 23, 59, 59),
            dayCount: 31,
          );
        }
        final first = DateTime(now.year, now.month + offset, 1);
        final lastDay = DateTime(first.year, first.month + 1, 0);
        return (
          start: first,
          end: DateTime(lastDay.year, lastDay.month, lastDay.day, 23, 59, 59),
          dayCount: lastDay.day,
        );

      case ChartRange.threeMonths:
        if (offset == 0) {
          final start = today.subtract(const Duration(days: 90));
          return (
            start: start,
            end: DateTime(today.year, today.month, today.day, 23, 59, 59),
            dayCount: 91,
          );
        }
        final endMonth = DateTime(now.year, now.month + offset * 3, 1);
        final lastDay = DateTime(endMonth.year, endMonth.month + 1, 0);
        final startMonth = DateTime(endMonth.year, endMonth.month - 2, 1);
        final days = lastDay.difference(startMonth).inDays + 1;
        return (
          start: startMonth,
          end: DateTime(lastDay.year, lastDay.month, lastDay.day, 23, 59, 59),
          dayCount: days,
        );

      case ChartRange.year:
        if (offset == 0) {
          final start = DateTime(now.year, now.month - 11, 1);
          final end = DateTime(today.year, today.month, today.day, 23, 59, 59);
          final days = today.difference(start).inDays + 1;
          return (start: start, end: end, dayCount: math.max(1, days));
        }
        final targetYear = now.year + offset;
        final start = DateTime(targetYear, 1, 1);
        final end = DateTime(targetYear, 12, 31, 23, 59, 59);
        final days = DateTime(targetYear, 12, 31).difference(start).inDays + 1;
        return (start: start, end: end, dayCount: days);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;
    final now = DateTime.now();

    final bounds = _periodBounds(range, offset, now);
    final startMs = bounds.start.millisecondsSinceEpoch;
    final endMs = bounds.end.millisecondsSinceEpoch;

    // Sum per-day focus within the period
    final dayTotals = <String, int>{};
    int totalPeriodMinutes = 0;
    for (final e in sessionLog) {
      if (e.mode != PomodoroMode.focus) continue;
      if (e.completedAt >= startMs && e.completedAt <= endMs) {
        totalPeriodMinutes += e.minutes;
        final ds = toLocalDateStr(
          DateTime.fromMillisecondsSinceEpoch(e.completedAt),
        );
        dayTotals[ds] = (dayTotals[ds] ?? 0) + e.minutes;
      }
    }

    final int goalDaysHit = dailyGoalMinutes > 0
        ? dayTotals.values.where((m) => m >= dailyGoalMinutes).length
        : 0;

    final int heroMinutes;
    final String inlineContext;
    final String insightText;

    if (range == ChartRange.day) {
      heroMinutes = totalPeriodMinutes;
      inlineContext = dailyGoalMinutes > 0
          ? 'of ${formatDuration(dailyGoalMinutes)} goal'
          : 'focused';

      if (dailyGoalMinutes <= 0) {
        insightText = totalPeriodMinutes > 0
            ? 'Total focus recorded for this day.'
            : (offset == 0
                  ? 'Start a focus session to build momentum today.'
                  : 'No focus recorded on this day.');
      } else if (totalPeriodMinutes >= dailyGoalMinutes) {
        final surplus = totalPeriodMinutes - dailyGoalMinutes;
        insightText = surplus > 0
            ? 'You hit your daily goal (+${formatDuration(surplus)}).'
            : 'You hit your daily goal!';
      } else {
        final remaining = dailyGoalMinutes - totalPeriodMinutes;
        insightText = offset == 0
            ? "You're ${formatDuration(remaining)} away from hitting your daily goal."
            : 'You were ${formatDuration(remaining)} away from hitting your daily goal.';
      }
    } else {
      heroMinutes = bounds.dayCount > 0
          ? (totalPeriodMinutes / bounds.dayCount).round()
          : 0;
      inlineContext = 'per day (avg)';

      if (goalDaysHit > 0) {
        final dayWord = goalDaysHit == 1 ? 'day' : 'days';
        final soFar = offset == 0 ? ' so far' : '';
        insightText =
            'You hit your goal on $goalDaysHit $dayWord$soFar, and focused a total of ${formatDuration(totalPeriodMinutes)}.';
      } else if (totalPeriodMinutes > 0) {
        insightText = offset == 0
            ? "You haven't hit your goal yet. You focused a total of ${formatDuration(totalPeriodMinutes)} so far."
            : "You didn't hit your goal. You focused a total of ${formatDuration(totalPeriodMinutes)}.";
      } else {
        insightText =
            "You didn't hit your goal. You focused a total of 0m.";
      }
    }

    final isLight = colorScheme.brightness == Brightness.light;
    final successColors = SuccessColors.fromColorScheme(
      colorScheme,
      harmonizeWith: colorScheme.primary,
    );
    final goalMet = dailyGoalMinutes > 0 && totalPeriodMinutes >= dailyGoalMinutes;
    final ringActiveColor = goalMet ? successColors.success : colorScheme.tertiary;
    final ringTrackColor = (goalMet
            ? successColors.successContainer
            : colorScheme.tertiaryContainer)
        .withValues(alpha: isLight ? 0.7 : 0.45);

    final double dayProgress = (range == ChartRange.day && dailyGoalMinutes > 0)
        ? (totalPeriodMinutes / dailyGoalMinutes).clamp(0.0, 1.0)
        : 0.0;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedSwitcher(
                duration: M3MotionDuration.medium1,
                switchInCurve: M3MotionEasing.emphasizedDecelerate,
                switchOutCurve: M3MotionEasing.emphasizedAccelerate,
                layoutBuilder: (currentChild, previousChildren) => Stack(
                  alignment: Alignment.centerLeft,
                  children: [...previousChildren, ?currentChild],
                ),
                child: Wrap(
                  key: ValueKey('${range.name}_${offset}_$heroMinutes'),
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 4,
                  runSpacing: 2,
                  children: [
                    Text(
                      formatDuration(heroMinutes),
                      style: TextStyle(
                        fontFamily: 'GoogleSansFlex',
                        fontSize: 38,
                        height: 1.05,
                        letterSpacing: -0.8,
                        wordSpacing: -18.0,
                        color: colorScheme.onSurface,
                        fontVariations: const [
                          FontVariation('wght', 650),
                          FontVariation('ROND', 80),
                        ],
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        inlineContext,
                        style: textTheme.titleSmall?.copyWith(
                          fontFamily: 'GoogleSansFlex',
                          fontWeight: FontWeight.w500,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                insightText,
                style: textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
        if (range == ChartRange.day) ...[
          const SizedBox(width: 14),
          TweenAnimationBuilder<double>(
            tween: Tween<double>(end: dayProgress),
            duration: M3MotionDuration.long1,
            curve: M3MotionEasing.emphasizedDecelerate,
            builder: (context, animatedProgress, _) {
              return SizedBox(
                width: 56,
                height: 56,
                child: CustomPaint(
                  painter: _GoalRingPainter(
                    progress: animatedProgress,
                    activeColor: ringActiveColor,
                    trackColor: ringTrackColor,
                  ),
                  child: Center(
                    child: Icon(
                      totalPeriodMinutes >= dailyGoalMinutes &&
                              dailyGoalMinutes > 0
                          ? Icons.check_rounded
                          : Icons.timer_rounded,
                      size: 22,
                      color: ringActiveColor,
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}

class _GoalRingPainter extends CustomPainter {
  final double progress;
  final Color activeColor;
  final Color trackColor;

  _GoalRingPainter({
    required this.progress,
    required this.activeColor,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 6.5;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = trackColor
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final activePaint = Paint()
      ..color = activeColor
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const startAngle = -math.pi / 2;
    final clamped = progress.clamp(0.0, 1.0);

    if (clamped <= 0.005) {
      canvas.drawCircle(center, radius, trackPaint);
      return;
    }

    if (clamped >= 0.995) {
      canvas.drawCircle(center, radius, activePaint);
      return;
    }

    // M3E gapped progress ring: clean gap between active arc and remaining track
    const gapRadians = 0.24;
    final activeSweep = (2 * math.pi * clamped).clamp(
      0.04,
      2 * math.pi - gapRadians * 2,
    );
    final trackStart = startAngle + activeSweep + gapRadians;
    final trackSweep = math.max(
      0.0,
      2 * math.pi - activeSweep - gapRadians * 2,
    );

    if (trackSweep > 0.02) {
      canvas.drawArc(rect, trackStart, trackSweep, false, trackPaint);
    }
    canvas.drawArc(rect, startAngle, activeSweep, false, activePaint);
  }

  @override
  bool shouldRepaint(covariant _GoalRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.trackColor != trackColor;
  }
}
