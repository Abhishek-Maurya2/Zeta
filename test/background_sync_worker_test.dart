import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart' show Brightness, Color, ColorScheme, ThemeMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:zeta/database/account_scope.dart';
import 'package:zeta/database/app_database.dart';
import 'package:zeta/database/daos/session_dao.dart';
import 'package:zeta/database/daos/sync_outbox_dao.dart';
import 'package:zeta/database/daos/task_dao.dart';
import 'package:zeta/models/pomodoro.dart';
import 'package:zeta/models/task.dart';
import 'package:zeta/services/android_pomodoro_widget_service.dart';
import 'package:zeta/services/android_tasks_widget_service.dart';
import 'package:zeta/services/background_sync_worker.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late TaskDao taskDao;
  late SessionDao sessionDao;
  late SyncOutboxDao outboxDao;

  setUp(() async {
    AccountScope.userId = 'user-123';
    db = AppDatabase(NativeDatabase.memory());
    taskDao = TaskDao(db);
    sessionDao = SessionDao(db);
    outboxDao = SyncOutboxDao(db);
  });

  tearDown(() async {
    AccountScope.userId = null;
    await db.close();
  });

  test('decodePendingTaskToggles parses valid entries and ignores malformed', () {
    const raw =
        '[{"taskId":"t1","completed":true,"updatedAtMs":1700000000000},{"taskId":"","completed":true},"bad"]';
    final toggles = decodePendingTaskToggles(raw);
    expect(toggles, hasLength(1));
    expect(toggles.first.taskId, 't1');
    expect(toggles.first.completed, isTrue);
    expect(toggles.first.updatedAtMs, 1700000000000);
  });

  test('applyPendingTaskToggles persists completion and queues outbox sync', () async {
    final now = DateTime(2026, 12, 4, 8, 0);
    await taskDao.upsertTask(
      Task(
        id: 'task-1',
        title: 'Buy milk',
        createdAt: now,
        updatedAt: now,
      ),
    );

    final maxTs = await applyPendingTaskToggles(
      taskDao: taskDao,
      toggles: const [
        PendingWidgetTaskToggle(
          taskId: 'task-1',
          completed: true,
          updatedAtMs: 1700000005000,
        ),
        PendingWidgetTaskToggle(
          taskId: 'missing-task',
          completed: true,
          updatedAtMs: 1700000006000,
        ),
      ],
    );

    expect(maxTs, 1700000006000);

    final saved = await taskDao.getTaskById('task-1');
    expect(saved, isNotNull);
    expect(saved!.completed, isTrue);
    expect(saved.completedAt, isNotNull);

    final pendingOutbox = await outboxDao.pendingForAccount(
      'user-123',
      feature: 'tasks',
    );
    expect(pendingOutbox.any((e) => e.entityId == 'task-1'), isTrue);
  });

  test('applyPendingPomodoroSessions persists sessions with deterministic sessionId and queues outbox sync', () async {
    final persistedIds = await applyPendingPomodoroSessions(
      sessionDao: sessionDao,
      rawSessions: const [
        {
          'sessionId': 'sess-1',
          'mode': 'focus',
          'minutes': 25,
          'completedAt': 1700000010000,
        },
        {
          'sessionId': 'sess-2',
          'mode': 'shortBreak',
          'minutes': 5,
          'completedAt': 1700000020000,
        },
      ],
    );

    expect(persistedIds, ['sess-1', 'sess-2']);

    final sessions = await sessionDao.getAllSessions();
    expect(sessions, hasLength(2));
    expect(sessions[0].id, 'sess-1');
    expect(sessions[0].mode, PomodoroMode.focus);
    expect(sessions[0].minutes, 25);
    expect(sessions[1].id, 'sess-2');
    expect(sessions[1].mode, PomodoroMode.shortBreak);
    expect(sessions[1].minutes, 5);

    final pendingOutbox = await outboxDao.pendingForAccount(
      'user-123',
      feature: 'pomodoro',
    );
    expect(pendingOutbox, hasLength(2));
  });

  test('applyPendingPomodoroSessions skips persistence when AccountScope.userId is null', () async {
    AccountScope.userId = null;
    final persistedIds = await applyPendingPomodoroSessions(
      sessionDao: sessionDao,
      rawSessions: const [
        {
          'sessionId': 'sess-orphan',
          'mode': 'focus',
          'minutes': 25,
          'completedAt': 1700000010000,
        },
      ],
    );

    expect(persistedIds, isEmpty);
    final sessions = await sessionDao.getAllSessions();
    expect(sessions, isEmpty);
  });

  test('SyncOutboxDao dead-letters entries after maxSyncAttempts failures', () async {
    await outboxDao.enqueue(
      userId: 'user-123',
      feature: 'pomodoro',
      entityType: 'session',
      entityId: 'sess-dlq',
      operation: 'upsert',
    );

    for (var i = 0; i < SyncOutboxDao.maxSyncAttempts; i++) {
      final pending = await outboxDao.pendingForAccount(
        'user-123',
        feature: 'pomodoro',
      );
      expect(pending, hasLength(1));
      await outboxDao.recordFailure(
        pending.first.id,
        pending.first.createdAtMs,
        'network error',
      );
    }

    final afterLimit = await outboxDao.pendingForAccount(
      'user-123',
      feature: 'pomodoro',
    );
    expect(afterLimit, isEmpty);
    expect(
      await outboxDao.hasPending(
        userId: 'user-123',
        feature: 'pomodoro',
        entityType: 'session',
        entityId: 'sess-dlq',
      ),
      isFalse,
    );
  });

  test(
    'decodePendingSubtaskToggles parses valid entries and ignores malformed',
    () {
      const raw =
          '[{"taskId":"t1","subtaskId":"s1","completed":true,"updatedAtMs":1700000000000},{"taskId":"t1","subtaskId":""},"bad"]';
      final toggles = decodePendingSubtaskToggles(raw);
      expect(toggles, hasLength(1));
      expect(toggles.first.taskId, 't1');
      expect(toggles.first.subtaskId, 's1');
      expect(toggles.first.completed, isTrue);
      expect(toggles.first.updatedAtMs, 1700000000000);
    },
  );

  test(
    'applyPendingSubtaskToggles persists subtask completion and queues outbox sync',
    () async {
      final now = DateTime(2026, 12, 4, 8, 0);
      await taskDao.upsertTask(
        Task(
          id: 'task-sub-1',
          title: 'Plan trip',
          subtasks: [
            Subtask(id: 'sub-1', title: 'Book flights', completed: false),
            Subtask(id: 'sub-2', title: 'Pack bag', completed: false),
          ],
          createdAt: now,
          updatedAt: now,
        ),
      );

      final maxTs = await applyPendingSubtaskToggles(
        taskDao: taskDao,
        toggles: const [
          PendingWidgetSubtaskToggle(
            taskId: 'task-sub-1',
            subtaskId: 'sub-1',
            completed: true,
            updatedAtMs: 1700000007000,
          ),
        ],
      );

      expect(maxTs, 1700000007000);

      final saved = await taskDao.getTaskById('task-sub-1');
      expect(saved, isNotNull);
      expect(saved!.subtasks[0].completed, isTrue);
      expect(saved.subtasks[1].completed, isFalse);

      final pendingOutbox = await outboxDao.pendingForAccount(
        'user-123',
        feature: 'tasks',
      );
      expect(pendingOutbox.any((e) => e.entityId == 'task-sub-1'), isTrue);
    },
  );

  test('buildTaskRowsPayload includes subtaskItems for tasks with subtasks', () {
    final now = DateTime(2026, 12, 4, 8, 0);
    final rows = AndroidTasksWidgetService.buildTaskRowsPayload([
      Task(
        id: 't1',
        title: 'Task with subtasks',
        subtasks: [
          Subtask(id: 's1', title: 'First', completed: true),
          Subtask(id: 's2', title: 'Second', completed: false),
        ],
        createdAt: now,
        updatedAt: now,
      ),
    ]);

    expect(rows, hasLength(1));
    expect(rows.first['subtasks'], '1/2');
    expect(rows.first['subtaskItems'], [
      {'id': 's1', 'title': 'First', 'completed': true},
      {'id': 's2', 'title': 'Second', 'completed': false},
    ]);
  });

  test('buildTasksWidgetPalettePayload includes light and dark maps and follows themeMode', () {
    const config = TasksWidgetConfig();
    final lightSystemPayload =
        AndroidTasksWidgetService.buildTasksWidgetPalettePayload(
      config: config,
      themeMode: ThemeMode.system,
      deviceAccentColor: 0xFF6750A4,
      platformBrightnessOverride: Brightness.light,
    );
    final darkSystemPayload =
        AndroidTasksWidgetService.buildTasksWidgetPalettePayload(
      config: config,
      themeMode: ThemeMode.system,
      deviceAccentColor: 0xFF6750A4,
      platformBrightnessOverride: Brightness.dark,
    );
    final forcedDarkPayload =
        AndroidTasksWidgetService.buildTasksWidgetPalettePayload(
      config: config,
      themeMode: ThemeMode.dark,
      deviceAccentColor: 0xFF6750A4,
      platformBrightnessOverride: Brightness.light,
    );

    expect(lightSystemPayload['themeMode'], 'system');
    expect(lightSystemPayload['light'], isA<Map<String, int>>());
    expect(lightSystemPayload['dark'], isA<Map<String, int>>());
    final lightMap = lightSystemPayload['light']! as Map<String, int>;
    final darkMap = lightSystemPayload['dark']! as Map<String, int>;
    expect(lightSystemPayload['bgColor'], lightMap['bgColor']);
    expect(darkSystemPayload['bgColor'], darkMap['bgColor']);
    expect(forcedDarkPayload['bgColor'], darkMap['bgColor']);
    expect(lightMap['bgColor'], isNot(equals(darkMap['bgColor'])));
  });

  test('buildPomodoroWidgetPalettePayload includes light and dark maps and follows themeMode', () {
    final lightScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF6750A4),
      brightness: Brightness.light,
    );
    final darkScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF6750A4),
      brightness: Brightness.dark,
    );

    final systemLight =
        AndroidPomodoroWidgetService.buildPomodoroWidgetPalettePayload(
      lightScheme: lightScheme,
      darkScheme: darkScheme,
      themeMode: ThemeMode.system,
      platformBrightnessOverride: Brightness.light,
    );
    final systemDark =
        AndroidPomodoroWidgetService.buildPomodoroWidgetPalettePayload(
      lightScheme: lightScheme,
      darkScheme: darkScheme,
      themeMode: ThemeMode.system,
      platformBrightnessOverride: Brightness.dark,
    );
    final forcedLight =
        AndroidPomodoroWidgetService.buildPomodoroWidgetPalettePayload(
      lightScheme: lightScheme,
      darkScheme: darkScheme,
      themeMode: ThemeMode.light,
      platformBrightnessOverride: Brightness.dark,
    );

    expect(systemLight['light'], isA<Map<String, int>>());
    expect(systemLight['dark'], isA<Map<String, int>>());
    expect(
      systemLight['surfaceContainer'],
      lightScheme.surfaceContainerHigh.toARGB32(),
    );
    expect(
      systemDark['surfaceContainer'],
      darkScheme.surfaceContainerHigh.toARGB32(),
    );
    expect(
      forcedLight['surfaceContainer'],
      lightScheme.surfaceContainerHigh.toARGB32(),
    );
  });
}
