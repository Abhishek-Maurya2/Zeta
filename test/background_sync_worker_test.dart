import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zeta/database/account_scope.dart';
import 'package:zeta/database/app_database.dart';
import 'package:zeta/database/daos/session_dao.dart';
import 'package:zeta/database/daos/sync_outbox_dao.dart';
import 'package:zeta/database/daos/task_dao.dart';
import 'package:zeta/models/pomodoro.dart';
import 'package:zeta/models/task.dart';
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

  test('applyPendingPomodoroSessions persists sessions and queues outbox sync', () async {
    await applyPendingPomodoroSessions(
      sessionDao: sessionDao,
      rawSessions: const [
        {
          'mode': 'focus',
          'minutes': 25,
          'completedAt': 1700000010000,
        },
        {
          'mode': 'shortBreak',
          'minutes': 5,
          'completedAt': 1700000020000,
        },
      ],
    );

    final sessions = await sessionDao.getAllSessions();
    expect(sessions, hasLength(2));
    expect(sessions[0].mode, PomodoroMode.focus);
    expect(sessions[0].minutes, 25);
    expect(sessions[1].mode, PomodoroMode.shortBreak);
    expect(sessions[1].minutes, 5);

    final pendingOutbox = await outboxDao.pendingForAccount(
      'user-123',
      feature: 'pomodoro',
    );
    expect(pendingOutbox, hasLength(2));
  });
}
