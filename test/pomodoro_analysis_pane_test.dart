import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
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
        minutes: 25,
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
    'PomodoroAnalysisPane supports range switching (D/W/M/Y) and period navigation (<, >, history)',
    (WidgetTester tester) async {
      final provider = PomodoroProvider();
      await tester.pump(const Duration(milliseconds: 50));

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

      Finder headerText(String text) => find.descendant(
        of: find.byType(PomodoroAnalysisHeader),
        matching: find.text(text),
      );

      // Default range is Week
      expect(headerText('This week'), findsOneWidget);
      expect(headerText('Week'), findsWidgets);

      // Switch to Day
      await tester.tap(find.text('D').first);
      await tester.pumpAndSettle();
      expect(headerText('Today'), findsOneWidget);
      expect(headerText('Day'), findsWidgets);

      // Navigate previous (<) -> Yesterday
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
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
      expect(headerText('This month'), findsOneWidget);
      expect(headerText('Month'), findsWidgets);

      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();
      expect(headerText('This month'), findsNothing);

      // Switch to Year (resets offset to 0)
      await tester.tap(find.text('Y').first);
      await tester.pumpAndSettle();
      expect(headerText('This year'), findsOneWidget);
      expect(headerText('Year'), findsWidgets);

      // Navigate previous (<) -> previous year, then history -> This year
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();
      expect(headerText('${DateTime.now().year - 1}'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.history_rounded));
      await tester.pumpAndSettle();
      expect(headerText('This year'), findsOneWidget);

      // Switch back to Week
      await tester.tap(find.text('W').first);
      await tester.pumpAndSettle();
      expect(headerText('This week'), findsOneWidget);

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
      expect(find.text('Total Focus'), findsOneWidget);
      expect(find.text('Sessions Done'), findsOneWidget);
      expect(find.text('Active Days'), findsOneWidget);

      // Verify Sessions Done card container uses surfaceContainerLowest (not tertiaryContainer or onTertiary)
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
      expect(decoration.color, isNot(equals(colorScheme.tertiaryContainer)));
    },
  );

  testWidgets(
    'PomodoroChartCanvas renders Day and Year scrollable views without crashing or overflowing',
    (WidgetTester tester) async {
      final now = DateTime.now();
      final logs = buildSampleLogs();

      final dayItems = PomodoroChartCanvas.buildDayBlocks(logs, now, 0, 30);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: PomodoroChartCanvas(
                range: ChartRange.day,
                offset: 0,
                items: dayItems,
                goalValue: 30,
                goalLabel: '30m',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(SingleChildScrollView), findsWidgets);

      final yearItems = PomodoroChartCanvas.buildYearMonths(logs, now, 0, 600);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: PomodoroChartCanvas(
                range: ChartRange.year,
                offset: 0,
                items: yearItems,
                goalValue: 600,
                goalLabel: '10h',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(SingleChildScrollView), findsWidgets);
    },
  );

  testWidgets(
    'PomodoroHeroStat displays consistent / day subtitle without redundant Total or Last chips',
    (WidgetTester tester) async {
      final logs = buildSampleLogs();

      for (final range in [ChartRange.week, ChartRange.month, ChartRange.year]) {
        for (final offset in [0, -1]) {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: PomodoroHeroStat(
                  range: range,
                  offset: offset,
                  sessionLog: logs,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('/ day'), findsOneWidget);
          expect(find.textContaining('Total'), findsNothing);
          expect(find.textContaining('Last'), findsNothing);
        }
      }
    },
  );
}
