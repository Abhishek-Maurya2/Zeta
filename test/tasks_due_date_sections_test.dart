import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zeta/database/database_provider.dart';
import 'package:zeta/pages/settings/components/settings_section_heading.dart';
import 'package:zeta/pages/tasks/tasks_page.dart';
import 'package:zeta/providers/task_provider.dart';
import 'package:zeta/services/cross_device_service.dart';
import 'package:zeta/services/preferences_service.dart';
import 'package:zeta/utils/date_time_utils.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      PreferencesService.keyCrossDeviceEnabled: false,
    });
    await PreferencesService.instance.init();
    await PreferencesService.instance.setCrossDeviceEnabled(false);
    try {
      final db = DatabaseProvider.instance.db;
      await db.delete(db.tasksTable).go();
    } catch (_) {}
    addTearDown(() {
      CrossDeviceService.instance.dispose();
    });
  });

  Finder sectionHeading(String title) => find.descendant(
    of: find.byType(SettingsSectionHeading),
    matching: find.text(title),
  );

  testWidgets(
    'TasksPage splits Scheduled into Overdue, Today, Tomorrow, and Scheduled when sorted by dueDate',
    (tester) async {
      final taskProvider = TaskProvider();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<TaskProvider>.value(value: taskProvider),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: TasksPage(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final yesterday = today.subtract(const Duration(days: 1));
      final tomorrow = today.add(const Duration(days: 1));
      final later = today.add(const Duration(days: 3));

      await taskProvider.addTask(
        title: 'Overdue Task',
        dueDate: DateTimeUtils.formatDateYMD(yesterday),
      );
      await taskProvider.addTask(
        title: 'Today Task',
        dueDate: DateTimeUtils.formatDateYMD(today),
      );
      await taskProvider.addTask(
        title: 'Tomorrow Task',
        dueDate: DateTimeUtils.formatDateYMD(tomorrow),
      );
      await taskProvider.addTask(
        title: 'Future Task',
        dueDate: DateTimeUtils.formatDateYMD(later),
      );
      await taskProvider.addTask(title: 'Backlog Task');

      taskProvider.setSortBy(TaskSortOption.dueDate);
      await tester.pumpAndSettle();

      expect(sectionHeading('Overdue'), findsOneWidget);
      expect(sectionHeading('Today'), findsOneWidget);
      expect(sectionHeading('Tomorrow'), findsOneWidget);
      expect(sectionHeading('Scheduled'), findsOneWidget);

      // Verify vertical ordering of visible headings
      expect(
        tester.getTopLeft(sectionHeading('Overdue')).dy,
        lessThan(tester.getTopLeft(sectionHeading('Today')).dy),
      );
      expect(
        tester.getTopLeft(sectionHeading('Today')).dy,
        lessThan(tester.getTopLeft(sectionHeading('Tomorrow')).dy),
      );
      expect(
        tester.getTopLeft(sectionHeading('Tomorrow')).dy,
        lessThan(tester.getTopLeft(sectionHeading('Scheduled')).dy),
      );

      // Scroll down to reveal Unscheduled inside the CustomScrollView
      await tester.scrollUntilVisible(
        sectionHeading('Unscheduled'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(sectionHeading('Unscheduled'), findsOneWidget);

      // Switching back to creationDesc groups all due-dated tasks under Scheduled
      taskProvider.setSortBy(TaskSortOption.creationDesc);
      await tester.pumpAndSettle();

      expect(sectionHeading('Overdue'), findsNothing);
      expect(sectionHeading('Today'), findsNothing);
      expect(sectionHeading('Tomorrow'), findsNothing);
      expect(sectionHeading('Scheduled'), findsOneWidget);
      await tester.scrollUntilVisible(
        sectionHeading('Unscheduled'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(sectionHeading('Unscheduled'), findsOneWidget);

      CrossDeviceService.instance.dispose();
      await tester.pump(const Duration(minutes: 5));
    },
  );
}
