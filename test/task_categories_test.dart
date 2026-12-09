import 'dart:io';

import 'package:drift/native.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zeta/components/glass_surface.dart';
import 'package:zeta/components/standard_chips.dart';
import 'package:zeta/components/task_card_item.dart';
import 'package:zeta/database/app_database.dart';
import 'package:zeta/database/daos/task_category_dao.dart';
import 'package:zeta/database/daos/task_dao.dart';
import 'package:zeta/database/database_provider.dart';
import 'package:zeta/models/task.dart';
import 'package:zeta/models/task_category.dart';
import 'package:zeta/pages/tasks/components/tasks_empty_view.dart';
import 'package:zeta/pages/tasks/components/tasks_filter_bar.dart';
import 'package:zeta/pages/tasks/tasks_page.dart';
import 'package:zeta/providers/task_provider.dart';
import 'package:zeta/services/cross_device_service.dart';
import 'package:zeta/services/preferences_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TaskCategory database & DAO', () {
    test(
      'persists categories, task.categoryId, and clears on category delete',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('zeta_cat_db_');
        final dbFile = File('${tempDir.path}/categories_test.db');

        final db = AppDatabase(NativeDatabase(dbFile));
        final categoryDao = TaskCategoryDao(db);
        final taskDao = TaskDao(db);

        final cat = TaskCategory(
          id: 'cat-work',
          name: 'Work',
          colorValue: TaskCategory.presetColors.first.toARGB32(),
          iconKey: 'work',
          sortOrder: 0,
        );
        await categoryDao.upsertCategory(cat);

        final task = Task(
          id: 'task-1',
          title: 'Prepare design spec',
          categoryId: cat.id,
        );
        await taskDao.upsertTask(task);
        await db.close();

        // Reopen to confirm persistence
        final reopened = AppDatabase(NativeDatabase(dbFile));
        final reopenedCatDao = TaskCategoryDao(reopened);
        final reopenedTaskDao = TaskDao(reopened);

        final loadedCategories = await reopenedCatDao.getActiveCategories();
        expect(loadedCategories.map((c) => c.name), ['Work']);
        expect(loadedCategories.first.iconKey, 'work');

        final loadedTask = await reopenedTaskDao.getTask('task-1');
        expect(loadedTask?.categoryId, 'cat-work');

        await reopenedTaskDao.clearCategoryFromTasks('cat-work');
        await reopenedCatDao.hardDelete('cat-work');

        expect(await reopenedCatDao.getActiveCategories(), isEmpty);
        final clearedTask = await reopenedTaskDao.getTask('task-1');
        expect(clearedTask?.categoryId, isNull);

        await reopened.close();
        try {
          await tempDir.delete(recursive: true);
        } catch (_) {}
      },
    );
  });

  group('TaskProvider categories & filtering', () {
    late TaskProvider taskProvider;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        PreferencesService.keyCrossDeviceEnabled: false,
      });
      await PreferencesService.instance.init();
      await PreferencesService.instance.setCrossDeviceEnabled(false);

      final db = DatabaseProvider.instance.db;
      await db.delete(db.tasksTable).go();
      await db.delete(db.taskCategoriesTable).go();

      taskProvider = TaskProvider();
      await taskProvider.loadFuture;
      addTearDown(() {
        taskProvider.dispose();
        CrossDeviceService.instance.dispose();
      });
    });

    test(
      'sorts due dates by time and places date-only tasks at day end',
      () async {
        const dueDate = '2026-12-09';
        await taskProvider.addTask(title: 'No time', dueDate: dueDate);
        await taskProvider.addTask(
          title: 'Afternoon',
          dueDate: dueDate,
          hasTime: true,
          dueTime: '3:00 PM',
        );
        await taskProvider.addTask(
          title: 'Morning',
          dueDate: dueDate,
          hasTime: true,
          dueTime: '9:00 AM',
        );
        await taskProvider.addTask(title: 'No due date');

        taskProvider.setSortBy(TaskSortOption.dueDate);

        const expectedOrder = ['Morning', 'Afternoon', 'No time'];
        expect(
          taskProvider.filteredAndSortedTasks
              .map((task) => task.title)
              .toList(),
          [...expectedOrder, 'No due date'],
        );
        expect(
          taskProvider.dueActiveTasks.map((task) => task.title).toList(),
          expectedOrder,
        );
        expect(
          taskProvider.tasksByDateKey['2026-12-9']
              ?.map((task) => task.title)
              .toList(),
          expectedOrder,
        );
      },
    );

    test('category counts include pending tasks only', () async {
      final work = await taskProvider.createCategory(name: 'Work');
      final pendingWorkId = await taskProvider.addTask(
        title: 'Pending work',
        categoryId: work.id,
      );
      final completedWorkId = await taskProvider.addTask(
        title: 'Completed work',
        categoryId: work.id,
      );
      final pendingUncategorizedId = await taskProvider.addTask(
        title: 'Pending uncategorized',
      );
      final completedUncategorizedId = await taskProvider.addTask(
        title: 'Completed uncategorized',
      );

      taskProvider.markTaskCompleted(completedWorkId);
      taskProvider.markTaskCompleted(completedUncategorizedId);

      expect(taskProvider.countForCategoryFilter(work.id), 1);
      expect(
        taskProvider.countForCategoryFilter(
          TaskProvider.uncategorizedFilterValue,
        ),
        1,
      );
      expect(taskProvider.countForCategoryFilter(null), 2);
      expect(taskProvider.pendingTasks.map((task) => task.id).toSet(), {
        pendingWorkId,
        pendingUncategorizedId,
      });
    });

    test('creates, assigns, bulk-assigns, filters orthogonally, and deletes categories', () async {
      final work = await taskProvider.createCategory(
        name: 'Work',
        colorValue: TaskCategory.presetColors[0].toARGB32(),
        iconKey: 'work',
      );
      final health = await taskProvider.createCategory(
        name: 'Health',
        colorValue: TaskCategory.presetColors[1].toARGB32(),
        iconKey: 'fitness',
      );

      final workTaskId = await taskProvider.addTask(
        title: 'Ship categories',
        categoryId: work.id,
      );
      final healthTaskId = await taskProvider.addTask(
        title: 'Evening run',
        dueDate: '2026-12-01',
        categoryId: health.id,
      );
      final plainTaskId = await taskProvider.addTask(title: 'Buy milk');

      expect(taskProvider.pendingTasks.length, 3);
      expect(taskProvider.countForCategoryFilter(work.id), 1);
      expect(
        taskProvider.countForCategoryFilter(
          TaskProvider.uncategorizedFilterValue,
        ),
        1,
      );

      // Filter to Work
      taskProvider.setCategoryFilter(work.id);
      expect(taskProvider.pendingTasks.map((t) => t.id), [workTaskId]);
      expect(taskProvider.selectedCategoryLabel, 'Work');

      // Filter to Uncategorized
      taskProvider.setCategoryFilter(TaskProvider.uncategorizedFilterValue);
      expect(taskProvider.pendingTasks.map((t) => t.id), [plainTaskId]);
      expect(taskProvider.selectedCategoryLabel, 'Uncategorized');

      // Bulk-assign Health + Uncategorized tasks to Work
      taskProvider.clearCategoryFilter();
      taskProvider.selectTask(healthTaskId);
      taskProvider.selectTask(plainTaskId);
      taskProvider.setCategoryForSelectedTasks(work.id);

      expect(taskProvider.isSelectionMode, isFalse);
      expect(taskProvider.countForCategoryFilter(work.id), 3);

      // Deleting active filtered category clears task.categoryId & resets filter
      taskProvider.setCategoryFilter(work.id);
      await taskProvider.deleteCategory(work.id);

      expect(taskProvider.isCategoryFiltered, isFalse);
      expect(taskProvider.allTasks.every((t) => t.categoryId == null), isTrue);
    });
  });

  group('Categories UI widgets', () {
    late TaskProvider taskProvider;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        PreferencesService.keyCrossDeviceEnabled: false,
      });
      await PreferencesService.instance.init();
      await PreferencesService.instance.setCrossDeviceEnabled(false);

      final db = DatabaseProvider.instance.db;
      await db.delete(db.tasksTable).go();
      await db.delete(db.taskCategoriesTable).go();

      taskProvider = TaskProvider();
      await taskProvider.loadFuture;
      addTearDown(() {
        taskProvider.dispose();
        CrossDeviceService.instance.dispose();
      });
    });

    testWidgets(
      'TaskCardItem displays TaskCategoryChip and fires onCategoryTap',
      (tester) async {
        final category = TaskCategory(
          id: 'cat-dev',
          name: 'Engineering',
          colorValue: TaskCategory.presetColors[0].toARGB32(),
          iconKey: 'code',
        );
        final task = Task(
          id: 'task-dev',
          title: 'Write widget tests',
          categoryId: category.id,
        );
        var tapped = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TaskCardItem(
                task: task,
                category: category,
                onCategoryTap: () => tapped = true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(TaskCategoryChip), findsOneWidget);
        expect(find.text('Engineering'), findsOneWidget);

        await tester.tap(find.byType(TaskCategoryChip));
        await tester.pumpAndSettle();
        expect(tapped, isTrue);
      },
    );

    testWidgets(
      'TasksFilterBar opens Space-style Glass dropdown without All/Uncategorized options',
      (tester) async {
        final work = await taskProvider.createCategory(name: 'Polity');
        await taskProvider.addTask(title: 'Task A', categoryId: work.id);

        Widget buildFilterBar() => MaterialApp(
          home: Scaffold(
            body: TasksFilterBar(
              filter: taskProvider.filter,
              totalCount: taskProvider.totalCount,
              sortBy: taskProvider.sortBy,
              onFilterChanged: taskProvider.setFilter,
              onSortChanged: taskProvider.setSortBy,
              onCycleSort: taskProvider.cycleSortOption,
              taskProvider: taskProvider,
              isCompact: false,
            ),
          ),
        );

        await tester.pumpWidget(buildFilterBar());
        await tester.pumpAndSettle();

        expect(find.text('Category').hitTestable(), findsOneWidget);
        expect(find.textContaining('Pending'), findsNothing);
        expect(
          find.byIcon(Symbols.expand_all_rounded).hitTestable(),
          findsOneWidget,
        );

        // Tap Category button inside M3EButtonGroup -> opens Space-style Glass panel
        await tester.tap(find.text('Category').hitTestable());
        await tester.pumpAndSettle();
        expect(
          find.byIcon(Symbols.collapse_all_rounded).hitTestable(),
          findsOneWidget,
        );

        expect(find.text('All Categories'), findsNothing);
        expect(find.text('Uncategorized'), findsNothing);
        expect(find.text('Polity').hitTestable(), findsOneWidget);

        // Select Polity from the dropdown
        await tester.tap(find.text('Polity').hitTestable());
        await tester.pumpAndSettle();
        expect(taskProvider.selectedCategoryFilter, work.id);

        await tester.pumpWidget(buildFilterBar());
        await tester.pumpAndSettle();
        expect(find.text('Polity').hitTestable(), findsOneWidget);

        // Tapping All (1) clears the active category filter
        await tester.tap(find.text('All (1)').hitTestable());
        await tester.pumpAndSettle();
        expect(taskProvider.isCategoryFiltered, isFalse);
      },
    );

    testWidgets('TasksFilterBar sort segment opens the glass sort menu', (
      tester,
    ) async {
      Widget buildFilterBar() => MaterialApp(
        home: Scaffold(
          body: TasksFilterBar(
            filter: taskProvider.filter,
            totalCount: taskProvider.totalCount,
            sortBy: taskProvider.sortBy,
            onFilterChanged: taskProvider.setFilter,
            onSortChanged: taskProvider.setSortBy,
            onCycleSort: taskProvider.cycleSortOption,
            taskProvider: taskProvider,
            isCompact: false,
          ),
        ),
      );

      await tester.pumpWidget(buildFilterBar());
      await tester.pumpAndSettle();

      expect(find.byType(GlassSurface), findsNothing);
      final sortOptions = find.bySemanticsLabel('Sort options');
      expect(sortOptions, findsOneWidget);
      await tester.tap(sortOptions);
      await tester.pumpAndSettle();

      expect(find.byType(GlassSurface), findsOneWidget);
      expect(find.text('Due Date'), findsOneWidget);
      expect(find.text('Newest'), findsWidgets);
      expect(find.text('Oldest'), findsOneWidget);
      expect(find.text('Date Created'), findsNothing);
      expect(find.text('Alphabetical'), findsNothing);
    });

    testWidgets(
      'TasksFilterBar allows editing an existing category from the dropdown',
      (tester) async {
        await taskProvider.createCategory(name: 'Polity');

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TasksFilterBar(
                filter: taskProvider.filter,
                totalCount: taskProvider.totalCount,
                sortBy: taskProvider.sortBy,
                onFilterChanged: taskProvider.setFilter,
                onSortChanged: taskProvider.setSortBy,
                onCycleSort: taskProvider.cycleSortOption,
                taskProvider: taskProvider,
                isCompact: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Category').hitTestable());
        await tester.pumpAndSettle();

        // Verify connected button group inside dropdown tile shows count and pencil
        expect(
          find.descendant(
            of: find.byType(M3EListItem),
            matching: find.byType(M3EButtonGroup),
          ),
          findsOneWidget,
        );
        expect(find.text('0').hitTestable(), findsOneWidget);

        // Tap the edit icon on the Polity row
        await tester.tap(find.byIcon(Symbols.edit_rounded).hitTestable());
        await tester.pumpAndSettle();

        expect(find.text('Edit Category'), findsOneWidget);
        await tester.enterText(find.byType(TextField).last, 'GS-II Polity');
        await tester.pumpAndSettle();

        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(taskProvider.categories.map((c) => c.name), ['GS-II Polity']);
      },
    );

    testWidgets(
      'TasksPage separates tasks under Scheduled and Unscheduled headings',
      (tester) async {
        await taskProvider.addTask(title: 'Due Soon', dueDate: '2026-12-01');
        await taskProvider.addTask(title: 'Anytime Task');

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<TaskProvider>.value(value: taskProvider),
            ],
            child: const MaterialApp(home: Scaffold(body: TasksPage())),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Scheduled'), findsOneWidget);
        expect(find.text('Unscheduled'), findsOneWidget);
        expect(find.text('Due Soon'), findsOneWidget);
        expect(find.text('Anytime Task'), findsOneWidget);
      },
    );

    testWidgets(
      'TasksEmptyView offers 1-tap clear when category filter has no tasks',
      (tester) async {
        var cleared = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TasksEmptyView(
                filter: TaskFilter.all,
                isSearching: false,
                searchQuery: '',
                onClearSearch: () {},
                isCategoryFiltered: true,
                selectedCategoryLabel: 'Fitness',
                onClearCategoryFilter: () => cleared = true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('No tasks in Fitness'), findsOneWidget);
        expect(find.text('Clear category filter'), findsOneWidget);

        await tester.tap(find.text('Clear category filter'));
        await tester.pumpAndSettle();
        expect(cleared, isTrue);
      },
    );
  });
}
