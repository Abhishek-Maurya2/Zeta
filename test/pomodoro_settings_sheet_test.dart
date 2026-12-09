import 'package:flutter_test/flutter_test.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zeta/components/settings_switch_tile.dart';
import 'package:zeta/database/database_provider.dart';
import 'package:zeta/models/pomodoro.dart';
import 'package:zeta/pages/pomodoro/components/pomodoro_settings_sheet.dart';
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

  Future<PomodoroProvider> pumpSettingsSheet(WidgetTester tester) async {
    final provider = PomodoroProvider();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(useMaterial3: true),
        home: ChangeNotifierProvider<PomodoroProvider>.value(
          value: provider,
          child: const Scaffold(
            body: PomodoroSettingsSheet(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return provider;
  }

  testWidgets('renders M3 sections, drag handle, header, and summary', (
    WidgetTester tester,
  ) async {
    final provider = await pumpSettingsSheet(tester);

    expect(find.text('Pomodoro Settings'), findsOneWidget);
    expect(find.text('25m focus · 5m break · 15m long every 4'), findsOneWidget);
    expect(find.text('Quick Presets'), findsOneWidget);
    expect(find.text('Timer Mode'), findsOneWidget);
    expect(find.text('Count Down'), findsOneWidget);
    expect(find.text('Count Up'), findsOneWidget);
    expect(find.text('Cycle Durations'), findsOneWidget);
    expect(find.text('Flow & Automation'), findsOneWidget);
    expect(find.text('Skip breaks'), findsOneWidget);
    expect(find.text('Sound & Notifications'), findsOneWidget);

    // Default settings -> reset button hidden
    expect(find.byTooltip('Reset to defaults'), findsNothing);
    expect(find.byTooltip('Close settings'), findsOneWidget);

    provider.dispose();
  });

  testWidgets('Count Up / Count Down SegmentedButton updates PomodoroProvider immediately', (
    WidgetTester tester,
  ) async {
    final provider = await pumpSettingsSheet(tester);

    expect(provider.settings.countUp, isFalse);
    expect(provider.isCountUp, isFalse);
    expect(
      find.text('Count down from your session duration'),
      findsOneWidget,
    );

    // Tap Count Up
    await tester.tap(find.text('Count Up'));
    await tester.pumpAndSettle();

    expect(provider.settings.countUp, isTrue);
    expect(provider.isCountUp, isTrue);
    expect(
      find.text('Count up from 00:00 to track elapsed time'),
      findsOneWidget,
    );
    // Reset button now visible because settings differ from defaults
    expect(find.byTooltip('Reset to defaults'), findsOneWidget);

    // Tap Count Down
    await tester.tap(find.text('Count Down'));
    await tester.pumpAndSettle();

    expect(provider.settings.countUp, isFalse);
    expect(provider.isCountUp, isFalse);
    expect(
      find.text('Count down from your session duration'),
      findsOneWidget,
    );
    expect(find.byTooltip('Reset to defaults'), findsNothing);

    provider.dispose();
  });

  testWidgets('Quick Preset updates durations and Reset restores defaults', (
    WidgetTester tester,
  ) async {
    final provider = await pumpSettingsSheet(tester);

    await tester.tap(find.text('Deep · 50/10'));
    await tester.pumpAndSettle();

    expect(provider.settings.focusDuration, 50);
    expect(provider.settings.shortBreakDuration, 10);
    expect(provider.settings.longBreakDuration, 20);
    expect(provider.settings.longBreakInterval, 3);
    expect(
      find.text('50m focus · 10m break · 20m long every 3'),
      findsOneWidget,
    );
    expect(find.byTooltip('Reset to defaults'), findsOneWidget);

    await tester.tap(find.byTooltip('Reset to defaults'));
    await tester.pumpAndSettle();

    expect(provider.settings.focusDuration, 25);
    expect(provider.settings.shortBreakDuration, 5);
    expect(provider.settings.longBreakDuration, 15);
    expect(provider.settings.longBreakInterval, 4);
    expect(find.byTooltip('Reset to defaults'), findsNothing);

    provider.dispose();
  });

  testWidgets('Skip breaks disables Auto-start breaks and updates summary', (
    WidgetTester tester,
  ) async {
    final provider = await pumpSettingsSheet(tester);

    final skipBreaksSwitch = find.descendant(
      of: find.ancestor(
        of: find.text('Skip breaks'),
        matching: find.byType(SettingsSwitchTile),
      ),
      matching: find.byType(M3ESwitch),
    );
    await tester.ensureVisible(skipBreaksSwitch);
    await tester.pumpAndSettle();
    await tester.tap(skipBreaksSwitch);
    await tester.pumpAndSettle();

    expect(provider.settings.skipBreaks, isTrue);
    expect(find.text('25m focus · Breaks skipped'), findsOneWidget);
    expect(find.text('Disabled while breaks are skipped'), findsOneWidget);

    provider.dispose();
  });

  testWidgets('Notification progress style toggles between session and queue', (
    WidgetTester tester,
  ) async {
    final provider = await pumpSettingsSheet(tester);

    final fullQueueFinder = find.text('Full queue');
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -800),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(fullQueueFinder);
    await tester.pumpAndSettle();
    await tester.tap(fullQueueFinder);
    await tester.pumpAndSettle();

    expect(
      provider.settings.notificationProgressMode,
      PomodoroNotificationProgressMode.queue,
    );
    expect(find.text('Track full Pomodoro queue segments'), findsOneWidget);

    // Disable progress notification -> hides progress style segmented button
    final progressNotifSwitch = find.descendant(
      of: find.ancestor(
        of: find.text('Progress notification'),
        matching: find.byType(SettingsSwitchTile),
      ),
      matching: find.byType(M3ESwitch),
    );
    await tester.ensureVisible(progressNotifSwitch);
    await tester.pumpAndSettle();
    await tester.tap(progressNotifSwitch);
    await tester.pumpAndSettle();

    expect(provider.settings.progressNotificationEnabled, isFalse);
    expect(find.text('Notification progress style'), findsNothing);

    provider.dispose();
  });

  testWidgets('Close button dismisses modal bottom sheet opened via show()', (
    WidgetTester tester,
  ) async {
    final provider = PomodoroProvider();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.pumpWidget(
      ChangeNotifierProvider<PomodoroProvider>.value(
        value: provider,
        child: MaterialApp(
          theme: ThemeData(useMaterial3: true),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => PomodoroSettingsSheet.show(context),
                  child: const Text('Open Settings'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Pomodoro Settings'), findsOneWidget);

    await tester.tap(find.byTooltip('Close settings'));
    await tester.pumpAndSettle();

    expect(find.text('Pomodoro Settings'), findsNothing);

    provider.dispose();
  });
}
