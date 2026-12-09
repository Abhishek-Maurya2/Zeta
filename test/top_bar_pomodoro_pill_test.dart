import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zeta/database/database_provider.dart';
import 'package:zeta/navigation/components/top_bar_pomodoro_pill.dart';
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

  Widget buildTestWidget(PomodoroProvider provider) {
    return MaterialApp(
      home: ChangeNotifierProvider<PomodoroProvider>.value(
        value: provider,
        child: const Scaffold(
          body: SizedBox(
            height: 64,
            child: Material(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [TopBarPomodoroPill()],
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('TopBarPomodoroPill is hidden when Pomodoro is not running', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final provider = PomodoroProvider();
    await tester.pump(const Duration(milliseconds: 50));

    expect(provider.isRunning, isFalse);

    await tester.pumpWidget(buildTestWidget(provider));
    await tester.pump();

    expect(find.byType(M3ELoadingIndicator), findsNothing);
    expect(find.text('25:00'), findsNothing);
    expect(find.byKey(const Key('pomodoro_pill_pause_btn')), findsNothing);

    provider.dispose();
  });

  testWidgets('TopBarPomodoroPill is hidden in compact mode even when running', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final provider = PomodoroProvider();
    await tester.pump(const Duration(milliseconds: 50));
    provider.startTimer();

    expect(provider.isRunning, isTrue);

    await tester.pumpWidget(buildTestWidget(provider));
    await tester.pump();

    expect(find.byType(M3ELoadingIndicator), findsNothing);
    expect(find.text('25:00'), findsNothing);

    provider.pauseTimer();
    provider.dispose();
  });

  testWidgets(
    'TopBarPomodoroPill shows standard loading indicator and time when running, '
    'and reveals pause/stop/skip on hover',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1000, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final provider = PomodoroProvider();
      await tester.pump(const Duration(milliseconds: 50));
      provider.startTimer();

      await tester.pumpWidget(buildTestWidget(provider));
      await tester.pump(const Duration(milliseconds: 50));

      final loadingFinder = find.byType(M3ELoadingIndicator);
      expect(loadingFinder, findsOneWidget);
      final loadingWidget = tester.widget<M3ELoadingIndicator>(loadingFinder);
      expect(loadingWidget.variant, M3ELoadingIndicatorVariant.defaultStyle);
      expect(find.text('25:00'), findsOneWidget);

      expect(find.byKey(const Key('pomodoro_pill_pause_btn')), findsNothing);
      expect(find.byKey(const Key('pomodoro_pill_stop_btn')), findsNothing);
      expect(find.byKey(const Key('pomodoro_pill_skip_btn')), findsNothing);

      // Hover over the pill
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);

      await gesture.moveTo(tester.getCenter(find.byType(TopBarPomodoroPill)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // Timer content hides, pause/stop/skip buttons appear
      expect(find.byType(M3ELoadingIndicator), findsNothing);
      expect(find.text('25:00'), findsNothing);
      expect(find.byKey(const Key('pomodoro_pill_pause_btn')), findsOneWidget);
      expect(find.byKey(const Key('pomodoro_pill_stop_btn')), findsOneWidget);
      expect(find.byKey(const Key('pomodoro_pill_skip_btn')), findsOneWidget);

      // Exit hover restores timer content
      await gesture.moveTo(const Offset(10, 10));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byType(M3ELoadingIndicator), findsOneWidget);
      expect(find.text('25:00'), findsOneWidget);
      expect(find.byKey(const Key('pomodoro_pill_pause_btn')), findsNothing);

      provider.pauseTimer();
      provider.dispose();
    },
  );

  testWidgets('TopBarPomodoroPill pause, stop, and skip buttons control timer', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final provider = PomodoroProvider();
    await tester.pump(const Duration(milliseconds: 50));
    provider.startTimer();

    await tester.pumpWidget(buildTestWidget(provider));
    await tester.pump(const Duration(milliseconds: 50));

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);

    // 1. Hover and tap Pause (pill stays visible so user can Resume)
    await gesture.moveTo(tester.getCenter(find.byType(TopBarPomodoroPill)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    await tester.tap(find.byKey(const Key('pomodoro_pill_pause_btn')));
    await tester.pump();
    expect(provider.isRunning, isFalse);
    expect(provider.hasActiveSession, isTrue);

    // Tap Resume on the still-visible pill
    await tester.tap(find.byKey(const Key('pomodoro_pill_pause_btn')));
    await tester.pump();
    expect(provider.isRunning, isTrue);

    // 2. Hover and tap Stop
    await gesture.moveTo(tester.getCenter(find.byType(TopBarPomodoroPill)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    await tester.tap(find.byKey(const Key('pomodoro_pill_stop_btn')));
    await tester.pump();
    expect(provider.isRunning, isFalse);
    expect(provider.hasActiveSession, isFalse);
    expect(provider.timeLeft, equals(provider.totalDuration));

    // 3. Restart, hover and tap Skip (pauses on next session, unified with notification Skip)
    final initialIndex = provider.activeQueueIndex;
    provider.startTimer();
    await tester.pump();
    await gesture.moveTo(tester.getCenter(find.byType(TopBarPomodoroPill)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    await tester.tap(find.byKey(const Key('pomodoro_pill_skip_btn')));
    await tester.pump();
    expect(provider.activeQueueIndex, equals(initialIndex + 1));
    expect(provider.isRunning, isFalse);
    expect(provider.hasActiveSession, isTrue);

    provider.resetTimer();
    provider.dispose();
  });

  testWidgets('TopBarPomodoroPill reflects isCountUp setting when updated', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final provider = PomodoroProvider();
    await tester.pump(const Duration(milliseconds: 50));
    provider.startTimer();
    provider.pauseTimer();

    await tester.pumpWidget(buildTestWidget(provider));
    await tester.pump();
    expect(find.text('25:00'), findsOneWidget);

    provider.updateSettings(provider.settings.copyWith(countUp: true));
    await tester.pump();
    expect(find.text('00:00'), findsOneWidget);

    provider.resetTimer();
    provider.dispose();
  });
}
