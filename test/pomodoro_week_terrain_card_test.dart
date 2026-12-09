import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zeta/database/database_provider.dart';
import 'package:zeta/pages/home/components/pomodoro_week_terrain_card.dart';
import 'package:zeta/pages/pomodoro/components/pomodoro_chart_canvas.dart';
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

  Widget buildCardApp({
    required PomodoroProvider provider,
    required double width,
  }) {
    return MaterialApp(
      home: ChangeNotifierProvider<PomodoroProvider>.value(
        value: provider,
        child: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              child: const PomodoroWeekTerrainCard(),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets(
    'PomodoroWeekTerrainCard overflows from left and scrolls horizontally on narrow screens without wrapping labels',
    (WidgetTester tester) async {
      final provider = PomodoroProvider();
      await tester.pump(const Duration(milliseconds: 50));

      final now = DateTime.now();
      final days = PomodoroChartCanvas.buildWeekDays(
        const [],
        now,
        0,
        PomodoroChartCanvas.toLocalDateStr(now),
        provider.settings.weekDailyGoalMinutes,
      );
      final oldestLabel = days.first['label'] as String;
      final todayLabel = days.last['label'] as String;

      await tester.pumpWidget(buildCardApp(provider: provider, width: 280));
      await tester.pumpAndSettle();

      // Should use a reversed horizontal SingleChildScrollView so content
      // anchors on the right (today) and overflows off the left edge.
      final scrollViewFinder = find.descendant(
        of: find.byType(PomodoroWeekTerrainCard),
        matching: find.byType(SingleChildScrollView),
      );
      expect(scrollViewFinder, findsOneWidget);
      final scrollView = tester.widget<SingleChildScrollView>(scrollViewFinder);
      expect(scrollView.scrollDirection, Axis.horizontal);
      expect(scrollView.reverse, isTrue);

      // All 7 day labels must remain single-line (no line wrapping).
      final cardRect = tester.getRect(find.byType(PomodoroWeekTerrainCard));
      double? singleLineHeight;
      for (final day in days) {
        final labelFinder = find.text(day['label'] as String);
        expect(labelFinder, findsOneWidget);
        final height = tester.getSize(labelFinder).height;
        singleLineHeight ??= height;
        expect(height, closeTo(singleLineHeight, 0.5));
      }

      // Initially today's label is inside the card viewport while the oldest
      // day overflows off the left edge.
      final todayRect = tester.getRect(find.text(todayLabel));
      final oldestInitialRect = tester.getRect(find.text(oldestLabel));
      expect(todayRect.right, lessThanOrEqualTo(cardRect.right));
      expect(todayRect.left, greaterThanOrEqualTo(cardRect.left));
      expect(oldestInitialRect.left, lessThan(cardRect.left));

      // Dragging right on the bar chart area itself must scroll the graph
      // horizontally to reveal the left-overflowed days.
      final chartPaintFinder = find.descendant(
        of: scrollViewFinder,
        matching: find.byType(CustomPaint),
      );
      await tester.drag(chartPaintFinder.first, const Offset(250, 0));
      await tester.pumpAndSettle();

      final oldestScrolledRect = tester.getRect(find.text(oldestLabel));
      expect(oldestScrolledRect.left, greaterThanOrEqualTo(cardRect.left));
      expect(oldestScrolledRect.right, lessThanOrEqualTo(cardRect.right));

      // Tapping a day pill still selects it without errors.
      await tester.tap(find.text(oldestLabel));
      await tester.pumpAndSettle();
      expect(find.text(days.first['tooltipLabel'] as String), findsOneWidget);
    },
  );

  testWidgets(
    'PomodoroWeekTerrainCard fits full width without horizontal scroll on wide screens',
    (WidgetTester tester) async {
      final provider = PomodoroProvider();
      await tester.pump(const Duration(milliseconds: 50));

      final now = DateTime.now();
      final days = PomodoroChartCanvas.buildWeekDays(
        const [],
        now,
        0,
        PomodoroChartCanvas.toLocalDateStr(now),
        provider.settings.weekDailyGoalMinutes,
      );

      await tester.pumpWidget(buildCardApp(provider: provider, width: 520));
      await tester.pumpAndSettle();

      final scrollViewFinder = find.descendant(
        of: find.byType(PomodoroWeekTerrainCard),
        matching: find.byType(SingleChildScrollView),
      );
      expect(scrollViewFinder, findsNothing);

      final cardRect = tester.getRect(find.byType(PomodoroWeekTerrainCard));
      for (final day in days) {
        final rect = tester.getRect(find.text(day['label'] as String));
        expect(rect.left, greaterThanOrEqualTo(cardRect.left));
        expect(rect.right, lessThanOrEqualTo(cardRect.right));
      }
    },
  );
}
