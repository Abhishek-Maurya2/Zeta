import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zeta/database/database_provider.dart';
import 'package:zeta/models/pomodoro.dart';
import 'package:zeta/pages/pomodoro/components/pomodoro_analysis_header.dart';
import 'package:zeta/pages/pomodoro/components/pomodoro_chart_canvas.dart';
import 'package:zeta/pages/pomodoro/components/pomodoro_hero_stat.dart';
import 'package:zeta/pages/pomodoro/components/pomodoro_summary_cards.dart';
import 'package:zeta/pages/pomodoro/pomodoro_analysis_pane.dart';
import 'package:zeta/providers/pomodoro_provider.dart';
import 'package:zeta/services/preferences_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.instance.init();
    await PreferencesService.instance.prefs.clear();
    try {
      final db = DatabaseProvider.instance.db;
      await db.delete(db.pomodoroSessionsTable).go();
    } catch (_) {}
  });

  List<PomodoroSessionLog> buildSampleLogs() {
    final now = DateTime.now();
    return [
      PomodoroSessionLog(
        id: 'log-1',
        completedAt: now.subtract(const Duration(hours: 2)).millisecondsSinceEpoch,
        minutes: 75,
        mode: PomodoroMode.focus,
      ),
      PomodoroSessionLog(
        id: 'log-2',
        completedAt: now.subtract(const Duration(days: 1, hours: 3)).millisecondsSinceEpoch,
        minutes: 50,
        mode: PomodoroMode.focus,
      ),
      PomodoroSessionLog(
        id: 'log-3',
        completedAt: now.subtract(const Duration(days: 2, hours: 1)).millisecondsSinceEpoch,
        minutes: 30,
        mode: PomodoroMode.focus,
      ),
    ];
  }

  testWidgets(
    'PomodoroAnalysisPane supports range switching (D/W/M/3M/Y), period navigation (<, >, history), single goal button, and chart callout drill-down',
    (WidgetTester tester) async {
      final provider = PomodoroProvider();
      await tester.pump(const Duration(milliseconds: 50));
      provider.sessionLog.addAll(buildSampleLogs());

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<PomodoroProvider>.value(
            value: provider,
            child: const Scaffold(
              body: PomodoroAnalysisPane(),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Only a single goal control is shown (no duplicate above + below chart)
      expect(find.byIcon(Icons.tune_rounded), findsOneWidget);

      final now = DateTime.now();
      Finder headerText(String text) => find.descendant(
        of: find.byType(PomodoroAnalysisHeader),
        matching: find.text(text),
      );

      // Default range is Week
      expect(
        headerText(
          PomodoroAnalysisHeader.formatPeriodTitle(ChartRange.week, 0, now),
        ),
        findsOneWidget,
      );
      expect(find.text('D'), findsWidgets);
      expect(find.text('Week'), findsWidgets);
      expect(find.text('M'), findsWidgets);
      expect(find.text('3M'), findsWidgets);
      expect(find.text('Y'), findsWidgets);

      // Switch to Day
      await tester.tap(find.text('D').first);
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pumpAndSettle();
      expect(headerText('Today'), findsOneWidget);
      expect(find.text('Day'), findsWidgets);

      // Navigate previous (<) -> Yesterday
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pumpAndSettle();
      expect(headerText('Yesterday'), findsOneWidget);

      // Navigate next (>) -> Today
      await tester.tap(find.byIcon(Icons.chevron_right_rounded));
      await tester.pumpAndSettle();
      expect(headerText('Today'), findsOneWidget);

      // Navigate back twice, then jump to current with history button
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();
      expect(headerText('Today'), findsNothing);

      await tester.tap(find.byIcon(Icons.history_rounded));
      await tester.pumpAndSettle();
      expect(headerText('Today'), findsOneWidget);

      // Switch to Month and navigate previous (<)
      await tester.tap(find.text('M').first);
      await tester.pumpAndSettle();
      expect(find.text('Month'), findsWidgets);
      expect(
        headerText(
          PomodoroAnalysisHeader.formatPeriodTitle(ChartRange.month, 0, now),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();
      expect(
        headerText(
          PomodoroAnalysisHeader.formatPeriodTitle(ChartRange.month, -1, now),
        ),
        findsOneWidget,
      );

      // Switch to 3M
      await tester.tap(find.text('3M').first);
      await tester.pumpAndSettle();
      expect(find.text('3 Months'), findsWidgets);
      expect(
        headerText(
          PomodoroAnalysisHeader.formatPeriodTitle(ChartRange.threeMonths, 0, now),
        ),
        findsOneWidget,
      );

      // Switch to Year (resets offset to 0)
      await tester.tap(find.text('Y').first);
      await tester.pumpAndSettle();
      expect(find.text('Year'), findsWidgets);
      expect(headerText('This year'), findsOneWidget);

      // Navigate previous (<) -> previous year, then history -> This year
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();
      expect(headerText('${now.year - 1}'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.history_rounded));
      await tester.pumpAndSettle();
      expect(headerText('This year'), findsOneWidget);

      // Switch back to Week, drill into Yesterday from the breakdown list, and verify Day sessions render
      await tester.tap(find.text('W').first);
      await tester.pumpAndSettle();
      final yesterdayFinder = find.text('Yesterday');
      expect(yesterdayFinder, findsOneWidget);
      await tester.ensureVisible(yesterdayFinder);
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getCenter(yesterdayFinder));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(headerText('Yesterday'), findsOneWidget);
      expect(find.text('Sessions'), findsOneWidget);

      // Go back to Week and verify tapping Today's bar callout also drills into Day view
      await tester.ensureVisible(find.text('W').first);
      await tester.tap(find.text('W').first);
      await tester.pumpAndSettle();
      final canvasRect = tester.getRect(find.byType(PomodoroChartCanvas));
      final plotWidth = canvasRect.width - 52.0;
      await tester.tapAt(
        Offset(canvasRect.left + plotWidth * (6.5 / 7.0), canvasRect.center.dy),
      );
      await tester.pumpAndSettle();
      final calloutFinder = find.descendant(
        of: find.byType(PomodoroChartCanvas),
        matching: find.text('1h 15m'),
      );
      expect(calloutFinder, findsOneWidget);
      await tester.tap(calloutFinder);
      await tester.pumpAndSettle();
      expect(headerText('Today'), findsOneWidget);

      provider.dispose();
    },
  );

  testWidgets(
    'PomodoroSummaryCards uses surfaceContainerLowest on Sessions Done and lays out cleanly at 320px width',
    (WidgetTester tester) async {
      final colorScheme = ColorScheme.fromSeed(seedColor: Colors.teal);
      final logs = buildSampleLogs();

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(colorScheme: colorScheme),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                child: SingleChildScrollView(
                  child: PomodoroSummaryCards(
                    sessionLog: logs,
                    range: ChartRange.week,
                    offset: 0,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Daily avg'), findsOneWidget);
      expect(find.text('Sessions Done'), findsOneWidget);
      expect(find.text('Active Days'), findsOneWidget);

      final sessionsCardFinder = find.ancestor(
        of: find.text('Sessions Done'),
        matching: find.byWidgetPredicate((widget) {
          if (widget is Container && widget.decoration is BoxDecoration) {
            final dec = widget.decoration as BoxDecoration;
            return dec.borderRadius == BorderRadius.circular(20);
          }
          return false;
        }),
      );
      expect(sessionsCardFinder, findsOneWidget);

      final container = tester.widget<Container>(sessionsCardFinder);
      final decoration = container.decoration as BoxDecoration;
      expect(decoration.color, equals(colorScheme.surfaceContainerLowest));
    },
  );

  testWidgets(
    'PomodoroChartCanvas renders all 5 ranges and supports tap selection callout without overflowing',
    (WidgetTester tester) async {
      final now = DateTime.now();
      final logs = buildSampleLogs();

      final builders = <ChartRange, List<Map<String, dynamic>>>{
        ChartRange.day: PomodoroChartCanvas.buildDayBlocks(logs, now, 0, 60),
        ChartRange.week: PomodoroChartCanvas.buildWeekDays(
          logs,
          now,
          0,
          PomodoroChartCanvas.toLocalDateStr(now),
          60,
        ),
        ChartRange.month: PomodoroChartCanvas.buildMonthDays(logs, now, 0, 60),
        ChartRange.threeMonths:
            PomodoroChartCanvas.buildThreeMonthWeeks(logs, now, 0, 60),
        ChartRange.year: PomodoroChartCanvas.buildYearMonths(logs, now, 0, 60),
      };

      for (final entry in builders.entries) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 340,
                child: PomodoroChartCanvas(
                  range: entry.key,
                  offset: 0,
                  items: entry.value,
                  goalValue: 60,
                  goalLabel: '1h',
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 120));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      // Tap last bar in Week view -> shows floating callout pill
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 340,
              child: PomodoroChartCanvas(
                range: ChartRange.week,
                offset: 0,
                items: builders[ChartRange.week]!,
                goalValue: 60,
                goalLabel: '1h',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final canvasRect = tester.getRect(find.byType(PomodoroChartCanvas));
      await tester.tapAt(Offset(canvasRect.left + 260, canvasRect.center.dy));
      await tester.pumpAndSettle();
      expect(find.text('1h 15m'), findsOneWidget);
    },
  );

  testWidgets(
    'PomodoroHeroStat displays Google Health-style inline goal / avg subtitles',
    (WidgetTester tester) async {
      final logs = buildSampleLogs();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PomodoroHeroStat(
              range: ChartRange.day,
              offset: 0,
              sessionLog: logs,
              dailyGoalMinutes: 60,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('of 1h goal'), findsOneWidget);

      for (final range in [
        ChartRange.week,
        ChartRange.month,
        ChartRange.threeMonths,
        ChartRange.year,
      ]) {
        for (final offset in [0, -1]) {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: PomodoroHeroStat(
                  range: range,
                  offset: offset,
                  sessionLog: logs,
                  dailyGoalMinutes: 60,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('per day (avg)'), findsOneWidget);
        }
      }
    },
  );
}
