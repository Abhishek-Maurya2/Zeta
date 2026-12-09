import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../database/account_scope.dart';
import '../database/app_database.dart';
import '../database/daos/session_dao.dart';
import '../database/daos/task_dao.dart';
import '../database/database_provider.dart';
import '../models/pomodoro.dart';
import 'android_pomodoro_widget_service.dart';
import 'android_tasks_widget_service.dart';
import 'network_service.dart';
import 'pomodoro_sync_service.dart';
import 'preferences_service.dart';
import 'supabase_service.dart';
import 'supabase_sync_service.dart';

const MethodChannel _bgChannel = MethodChannel('zeta/background_sync');

/// Headless Dart entrypoint launched by Android WorkManager (`BackgroundSyncWorker`)
/// when widget or notification actions occur while the main app is closed.
Future<void> runBackgroundSync() async {
  WidgetsFlutterBinding.ensureInitialized();

  var needsRetry = false;
  var dbInitialized = false;
  try {
    await () async {
      await PreferencesService.instance.init();
      DatabaseProvider.instance.init(AppDatabase.isolated());
      dbInitialized = true;

      final supabase = SupabaseService();
      var supabaseInitFailed = false;
      try {
        await supabase.init();
      } catch (e) {
        supabaseInitFailed = true;
        debugPrint('backgroundSyncMain: SupabaseService.init warning: $e');
      }
      AccountScope.userId = supabase.currentUser?.id;

      // 0. Refresh Tasks & Pomodoro widget palettes (e.g. after wallpaper change)
      try {
        final deviceAccentColor =
            await _bgChannel.invokeMethod<int>('getDeviceAccentColor');
        final prefs = PreferencesService.instance.prefs;
        final themeModeName = prefs.getString('zeta_theme_mode');
        final themeMode = ThemeMode.values.firstWhere(
          (m) => m.name == themeModeName,
          orElse: () => ThemeMode.system,
        );
        final tasksPayload =
            AndroidTasksWidgetService.buildTasksWidgetPalettePayload(
          config: AndroidTasksWidgetService.instance.getConfig(),
          themeMode: themeMode,
          deviceAccentColor: deviceAccentColor,
        );
        final pomodoroPayload = AndroidPomodoroWidgetService
            .buildPomodoroWidgetPalettePayloadFromPrefs(
          deviceAccentColor: deviceAccentColor,
        );
        await _bgChannel.invokeMethod<void>('updateWidgetPalettes', {
          'tasks': tasksPayload,
          'pomodoro': pomodoroPayload,
          'deviceAccentColor': deviceAccentColor,
        });
      } catch (e) {
        debugPrint('backgroundSyncMain: widget palette refresh warning: $e');
      }

      final db = DatabaseProvider.instance.db;
      final taskDao = TaskDao(db);
      final sessionDao = SessionDao(db);

      // 1. Drain pending Tasks widget toggles into Drift + SyncOutboxDao
      final rawToggles =
          await _bgChannel.invokeMethod<String>('getPendingTaskToggles') ?? '[]';
      final toggles = decodePendingTaskToggles(rawToggles);
      if (toggles.isNotEmpty) {
        final maxTimestampMs = await applyPendingTaskToggles(
          taskDao: taskDao,
          toggles: toggles,
          stopOnMissing: supabaseInitFailed && AccountScope.userId == null,
        );
        if (maxTimestampMs > 0) {
          await _bgChannel.invokeMethod<void>(
            'clearPendingTaskToggles',
            maxTimestampMs,
          );
        }
      }

      // 1b. Drain pending Tasks widget subtask toggles into Drift + SyncOutboxDao
      final rawSubtaskToggles =
          await _bgChannel.invokeMethod<String>('getPendingSubtaskToggles') ??
              '[]';
      final subtaskToggles = decodePendingSubtaskToggles(rawSubtaskToggles);
      if (subtaskToggles.isNotEmpty) {
        final maxSubtaskTimestampMs = await applyPendingSubtaskToggles(
          taskDao: taskDao,
          toggles: subtaskToggles,
          stopOnMissing: supabaseInitFailed && AccountScope.userId == null,
        );
        if (maxSubtaskTimestampMs > 0) {
          await _bgChannel.invokeMethod<void>(
            'clearPendingSubtaskToggles',
            maxSubtaskTimestampMs,
          );
        }
      }

      if (toggles.isNotEmpty || subtaskToggles.isNotEmpty) {
        final updatedTasks = await taskDao.getActiveTasks();
        final rowsJson = jsonEncode(
          AndroidTasksWidgetService.buildTaskRowsPayload(updatedTasks),
        );
        await _bgChannel.invokeMethod<void>('refreshTasksWidget', rowsJson);
      }

      // 2. Drain pending completed Pomodoro sessions into Drift + SyncOutboxDao
      final rawSessions = await _bgChannel.invokeMethod<List<dynamic>>(
        'getPendingPomodoroSessions',
      );
      if (rawSessions != null && rawSessions.isNotEmpty) {
        if (AccountScope.userId == null) {
          needsRetry = true;
        } else {
          final persistedIds = await applyPendingPomodoroSessions(
            sessionDao: sessionDao,
            rawSessions: rawSessions,
          );
          if (persistedIds.isNotEmpty) {
            await _bgChannel.invokeMethod<bool>(
              'ackPendingPomodoroSessions',
              persistedIds,
            );
          }
        }
      }

      final hasPendingWork =
          toggles.isNotEmpty ||
          subtaskToggles.isNotEmpty ||
          (rawSessions != null && rawSessions.isNotEmpty);
      if (supabaseInitFailed && hasPendingWork) {
        needsRetry = true;
      }

      // 3. Push queued outbox changes to Supabase when online & authenticated
      await NetworkService().checkConnectivity();
      if (supabase.isInitialized && supabase.isAuthenticated) {
        if (!NetworkService().isOnline) {
          if (hasPendingWork) needsRetry = true;
        } else {
          final taskSync = SupabaseSyncService();
          taskSync.getTaskForSync = taskDao.getTaskById;
          await taskSync.processPendingQueue();

          final pomodoroSync = PomodoroSyncService();
          pomodoroSync.getSessionForSync = sessionDao.getSession;
          await pomodoroSync.processPendingQueue();

          final outbox = DatabaseProvider.instance.syncOutboxDao;
          final userId = supabase.effectiveUserId;
          final remainingTasks = await outbox.pendingForAccount(
            userId,
            feature: 'tasks',
          );
          final remainingPomodoro = await outbox.pendingForAccount(
            userId,
            feature: 'pomodoro',
          );
          if (remainingTasks.isNotEmpty || remainingPomodoro.isNotEmpty) {
            needsRetry = true;
          }
        }
      }
    }().timeout(const Duration(seconds: 38));
  } on TimeoutException catch (e) {
    debugPrint('backgroundSyncMain timed out: $e');
    needsRetry = true;
  } catch (e, st) {
    debugPrint('backgroundSyncMain error: $e\n$st');
    needsRetry = true;
  } finally {
    try {
      NetworkService().dispose();
    } catch (_) {}
    if (dbInitialized) {
      try {
        await DatabaseProvider.instance.close();
      } catch (_) {}
    }
    try {
      await _bgChannel.invokeMethod<void>('completeSync', {
        'needsRetry': needsRetry,
      });
    } catch (_) {}
  }
}

class PendingWidgetTaskToggle {
  final String taskId;
  final bool completed;
  final int updatedAtMs;

  const PendingWidgetTaskToggle({
    required this.taskId,
    required this.completed,
    required this.updatedAtMs,
  });
}

List<PendingWidgetTaskToggle> decodePendingTaskToggles(String rawJson) {
  try {
    final decoded = jsonDecode(rawJson);
    if (decoded is! List) return const [];
    final result = <PendingWidgetTaskToggle>[];
    for (final item in decoded) {
      if (item is! Map) continue;
      final taskId = item['taskId']?.toString() ?? '';
      if (taskId.isEmpty) continue;
      final completed = item['completed'] == true;
      final updatedAtMs = (item['updatedAtMs'] as num?)?.toInt() ?? 0;
      result.add(
        PendingWidgetTaskToggle(
          taskId: taskId,
          completed: completed,
          updatedAtMs: updatedAtMs,
        ),
      );
    }
    return result;
  } catch (_) {
    return const [];
  }
}

/// Applies [toggles] to [taskDao] via `upsertTaskAndQueue`, returning the
/// maximum `updatedAtMs` processed so callers can clear only processed entries.
///
/// When [stopOnMissing] is true (e.g. Supabase session restoration failed so
/// `AccountScope.userId` is null), processing stops before the first missing
/// task so user-owned toggles are preserved for retry.
Future<int> applyPendingTaskToggles({
  required TaskDao taskDao,
  required List<PendingWidgetTaskToggle> toggles,
  bool stopOnMissing = false,
}) async {
  var maxTimestampMs = 0;
  for (final toggle in toggles) {
    final existing = await taskDao.getTaskById(toggle.taskId);
    if (existing == null) {
      if (stopOnMissing) break;
      if (toggle.updatedAtMs > maxTimestampMs) {
        maxTimestampMs = toggle.updatedAtMs;
      }
      continue;
    }

    if (toggle.updatedAtMs > maxTimestampMs) {
      maxTimestampMs = toggle.updatedAtMs;
    }

    final updatedAt = toggle.updatedAtMs > 0
        ? DateTime.fromMillisecondsSinceEpoch(toggle.updatedAtMs)
        : DateTime.now();

    if (existing.completed == toggle.completed &&
        (!toggle.completed || existing.completedAt != null)) {
      continue;
    }

    existing.completed = toggle.completed;
    existing.updatedAt = updatedAt;
    existing.completedAt = toggle.completed
        ? (existing.completedAt ?? updatedAt)
        : null;
    await taskDao.upsertTaskAndQueue(existing);
  }
  return maxTimestampMs;
}

class PendingWidgetSubtaskToggle {
  final String taskId;
  final String subtaskId;
  final bool completed;
  final int updatedAtMs;

  const PendingWidgetSubtaskToggle({
    required this.taskId,
    required this.subtaskId,
    required this.completed,
    required this.updatedAtMs,
  });
}

List<PendingWidgetSubtaskToggle> decodePendingSubtaskToggles(String rawJson) {
  try {
    final decoded = jsonDecode(rawJson);
    if (decoded is! List) return const [];
    final result = <PendingWidgetSubtaskToggle>[];
    for (final item in decoded) {
      if (item is! Map) continue;
      final taskId = item['taskId']?.toString() ?? '';
      final subtaskId = item['subtaskId']?.toString() ?? '';
      if (taskId.isEmpty || subtaskId.isEmpty) continue;
      final completed = item['completed'] == true;
      final updatedAtMs = (item['updatedAtMs'] as num?)?.toInt() ?? 0;
      result.add(
        PendingWidgetSubtaskToggle(
          taskId: taskId,
          subtaskId: subtaskId,
          completed: completed,
          updatedAtMs: updatedAtMs,
        ),
      );
    }
    return result;
  } catch (_) {
    return const [];
  }
}

/// Applies [toggles] to subtasks in [taskDao] via `upsertTaskAndQueue`,
/// returning the maximum `updatedAtMs` processed.
Future<int> applyPendingSubtaskToggles({
  required TaskDao taskDao,
  required List<PendingWidgetSubtaskToggle> toggles,
  bool stopOnMissing = false,
}) async {
  var maxTimestampMs = 0;
  for (final toggle in toggles) {
    final existing = await taskDao.getTaskById(toggle.taskId);
    if (existing == null) {
      if (stopOnMissing) break;
      if (toggle.updatedAtMs > maxTimestampMs) {
        maxTimestampMs = toggle.updatedAtMs;
      }
      continue;
    }

    if (toggle.updatedAtMs > maxTimestampMs) {
      maxTimestampMs = toggle.updatedAtMs;
    }

    final subtaskIndex = existing.subtasks.indexWhere(
      (s) => s.id == toggle.subtaskId,
    );
    if (subtaskIndex == -1) continue;
    if (existing.subtasks[subtaskIndex].completed == toggle.completed) {
      continue;
    }

    final updatedAt = toggle.updatedAtMs > 0
        ? DateTime.fromMillisecondsSinceEpoch(toggle.updatedAtMs)
        : DateTime.now();

    existing.subtasks[subtaskIndex].completed = toggle.completed;
    existing.updatedAt = updatedAt;
    await taskDao.upsertTaskAndQueue(existing);
  }
  return maxTimestampMs;
}

/// Persists native completed Pomodoro sessions into [sessionDao] and queues
/// them in `SyncOutboxDao` for cloud sync, returning the list of persisted
/// `sessionId`s so callers can acknowledge only persisted entries.
Future<List<String>> applyPendingPomodoroSessions({
  required SessionDao sessionDao,
  required List<dynamic> rawSessions,
}) async {
  if (AccountScope.userId == null) {
    return const [];
  }
  const uuid = Uuid();
  final persistedIds = <String>[];
  for (final raw in rawSessions) {
    if (raw is! Map) continue;
    final rawSessionId = raw['sessionId']?.toString().trim() ?? '';
    final sessionId = rawSessionId.isNotEmpty ? rawSessionId : uuid.v4();
    final mode = PomodoroMode.fromString(raw['mode']?.toString() ?? 'focus');
    final minutes = (raw['minutes'] as num?)?.toInt() ?? 25;
    final completedAt =
        (raw['completedAt'] as num?)?.toInt() ??
        DateTime.now().millisecondsSinceEpoch;
    final session = PomodoroSessionLog(
      id: sessionId,
      mode: mode,
      minutes: minutes > 0 ? minutes : 1,
      completedAt: completedAt,
    );
    await sessionDao.upsertSessionAndQueue(session);
    if (rawSessionId.isNotEmpty) {
      persistedIds.add(rawSessionId);
    }
  }
  return persistedIds;
}
