import 'package:zeta/core/core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:material_3_expressive/material_3_expressive.dart';
import '../../models/pomodoro.dart';
import '../../providers/pomodoro_provider.dart';
import 'components/pomodoro_chart_canvas.dart';
import 'components/pomodoro_formatters.dart';
import 'components/pomodoro_analysis_header.dart';
import 'components/pomodoro_hero_stat.dart';
import 'components/pomodoro_summary_cards.dart';
import 'components/pomodoro_session_list.dart';
import 'components/pomodoro_goal_sheet.dart';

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

  Widget _buildChartCard(
    BuildContext context,
    PomodoroSettings settings,
    List<PomodoroSessionLog> sessionLog,
    ColorScheme colorScheme,
    TextTheme textTheme,
  ) {
    final now = DateTime.now();
    final todayStr = toLocalDateStr(now);

    final List<Map<String, dynamic>> items;
    final int goalValue;
    final String goalLabel;

    switch (_range) {
      case ChartRange.day:
        goalValue = settings.dayBlockGoalMinutes;
        goalLabel = formatDuration(goalValue);
        items = PomodoroChartCanvas.buildDayBlocks(
          sessionLog,
          now,
          _offset,
          goalValue,
        );
      case ChartRange.week:
        goalValue = settings.weekDailyGoalMinutes;
        goalLabel = formatDuration(goalValue);
        items = PomodoroChartCanvas.buildWeekDays(
          sessionLog,
          now,
          _offset,
          todayStr,
          goalValue,
        );
      case ChartRange.month:
        goalValue = settings.monthWeeklyGoalMinutes;
        goalLabel = formatDuration(goalValue);
        items = PomodoroChartCanvas.buildMonthWeeks(
          sessionLog,
          now,
          _offset,
          goalValue,
        );
      case ChartRange.year:
        goalValue = settings.yearMonthlyGoalMinutes;
        goalLabel = formatDuration(goalValue);
        items = PomodoroChartCanvas.buildYearMonths(
          sessionLog,
          now,
          _offset,
          goalValue,
        );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.14),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header: Visual Legend & Set Goal Action ──
          Row(
            children: [
              // Goal indicator
              Container(
                width: 14,
                height: 3,
                decoration: BoxDecoration(
                  color: colorScheme.primary,
                  borderRadius: BorderRadius.circular(1.5),
                ),
              ),
              const SizedBox(width: 5),
              Text(
                'Goal · $goalLabel',
                style: textTheme.labelSmall?.copyWith(
                  color: colorScheme.primary,
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
              ),
              const SizedBox(width: 14),
              // Avg indicator (small dashes)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 4,
                    height: 3,
                    decoration: BoxDecoration(
                      color: colorScheme.secondary,
                      borderRadius: BorderRadius.circular(1.5),
                    ),
                  ),
                  const SizedBox(width: 2),
                  Container(
                    width: 4,
                    height: 3,
                    decoration: BoxDecoration(
                      color: colorScheme.secondary,
                      borderRadius: BorderRadius.circular(1.5),
                    ),
                  ),
                  const SizedBox(width: 2),
                  Container(
                    width: 4,
                    height: 3,
                    decoration: BoxDecoration(
                      color: colorScheme.secondary,
                      borderRadius: BorderRadius.circular(1.5),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 5),
              Text(
                'Avg',
                style: textTheme.labelSmall?.copyWith(
                  color: colorScheme.secondary,
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
              ),
              const Spacer(),
              // Set Goal Button
              M3EIconButton(
                icon: const Icon(Icons.tune_rounded),
                tooltip: 'Set focus goals',
                onPressed: () => PomodoroGoalSheet.show(
                  context,
                  context.read<PomodoroProvider>(),
                ),
                width: M3EIconButtonWidth.wide,
                variant: M3EIconButtonVariant.filled,
                size: M3EIconButtonSize.xs,
              ),
            ],
          ),

          const SizedBox(height: 16),

          PomodoroChartCanvas(
            range: _range,
            offset: _offset,
            items: items,
            goalValue: goalValue,
            goalLabel: goalLabel,
            chartHeight: 250,
          ),
        ],
      ),
    );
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
          // ─── Header: Range Selector & Period Navigation ───────────
          PomodoroAnalysisHeader(
            range: _range,
            offset: _offset,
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

          const SizedBox(height: 20),

          // ─── Hero Stat Section ────────────────────────────────────
          PomodoroHeroStat(
            range: _range,
            offset: _offset,
            sessionLog: sessionLog,
          ),

          const SizedBox(height: 25),

          // ─── Visual Chart Card ────────────────────────────────────
          _buildChartCard(context, settings, sessionLog, colorScheme, textTheme),

          const SizedBox(height: 35),

          // ─── Summary Stat Cards Grid ──────────────────────────────
          PomodoroSummaryCards(
            sessionLog: sessionLog,
            range: _range,
            offset: _offset,
          ),

          const SizedBox(height: 30),

          // ─── Completed Session Log List ───────────────────────────
          const PomodoroSessionList(),
        ],
      ),
    );
  }
}
