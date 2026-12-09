import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zeta/database/database_provider.dart';
import 'package:zeta/pages/tasks/components/tasks_filter_bar.dart';
import 'package:zeta/providers/task_provider.dart';
import 'package:zeta/services/cross_device_service.dart';
import 'package:zeta/services/preferences_service.dart';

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
      await db.delete(db.taskCategoriesTable).go();
    } catch (_) {}
    addTearDown(() {
      CrossDeviceService.instance.dispose();
    });
  });

  Future<void> pumpAtWidth(
    WidgetTester tester, {
    required TaskProvider provider,
    required double width,
    required bool isCompact,
  }) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: provider,
            builder: (context, _) => TasksFilterBar(
              filter: provider.filter,
              totalCount: provider.totalCount,
              sortBy: provider.sortBy,
              onFilterChanged: provider.setFilter,
              onSortChanged: provider.setSortBy,
              onCycleSort: provider.cycleSortOption,
              taskProvider: provider,
              isCompact: isCompact,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'TasksFilterBar shows 3 categories on large, 2 on medium and compact with icons only when selected',
    (tester) async {
      final provider = TaskProvider();
      await tester.pump(const Duration(milliseconds: 50));

      final cat1 = await provider.createCategory(name: 'Work', iconKey: 'work');
      await provider.createCategory(name: 'Health', iconKey: 'fitness');
      await provider.createCategory(name: 'Study', iconKey: 'school');
      await provider.createCategory(name: 'Personal', iconKey: 'home');

      // Large screen (>= 1200): All + 3 categories + expand
      await pumpAtWidth(
        tester,
        provider: provider,
        width: 1280,
        isCompact: false,
      );
      expect(find.text('All'), findsWidgets);
      expect(find.text('Work'), findsWidgets);
      expect(find.text('Health'), findsWidgets);
      expect(find.text('Study'), findsWidgets);
      expect(find.text('Personal'), findsNothing);
      expect(find.byIcon(Symbols.expand_all_rounded), findsWidgets);

      // Category icons are hidden when unselected
      expect(find.byIcon(cat1.icon), findsNothing);

      // Tapping an inline category filters by it and shows its icon; tapping again clears
      await tester.tap(find.text('Work').first);
      await tester.pumpAndSettle();
      expect(provider.selectedCategoryFilter, cat1.id);
      expect(find.byIcon(cat1.icon), findsWidgets);

      await tester.tap(find.text('Work').first);
      await tester.pumpAndSettle();
      expect(provider.selectedCategoryFilter, isNull);
      expect(find.byIcon(cat1.icon), findsNothing);

      // Medium screen (600-839): All + 2 categories + expand
      await pumpAtWidth(
        tester,
        provider: provider,
        width: 700,
        isCompact: false,
      );
      expect(find.text('All'), findsWidgets);
      expect(find.text('Work'), findsWidgets);
      expect(find.text('Health'), findsWidgets);
      expect(find.text('Study'), findsNothing);
      expect(find.text('Personal'), findsNothing);
      expect(find.byIcon(Symbols.expand_all_rounded), findsWidgets);

      // Compact screen (< 600): All + 2 categories + expand
      await pumpAtWidth(
        tester,
        provider: provider,
        width: 420,
        isCompact: true,
      );
      expect(find.text('All'), findsWidgets);
      expect(find.text('Work'), findsWidgets);
      expect(find.text('Health'), findsWidgets);
      expect(find.text('Study'), findsNothing);
      expect(find.text('Personal'), findsNothing);
      expect(find.byIcon(Symbols.expand_all_rounded), findsWidgets);

      CrossDeviceService.instance.dispose();
      await tester.pump(const Duration(minutes: 5));
    },
  );
}
