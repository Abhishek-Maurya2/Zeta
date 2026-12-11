import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:zeta/core/core.dart';

import '../../../models/pomodoro.dart';
import '../../../theme/motion_tokens.dart';
import '../../../utils/haptics.dart';

enum ChartRange {
  day,
  week,
  month,
  threeMonths,
  year;

  String get fullLabel {
    switch (this) {
      case ChartRange.day:
        return 'Day';
      case ChartRange.week:
        return 'Week';
      case ChartRange.month:
        return 'Month';
      case ChartRange.threeMonths:
        return '3 Months';
      case ChartRange.year:
        return 'Year';
    }
  }

  String get shortLabel {
    switch (this) {
      case ChartRange.day:
        return 'D';
      case ChartRange.week:
        return 'W';
      case ChartRange.month:
        return 'M';
      case ChartRange.threeMonths:
        return '3M';
      case ChartRange.year:
        return 'Y';
    }
  }
}

/// Snapshot of chart state used to interpolate smoothly between range switches,
/// period navigation (`<` / `>`), and goal updates.
class _ChartSnapshot {
  final ChartRange range;
  final int offset;
  final List<Map<String, dynamic>> items;
  final int goalValue;
  final String goalLabel;
  final double effectiveMax;
  final bool showGoalLine;

  const _ChartSnapshot({
    required this.range,
    required this.offset,
    required this.items,
    required this.goalValue,
    required this.goalLabel,
    required this.effectiveMax,
    required this.showGoalLine,
  });

  factory _ChartSnapshot.from({
    required ChartRange range,
    required int offset,
    required List<Map<String, dynamic>> items,
    required int goalValue,
    required String goalLabel,
  }) {
    final showGoalLine = range != ChartRange.day && goalValue > 0;
    final maxItemFocus = items.fold<int>(
      0,
      (m, item) => math.max(m, item['focus'] as int? ?? 0),
    );
    final double effectiveMax;
    if (showGoalLine) {
      effectiveMax = maxItemFocus > goalValue
          ? (maxItemFocus * 1.08).ceilToDouble()
          : goalValue.toDouble();
    } else {
      effectiveMax = math.max(60.0, (maxItemFocus * 1.12).ceilToDouble());
    }
    return _ChartSnapshot(
      range: range,
      offset: offset,
      items: items,
      goalValue: goalValue,
      goalLabel: goalLabel,
      effectiveMax: effectiveMax,
      showGoalLine: showGoalLine,
    );
  }
}

enum _TransitionKind { initial, rangeMorph, periodSlide, dataUpdate }

/// Google Health / Material 3 Expressive animated vertical pill bar chart.
///
/// Supports:
/// - Smooth baseline-up morph transitions when switching ranges (`D / W / M / 3M / Y`)
/// - Directional horizontal slide + fade transitions when stepping `<` / `>`
/// - Smooth goal-line & Y-axis scale interpolation when goals change
/// - Scalloped `M3EShapeKind.cookie12Sided` checkmark badges on goal-met bars
/// - Interactive tap / horizontal scrub / hover bar selection with floating callout
class PomodoroChartCanvas extends StatefulWidget {
  final ChartRange range;
  final int offset;
  final List<Map<String, dynamic>> items;
  final int goalValue;
  final String goalLabel;
  final double chartHeight;
  final double minBarWidth;
  final double maxBarWidth;
  final ValueChanged<String>? onDrillDownDay;

  const PomodoroChartCanvas({
    super.key,
    required this.range,
    this.offset = 0,
    required this.items,
    required this.goalValue,
    required this.goalLabel,
    this.chartHeight = 236.0,
    this.minBarWidth = 40.0,
    this.maxBarWidth = 50.0,
    this.onDrillDownDay,
  });

  static String formatDuration(int minutes) {
    if (minutes <= 0) return '0m';
    final d = minutes ~/ 1440;
    final h = (minutes % 1440) ~/ 60;
    final m = minutes % 60;
    final parts = <String>[
      if (d > 0) '${d}d',
      if (h > 0) '${h}h',
      if (m > 0) '${m}m',
    ];
    return parts.join(' ');
  }

  static String formatAxisDuration(int minutes) {
    if (minutes <= 0) return '0';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (h > 0 && m > 0) return '$h:${m.toString().padLeft(2, '0')}';
    if (h > 0) return '${h}h';
    return '${m}m';
  }

  static String toLocalDateStr(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String monthName(int month) {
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

  static String fullMonthName(int month) {
    const months = [
      '',
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return month >= 1 && month <= 12 ? months[month] : '';
  }

  // ─── Data Generation Helpers for Chart Ranges ─────────────────────────────

  /// Builds 24 hourly buckets (12 AM – 11 PM) for the selected day, matching
  /// Google Health's Day chart density and tick rhythm.
  static List<Map<String, dynamic>> buildDayBlocks(
    List<PomodoroSessionLog> sessionLog,
    DateTime now,
    int offset,
    int blockGoal,
  ) {
    final target = DateTime(now.year, now.month, now.day).add(
      Duration(days: offset),
    );
    final ds = toLocalDateStr(target);
    final isToday = ds == toLocalDateStr(now);

    final hours = List<int>.filled(24, 0);
    for (final e in sessionLog) {
      if (e.mode != PomodoroMode.focus) continue;
      final d = DateTime.fromMillisecondsSinceEpoch(e.completedAt);
      if (toLocalDateStr(d) == ds) {
        hours[d.hour] += e.minutes;
      }
    }

    String formatHour12(int h) {
      if (h == 0) return '12 AM';
      if (h < 12) return '$h AM';
      if (h == 12) return '12 PM';
      return '${h - 12} PM';
    }

    String formatTick12(int h) {
      if (h == 0) return '12AM';
      if (h < 12) return '${h}AM';
      if (h == 12) return '12PM';
      return '${h - 12}PM';
    }

    const tickHours = {0, 4, 8, 12, 16, 20, 23};

    return List.generate(24, (h) {
      final focus = hours[h];
      final nextH = (h + 1) % 24;
      final showTick = tickHours.contains(h);
      return {
        'label': formatTick12(h),
        'axisLabel': showTick ? formatTick12(h) : '',
        'showTick': showTick,
        'tooltipLabel': '${formatHour12(h)} – ${formatHour12(nextH)}',
        'focus': focus,
        'hitGoal': false,
        'isHighlighted': isToday && h == now.hour,
      };
    });
  }

  /// Builds 7 daily buckets for Week view (`offset == 0`: rolling 7 days ending
  /// today; `offset < 0`: Sun–Sat calendar week).
  static List<Map<String, dynamic>> buildWeekDays(
    List<PomodoroSessionLog> sessionLog,
    DateTime now,
    int offset,
    String todayStr,
    int weekDailyGoal,
  ) {
    const dayNamesShort = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
    const fullDayNames = [
      'Sunday',
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
    ];

    if (offset == 0) {
      final targetEndDay = DateTime(now.year, now.month, now.day);
      final rawDays = <Map<String, dynamic>>[];
      for (int i = 0; i < 7; i++) {
        final d = targetEndDay.subtract(Duration(days: 6 - i));
        final ds = toLocalDateStr(d);
        final focus = _sumFocusForDay(sessionLog, ds);
        final dayIdx = d.weekday % 7;
        rawDays.add({
          'label': dayNamesShort[dayIdx],
          'shortLabel': dayNamesShort[dayIdx][0],
          'axisLabel': dayNamesShort[dayIdx][0],
          'showTick': false,
          'tooltipLabel': '${monthName(d.month)} ${d.day}',
          'dateStr': ds,
          'dateMs': d.millisecondsSinceEpoch,
          'isHighlighted': ds == todayStr,
          'focus': focus,
          'hitGoal': weekDailyGoal > 0 && focus >= weekDailyGoal,
        });
      }
      return rawDays;
    }

    final startOfWeek = now
        .subtract(Duration(days: now.weekday % 7))
        .add(Duration(days: offset * 7));

    final rawDays = <Map<String, dynamic>>[];
    for (int i = 0; i < 7; i++) {
      final d = DateTime(
        startOfWeek.year,
        startOfWeek.month,
        startOfWeek.day + i,
      );
      final ds = toLocalDateStr(d);
      final focus = _sumFocusForDay(sessionLog, ds);
      rawDays.add({
        'label': dayNamesShort[i],
        'shortLabel': dayNamesShort[i][0],
        'axisLabel': dayNamesShort[i][0],
        'showTick': false,
        'tooltipLabel': '${fullDayNames[i]} (${monthName(d.month)} ${d.day})',
        'dateStr': ds,
        'dateMs': d.millisecondsSinceEpoch,
        'isHighlighted': false,
        'focus': focus,
        'hitGoal': weekDailyGoal > 0 && focus >= weekDailyGoal,
      });
    }
    return rawDays;
  }

  /// Builds daily bars for Month view (~31 rolling days for `offset == 0`,
  /// or 1..daysInMonth for `offset < 0`) so Month matches Google Health's M view.
  static List<Map<String, dynamic>> buildMonthDays(
    List<PomodoroSessionLog> sessionLog,
    DateTime now,
    int offset,
    int dailyGoal,
  ) {
    final todayStr = toLocalDateStr(now);
    final List<DateTime> dates;

    if (offset == 0) {
      final endDay = DateTime(now.year, now.month, now.day);
      dates = List.generate(31, (i) => endDay.subtract(Duration(days: 30 - i)));
    } else {
      final first = DateTime(now.year, now.month + offset, 1);
      final daysInMonth = DateTime(first.year, first.month + 1, 0).day;
      dates = List.generate(
        daysInMonth,
        (i) => DateTime(first.year, first.month, i + 1),
      );
    }

    final count = dates.length;
    final labelIndices = <int>{
      0,
      (count * 0.32).round(),
      (count * 0.65).round(),
      count - 1,
    };

    return List.generate(count, (i) {
      final d = dates[i];
      final ds = toLocalDateStr(d);
      final focus = _sumFocusForDay(sessionLog, ds);
      final isLabelIdx = labelIndices.contains(i);
      final isDotIdx = !isLabelIdx && (i % 5 == 0);
      return {
        'label': '${d.day}',
        'axisLabel': isLabelIdx ? '${d.day}' : '',
        'showTick': isLabelIdx,
        'showDot': isDotIdx,
        'tooltipLabel': '${monthName(d.month)} ${d.day}',
        'dateStr': ds,
        'dateMs': d.millisecondsSinceEpoch,
        'isHighlighted': ds == todayStr,
        'focus': focus,
        'hitGoal': dailyGoal > 0 && focus >= dailyGoal,
      };
    });
  }

  /// Legacy 4-week builder retained for API compatibility.
  static List<Map<String, dynamic>> buildMonthWeeks(
    List<PomodoroSessionLog> sessionLog,
    DateTime now,
    int offset,
    int weeklyGoal,
  ) {
    return buildMonthDays(sessionLog, now, offset, weeklyGoal);
  }

  /// Builds 13 weekly bars for 3M view, each representing daily average focus
  /// minutes in that week against `dailyGoal`.
  static List<Map<String, dynamic>> buildThreeMonthWeeks(
    List<PomodoroSessionLog> sessionLog,
    DateTime now,
    int offset,
    int dailyGoal,
  ) {
    final DateTime windowEnd;
    final DateTime windowStart;

    if (offset == 0) {
      windowEnd = DateTime(now.year, now.month, now.day);
      windowStart = windowEnd.subtract(const Duration(days: 90)); // 91 days = 13 weeks
    } else {
      final endMonth = DateTime(now.year, now.month + offset * 3, 1);
      final lastDay = DateTime(endMonth.year, endMonth.month + 1, 0);
      windowEnd = lastDay;
      final startMonth = DateTime(endMonth.year, endMonth.month - 2, 1);
      windowStart = startMonth;
    }

    final totalDays = windowEnd.difference(windowStart).inDays + 1;
    const bucketCount = 13;
    final daysPerBucket = math.max(1.0, totalDays / bucketCount);

    return List.generate(bucketCount, (i) {
      final startOffset = (i * daysPerBucket).floor();
      final endOffset = i == bucketCount - 1
          ? totalDays - 1
          : (((i + 1) * daysPerBucket).floor() - 1).clamp(startOffset, totalDays - 1);

      final bStart = windowStart.add(Duration(days: startOffset));
      final bEnd = windowStart.add(Duration(days: endOffset));
      final bucketDays = math.max(1, endOffset - startOffset + 1);

      final startMs = DateTime(
        bStart.year,
        bStart.month,
        bStart.day,
      ).millisecondsSinceEpoch;
      final endMs = DateTime(
        bEnd.year,
        bEnd.month,
        bEnd.day,
        23,
        59,
        59,
      ).millisecondsSinceEpoch;

      final totalFocus = sessionLog
          .where(
            (e) =>
                e.mode == PomodoroMode.focus &&
                e.completedAt >= startMs &&
                e.completedAt <= endMs,
          )
          .fold<int>(0, (sum, e) => sum + e.minutes);

      final dailyAvg = (totalFocus / bucketDays).round();
      final String axisLabel;
      final bool showTick;
      if (i == 0) {
        axisLabel = fullMonthName(bStart.month);
        showTick = true;
      } else if (i == bucketCount - 2 || (i == bucketCount - 1 && bucketCount < 4)) {
        axisLabel = fullMonthName(bEnd.month);
        showTick = true;
      } else {
        axisLabel = '';
        showTick = false;
      }

      return {
        'label': '${monthName(bStart.month)} ${bStart.day}',
        'axisLabel': axisLabel,
        'showTick': showTick,
        'showDot': !showTick,
        'tooltipLabel':
            '${monthName(bStart.month)} ${bStart.day} – ${monthName(bEnd.month)} ${bEnd.day}',
        'focus': dailyAvg,
        'totalMinutes': totalFocus,
        'hitGoal': dailyGoal > 0 && dailyAvg >= dailyGoal,
        'isHighlighted': offset == 0 && i == bucketCount - 1,
      };
    });
  }

  /// Builds 12 monthly bars for Year view, each showing daily average focus
  /// minutes in that month against `dailyGoal`.
  static List<Map<String, dynamic>> buildYearMonths(
    List<PomodoroSessionLog> sessionLog,
    DateTime now,
    int offset,
    int dailyGoal,
  ) {
    const monthLetters = ['J', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D'];

    if (offset == 0) {
      final targetEndMonth = DateTime(now.year, now.month, 1);
      return List.generate(12, (i) {
        final mDate = DateTime(
          targetEndMonth.year,
          targetEndMonth.month - 11 + i,
          1,
        );
        final isCurrentMonth =
            mDate.year == now.year && mDate.month == now.month;
        final daysInBucket = isCurrentMonth
            ? math.max(1, now.day)
            : DateTime(mDate.year, mDate.month + 1, 0).day;

        final total = sessionLog
            .where((e) {
              if (e.mode != PomodoroMode.focus) return false;
              final d = DateTime.fromMillisecondsSinceEpoch(e.completedAt);
              return d.year == mDate.year && d.month == mDate.month;
            })
            .fold<int>(0, (sum, e) => sum + e.minutes);

        final dailyAvg = (total / daysInBucket).round();
        return {
          'label': monthLetters[mDate.month - 1],
          'axisLabel': monthLetters[mDate.month - 1],
          'showTick': false,
          'tooltipLabel': '${fullMonthName(mDate.month)} ${mDate.year}',
          'focus': dailyAvg,
          'totalMinutes': total,
          'hitGoal': dailyGoal > 0 && dailyAvg >= dailyGoal,
          'isHighlighted': isCurrentMonth,
        };
      });
    }

    final targetYear = now.year + offset;
    return List.generate(12, (idx) {
      final m = idx + 1;
      final daysInBucket = DateTime(targetYear, m + 1, 0).day;
      final total = sessionLog
          .where((e) {
            if (e.mode != PomodoroMode.focus) return false;
            final d = DateTime.fromMillisecondsSinceEpoch(e.completedAt);
            return d.year == targetYear && d.month == m;
          })
          .fold<int>(0, (sum, e) => sum + e.minutes);

      final dailyAvg = (total / daysInBucket).round();
      return {
        'label': monthLetters[idx],
        'axisLabel': monthLetters[idx],
        'showTick': false,
        'tooltipLabel': '${fullMonthName(m)} $targetYear',
        'focus': dailyAvg,
        'totalMinutes': total,
        'hitGoal': dailyGoal > 0 && dailyAvg >= dailyGoal,
        'isHighlighted': false,
      };
    });
  }

  static int _sumFocusForDay(List<PomodoroSessionLog> sessionLog, String ds) {
    int sum = 0;
    for (final e in sessionLog) {
      if (e.mode != PomodoroMode.focus) continue;
      final d = DateTime.fromMillisecondsSinceEpoch(e.completedAt);
      if (toLocalDateStr(d) == ds) {
        sum += e.minutes;
      }
    }
    return sum;
  }

  @override
  State<PomodoroChartCanvas> createState() => _PomodoroChartCanvasState();
}

class _PomodoroChartCanvasState extends State<PomodoroChartCanvas>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _curvedProgress;

  _ChartSnapshot? _previous;
  late _ChartSnapshot _current;
  _TransitionKind _transitionKind = _TransitionKind.initial;
  double _slideDirection = 1.0;
  int? _selectedIndex;

  // Cached unit-normalized 12-sided scalloped cookie polygon path from M3E.
  static final Path _unitBadgePath = _buildNormalizedBadgePath();

  static Path _buildNormalizedBadgePath() {
    final raw = M3EShapeKind.cookie12Sided.polygon.toPath();
    final bounds = raw.getBounds();
    if (bounds.isEmpty) {
      return Path()..addOval(const Rect.fromLTWH(0, 0, 1, 1));
    }
    final matrix = Matrix4.identity()
      ..scaleByDouble(1.0 / bounds.width, 1.0 / bounds.height, 1, 1)
      ..translateByDouble(-bounds.left, -bounds.top, 0, 1);
    return raw.transform(matrix.storage);
  }

  @override
  void initState() {
    super.initState();
    _current = _ChartSnapshot.from(
      range: widget.range,
      offset: widget.offset,
      items: widget.items,
      goalValue: widget.goalValue,
      goalLabel: widget.goalLabel,
    );
    _controller = AnimationController(
      vsync: this,
      duration: M3MotionDuration.long1,
    );
    _curvedProgress = CurvedAnimation(
      parent: _controller,
      curve: M3MotionEasing.emphasizedDecelerate,
    );
    _controller.forward();
  }

  @override
  void didUpdateWidget(covariant PomodoroChartCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);

    final nextSnapshot = _ChartSnapshot.from(
      range: widget.range,
      offset: widget.offset,
      items: widget.items,
      goalValue: widget.goalValue,
      goalLabel: widget.goalLabel,
    );

    final rangeChanged = oldWidget.range != widget.range;
    final offsetChanged = oldWidget.offset != widget.offset;
    final goalChanged = oldWidget.goalValue != widget.goalValue;
    final dataChanged = !_itemsEqual(oldWidget.items, widget.items);

    if (rangeChanged || offsetChanged || goalChanged || dataChanged) {
      _previous = _current;
      _current = nextSnapshot;
      _selectedIndex = null;

      final disableAnimations =
          MediaQuery.maybeDisableAnimationsOf(context) ?? false;

      if (rangeChanged) {
        _transitionKind = _TransitionKind.rangeMorph;
        _controller.duration = disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 460);
      } else if (offsetChanged) {
        _transitionKind = _TransitionKind.periodSlide;
        // Going backwards (<, offset decreases) slides old bars right (+1)
        // and brings new bars in from left (-1).
        _slideDirection = widget.offset < oldWidget.offset ? 1.0 : -1.0;
        _controller.duration = disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 420);
      } else {
        _transitionKind = _TransitionKind.dataUpdate;
        _controller.duration = disableAnimations
            ? Duration.zero
            : M3MotionDuration.medium3;
      }

      if (disableAnimations) {
        _controller.value = 1.0;
      } else {
        _controller.forward(from: 0.0);
      }
    }
  }

  bool _itemsEqual(
    List<Map<String, dynamic>> a,
    List<Map<String, dynamic>> b,
  ) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i]['focus'] != b[i]['focus'] ||
          a[i]['hitGoal'] != b[i]['hitGoal'] ||
          a[i]['label'] != b[i]['label']) {
        return false;
      }
    }
    return true;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _selectAt(Offset localPosition, double totalWidth, {bool toggle = false}) {
    const rightAxisWidth = 44.0;
    final plotWidth = math.max(120.0, totalWidth - rightAxisWidth - 8.0);
    final count = _current.items.length;
    if (count == 0 || localPosition.dx < 0 || localPosition.dx > plotWidth) {
      if (_selectedIndex != null) {
        setState(() => _selectedIndex = null);
      }
      return;
    }
    final idx = ((localPosition.dx / plotWidth) * count)
        .floor()
        .clamp(0, count - 1);
    if (toggle && _selectedIndex == idx) {
      ZetaHaptics.selection();
      setState(() => _selectedIndex = null);
    } else if (_selectedIndex != idx) {
      ZetaHaptics.selection();
      setState(() => _selectedIndex = idx);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;
    final isLight = colorScheme.brightness == Brightness.light;
    final successColors = SuccessColors.fromColorScheme(
      colorScheme,
      harmonizeWith: colorScheme.primary,
    );

    // Multi-role Material 3 Expressive color mapping:
    // - Goal met: harmonized Success green + contrasting scalloped rosette badge
    // - Mid/high focus (>= 50% goal, or hourly peaks in Day): Tertiary
    // - Light focus (< 50% goal): Secondary
    // - Selected bar highlight: Primary
    final lowBarColor = colorScheme.secondary;
    final midBarColor = colorScheme.tertiary;
    final goalMetBarColor = successColors.success;
    final selectedBarColor = colorScheme.primary;
    final badgeFillColor = isLight
        ? successColors.onSuccessContainer
        : successColors.successContainer;
    final badgeIconColor = isLight
        ? successColors.successContainer
        : successColors.onSuccessContainer;
    final goalLineColor = successColors.success;
    final emptyDashColor = colorScheme.outlineVariant.withValues(alpha: 0.72);
    final todayPillColor = colorScheme.surfaceContainerHighest;

    return Semantics(
      label:
          '${widget.range.fullLabel} focus bar chart. Daily goal ${widget.goalLabel}.',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final totalWidth = constraints.maxWidth;
          if (totalWidth <= 0) return const SizedBox.shrink();

          final selectedItem =
              (_selectedIndex != null && _selectedIndex! < _current.items.length)
              ? _current.items[_selectedIndex!]
              : null;

          return SizedBox(
            height: widget.chartHeight,
            width: totalWidth,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: MouseRegion(
                    onHover: (event) => _selectAt(event.localPosition, totalWidth),
                    onExit: (_) {
                      if (_selectedIndex != null) {
                        setState(() => _selectedIndex = null);
                      }
                    },
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (d) =>
                          _selectAt(d.localPosition, totalWidth, toggle: true),
                      onHorizontalDragStart: (d) =>
                          _selectAt(d.localPosition, totalWidth),
                      onHorizontalDragUpdate: (d) =>
                          _selectAt(d.localPosition, totalWidth),
                      child: AnimatedBuilder(
                        animation: _controller,
                        builder: (context, _) {
                          return CustomPaint(
                            size: Size(totalWidth, widget.chartHeight),
                            painter: _HealthBarChartPainter(
                              current: _current,
                              previous: _previous,
                              transitionKind: _transitionKind,
                              progress: _curvedProgress.value,
                              rawProgress: _controller.value,
                              slideDirection: _slideDirection,
                              selectedIndex: _selectedIndex,
                              unitBadgePath: _unitBadgePath,
                              lowBarColor: lowBarColor,
                              midBarColor: midBarColor,
                              goalMetBarColor: goalMetBarColor,
                              selectedBarColor: selectedBarColor,
                              badgeFillColor: badgeFillColor,
                              badgeIconColor: badgeIconColor,
                              goalLineColor: goalLineColor,
                              emptyDashColor: emptyDashColor,
                              todayPillColor: todayPillColor,
                              axisTextColor: colorScheme.onSurfaceVariant,
                              todayTextColor: colorScheme.onSurface,
                              textTheme: textTheme,
                              textDirection: Directionality.of(context),
                              textScaler: MediaQuery.textScalerOf(context),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),

                // Floating M3 callout pill when a bar is tapped/scrubbed
                if (selectedItem != null)
                  _buildSelectionCallout(
                    selectedItem: selectedItem,
                    selectedIndex: _selectedIndex!,
                    totalCount: _current.items.length,
                    totalWidth: totalWidth,
                    colorScheme: colorScheme,
                    textTheme: textTheme,
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildSelectionCallout({
    required Map<String, dynamic> selectedItem,
    required int selectedIndex,
    required int totalCount,
    required double totalWidth,
    required ColorScheme colorScheme,
    required TextTheme textTheme,
  }) {
    const rightAxisWidth = 44.0;
    final plotWidth = math.max(120.0, totalWidth - rightAxisWidth - 8.0);
    final slotWidth = plotWidth / math.max(1, totalCount);
    final barCenterX = slotWidth * (selectedIndex + 0.5);

    final tooltipLabel =
        selectedItem['tooltipLabel'] as String? ??
        selectedItem['label'] as String? ??
        '';
    final focus = selectedItem['focus'] as int? ?? 0;
    final totalMinutes = selectedItem['totalMinutes'] as int?;
    final isAvgRange =
        _current.range == ChartRange.threeMonths ||
        _current.range == ChartRange.year;

    final valueText = isAvgRange && totalMinutes != null
        ? '${PomodoroChartCanvas.formatDuration(focus)}/day · ${PomodoroChartCanvas.formatDuration(totalMinutes)} total'
        : PomodoroChartCanvas.formatDuration(focus);

    final alignRight = barCenterX > plotWidth * 0.62;
    final double? leftPos = alignRight
        ? null
        : (barCenterX - 60.0)
            .clamp(0.0, math.max(0.0, plotWidth - 160.0))
            .toDouble();
    final double? rightPos = alignRight
        ? (totalWidth - barCenterX - 60.0)
            .clamp(
              rightAxisWidth + 8.0,
              math.max(rightAxisWidth + 8.0, totalWidth - 160.0),
            )
            .toDouble()
        : null;

    final dateStr = selectedItem['dateStr'] as String?;
    final canDrillDown =
        dateStr != null &&
        widget.onDrillDownDay != null &&
        _current.range != ChartRange.day;

    return Positioned(
      top: -6,
      left: leftPos,
      right: rightPos,
      child: Material(
        color: colorScheme.inverseSurface,
        borderRadius: BorderRadius.circular(12),
        elevation: 3,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: canDrillDown ? () => widget.onDrillDownDay!(dateStr) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$tooltipLabel  ',
                  style: textTheme.labelSmall?.copyWith(
                    color: colorScheme.onInverseSurface.withValues(alpha: 0.78),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  valueText,
                  style: textTheme.labelSmall?.copyWith(
                    color: colorScheme.onInverseSurface,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (canDrillDown) ...[
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 14,
                    color: colorScheme.onInverseSurface.withValues(alpha: 0.85),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HealthBarChartPainter extends CustomPainter {
  final _ChartSnapshot current;
  final _ChartSnapshot? previous;
  final _TransitionKind transitionKind;
  final double progress;
  final double rawProgress;
  final double slideDirection;
  final int? selectedIndex;
  final Path unitBadgePath;
  final Color lowBarColor;
  final Color midBarColor;
  final Color goalMetBarColor;
  final Color selectedBarColor;
  final Color badgeFillColor;
  final Color badgeIconColor;
  final Color goalLineColor;
  final Color emptyDashColor;
  final Color todayPillColor;
  final Color axisTextColor;
  final Color todayTextColor;
  final TextTheme textTheme;
  final TextDirection textDirection;
  final TextScaler textScaler;

  _HealthBarChartPainter({
    required this.current,
    required this.previous,
    required this.transitionKind,
    required this.progress,
    required this.rawProgress,
    required this.slideDirection,
    required this.selectedIndex,
    required this.unitBadgePath,
    required this.lowBarColor,
    required this.midBarColor,
    required this.goalMetBarColor,
    required this.selectedBarColor,
    required this.badgeFillColor,
    required this.badgeIconColor,
    required this.goalLineColor,
    required this.emptyDashColor,
    required this.todayPillColor,
    required this.axisTextColor,
    required this.todayTextColor,
    required this.textTheme,
    required this.textDirection,
    required this.textScaler,
  });

  Color _resolveBarColor({
    required _ChartSnapshot snapshot,
    required int focus,
    required bool hitGoal,
    required bool isSelected,
  }) {
    if (isSelected) return selectedBarColor;
    if (snapshot.showGoalLine && hitGoal) return goalMetBarColor;
    if (snapshot.showGoalLine && snapshot.goalValue > 0) {
      return focus >= (snapshot.goalValue * 0.5) ? midBarColor : lowBarColor;
    }
    // Day view (hourly): differentiate peak hours (>= 45% of max) vs lighter hours
    return snapshot.effectiveMax > 0 && focus >= (snapshot.effectiveMax * 0.45)
        ? midBarColor
        : lowBarColor;
  }

  static const double _rightAxisWidth = 44.0;
  static const double _topPadding = 12.0;
  static const double _bottomAxisHeight = 28.0;

  @override
  void paint(Canvas canvas, Size size) {
    final plotWidth = math.max(120.0, size.width - _rightAxisWidth - 8.0);
    final plotHeight = math.max(
      40.0,
      size.height - _topPadding - _bottomAxisHeight,
    );
    final baselineY = _topPadding + plotHeight;

    final prev = previous;
    final hasPrev = prev != null && rawProgress < 1.0;

    final interpolatedMax = hasPrev
        ? ui.lerpDouble(prev.effectiveMax, current.effectiveMax, progress)!
        : current.effectiveMax;
    final interpolatedGoal = hasPrev
        ? ui.lerpDouble(
            prev.goalValue.toDouble(),
            current.goalValue.toDouble(),
            progress,
          )!
        : current.goalValue.toDouble();

    // 1. Goal line (drawn behind bars or cleanly across plot)
    final currentGoalAlpha = current.showGoalLine
        ? (hasPrev && !prev.showGoalLine ? progress : 1.0)
        : (hasPrev && prev.showGoalLine ? (1.0 - progress) : 0.0);

    if (currentGoalAlpha > 0.01 && interpolatedMax > 0) {
      final goalRatio = (interpolatedGoal / interpolatedMax).clamp(0.0, 1.0);
      final goalY = baselineY - (goalRatio * plotHeight);
      final linePaint = Paint()
        ..color = goalLineColor.withValues(alpha: 0.78 * currentGoalAlpha)
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(0, goalY),
        Offset(plotWidth, goalY),
        linePaint,
      );
    }

    // 2. Clip plot area horizontally so sliding bars never bleed over Y-axis
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, plotWidth, size.height));

    if (hasPrev && transitionKind == _TransitionKind.periodSlide) {
      // Outgoing period slides out in slideDirection
      final exitAlpha = (1.0 - rawProgress * 1.45).clamp(0.0, 1.0);
      final exitDx = slideDirection * plotWidth * 0.42 * progress;
      if (exitAlpha > 0.01) {
        _paintSnapshotBarsAndXAxis(
          canvas: canvas,
          snapshot: prev,
          plotWidth: plotWidth,
          plotHeight: plotHeight,
          baselineY: baselineY,
          effectiveMax: interpolatedMax,
          dxOffset: exitDx,
          alpha: exitAlpha,
          heightScale: 1.0,
          badgeScale: 1.0,
          allowSelection: false,
        );
      }

      // Incoming period slides in from -slideDirection
      final enterAlpha = (rawProgress * 1.45).clamp(0.0, 1.0);
      final enterDx = -slideDirection * plotWidth * 0.42 * (1.0 - progress);
      _paintSnapshotBarsAndXAxis(
        canvas: canvas,
        snapshot: current,
        plotWidth: plotWidth,
        plotHeight: plotHeight,
        baselineY: baselineY,
        effectiveMax: interpolatedMax,
        dxOffset: enterDx,
        alpha: enterAlpha,
        heightScale: 0.88 + 0.12 * progress,
        badgeScale: _badgePopScale(rawProgress),
        allowSelection: true,
      );
    } else if (hasPrev && transitionKind == _TransitionKind.rangeMorph) {
      // Range switch morph: previous fades & settles down, new grows cleanly from baseline
      final exitAlpha = (1.0 - rawProgress * 2.1).clamp(0.0, 1.0);
      if (exitAlpha > 0.01) {
        _paintSnapshotBarsAndXAxis(
          canvas: canvas,
          snapshot: prev,
          plotWidth: plotWidth,
          plotHeight: plotHeight,
          baselineY: baselineY,
          effectiveMax: interpolatedMax,
          dxOffset: 0.0,
          alpha: exitAlpha,
          heightScale: 1.0 - 0.35 * progress,
          badgeScale: 1.0 - progress,
          allowSelection: false,
        );
      }

      final enterAlpha = (rawProgress * 1.6).clamp(0.0, 1.0);
      _paintSnapshotBarsAndXAxis(
        canvas: canvas,
        snapshot: current,
        plotWidth: plotWidth,
        plotHeight: plotHeight,
        baselineY: baselineY,
        effectiveMax: interpolatedMax,
        dxOffset: 0.0,
        alpha: enterAlpha,
        heightScale: progress,
        badgeScale: _badgePopScale(rawProgress),
        allowSelection: true,
        staggerStrength: 0.14,
      );
    } else if (hasPrev && transitionKind == _TransitionKind.dataUpdate) {
      // Smoothly interpolate heights when goal or data updates in place
      _paintInterpolatedBars(
        canvas: canvas,
        prev: prev,
        curr: current,
        plotWidth: plotWidth,
        plotHeight: plotHeight,
        baselineY: baselineY,
        effectiveMax: interpolatedMax,
        t: progress,
      );
    } else {
      // Initial mount reveal from baseline (or settled state)
      final settled = rawProgress >= 1.0;
      _paintSnapshotBarsAndXAxis(
        canvas: canvas,
        snapshot: current,
        plotWidth: plotWidth,
        plotHeight: plotHeight,
        baselineY: baselineY,
        effectiveMax: current.effectiveMax,
        dxOffset: 0.0,
        alpha: 1.0,
        heightScale: settled ? 1.0 : progress,
        badgeScale: settled ? 1.0 : _badgePopScale(rawProgress),
        allowSelection: true,
        staggerStrength: settled ? 0.0 : 0.16,
      );
    }

    canvas.restore();

    // 3. Right Y-axis tick labels (cross-fade when scale changes)
    if (hasPrev &&
        (prev.effectiveMax != current.effectiveMax ||
            prev.showGoalLine != current.showGoalLine ||
            prev.goalValue != current.goalValue)) {
      final outAlpha = (1.0 - rawProgress * 1.8).clamp(0.0, 1.0);
      final inAlpha = (rawProgress * 1.6 - 0.15).clamp(0.0, 1.0);
      if (outAlpha > 0.01) {
        _paintRightYAxis(
          canvas: canvas,
          snapshot: prev,
          size: size,
          plotHeight: plotHeight,
          baselineY: baselineY,
          alpha: outAlpha,
        );
      }
      if (inAlpha > 0.01) {
        _paintRightYAxis(
          canvas: canvas,
          snapshot: current,
          size: size,
          plotHeight: plotHeight,
          baselineY: baselineY,
          alpha: inAlpha,
        );
      }
    } else {
      _paintRightYAxis(
        canvas: canvas,
        snapshot: current,
        size: size,
        plotHeight: plotHeight,
        baselineY: baselineY,
        alpha: 1.0,
      );
    }
  }

  double _badgePopScale(double t) {
    if (t < 0.45) return 0.0;
    final local = ((t - 0.45) / 0.55).clamp(0.0, 1.0);
    return Curves.easeOutBack.transform(local);
  }

  double _barWidthForRange(ChartRange range, double slotWidth) {
    switch (range) {
      case ChartRange.day:
        return (slotWidth * 0.64).clamp(4.0, 12.0);
      case ChartRange.week:
        return (slotWidth * 0.72).clamp(18.0, 44.0);
      case ChartRange.month:
        return (slotWidth * 0.62).clamp(4.0, 10.0);
      case ChartRange.threeMonths:
        return (slotWidth * 0.68).clamp(8.0, 20.0);
      case ChartRange.year:
        return (slotWidth * 0.68).clamp(9.0, 22.0);
    }
  }

  void _paintSnapshotBarsAndXAxis({
    required Canvas canvas,
    required _ChartSnapshot snapshot,
    required double plotWidth,
    required double plotHeight,
    required double baselineY,
    required double effectiveMax,
    required double dxOffset,
    required double alpha,
    required double heightScale,
    required double badgeScale,
    required bool allowSelection,
    double staggerStrength = 0.0,
  }) {
    final items = snapshot.items;
    final count = items.length;
    if (count == 0) return;

    final slotWidth = plotWidth / count;
    final barWidth = _barWidthForRange(snapshot.range, slotWidth);
    final hasAnySelection = allowSelection && selectedIndex != null;

    for (int i = 0; i < count; i++) {
      final item = items[i];
      final focus = item['focus'] as int? ?? 0;
      final hitGoal = item['hitGoal'] as bool? ?? false;
      final isHighlighted = item['isHighlighted'] as bool? ?? false;
      final axisLabel = item['axisLabel'] as String? ?? '';
      final showTick = item['showTick'] as bool? ?? false;
      final showDot = item['showDot'] as bool? ?? false;

      final centerX = slotWidth * (i + 0.5) + dxOffset;
      final isSelected = allowSelection && selectedIndex == i;
      final dimMultiplier = hasAnySelection && !isSelected ? 0.38 : 1.0;
      final effectiveAlpha = (alpha * dimMultiplier).clamp(0.0, 1.0);

      // Compute staggered reveal for this bar
      double barReveal = heightScale;
      if (staggerStrength > 0 && count > 1) {
        final delay = (i / (count - 1)) * staggerStrength;
        barReveal = ((heightScale - delay) / (1.0 - delay)).clamp(0.0, 1.0);
      }

      if (focus <= 0) {
        // Empty indicator
        if (snapshot.range == ChartRange.week) {
          final dashRect = RRect.fromRectAndRadius(
            Rect.fromLTWH(
              centerX - barWidth / 2,
              baselineY - 2.5,
              barWidth,
              2.5,
            ),
            const Radius.circular(1.25),
          );
          final dashColor = isHighlighted
              ? goalMetBarColor.withValues(alpha: 0.65 * effectiveAlpha)
              : emptyDashColor.withValues(alpha: effectiveAlpha);
          canvas.drawRRect(dashRect, Paint()..color = dashColor);
        }
      } else {
        final fraction = effectiveMax > 0
            ? (focus / effectiveMax).clamp(0.0, 1.0)
            : 0.0;
        final targetHeight = math.max(3.5, fraction * plotHeight);
        final barHeight = math.max(2.5, targetHeight * barReveal);
        final top = baselineY - barHeight;
        final left = centerX - barWidth / 2;

        final radius = math.min(barWidth / 2, barHeight / 2);
        final rrect = RRect.fromRectAndRadius(
          Rect.fromLTWH(left, top, barWidth, barHeight),
          Radius.circular(radius),
        );

        final baseColor = _resolveBarColor(
          snapshot: snapshot,
          focus: focus,
          hitGoal: hitGoal,
          isSelected: isSelected,
        );
        canvas.drawRRect(
          rrect,
          Paint()..color = baseColor.withValues(alpha: effectiveAlpha),
        );

        // Scalloped rosette goal-met badge inside wide bars (Week view)
        if (snapshot.showGoalLine && hitGoal && barWidth >= 20.0) {
          final badgeSize = (barWidth * 0.72).clamp(16.0, 32.0);
          final topInset = ((barWidth - badgeSize) / 2).clamp(3.0, 8.0);
          if (barHeight >= badgeSize + topInset * 1.5 && badgeScale > 0.05) {
            final badgeCenterX = centerX;
            final badgeCenterY = top + topInset + badgeSize / 2;
            _paintGoalBadge(
              canvas: canvas,
              center: Offset(badgeCenterX, badgeCenterY),
              size: badgeSize * badgeScale,
              alpha: effectiveAlpha,
            );
          }
        }
      }

      // X-axis ticks, baseline dots, and labels
      if (showTick) {
        canvas.drawLine(
          Offset(centerX, baselineY + 4),
          Offset(centerX, baselineY + 8),
          Paint()
            ..color = axisTextColor.withValues(alpha: 0.65 * alpha)
            ..strokeWidth = 1.2
            ..strokeCap = StrokeCap.round,
        );
      } else if (showDot) {
        canvas.drawCircle(
          Offset(centerX, baselineY + 6),
          1.35,
          Paint()..color = axisTextColor.withValues(alpha: 0.45 * alpha),
        );
      }

      if (axisLabel.isNotEmpty) {
        _paintXAxisLabel(
          canvas: canvas,
          label: axisLabel,
          centerX: centerX,
          baselineY: baselineY,
          isHighlighted: isHighlighted,
          alpha: alpha,
          showCirclePill:
              isHighlighted &&
              (snapshot.range == ChartRange.week ||
                  snapshot.range == ChartRange.month ||
                  snapshot.range == ChartRange.year),
          compactFont: count > 14,
        );
      }
    }
  }

  void _paintInterpolatedBars({
    required Canvas canvas,
    required _ChartSnapshot prev,
    required _ChartSnapshot curr,
    required double plotWidth,
    required double plotHeight,
    required double baselineY,
    required double effectiveMax,
    required double t,
  }) {
    final items = curr.items;
    final count = items.length;
    if (count == 0) return;

    final slotWidth = plotWidth / count;
    final barWidth = _barWidthForRange(curr.range, slotWidth);
    final hasAnySelection = selectedIndex != null;

    for (int i = 0; i < count; i++) {
      final currItem = items[i];
      final prevFocus = i < prev.items.length
          ? (prev.items[i]['focus'] as int? ?? 0).toDouble()
          : 0.0;
      final currFocus = (currItem['focus'] as int? ?? 0).toDouble();
      final lerpedFocus = ui.lerpDouble(prevFocus, currFocus, t)!;

      final hitGoal = currItem['hitGoal'] as bool? ?? false;
      final prevHitGoal = i < prev.items.length
          ? (prev.items[i]['hitGoal'] as bool? ?? false)
          : false;
      final isHighlighted = currItem['isHighlighted'] as bool? ?? false;
      final axisLabel = currItem['axisLabel'] as String? ?? '';
      final showTick = currItem['showTick'] as bool? ?? false;
      final showDot = currItem['showDot'] as bool? ?? false;

      final centerX = slotWidth * (i + 0.5);
      final isSelected = selectedIndex == i;
      final alpha = hasAnySelection && !isSelected ? 0.38 : 1.0;

      if (lerpedFocus <= 0.1) {
        if (curr.range == ChartRange.week) {
          final dashRect = RRect.fromRectAndRadius(
            Rect.fromLTWH(
              centerX - barWidth / 2,
              baselineY - 2.5,
              barWidth,
              2.5,
            ),
            const Radius.circular(1.25),
          );
          canvas.drawRRect(
            dashRect,
            Paint()..color = emptyDashColor.withValues(alpha: alpha),
          );
        }
      } else {
        final fraction = effectiveMax > 0
            ? (lerpedFocus / effectiveMax).clamp(0.0, 1.0)
            : 0.0;
        final barHeight = math.max(3.5, fraction * plotHeight);
        final top = baselineY - barHeight;
        final left = centerX - barWidth / 2;
        final radius = math.min(barWidth / 2, barHeight / 2);

        final prevColor = _resolveBarColor(
          snapshot: prev,
          focus: prevFocus.round(),
          hitGoal: prevHitGoal,
          isSelected: isSelected,
        );
        final currColor = _resolveBarColor(
          snapshot: curr,
          focus: currFocus.round(),
          hitGoal: hitGoal,
          isSelected: isSelected,
        );
        final barColor = Color.lerp(prevColor, currColor, t)!;

        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(left, top, barWidth, barHeight),
            Radius.circular(radius),
          ),
          Paint()..color = barColor.withValues(alpha: alpha),
        );

        if (curr.showGoalLine && hitGoal && barWidth >= 20.0) {
          final badgeSize = (barWidth * 0.72).clamp(16.0, 32.0);
          final topInset = ((barWidth - badgeSize) / 2).clamp(3.0, 8.0);
          final badgeScale = prevHitGoal ? 1.0 : Curves.easeOutBack.transform(t);
          if (barHeight >= badgeSize + topInset * 1.5 && badgeScale > 0.05) {
            _paintGoalBadge(
              canvas: canvas,
              center: Offset(centerX, top + topInset + badgeSize / 2),
              size: badgeSize * badgeScale,
              alpha: alpha,
            );
          }
        }
      }

      if (showTick) {
        canvas.drawLine(
          Offset(centerX, baselineY + 4),
          Offset(centerX, baselineY + 8),
          Paint()
            ..color = axisTextColor.withValues(alpha: 0.65)
            ..strokeWidth = 1.2
            ..strokeCap = StrokeCap.round,
        );
      } else if (showDot) {
        canvas.drawCircle(
          Offset(centerX, baselineY + 6),
          1.35,
          Paint()..color = axisTextColor.withValues(alpha: 0.45),
        );
      }

      if (axisLabel.isNotEmpty) {
        _paintXAxisLabel(
          canvas: canvas,
          label: axisLabel,
          centerX: centerX,
          baselineY: baselineY,
          isHighlighted: isHighlighted,
          alpha: 1.0,
          showCirclePill:
              isHighlighted &&
              (curr.range == ChartRange.week ||
                  curr.range == ChartRange.month ||
                  curr.range == ChartRange.year),
          compactFont: count > 14,
        );
      }
    }
  }

  void _paintGoalBadge({
    required Canvas canvas,
    required Offset center,
    required double size,
    required double alpha,
  }) {
    canvas.save();
    canvas.translate(center.dx - size / 2, center.dy - size / 2);
    canvas.scale(size, size);
    canvas.drawPath(
      unitBadgePath,
      Paint()..color = badgeFillColor.withValues(alpha: alpha),
    );
    canvas.restore();

    // Crisp checkmark centered inside the rosette
    final checkPaint = Paint()
      ..color = badgeIconColor.withValues(alpha: alpha)
      ..strokeWidth = (size * 0.11).clamp(1.6, 2.6)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(center.dx - size * 0.21, center.dy + size * 0.02)
      ..lineTo(center.dx - size * 0.04, center.dy + size * 0.18)
      ..lineTo(center.dx + size * 0.24, center.dy - size * 0.15);
    canvas.drawPath(path, checkPaint);
  }

  void _paintXAxisLabel({
    required Canvas canvas,
    required String label,
    required double centerX,
    required double baselineY,
    required bool isHighlighted,
    required double alpha,
    required bool showCirclePill,
    required bool compactFont,
  }) {
    final labelCenterY = baselineY + 17.5;

    if (showCirclePill) {
      canvas.drawCircle(
        Offset(centerX, labelCenterY),
        9.5,
        Paint()..color = todayPillColor.withValues(alpha: alpha),
      );
    }

    final style = textTheme.labelSmall?.copyWith(
      fontFamily: 'GoogleSansFlex',
      fontSize: compactFont ? 10.0 : 11.5,
      fontWeight: isHighlighted ? FontWeight.w700 : FontWeight.w500,
      color: (isHighlighted ? todayTextColor : axisTextColor).withValues(
        alpha: alpha,
      ),
    );

    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      maxLines: 1,
      textDirection: textDirection,
      textScaler: textScaler,
    )..layout();

    final dx = (centerX - painter.width / 2).clamp(
      0.0,
      double.infinity,
    );
    painter.paint(
      canvas,
      Offset(dx, labelCenterY - painter.height / 2),
    );
    painter.dispose();
  }

  void _paintRightYAxis({
    required Canvas canvas,
    required _ChartSnapshot snapshot,
    required Size size,
    required double plotHeight,
    required double baselineY,
    required double alpha,
  }) {
    final maxVal = snapshot.effectiveMax;
    if (maxVal <= 0) return;

    final axisLeft = size.width - _rightAxisWidth;
    final goalRatio = snapshot.showGoalLine
        ? (snapshot.goalValue / maxVal).clamp(0.0, 1.0)
        : -1.0;
    final goalY = goalRatio >= 0 ? baselineY - (goalRatio * plotHeight) : -100.0;

    void drawTick(double y, String text, {required bool isGoal}) {
      final style = textTheme.labelSmall?.copyWith(
        fontFamily: 'GoogleSansFlex',
        fontSize: 10.5,
        fontWeight: isGoal ? FontWeight.w700 : FontWeight.w500,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: (isGoal ? goalLineColor : axisTextColor.withValues(alpha: 0.72))
            .withValues(alpha: isGoal ? alpha : alpha * 0.72),
      );
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        maxLines: 1,
        textDirection: textDirection,
        textScaler: textScaler,
      )..layout();
      painter.paint(
        canvas,
        Offset(axisLeft, (y - painter.height / 2).clamp(0.0, size.height - 14)),
      );
      painter.dispose();
    }

    // Always draw 0 at baseline
    drawTick(baselineY, '0', isGoal: false);

    // Goal tick if visible
    if (snapshot.showGoalLine) {
      drawTick(goalY, snapshot.goalLabel, isGoal: true);
    }

    // 1/3, 2/3, and top ticks (skip if colliding vertically with Goal label)
    final fractions = snapshot.showGoalLine && maxVal <= snapshot.goalValue
        ? [1 / 3, 2 / 3]
        : [1 / 3, 2 / 3, 1.0];

    for (final f in fractions) {
      final y = baselineY - f * plotHeight;
      if (snapshot.showGoalLine && (y - goalY).abs() < 15.0) {
        continue;
      }
      if ((y - baselineY).abs() < 14.0) continue;
      final label = PomodoroChartCanvas.formatAxisDuration(
        (maxVal * f).round(),
      );
      drawTick(y, label, isGoal: false);
    }
  }

  @override
  bool shouldRepaint(covariant _HealthBarChartPainter oldDelegate) {
    return true;
  }
}
