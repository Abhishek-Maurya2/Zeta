import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:zeta/core/core.dart';

import '../../models/pomodoro.dart';
import '../../providers/pomodoro_provider.dart';
import '../../theme/success_colors.dart';
import '../../utils/haptics.dart';
import 'components/pomodoro_analysis_header.dart';
import 'components/pomodoro_chart_canvas.dart';
import 'components/pomodoro_formatters.dart';
import 'components/pomodoro_goal_sheet.dart';
import 'components/pomodoro_hero_stat.dart';
import 'components/pomodoro_summary_cards.dart';

class PomodoroAnalysisPane extends StatefulWidget {
  final bool isSplitPane;
  final double topInset;

  const PomodoroAnalysisPane({
    super.key,
    this.isSplitPane = false,
    this.topInset = 0.0,
  });

  @override
  State<PomodoroAnalysisPane> createState() => _PomodoroAnalysisPaneState();
}

class _PomodoroAnalysisPaneState extends State<PomodoroAnalysisPane> {
  ChartRange _range = ChartRange.week;
  int _offset = 0; // 0 = current, -1 = previous, etc.

  int _computeGoalStreak(
    List<PomodoroSessionLog> sessionLog,
    int dailyGoalMinutes,
    DateTime now,
  ) {
    if (dailyGoalMinutes <= 0) return 0;
    final dayTotals = <String, int>{};
    for (final e in sessionLog) {
      if (e.mode != PomodoroMode.focus) continue;
      final ds = toLocalDateStr(
        DateTime.fromMillisecondsSinceEpoch(e.completedAt),
      );
      dayTotals[ds] = (dayTotals[ds] ?? 0) + e.minutes;
    }

    final today = DateTime(now.year, now.month, now.day);
    int streak = 0;
    final todayTotal = dayTotals[toLocalDateStr(today)] ?? 0;
    final startBack = todayTotal >= dailyGoalMinutes ? 0 : 1;

    for (int i = startBack; i < 365; i++) {
      final d = today.subtract(Duration(days: i));
      final total = dayTotals[toLocalDateStr(d)] ?? 0;
      if (total >= dailyGoalMinutes) {
        streak++;
      } else {
        break;
      }
    }
    return streak;
  }

  void _openDayForDateStr(String dateStr, DateTime now) {
    final parsed = DateTime.tryParse(dateStr);
    if (parsed == null) return;
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(parsed.year, parsed.month, parsed.day);
    final diffDays = target.difference(today).inDays;
    if (diffDays > 0) return;

    ZetaHaptics.selection();
    setState(() {
      _range = ChartRange.day;
      _offset = diffDays;
    });
  }

  @override
  Widget build(BuildContext context) {
    final data = context.select<
        PomodoroProvider,
        ({PomodoroSettings settings, List<PomodoroSessionLog> sessionLog})>(
      (p) => (settings: p.settings, sessionLog: p.sessionLog),
    );
    final settings = data.settings;
    final sessionLog = data.sessionLog;
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;

    final now = DateTime.now();
    final todayStr = toLocalDateStr(now);
    final dailyGoal = settings.dailyGoalMinutes;
    final goalLabel = formatDuration(dailyGoal);

    final List<Map<String, dynamic>> items;
    switch (_range) {
      case ChartRange.day:
        items = PomodoroChartCanvas.buildDayBlocks(
          sessionLog,
          now,
          _offset,
          dailyGoal,
        );
      case ChartRange.week:
        items = PomodoroChartCanvas.buildWeekDays(
          sessionLog,
          now,
          _offset,
          todayStr,
          dailyGoal,
        );
      case ChartRange.month:
        items = PomodoroChartCanvas.buildMonthDays(
          sessionLog,
          now,
          _offset,
          dailyGoal,
        );
      case ChartRange.threeMonths:
        items = PomodoroChartCanvas.buildThreeMonthWeeks(
          sessionLog,
          now,
          _offset,
          dailyGoal,
        );
      case ChartRange.year:
        items = PomodoroChartCanvas.buildYearMonths(
          sessionLog,
          now,
          _offset,
          dailyGoal,
        );
    }

    final streak = _computeGoalStreak(sessionLog, dailyGoal, now);

    return SingleChildScrollView(
      padding: EdgeInsets.only(
        left: widget.isSplitPane ? 12 : 16,
        right: widget.isSplitPane ? 12 : 16,
        top: 12 + widget.topInset,
        bottom: 80,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ─── Header: Connected [D W M 3M Y] & Period Navigation ───────────
          PomodoroAnalysisHeader(
            range: _range,
            offset: _offset,
            isSplitPane: widget.isSplitPane,
            onRangeChanged: (newRange) {
              setState(() {
                _range = newRange;
                _offset = 0;
              });
            },
            onOffsetChanged: (newOffset) {
              setState(() {
                _offset = newOffset;
              });
            },
          ),

          const SizedBox(height: 18),

          // ─── Hero Stat & Day Goal Ring ────────────────────────────────────
          PomodoroHeroStat(
            range: _range,
            offset: _offset,
            sessionLog: sessionLog,
            dailyGoalMinutes: dailyGoal,
          ),

          const SizedBox(height: 18),

          // ─── Frameless Google Health Animated Bar Chart ───────────────────
          PomodoroChartCanvas(
            range: _range,
            offset: _offset,
            items: items,
            goalValue: dailyGoal,
            goalLabel: goalLabel,
            chartHeight: 236,
            onDrillDownDay: (ds) => _openDayForDateStr(ds, now),
          ),

          const SizedBox(height: 22),

          // ─── Single Streak / Daily Goal Insight Card ──────────────────────
          _StreakInsightCard(
            streakDays: streak,
            dailyGoalMinutes: dailyGoal,
            isSplitPane: widget.isSplitPane,
            colorScheme: colorScheme,
            textTheme: textTheme,
            onTapGoal: () => PomodoroGoalSheet.show(
              context,
              context.read<PomodoroProvider>(),
            ),
          ),

          const SizedBox(height: 24),

          // ─── Summary Stat Cards Grid ──────────────────────────────────────
          PomodoroSummaryCards(
            sessionLog: sessionLog,
            range: _range,
            offset: _offset,
          ),

          const SizedBox(height: 24),

          // ─── Google Health Period Breakdown / Selected Day Sessions ───────
          if (_range == ChartRange.day)
            _SelectedDaySessionsSection(
              sessionLog: sessionLog,
              targetDay: DateTime(now.year, now.month, now.day).add(
                Duration(days: _offset),
              ),
              isSplitPane: widget.isSplitPane,
            )
          else
            _PeriodBreakdownSection(
              range: _range,
              offset: _offset,
              items: items,
              now: now,
              isSplitPane: widget.isSplitPane,
              onSelectDay: (ds) => _openDayForDateStr(ds, now),
            ),
        ],
      ),
    );
  }
}

class _StreakInsightCard extends StatelessWidget {
  final int streakDays;
  final int dailyGoalMinutes;
  final bool isSplitPane;
  final ColorScheme colorScheme;
  final TextTheme textTheme;
  final VoidCallback onTapGoal;

  const _StreakInsightCard({
    required this.streakDays,
    required this.dailyGoalMinutes,
    required this.isSplitPane,
    required this.colorScheme,
    required this.textTheme,
    required this.onTapGoal,
  });

  @override
  Widget build(BuildContext context) {
    final hasStreak = streakDays > 0;
    final title = hasStreak
        ? '$streakDays day streak'
        : 'Daily goal · ${formatDuration(dailyGoalMinutes)}';
    final subtitle = hasStreak
        ? 'Keep hitting your daily focus goal to continue your streak!'
        : 'Hit ${formatDuration(dailyGoalMinutes)} of focus in a day to start a streak.';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 16),
      decoration: BoxDecoration(
        color: isSplitPane
            ? colorScheme.surfaceContainerLowest.withValues(alpha: 0.72)
            : colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.14),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.tertiaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.local_fire_department_rounded,
                      size: 14,
                      color: colorScheme.onTertiaryContainer,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Focus',
                      style: textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colorScheme.onTertiaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Material(
                color: colorScheme.primaryContainer.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onTapGoal,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.tune_rounded,
                          size: 14,
                          color: colorScheme.onPrimaryContainer,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          formatDuration(dailyGoalMinutes),
                          style: textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colorScheme.onPrimaryContainer,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            style: textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _PeriodBreakdownSection extends StatelessWidget {
  final ChartRange range;
  final int offset;
  final List<Map<String, dynamic>> items;
  final DateTime now;
  final bool isSplitPane;
  final ValueChanged<String> onSelectDay;

  const _PeriodBreakdownSection({
    required this.range,
    required this.offset,
    required this.items,
    required this.now,
    required this.isSplitPane,
    required this.onSelectDay,
  });

  String _formatRowLabel(
    Map<String, dynamic> item,
    String todayStr,
    String yesterdayStr,
  ) {
    final dateStr = item['dateStr'] as String?;
    if (dateStr != null) {
      if (dateStr == todayStr) return 'Today';
      if (dateStr == yesterdayStr) return 'Yesterday';
      final parsed = DateTime.tryParse(dateStr);
      if (parsed != null) {
        const weekdays = ['', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
        return '${weekdays[parsed.weekday]}, ${monthName(parsed.month)} ${parsed.day}';
      }
    }
    return item['tooltipLabel'] as String? ?? item['label'] as String? ?? '';
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;
    final todayStr = toLocalDateStr(now);
    final yesterdayStr = toLocalDateStr(now.subtract(const Duration(days: 1)));

    final List<Map<String, dynamic>> rows;
    if (range == ChartRange.month) {
      final reversed = items.reversed.toList();
      final filtered = reversed
          .where((item) => (item['focus'] as int? ?? 0) > 0)
          .take(10)
          .toList();
      rows = filtered.isNotEmpty ? filtered : reversed.take(7).toList();
    } else {
      rows = items.reversed.toList();
    }

    if (rows.isEmpty) return const SizedBox.shrink();

    final sectionTitle = PomodoroAnalysisHeader.formatPeriodTitle(
      range,
      offset,
      now,
    );
    final trailingHeader =
        (range == ChartRange.threeMonths || range == ChartRange.year)
        ? 'Daily average'
        : null;

    final successColors = SuccessColors.fromColorScheme(
      colorScheme,
      harmonizeWith: colorScheme.primary,
    );
    final isLight = colorScheme.brightness == Brightness.light;
    final badgeColor = successColors.success;
    final badgeCheckColor = isLight
        ? successColors.successContainer
        : successColors.onSuccessContainer;

    final rowBg = isSplitPane
        ? colorScheme.surfaceContainerLowest.withValues(alpha: 0.72)
        : colorScheme.surfaceContainerLowest;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                sectionTitle,
                style: textTheme.titleMedium?.copyWith(
                  fontFamily: 'GoogleSansFlex',
                  fontWeight: FontWeight.w500,
                  color: colorScheme.onSurface,
                ),
              ),
              if (trailingHeader != null)
                Text(
                  trailingHeader,
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        Column(
          children: List.generate(rows.length, (i) {
            final item = rows[i];
            final focus = item['focus'] as int? ?? 0;
            final hitGoal = item['hitGoal'] as bool? ?? false;
            final dateStr = item['dateStr'] as String?;
            final isFirst = i == 0;
            final isLast = i == rows.length - 1;

            final radius = BorderRadius.vertical(
              top: Radius.circular(isFirst ? 20 : 4),
              bottom: Radius.circular(isLast ? 20 : 4),
            );

            return Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 2),
              child: Material(
                color: rowBg,
                borderRadius: radius,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: dateStr != null ? () => onSelectDay(dateStr) : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 15,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _formatRowLabel(item, todayStr, yesterdayStr),
                            style: textTheme.bodyMedium?.copyWith(
                              color: colorScheme.onSurface,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        if (hitGoal) ...[
                          M3EShapeContainer.cookie12Sided(
                            width: 22,
                            height: 22,
                            color: badgeColor,
                            child: Center(
                              child: Icon(
                                Icons.check_rounded,
                                size: 13,
                                color: badgeCheckColor,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Text(
                          formatDuration(focus),
                          style: textTheme.titleMedium?.copyWith(
                            fontFamily: 'GoogleSansFlex',
                            fontWeight: FontWeight.w600,
                            color: colorScheme.onSurface,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ],
    );
  }
}

class _SelectedDaySessionsSection extends StatelessWidget {
  final List<PomodoroSessionLog> sessionLog;
  final DateTime targetDay;
  final bool isSplitPane;

  const _SelectedDaySessionsSection({
    required this.sessionLog,
    required this.targetDay,
    required this.isSplitPane,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;
    final targetStr = toLocalDateStr(targetDay);

    final daySessions = sessionLog.reversed.where((e) {
      final d = DateTime.fromMillisecondsSinceEpoch(e.completedAt);
      return toLocalDateStr(d) == targetStr;
    }).toList();

    final rowBg = isSplitPane
        ? colorScheme.surfaceContainerLowest.withValues(alpha: 0.72)
        : colorScheme.surfaceContainerLowest;

    if (daySessions.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        decoration: BoxDecoration(
          color: rowBg,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          'No sessions recorded on this day.',
          style: textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            'Sessions',
            style: textTheme.titleMedium?.copyWith(
              fontFamily: 'GoogleSansFlex',
              fontWeight: FontWeight.w500,
              color: colorScheme.onSurface,
            ),
          ),
        ),
        Column(
          children: List.generate(daySessions.length, (i) {
            final entry = daySessions[i];
            final date = DateTime.fromMillisecondsSinceEpoch(entry.completedAt);
            final isPm = date.hour >= 12;
            final hour12 = date.hour == 0
                ? 12
                : (date.hour > 12 ? date.hour - 12 : date.hour);
            final timeStr =
                '$hour12:${date.minute.toString().padLeft(2, '0')} ${isPm ? 'PM' : 'AM'}';
            final isFocus = entry.mode == PomodoroMode.focus;
            final isFirst = i == 0;
            final isLast = i == daySessions.length - 1;

            return Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 2),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: rowBg,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(isFirst ? 20 : 4),
                    bottom: Radius.circular(isLast ? 20 : 4),
                  ),
                ),
                child: Row(
                  children: [
                    M3EShapeContainer(
                      kind: isFocus
                          ? M3EShapeKind.ghostish
                          : (entry.mode == PomodoroMode.shortBreak
                                ? M3EShapeKind.softBoom
                                : M3EShapeKind.pill),
                      width: 36,
                      height: 36,
                      color: isFocus
                          ? colorScheme.tertiaryContainer
                          : colorScheme.secondaryContainer,
                      child: Center(
                        child: Icon(
                          isFocus
                              ? Icons.psychology_rounded
                              : (entry.mode == PomodoroMode.shortBreak
                                    ? Icons.coffee_rounded
                                    : Icons.hotel_rounded),
                          size: 18,
                          color: isFocus
                              ? colorScheme.onTertiaryContainer
                              : colorScheme.onSecondaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entry.mode.label,
                            style: textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: colorScheme.onSurface,
                            ),
                          ),
                          Text(
                            timeStr,
                            style: textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      formatDuration(entry.minutes),
                      style: textTheme.titleMedium?.copyWith(
                        fontFamily: 'GoogleSansFlex',
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurface,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ),
      ],
    );
  }
}
