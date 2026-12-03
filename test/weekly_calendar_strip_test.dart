import 'package:flutter_test/flutter_test.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zeta/database/database_provider.dart';
import 'package:zeta/pages/home/components/weather_header_telemetry.dart';
import 'package:zeta/pages/home/components/weekly_calendar_strip.dart';
import 'package:zeta/providers/navigation_provider.dart';
import 'package:zeta/providers/task_provider.dart';
import 'package:zeta/providers/weather_provider.dart';
import 'package:zeta/services/cross_device_service.dart';
import 'package:zeta/services/preferences_service.dart';
import 'package:zeta/services/weather_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late TaskProvider taskProvider;
  late WeatherProvider weatherProvider;
  late NavigationProvider navigationProvider;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      PreferencesService.keyCrossDeviceEnabled: false,
      PreferencesService.keyShowWeatherInHeader: false,
      PreferencesService.keyWeatherEnabled: false,
    });
    await PreferencesService.instance.init();
    await PreferencesService.instance.setCrossDeviceEnabled(false);
    try {
      final db = DatabaseProvider.instance.db;
      await db.delete(db.tasksTable).go();
    } catch (_) {}

    taskProvider = TaskProvider();
    weatherProvider = WeatherProvider();
    navigationProvider = NavigationProvider();

    addTearDown(() {
      CrossDeviceService.instance.dispose();
      taskProvider.dispose();
      weatherProvider.dispose();
      navigationProvider.dispose();
    });
  });

  Widget createWidgetUnderTest({
    required Size screenSize,
    required DateTime selectedDate,
    required ValueChanged<DateTime> onSelectDate,
    required VoidCallback onResetToToday,
    int? weekOffset,
    ValueChanged<int>? onShiftWeek,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<TaskProvider>.value(value: taskProvider),
        ChangeNotifierProvider<WeatherProvider>.value(value: weatherProvider),
        ChangeNotifierProvider<NavigationProvider>.value(value: navigationProvider),
      ],
      child: MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: screenSize),
          child: Scaffold(
            body: SizedBox(
              width: screenSize.width,
              child: WeeklyCalendarStrip(
                selectedDate: selectedDate,
                onSelectDate: onSelectDate,
                onResetToToday: onResetToToday,
                weekOffset: weekOffset,
                onShiftWeek: onShiftWeek,
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets(
      'Compact mode takes all horizontal space and shows at least 4 dates',
      (tester) async {
    const compactSize = Size(400, 800);
    final now = DateTime.now();
    final selectedDate = DateTime(now.year, now.month, now.day);
    DateTime? chosenDate;

    await tester.pumpWidget(
      createWidgetUnderTest(
        screenSize: compactSize,
        selectedDate: selectedDate,
        onSelectDate: (d) => chosenDate = d,
        onResetToToday: () {},
      ),
    );
    await tester.pumpAndSettle();

    // Verify previous and next chevrons exist and do not overlap the scroll strip
    final prevChevron = find.bySemanticsLabel('Previous days');
    final nextChevron = find.bySemanticsLabel('Next days');
    expect(prevChevron, findsOneWidget);
    expect(nextChevron, findsOneWidget);

    final scrollView = find.descendant(
      of: find.byType(WeeklyCalendarStrip),
      matching: find.byType(CustomScrollView),
    );
    expect(scrollView, findsOneWidget);

    final prevRect = tester.getRect(prevChevron);
    final stripRect = tester.getRect(scrollView);
    final nextRect = tester.getRect(nextChevron);
    expect(prevRect.right, lessThanOrEqualTo(stripRect.left));
    expect(stripRect.right, lessThanOrEqualTo(nextRect.left));

    // Verify at least 4 date items are visible in the viewport
    final inkWells = find.descendant(
      of: scrollView,
      matching: find.byType(InkWell),
    );
    expect(inkWells.evaluate().length, greaterThanOrEqualTo(4));

    // Tap on a visible day item (such as today's date)
    final todayDayNum = selectedDate.day.toString();
    await tester.tap(find.text(todayDayNum).first);
    await tester.pumpAndSettle();
    expect(chosenDate, isNotNull);

    // Tap on 'Next days' chevron button
    await tester.tap(nextChevron);
    await tester.pumpAndSettle();
  });


  testWidgets(
      'Compact mode on narrow viewport (320px) shows at least 4 dates',
      (tester) async {
    const narrowSize = Size(320, 600);
    final now = DateTime.now();
    final selectedDate = DateTime(now.year, now.month, now.day);

    await tester.pumpWidget(
      createWidgetUnderTest(
        screenSize: narrowSize,
        selectedDate: selectedDate,
        onSelectDate: (_) {},
        onResetToToday: () {},
      ),
    );
    await tester.pumpAndSettle();

    // Verify at least 4 date items are visible in narrow compact mode
    final inkWells = find.descendant(
      of: find.byType(CustomScrollView),
      matching: find.byType(InkWell),
    );
    expect(inkWells.evaluate().length, greaterThanOrEqualTo(4));
  });

  testWidgets(
      'Wide mode renders chevrons and 7 unclipped days without overlap',
      (tester) async {
    const wideSize = Size(1024, 768);
    final now = DateTime.now();
    final selectedDate = DateTime(now.year, now.month, now.day);

    await tester.pumpWidget(
      createWidgetUnderTest(
        screenSize: wideSize,
        selectedDate: selectedDate,
        onSelectDate: (_) {},
        onResetToToday: () {},
      ),
    );
    await tester.pumpAndSettle();

    // In wide mode, both chevrons exist and do not overlap the scroll strip
    final prevChevron = find.bySemanticsLabel('Previous days');
    final nextChevron = find.bySemanticsLabel('Next days');
    expect(prevChevron, findsOneWidget);
    expect(nextChevron, findsOneWidget);

    final scrollView = find.descendant(
      of: find.byType(WeeklyCalendarStrip),
      matching: find.byType(CustomScrollView),
    );
    final prevRect = tester.getRect(prevChevron);
    final stripRect = tester.getRect(scrollView);
    final nextRect = tester.getRect(nextChevron);
    expect(prevRect.right, lessThanOrEqualTo(stripRect.left));
    expect(stripRect.right, lessThanOrEqualTo(nextRect.left));

    // Days are displayed in CustomScrollView cleanly inside strip bounds
    final inkWells = find.descendant(
      of: scrollView,
      matching: find.byType(InkWell),
    );
    final visiblePillRects = <Rect>[];
    for (var i = 0; i < inkWells.evaluate().length; i++) {
      final pillRect = tester.getRect(inkWells.at(i));
      if (pillRect.center.dx >= stripRect.left &&
          pillRect.center.dx <= stripRect.right) {
        visiblePillRects.add(pillRect);
      }
    }
    expect(visiblePillRects.length, equals(7));
    for (final pillRect in visiblePillRects) {
      expect(pillRect.left, greaterThanOrEqualTo(stripRect.left - 0.5));
      expect(pillRect.right, lessThanOrEqualTo(stripRect.right + 0.5));
    }
  });

  testWidgets(
      'Weather telemetry flyout renders directly below trigger and stays within screen bounds',
      (tester) async {
    final weatherNotifier = _FakeWeatherProvider();
    addTearDown(weatherNotifier.dispose);

    for (final screenSize in const [Size(360, 720), Size(1024, 768)]) {
      tester.view.physicalSize = screenSize;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<TaskProvider>.value(value: taskProvider),
            ChangeNotifierProvider<WeatherProvider>.value(
              value: weatherNotifier,
            ),
            ChangeNotifierProvider<NavigationProvider>.value(
              value: navigationProvider,
            ),
          ],
          child: MaterialApp(
            key: ValueKey(screenSize),
            home: Scaffold(
              body: Padding(
                padding: EdgeInsets.only(
                  left: screenSize.width > 600 ? 96 : 16,
                  top: 72,
                  right: 16,
                ),
                child: const Align(
                  alignment: Alignment.topLeft,
                  child: WeatherHeaderTelemetry(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final triggerRect = tester.getRect(find.byType(WeatherHeaderTelemetry));
      await tester.longPress(find.text('19°C'));
      await tester.pumpAndSettle();

      final flyoutText = find.text('Refresh Weather');
      expect(flyoutText, findsOneWidget);

      final flyoutCard = find.ancestor(
        of: flyoutText,
        matching: find.byType(Card),
      ).first;
      final cardRect = tester.getRect(flyoutCard);

      // Directly below the weather chip (8px gap)
      expect(cardRect.top, closeTo(triggerRect.bottom + 8.0, 2.0));
      // Never overflows screen left, right, or bottom edges
      expect(cardRect.left, greaterThanOrEqualTo(11.5));
      expect(cardRect.right, lessThanOrEqualTo(screenSize.width - 11.5));
      expect(cardRect.bottom, lessThanOrEqualTo(screenSize.height - 11.5));
    }
  });

  testWidgets(
      'Tasks moved to bin are excluded from tasksByDateKey and WeeklyCalendarStrip',
      (tester) async {
    const wideSize = Size(1200, 800);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    final dueStr =
        '${tomorrow.year}-${tomorrow.month.toString().padLeft(2, '0')}-${tomorrow.day.toString().padLeft(2, '0')}';
    final dateKey = '${tomorrow.year}-${tomorrow.month}-${tomorrow.day}';

    final taskId = await taskProvider.addTask(
      title: 'Binned task',
      dueDate: dueStr,
    );

    await tester.pumpWidget(
      createWidgetUnderTest(
        screenSize: wideSize,
        selectedDate: today,
        onSelectDate: (_) {},
        onResetToToday: () {},
      ),
    );
    await tester.pumpAndSettle();

    expect(taskProvider.tasksByDateKey[dateKey], hasLength(1));
    expect(
      find.byWidgetPredicate(
        (w) => w is M3ETooltip && (w.message?.contains('1 pending') ?? false),
      ),
      findsOneWidget,
    );

    taskProvider.deleteTask(taskId);
    await tester.pumpAndSettle();

    expect(taskProvider.binCount, 1);
    expect(taskProvider.tasksByDateKey[dateKey], isNull);
    expect(taskProvider.activeTasks, isEmpty);
    expect(
      find.byWidgetPredicate(
        (w) => w is M3ETooltip && (w.message?.contains('1 pending') ?? false),
      ),
      findsNothing,
    );
  });
}

class _FakeWeatherProvider extends ChangeNotifier implements WeatherProvider {
  @override
  bool get weatherEnabled => true;

  @override
  bool get showWeatherInHeader => true;

  @override
  bool get isWeatherLoading => false;

  @override
  String get cityName => 'Bengaluru';

  @override
  WeatherData? get weatherData => WeatherData(
        temperature: 19,
        weatherCode: 0,
        condition: 'Clear Sky',
        humidity: 55,
        windSpeed: 12,
        cityName: 'Bengaluru',
        fetchedAt: DateTime(2026, 11, 29, 20),
        isDay: false,
        hourlyForecast: [
          HourlyForecast(
            time: DateTime(2026, 11, 29, 20),
            temperature: 19,
            weatherCode: 0,
            isDay: false,
          ),
          HourlyForecast(
            time: DateTime(2026, 11, 29, 21),
            temperature: 18,
            weatherCode: 1,
            isDay: false,
          ),
        ],
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

